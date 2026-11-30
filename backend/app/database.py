"""Relational ledger schema & atomic transaction helpers (SQLite with BEGIN IMMEDIATE; PostgreSQL-ready SQL)."""

from __future__ import annotations

import sqlite3
from contextlib import contextmanager
from decimal import Decimal, InvalidOperation, ROUND_HALF_UP
from typing import Iterator


SCHEMA_SQL = """
PRAGMA foreign_keys = ON;

CREATE TABLE IF NOT EXISTS users (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    username TEXT NOT NULL UNIQUE,
    email TEXT NOT NULL UNIQUE,
    password_hash TEXT NOT NULL,
    token_version INTEGER NOT NULL DEFAULT 1,
    created_at INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS wallet_accounts (
    username TEXT PRIMARY KEY REFERENCES users(username) ON DELETE CASCADE,
    full_name TEXT NOT NULL DEFAULT '',
    device_id TEXT NOT NULL,
    public_key TEXT NOT NULL,
    balance_paisa INTEGER NOT NULL DEFAULT 0 CHECK (balance_paisa >= 0),
    updated_at INTEGER NOT NULL
);

-- Replay protection table: UNIQUE qr_hash enforces one-time offline QR settlement at the database layer.
CREATE TABLE IF NOT EXISTS redeemed_qr_tokens (
    qr_hash TEXT PRIMARY KEY,
    txn_id TEXT NOT NULL,
    payer_username TEXT NOT NULL REFERENCES users(username),
    payee_username TEXT NOT NULL REFERENCES users(username),
    amount_paisa INTEGER NOT NULL CHECK (amount_paisa > 0),
    qr_timestamp INTEGER NOT NULL,
    redeemed_at INTEGER NOT NULL
);

-- Double-entry transaction ledger: every peer transfer writes paired debit + credit rows under one txn_id.
CREATE TABLE IF NOT EXISTS transactions (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    txn_id TEXT NOT NULL,
    username TEXT NOT NULL REFERENCES users(username),
    counterparty TEXT NOT NULL,
    entry_type TEXT NOT NULL CHECK (entry_type IN ('debit', 'credit', 'topup', 'refund')),
    amount_paisa INTEGER NOT NULL CHECK (amount_paisa > 0),
    qr_hash TEXT DEFAULT NULL,
    status TEXT NOT NULL DEFAULT 'completed' CHECK (status IN ('pending', 'completed', 'failed')),
    remarks TEXT NOT NULL DEFAULT '',
    created_at INTEGER NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_transactions_username_created
    ON transactions(username, created_at DESC);

CREATE TABLE IF NOT EXISTS topup_orders (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    order_ref TEXT NOT NULL UNIQUE,
    username TEXT NOT NULL REFERENCES users(username),
    amount_paisa INTEGER NOT NULL CHECK (amount_paisa > 0),
    status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'completed', 'failed')),
    rrn TEXT DEFAULT NULL,
    created_at INTEGER NOT NULL,
    completed_at INTEGER DEFAULT NULL
);

-- Idempotent bank-notification ingestion: UNIQUE rrn prevents double-crediting on webhook retries.
CREATE TABLE IF NOT EXISTS payment_logs (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    rrn TEXT NOT NULL UNIQUE,
    order_ref TEXT NOT NULL,
    sender TEXT NOT NULL DEFAULT '',
    amount_paisa INTEGER NOT NULL CHECK (amount_paisa > 0),
    raw_remarks TEXT NOT NULL DEFAULT '',
    received_at INTEGER NOT NULL
);
"""


def npr_to_paisa(amount: str | int | float | Decimal) -> int:
    """Parse NPR monetary amount strictly into positive integer paisa (1 NPR = 100 paisa)."""
    try:
        dec = Decimal(str(amount).strip())
    except InvalidOperation as exc:
        raise ValueError("Invalid monetary amount") from exc
    if not dec.is_finite() or dec <= 0:
        raise ValueError("Amount must be greater than zero")
    scaled = (dec * Decimal("100")).quantize(Decimal("1"), rounding=ROUND_HALF_UP)
    if dec * Decimal("100") != scaled:
        raise ValueError("Amount supports at most 2 decimal places")
    return int(scaled)


def paisa_to_npr(paisa: int) -> str:
    return f"{Decimal(paisa) / Decimal(100):.2f}"


class Database:
    def __init__(self, path: str):
        self.path = path
        self.init_schema()

    def connect(self) -> sqlite3.Connection:
        conn = sqlite3.connect(self.path, isolation_level=None, check_same_thread=False)
        conn.row_factory = sqlite3.Row
        conn.execute("PRAGMA foreign_keys = ON;")
        conn.execute("PRAGMA journal_mode = WAL;")
        return conn

    def init_schema(self) -> None:
        conn = self.connect()
        try:
            conn.executescript(SCHEMA_SQL)
        finally:
            conn.close()

    @contextmanager
    def transaction(self) -> Iterator[sqlite3.Connection]:
        """Acquire a write-locked atomic transaction (BEGIN IMMEDIATE) with automatic rollback on error."""
        conn = self.connect()
        try:
            conn.execute("BEGIN IMMEDIATE")
            yield conn
            conn.execute("COMMIT")
        except Exception:
            conn.execute("ROLLBACK")
            raise
        finally:
            conn.close()

    @contextmanager
    def read(self) -> Iterator[sqlite3.Connection]:
        conn = self.connect()
        try:
            yield conn
        finally:
            conn.close()

