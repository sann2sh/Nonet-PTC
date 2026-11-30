"""Pydantic request and response schemas."""

from __future__ import annotations

from pydantic import BaseModel, Field


class RegisterRequest(BaseModel):
    username: str = Field(..., min_length=3, max_length=64, pattern=r"^[a-zA-Z0-9_.-]+$")
    email: str = Field(..., min_length=5, max_length=255)
    password: str = Field(..., min_length=8, max_length=128)
    full_name: str = Field(default="", max_length=128)
    device_id: str = Field(..., min_length=2, max_length=128)
    public_key: str = Field(..., description="Base64-encoded 32-byte Ed25519 public key")


class LoginRequest(BaseModel):
    username: str = Field(..., min_length=3, max_length=64)
    password: str = Field(..., min_length=1, max_length=128)


class TokenResponse(BaseModel):
    access_token: str
    token_type: str = "bearer"
    username: str


class RotateKeyRequest(BaseModel):
    device_id: str = Field(..., min_length=2, max_length=128)
    public_key: str = Field(..., description="Base64-encoded 32-byte Ed25519 public key")


class WalletResponse(BaseModel):
    username: str
    full_name: str
    device_id: str
    public_key: str
    balance_paisa: int
    balance_npr: str


class TransactionItem(BaseModel):
    txn_id: str
    entry_type: str
    counterparty: str
    amount_paisa: int
    amount_npr: str
    status: str
    remarks: str
    created_at: int


class VerifyQRPaymentRequest(BaseModel):
    username: str = Field(..., description="Payer username encoded in offline QR")
    amount: str = Field(..., description="Canonical amount string signed by payer (e.g. '25' or '25.50')")
    timestamp: int = Field(..., description="Unix epoch seconds when payer signed the QR offline")
    signature: str = Field(..., description="Base64-encoded 64-byte detached Ed25519 signature")


class PaymentSettlementResponse(BaseModel):
    status: str
    txn_id: str
    payer: str
    payee: str
    amount_paisa: int
    amount_npr: str
    msg: str


class CreateTopupOrderRequest(BaseModel):
    amount: str = Field(..., description="Top-up amount in NPR (e.g. '500.00')")


class TopupOrderResponse(BaseModel):
    order_ref: str
    username: str
    amount_paisa: int
    amount_npr: str
    status: str
    created_at: int


class TopupWebhookRequest(BaseModel):
    rrn: str = Field(..., min_length=4, max_length=64, description="Bank reference number (idempotency key)")
    order_ref: str = Field(..., min_length=4, max_length=32)
    amount: str = Field(..., description="Received amount in NPR")
    sender: str = Field(default="", max_length=128)
    raw_remarks: str = Field(default="", max_length=512)

