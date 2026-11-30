"""End-to-end security, cryptography, double-entry ledger, and top-up tests for Nonet-PTC FastAPI backend."""

from __future__ import annotations

import base64
import time

import pytest
from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey
from fastapi.testclient import TestClient

from app.config import Settings
from app.main import create_app


def generate_ed25519_keypair() -> tuple[Ed25519PrivateKey, str]:
    priv = Ed25519PrivateKey.generate()
    pub_raw = priv.public_key().public_bytes(
        encoding=serialization.Encoding.Raw,
        format=serialization.PublicFormat.Raw,
    )
    return priv, base64.b64encode(pub_raw).decode("ascii")


def sign_offline_qr(priv: Ed25519PrivateKey, username: str, amount: str, timestamp: int) -> dict:
    msg = f"{username}{amount}{timestamp}".encode("utf-8")
    sig_b64 = base64.b64encode(priv.sign(msg)).decode("ascii")
    return {
        "username": username,
        "amount": amount,
        "timestamp": timestamp,
        "signature": sig_b64,
    }


@pytest.fixture()
def client(tmp_path):
    settings = Settings(
        database_path=str(tmp_path / "test_nonet.db"),
        secret_key="test-jwt-secret-key-very-strong",
        webhook_secret="test-webhook-hmac-secret",
        token_ttl_seconds=3600,
        qr_max_age_seconds=300,
        initial_welcome_paisa=0,
    )
    app = create_app(settings)
    with TestClient(app) as tc:
        yield tc


def register_user(client: TestClient, username: str, email: str, password: str = "StrongPass123!"):
    priv, pub_b64 = generate_ed25519_keypair()
    resp = client.post(
        "/api/v1/auth/register",
        json={
            "username": username,
            "email": email,
            "password": password,
            "full_name": f"{username.title()} User",
            "device_id": f"dev-{username}",
            "public_key": pub_b64,
        },
    )
    assert resp.status_code == 201, resp.text
    token = resp.json()["access_token"]
    return priv, pub_b64, {"Authorization": f"Bearer {token}"}


def topup_user(client: TestClient, headers: dict, amount: str, rrn: str) -> str:
    order_resp = client.post("/api/v1/topup/orders", json={"amount": amount}, headers=headers)
    assert order_resp.status_code == 201, order_resp.text
    order_ref = order_resp.json()["order_ref"]
    hook_resp = client.post(
        "/api/v1/topup/webhook",
        json={"rrn": rrn, "order_ref": order_ref, "amount": amount, "sender": "TestBank"},
        headers={"X-Webhook-Secret": "test-webhook-hmac-secret"},
    )
    assert hook_resp.status_code == 200, hook_resp.text
    return order_ref


def test_health_and_unauthenticated_rejection(client: TestClient):
    assert client.get("/api/v1/health").status_code == 200
    assert client.get("/api/v1/wallet/me").status_code == 401
    assert client.post("/api/v1/payments/verify-qr", json={}).status_code == 401
    assert client.put("/api/v1/auth/public-key", json={"device_id": "d", "public_key": "x"}).status_code == 401


def test_register_login_and_authenticated_key_rotation(client: TestClient):
    _, _, headers = register_user(client, "alice", "alice@example.com")

    bad_login = client.post("/api/v1/auth/login", json={"username": "alice", "password": "wrong"})
    assert bad_login.status_code == 401

    good_login = client.post("/api/v1/auth/login", json={"username": "alice", "password": "StrongPass123!"})
    assert good_login.status_code == 200

    _, new_pub_b64 = generate_ed25519_keypair()
    rot = client.put(
        "/api/v1/auth/public-key",
        json={"device_id": "dev-alice-new", "public_key": new_pub_b64},
        headers=headers,
    )
    assert rot.status_code == 200
    assert rot.json()["device_id"] == "dev-alice-new"
    assert rot.json()["public_key"] == new_pub_b64


def test_offline_ed25519_qr_settlement_and_double_entry_ledger(client: TestClient):
    payer_priv, _, payer_hdrs = register_user(client, "passenger1", "p1@example.com")
    _, _, operator_hdrs = register_user(client, "bus_op1", "op1@example.com")

    topup_user(client, payer_hdrs, "100.00", rrn="RRN100001")

    qr = sign_offline_qr(payer_priv, "passenger1", "25.50", int(time.time()))
    settle = client.post("/api/v1/payments/verify-qr", json=qr, headers=operator_hdrs)
    assert settle.status_code == 200, settle.text
    body = settle.json()
    assert body["status"] == "success"
    assert body["amount_paisa"] == 2550

    payer_wallet = client.get("/api/v1/wallet/me", headers=payer_hdrs).json()
    op_wallet = client.get("/api/v1/wallet/me", headers=operator_hdrs).json()
    assert payer_wallet["balance_npr"] == "74.50"
    assert op_wallet["balance_npr"] == "25.50"

    payer_txns = client.get("/api/v1/wallet/transactions", headers=payer_hdrs).json()
    op_txns = client.get("/api/v1/wallet/transactions", headers=operator_hdrs).json()
    assert payer_txns[0]["entry_type"] == "debit"
    assert op_txns[0]["entry_type"] == "credit"
    assert payer_txns[0]["txn_id"] == op_txns[0]["txn_id"] == body["txn_id"]


def test_replay_attack_rejected_without_double_debit(client: TestClient):
    payer_priv, _, payer_hdrs = register_user(client, "passenger2", "p2@example.com")
    _, _, operator_hdrs = register_user(client, "bus_op2", "op2@example.com")
    topup_user(client, payer_hdrs, "100.00", rrn="RRN100002")

    qr = sign_offline_qr(payer_priv, "passenger2", "20", int(time.time()))
    assert client.post("/api/v1/payments/verify-qr", json=qr, headers=operator_hdrs).status_code == 200

    replay = client.post("/api/v1/payments/verify-qr", json=qr, headers=operator_hdrs)
    assert replay.status_code == 409
    assert client.get("/api/v1/wallet/me", headers=payer_hdrs).json()["balance_npr"] == "80.00"


def test_tampered_amount_and_expired_qr_rejected(client: TestClient):
    payer_priv, _, payer_hdrs = register_user(client, "passenger3", "p3@example.com")
    _, _, operator_hdrs = register_user(client, "bus_op3", "op3@example.com")
    topup_user(client, payer_hdrs, "100.00", rrn="RRN100003")

    # Tamper amount after signing
    qr = sign_offline_qr(payer_priv, "passenger3", "15", int(time.time()))
    qr["amount"] = "95"
    assert client.post("/api/v1/payments/verify-qr", json=qr, headers=operator_hdrs).status_code == 403

    # Expired QR timestamp (10 minutes old)
    stale_qr = sign_offline_qr(payer_priv, "passenger3", "15", int(time.time()) - 600)
    assert client.post("/api/v1/payments/verify-qr", json=stale_qr, headers=operator_hdrs).status_code == 400


def test_insufficient_balance_and_self_payment_rejected(client: TestClient):
    payer_priv, _, payer_hdrs = register_user(client, "passenger4", "p4@example.com")
    _, _, operator_hdrs = register_user(client, "bus_op4", "op4@example.com")

    qr = sign_offline_qr(payer_priv, "passenger4", "50", int(time.time()))
    assert client.post("/api/v1/payments/verify-qr", json=qr, headers=operator_hdrs).status_code == 402
    assert client.post("/api/v1/payments/verify-qr", json=qr, headers=payer_hdrs).status_code == 400


def test_webhook_auth_idempotency_amount_check_and_sse(client: TestClient):
    _, _, hdrs = register_user(client, "passenger5", "p5@example.com")
    order_ref = client.post("/api/v1/topup/orders", json={"amount": "250.00"}, headers=hdrs).json()["order_ref"]

    # Unauthorized webhook rejected
    unauth = client.post(
        "/api/v1/topup/webhook",
        json={"rrn": "RRN5001", "order_ref": order_ref, "amount": "250.00"},
        headers={"X-Webhook-Secret": "wrong-secret"},
    )
    assert unauth.status_code == 401

    # Amount mismatch rejected
    mismatch = client.post(
        "/api/v1/topup/webhook",
        json={"rrn": "RRN5001", "order_ref": order_ref, "amount": "200.00"},
        headers={"X-Webhook-Secret": "test-webhook-hmac-secret"},
    )
    assert mismatch.status_code == 400

    # Valid webhook settles order
    ok = client.post(
        "/api/v1/topup/webhook",
        json={"rrn": "RRN5001", "order_ref": order_ref, "amount": "250.00"},
        headers={"X-Webhook-Secret": "test-webhook-hmac-secret"},
    )
    assert ok.status_code == 200
    assert ok.json()["status"] == "completed"

    # Duplicate RRN webhook is idempotent (no double credit)
    dup = client.post(
        "/api/v1/topup/webhook",
        json={"rrn": "RRN5001", "order_ref": order_ref, "amount": "250.00"},
        headers={"X-Webhook-Secret": "test-webhook-hmac-secret"},
    )
    assert dup.status_code == 200
    assert dup.json()["status"] == "already_processed"
    assert client.get("/api/v1/wallet/me", headers=hdrs).json()["balance_npr"] == "250.00"

    # SSE stream emits completed settlement immediately
    sse = client.get(f"/api/v1/topup/orders/{order_ref}/events", headers=hdrs)
    assert sse.status_code == 200
    assert "completed" in sse.text
    assert "250.00" in sse.text

