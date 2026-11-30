"""Nonet-PTC FastAPI Application — Offline Ed25519 QR Settlement, Double-Entry Ledger & SSE Top-Up."""

from __future__ import annotations

import asyncio
import json
import secrets
import sqlite3
import time
from typing import AsyncIterator

from fastapi import Depends, FastAPI, Header, HTTPException, Query, status
from fastapi.responses import StreamingResponse
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer

from .config import Settings, get_settings
from .database import Database, npr_to_paisa, paisa_to_npr
from .schemas import (
    CreateTopupOrderRequest,
    LoginRequest,
    PaymentSettlementResponse,
    RegisterRequest,
    RotateKeyRequest,
    TokenResponse,
    TopupOrderResponse,
    TopupWebhookRequest,
    TransactionItem,
    VerifyQRPaymentRequest,
    WalletResponse,
)
from .security import (
    compute_qr_hash,
    create_access_token,
    decode_access_token,
    hash_password,
    validate_ed25519_public_key,
    verify_ed25519_qr_signature,
    verify_password,
    verify_webhook_secret,
)

bearer_scheme = HTTPBearer(auto_error=False)


class OrderEventBus:
    """In-memory pub/sub notifying SSE subscribers immediately when a bank top-up settles."""

    def __init__(self) -> None:
        self._waiters: dict[str, list[asyncio.Queue[dict]]] = {}

    def subscribe(self, order_ref: str) -> asyncio.Queue[dict]:
        q: asyncio.Queue[dict] = asyncio.Queue(maxsize=4)
        self._waiters.setdefault(order_ref, []).append(q)
        return q

    def unsubscribe(self, order_ref: str, q: asyncio.Queue[dict]) -> None:
        lst = self._waiters.get(order_ref)
        if lst and q in lst:
            lst.remove(q)
            if not lst:
                self._waiters.pop(order_ref, None)

    def publish(self, order_ref: str, event: dict) -> None:
        for q in list(self._waiters.get(order_ref, [])):
            try:
                q.put_nowait(event)
            except asyncio.QueueFull:
                pass


def create_app(settings: Settings | None = None) -> FastAPI:
    cfg = settings or get_settings()
    db = Database(cfg.database_path)
    bus = OrderEventBus()

    app = FastAPI(
        title="Nonet-PTC API",
        version="2.0.0",
        description=(
            "Connectivity-resilient offline transit fare payment backend using Ed25519 signed QR tokens, "
            "atomic double-entry ledger settlement, and authenticated SSE top-up confirmation."
        ),
    )
    app.state.db = db
    app.state.settings = cfg
    app.state.bus = bus

    def get_current_user(
        creds: HTTPAuthorizationCredentials | None = Depends(bearer_scheme),
    ) -> str:
        if creds is None or creds.scheme.lower() != "bearer":
            raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Missing bearer token")
        payload = decode_access_token(creds.credentials, cfg.secret_key)
        if not payload:
            raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Invalid or expired token")
        username = str(payload.get("sub", ""))
        token_ver = int(payload.get("ver", -1))
        with db.read() as conn:
            row = conn.execute(
                "SELECT username, token_version FROM users WHERE username = ?",
                (username,),
            ).fetchone()
        if not row or int(row["token_version"]) != token_ver:
            raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Session revoked")
        return str(row["username"])

    @app.get("/api/v1/health")
    def health() -> dict:
        return {"status": "ok", "service": "nonet-ptc-api"}

    @app.get("/api/v1/app-version")
    def app_version() -> dict:
        return {"latest_version": cfg.app_latest_version}

    # ── Auth & Ed25519 Device Key Management ──────────────────────────────────

    @app.post("/api/v1/auth/register", response_model=TokenResponse, status_code=status.HTTP_201_CREATED)
    def register(req: RegisterRequest) -> TokenResponse:
        try:
            validate_ed25519_public_key(req.public_key)
        except ValueError as exc:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(exc)) from exc

        now = int(time.time())
        pw_hash = hash_password(req.password)
        try:
            with db.transaction() as conn:
                conn.execute(
                    "INSERT INTO users (username, email, password_hash, token_version, created_at) VALUES (?, ?, ?, 1, ?)",
                    (req.username, req.email.lower().strip(), pw_hash, now),
                )
                conn.execute(
                    """
                    INSERT INTO wallet_accounts (username, full_name, device_id, public_key, balance_paisa, updated_at)
                    VALUES (?, ?, ?, ?, ?, ?)
                    """,
                    (
                        req.username,
                        req.full_name.strip(),
                        req.device_id.strip(),
                        req.public_key.strip(),
                        cfg.initial_welcome_paisa,
                        now,
                    ),
                )
        except sqlite3.IntegrityError as exc:
            raise HTTPException(status_code=status.HTTP_409_CONFLICT, detail="Username or email already exists") from exc

        token = create_access_token(req.username, 1, cfg.secret_key, cfg.token_ttl_seconds)
        return TokenResponse(access_token=token, username=req.username)

    @app.post("/api/v1/auth/login", response_model=TokenResponse)
    def login(req: LoginRequest) -> TokenResponse:
        with db.read() as conn:
            row = conn.execute(
                "SELECT username, password_hash, token_version FROM users WHERE username = ?",
                (req.username,),
            ).fetchone()
        if not row or not verify_password(req.password, row["password_hash"]):
            raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Invalid credentials")

        token = create_access_token(row["username"], int(row["token_version"]), cfg.secret_key, cfg.token_ttl_seconds)
        return TokenResponse(access_token=token, username=row["username"])

    @app.put("/api/v1/auth/public-key", response_model=WalletResponse)
    def rotate_public_key(
        req: RotateKeyRequest,
        current_user: str = Depends(get_current_user),
    ) -> WalletResponse:
        try:
            validate_ed25519_public_key(req.public_key)
        except ValueError as exc:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(exc)) from exc

        now = int(time.time())
        with db.transaction() as conn:
            conn.execute(
                """
                UPDATE wallet_accounts
                SET device_id = ?, public_key = ?, updated_at = ?
                WHERE username = ?
                """,
                (req.device_id.strip(), req.public_key.strip(), now, current_user),
            )
            row = conn.execute(
                "SELECT username, full_name, device_id, public_key, balance_paisa FROM wallet_accounts WHERE username = ?",
                (current_user,),
            ).fetchone()
        return WalletResponse(
            username=row["username"],
            full_name=row["full_name"],
            device_id=row["device_id"],
            public_key=row["public_key"],
            balance_paisa=int(row["balance_paisa"]),
            balance_npr=paisa_to_npr(int(row["balance_paisa"])),
        )

    # ── Wallet & Double-Entry History ─────────────────────────────────────────

    @app.get("/api/v1/wallet/me", response_model=WalletResponse)
    def get_wallet(current_user: str = Depends(get_current_user)) -> WalletResponse:
        with db.read() as conn:
            row = conn.execute(
                "SELECT username, full_name, device_id, public_key, balance_paisa FROM wallet_accounts WHERE username = ?",
                (current_user,),
            ).fetchone()
        if not row:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Wallet not found")
        return WalletResponse(
            username=row["username"],
            full_name=row["full_name"],
            device_id=row["device_id"],
            public_key=row["public_key"],
            balance_paisa=int(row["balance_paisa"]),
            balance_npr=paisa_to_npr(int(row["balance_paisa"])),
        )

    @app.get("/api/v1/wallet/transactions", response_model=list[TransactionItem])
    def list_transactions(
        limit: int = Query(default=50, ge=1, le=200),
        current_user: str = Depends(get_current_user),
    ) -> list[TransactionItem]:
        with db.read() as conn:
            rows = conn.execute(
                """
                SELECT txn_id, entry_type, counterparty, amount_paisa, status, remarks, created_at
                FROM transactions
                WHERE username = ?
                ORDER BY created_at DESC, id DESC
                LIMIT ?
                """,
                (current_user, limit),
            ).fetchall()
        return [
            TransactionItem(
                txn_id=r["txn_id"],
                entry_type=r["entry_type"],
                counterparty=r["counterparty"],
                amount_paisa=int(r["amount_paisa"]),
                amount_npr=paisa_to_npr(int(r["amount_paisa"])),
                status=r["status"],
                remarks=r["remarks"],
                created_at=int(r["created_at"]),
            )
            for r in rows
        ]

    # ── Offline Ed25519 QR Payment Verification & Atomic Settlement ───────────

    @app.post("/api/v1/payments/verify-qr", response_model=PaymentSettlementResponse)
    def verify_and_settle_qr(
        req: VerifyQRPaymentRequest,
        payee_user: str = Depends(get_current_user),
    ) -> PaymentSettlementResponse:
        payer_user = req.username.strip()
        if payer_user == payee_user:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Cannot pay yourself")

        try:
            amount_paisa = npr_to_paisa(req.amount)
        except ValueError as exc:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(exc)) from exc

        now = int(time.time())
        if abs(now - req.timestamp) > cfg.qr_max_age_seconds:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="QR token expired or clock skewed")

        qr_hash = compute_qr_hash(req.signature)
        txn_id = secrets.token_hex(16)

        with db.transaction() as conn:
            payer = conn.execute(
                "SELECT username, public_key, balance_paisa FROM wallet_accounts WHERE username = ?",
                (payer_user,),
            ).fetchone()
            if not payer:
                raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Payer account not found")

            if not verify_ed25519_qr_signature(
                public_key_b64=payer["public_key"],
                signature_b64=req.signature,
                username=payer_user,
                amount_str=req.amount,
                timestamp=req.timestamp,
            ):
                raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Invalid Ed25519 signature")

            if int(payer["balance_paisa"]) < amount_paisa:
                raise HTTPException(status_code=status.HTTP_402_PAYMENT_REQUIRED, detail="Insufficient balance")

            try:
                conn.execute(
                    """
                    INSERT INTO redeemed_qr_tokens
                        (qr_hash, txn_id, payer_username, payee_username, amount_paisa, qr_timestamp, redeemed_at)
                    VALUES (?, ?, ?, ?, ?, ?, ?)
                    """,
                    (qr_hash, txn_id, payer_user, payee_user, amount_paisa, req.timestamp, now),
                )
            except sqlite3.IntegrityError as exc:
                raise HTTPException(status_code=status.HTTP_409_CONFLICT, detail="QR token already redeemed") from exc

            conn.execute(
                "UPDATE wallet_accounts SET balance_paisa = balance_paisa - ?, updated_at = ? WHERE username = ?",
                (amount_paisa, now, payer_user),
            )
            conn.execute(
                "UPDATE wallet_accounts SET balance_paisa = balance_paisa + ?, updated_at = ? WHERE username = ?",
                (amount_paisa, now, payee_user),
            )

            # Double-entry ledger: paired debit + credit rows under the same txn_id
            conn.execute(
                """
                INSERT INTO transactions
                    (txn_id, username, counterparty, entry_type, amount_paisa, qr_hash, status, remarks, created_at)
                VALUES (?, ?, ?, 'debit', ?, ?, 'completed', ?, ?)
                """,
                (txn_id, payer_user, payee_user, amount_paisa, qr_hash, f"Fare paid to {payee_user}", now),
            )
            conn.execute(
                """
                INSERT INTO transactions
                    (txn_id, username, counterparty, entry_type, amount_paisa, qr_hash, status, remarks, created_at)
                VALUES (?, ?, ?, 'credit', ?, ?, 'completed', ?, ?)
                """,
                (txn_id, payee_user, payer_user, amount_paisa, qr_hash, f"Fare received from {payer_user}", now),
            )

        return PaymentSettlementResponse(
            status="success",
            txn_id=txn_id,
            payer=payer_user,
            payee=payee_user,
            amount_paisa=amount_paisa,
            amount_npr=paisa_to_npr(amount_paisa),
            msg="Transaction settled atomically",
        )

    # ── Automated Bank-Notification Top-Up & SSE ──────────────────────────────

    @app.post("/api/v1/topup/orders", response_model=TopupOrderResponse, status_code=status.HTTP_201_CREATED)
    def create_topup_order(
        req: CreateTopupOrderRequest,
        current_user: str = Depends(get_current_user),
    ) -> TopupOrderResponse:
        try:
            amount_paisa = npr_to_paisa(req.amount)
        except ValueError as exc:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(exc)) from exc

        now = int(time.time())
        order_ref = f"7{secrets.randbelow(900000) + 100000}"
        with db.transaction() as conn:
            conn.execute(
                """
                INSERT INTO topup_orders (order_ref, username, amount_paisa, status, created_at)
                VALUES (?, ?, ?, 'pending', ?)
                """,
                (order_ref, current_user, amount_paisa, now),
            )
        return TopupOrderResponse(
            order_ref=order_ref,
            username=current_user,
            amount_paisa=amount_paisa,
            amount_npr=paisa_to_npr(amount_paisa),
            status="pending",
            created_at=now,
        )

    @app.post("/api/v1/topup/webhook")
    def ingest_bank_notification_webhook(
        req: TopupWebhookRequest,
        x_webhook_secret: str | None = Header(default=None, alias="X-Webhook-Secret"),
    ) -> dict:
        if not verify_webhook_secret(x_webhook_secret, cfg.webhook_secret):
            raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Invalid webhook secret")

        try:
            amount_paisa = npr_to_paisa(req.amount)
        except ValueError as exc:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(exc)) from exc

        now = int(time.time())
        txn_id = secrets.token_hex(16)

        with db.transaction() as conn:
            existing = conn.execute("SELECT id FROM payment_logs WHERE rrn = ?", (req.rrn.strip(),)).fetchone()
            if existing:
                return {"status": "already_processed", "rrn": req.rrn.strip()}

            order = conn.execute(
                "SELECT id, order_ref, username, amount_paisa, status FROM topup_orders WHERE order_ref = ?",
                (req.order_ref.strip(),),
            ).fetchone()
            if not order:
                raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Order not found")
            if order["status"] != "pending":
                return {"status": "already_completed", "order_ref": order["order_ref"]}
            if int(order["amount_paisa"]) != amount_paisa:
                raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Amount mismatch with pending order")

            conn.execute(
                """
                INSERT INTO payment_logs (rrn, order_ref, sender, amount_paisa, raw_remarks, received_at)
                VALUES (?, ?, ?, ?, ?, ?)
                """,
                (req.rrn.strip(), order["order_ref"], req.sender.strip(), amount_paisa, req.raw_remarks.strip(), now),
            )
            conn.execute(
                "UPDATE topup_orders SET status = 'completed', rrn = ?, completed_at = ? WHERE id = ?",
                (req.rrn.strip(), now, order["id"]),
            )
            conn.execute(
                "UPDATE wallet_accounts SET balance_paisa = balance_paisa + ?, updated_at = ? WHERE username = ?",
                (amount_paisa, now, order["username"]),
            )
            conn.execute(
                """
                INSERT INTO transactions
                    (txn_id, username, counterparty, entry_type, amount_paisa, status, remarks, created_at)
                VALUES (?, ?, 'bank_topup', 'topup', ?, 'completed', ?, ?)
                """,
                (txn_id, order["username"], amount_paisa, f"Top-up order {order['order_ref']} | RRN:{req.rrn.strip()}", now),
            )

        event = {
            "order_ref": order["order_ref"],
            "status": "completed",
            "amount_npr": paisa_to_npr(amount_paisa),
            "txn_id": txn_id,
        }
        bus.publish(order["order_ref"], event)
        return {"status": "completed", "txn_id": txn_id, "order_ref": order["order_ref"]}

    @app.get("/api/v1/topup/orders/{order_ref}/events")
    async def stream_topup_order_events(
        order_ref: str,
        current_user: str = Depends(get_current_user),
    ) -> StreamingResponse:
        with db.read() as conn:
            order = conn.execute(
                "SELECT order_ref, username, amount_paisa, status FROM topup_orders WHERE order_ref = ?",
                (order_ref,),
            ).fetchone()
        if not order or order["username"] != current_user:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Order not found")

        async def event_stream() -> AsyncIterator[str]:
            if order["status"] == "completed":
                payload = {
                    "order_ref": order["order_ref"],
                    "status": "completed",
                    "amount_npr": paisa_to_npr(int(order["amount_paisa"])),
                }
                yield f"data: {json.dumps(payload)}\n\n"
                return

            q = bus.subscribe(order_ref)
            try:
                for _ in range(30):
                    try:
                        event = await asyncio.wait_for(q.get(), timeout=2.0)
                        yield f"data: {json.dumps(event)}\n\n"
                        return
                    except asyncio.TimeoutError:
                        yield ": heartbeat\n\n"
            finally:
                bus.unsubscribe(order_ref, q)

        return StreamingResponse(event_stream(), media_type="text/event-stream")

    return app


app = create_app()

