"""Cryptographic primitives: PBKDF2 password hashing, signed Bearer tokens, Ed25519 QR & HMAC webhook verification."""

from __future__ import annotations

import base64
import hashlib
import hmac
import json
import secrets
import time
from typing import Any

from cryptography.exceptions import InvalidSignature
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PublicKey

PBKDF2_ITERATIONS = 260_000


def hash_password(password: str) -> str:
    salt = secrets.token_bytes(16)
    dk = hashlib.pbkdf2_hmac("sha256", password.encode("utf-8"), salt, PBKDF2_ITERATIONS)
    return f"pbkdf2_sha256${PBKDF2_ITERATIONS}${salt.hex()}${dk.hex()}"


def verify_password(password: str, stored_hash: str) -> bool:
    try:
        algo, iters_s, salt_hex, dk_hex = stored_hash.split("$", 3)
        if algo != "pbkdf2_sha256":
            return False
        dk = hashlib.pbkdf2_hmac(
            "sha256",
            password.encode("utf-8"),
            bytes.fromhex(salt_hex),
            int(iters_s),
        )
        return hmac.compare_digest(dk.hex(), dk_hex)
    except Exception:
        return False


def _b64url_encode(raw: bytes) -> str:
    return base64.urlsafe_b64encode(raw).rstrip(b"=").decode("ascii")


def _b64url_decode(encoded: str) -> bytes:
    padding = "=" * (-len(encoded) % 4)
    return base64.urlsafe_b64decode(encoded + padding)


def create_access_token(
    username: str,
    token_version: int,
    secret_key: str,
    ttl_seconds: int,
) -> str:
    header = _b64url_encode(json.dumps({"alg": "HS256", "typ": "JWT"}, separators=(",", ":")).encode())
    now = int(time.time())
    payload_dict = {
        "sub": username,
        "ver": token_version,
        "iat": now,
        "exp": now + ttl_seconds,
    }
    payload = _b64url_encode(json.dumps(payload_dict, separators=(",", ":")).encode())
    signing_input = f"{header}.{payload}".encode("ascii")
    sig = hmac.new(secret_key.encode("utf-8"), signing_input, hashlib.sha256).digest()
    return f"{header}.{payload}.{_b64url_encode(sig)}"


def decode_access_token(token: str, secret_key: str) -> dict[str, Any] | None:
    try:
        parts = token.split(".")
        if len(parts) != 3:
            return None
        header_b64, payload_b64, sig_b64 = parts
        signing_input = f"{header_b64}.{payload_b64}".encode("ascii")
        expected_sig = hmac.new(secret_key.encode("utf-8"), signing_input, hashlib.sha256).digest()
        provided_sig = _b64url_decode(sig_b64)
        if not hmac.compare_digest(expected_sig, provided_sig):
            return None
        payload = json.loads(_b64url_decode(payload_b64))
        if int(payload.get("exp", 0)) < int(time.time()):
            return None
        return payload
    except Exception:
        return None


def validate_ed25519_public_key(public_key_b64: str) -> bytes:
    raw = base64.b64decode(public_key_b64.strip(), validate=True)
    if len(raw) != 32:
        raise ValueError("Ed25519 public key must be exactly 32 bytes")
    Ed25519PublicKey.from_public_bytes(raw)
    return raw


def verify_ed25519_qr_signature(
    public_key_b64: str,
    signature_b64: str,
    username: str,
    amount_str: str,
    timestamp: int,
) -> bool:
    """Verify detached Ed25519 signature over canonical offline QR payload ``username + amount + timestamp``."""
    try:
        pub_bytes = validate_ed25519_public_key(public_key_b64)
        sig_bytes = base64.b64decode(signature_b64.strip(), validate=True)
        if len(sig_bytes) != 64:
            return False
        pub_key = Ed25519PublicKey.from_public_bytes(pub_bytes)
        message = f"{username}{amount_str}{timestamp}".encode("utf-8")
        pub_key.verify(sig_bytes, message)
        return True
    except (InvalidSignature, ValueError, Exception):
        return False


def compute_qr_hash(signature_b64: str) -> str:
    return hashlib.sha256(signature_b64.strip().encode("utf-8")).hexdigest()


def verify_webhook_secret(provided: str | None, expected: str) -> bool:
    if not provided or not expected:
        return False
    return hmac.compare_digest(provided.strip(), expected.strip())

