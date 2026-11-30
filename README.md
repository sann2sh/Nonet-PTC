# Nonet-PTC — Offline Cryptographic Transit Payment & Public Transport Companion

[![Backend CI](https://github.com/sann2sh/Nonet-PTC/actions/workflows/ci.yml/badge.svg)](https://github.com/sann2sh/Nonet-PTC/actions/workflows/ci.yml)
[![Idea Studio 2025](https://img.shields.io/badge/Selected-College%20Idea%20Hunt%202025%20(Idea%20Studio)-blue)](https://ideastudio.org.np/initiatives/college-idea-hunt/seasons/college%20idea%20hunt-2025/ideators/santosh-ray)

**Nonet-PTC (NoNetPay Travel Companion)** is a connectivity-resilient public transport payment and transit ecosystem built for Nepal. Passengers generate **cryptographically signed Ed25519 QR fare tokens completely offline** and plan multi-leg bus routes, while operators or a **Raspberry Pi physical bus terminal** verify and settle fares atomically through a hardened **FastAPI double-entry ledger backend**.

> **Recognition:** Selected for **College Idea Hunt — Idea Studio 2025** — [View Ideator Profile on Idea Studio Nepal](https://ideastudio.org.np/initiatives/college-idea-hunt/seasons/college%20idea%20hunt-2025/ideators/santosh-ray)

---

## App Screenshots

| Wallet Dashboard | Offline Signed QR Pay | Payment Settled | Account Statement |
| :---: | :---: | :---: | :---: |
| <img src="7.png" width="190" alt="Wallet Dashboard" /> | <img src="1.png" width="190" alt="Offline QR Payment" /> | <img src="4.png" width="190" alt="Transaction Successful" /> | <img src="6.png" width="190" alt="Account Statement" /> |

| Transit Planner Map | Multi-Leg Route Steps | Device Keys & Biometrics | Sign In |
| :---: | :---: | :---: | :---: |
| <img src="9.png" width="190" alt="Transit Map" /> | <img src="8.png" width="190" alt="Transfer Route Steps" /> | <img src="5.png" width="190" alt="Account Details & Biometrics" /> | <img src="3.png" width="190" alt="Sign In" /> |

---

## System Architecture

```mermaid
flowchart LR
    subgraph Offline["Passenger App — Flutter (100% Offline Capable)"]
        Wallet["Ed25519 Keypair in Secure Storage<br/>Signs: username + amount + timestamp<br/>Biometric Login · Offline Transit Planner"]
    end

    subgraph Edge["Operator / Physical Bus Terminal"]
        Phone["Operator Phone Scanner"]
        Pi["Raspberry Pi Bus Terminal<br/>(OpenCV + pyzbar + espeak-ng TTS)"]
    end

    subgraph Backend["FastAPI Settlement Backend (backend/)"]
        Auth["PBKDF2 + Signed Bearer Auth<br/>& Authenticated Key Rotation"]
        Verify["Ed25519 Signature Verification<br/>+ Timestamp Freshness Window<br/>+ DB UNIQUE(qr_hash) Replay Guard"]
        Ledger["Atomic Double-Entry Ledger<br/>(Integer Paisa · Paired Debit/Credit)"]
        TopUp["Authenticated Top-Up Webhook<br/>+ Real-Time SSE Settlement Stream"]
    end

    Wallet -->|"Offline Signed QR"| Phone & Pi
    Phone & Pi -->|"Bearer Auth POST /api/v1/payments/verify-qr"| Auth --> Verify --> Ledger
    TopUp -->|"text/event-stream"| Wallet
    TopUp --> Ledger
```

---

## Key Features

### Smart Offline Payment System
- **Offline Cryptographic QR Payments:** Execute fare payments with zero cellular connectivity. The passenger app signs `username + amount + unix_timestamp` locally using an **Ed25519** private key stored in `flutter_secure_storage` and renders a dynamic QR code (`qr_flutter`) scanned by an operator phone (`mobile_scanner`) or physical bus terminal.
- **Physical Bus Terminal (`pay/physical_bus_terminal/`):** Raspberry Pi camera scanner (`OpenCV` + `pyzbar`) with duplicate-scan cooldown and instant `espeak-ng` voice confirmation.
- **Wallet Top-Up & Real-Time SSE Confirmation:** Order-based wallet top-up flow with an authenticated webhook endpoint (`X-Webhook-Secret` + `UNIQUE(rrn)` idempotency) and **Server-Sent Events (`text/event-stream`)** pushing instant settlement confirmation back to the app.

### Intelligent Transit Planner
- **Direct & Multi-Leg Transfer Routing:** Offline-capable CSV transit graph supporting Haversine nearest-stop lookup, direct routes, and 1-transfer route suggestions with estimated fares and active vehicle info.
- **Integrated Google Maps Visualization:** Renders stops, transfer points, and bus routes cleanly using `google_maps_flutter`.

### Security, Account Management & Analytics
- **Hybrid Online/Offline Auth & Biometrics:** Fingerprint / Face ID authentication via `local_auth`, optimized Quick Login flow, password recovery, profile picture upload, and automatic in-app version checking.
- **Full Account Statement & Easy History:** Real-time running balances, paired debit/credit ledger entries, and top-up logs.
- **Hardened FastAPI Backend (`backend/`):**
  - Migrated from the original hackathon prototype to a typed **Python FastAPI** service with automated `pytest` coverage and GitHub Actions CI.
  - **Auth & Key Security:** PBKDF2-HMAC-SHA256 (`260,000` iterations) password hashing, signed Bearer JWTs with session revocation (`token_version`), and authenticated Ed25519 device public-key rotation (`PUT /api/v1/auth/public-key`).
  - **Replay, Tamper & Precision Protection:** Detached Ed25519 signature verification (`cryptography`), configurable QR freshness window (`NONET_QR_MAX_AGE_SECONDS`), database-enforced one-time redemption (`UNIQUE(qr_hash)`), integer-paisa accounting (zero floating-point rounding drift), and atomic `BEGIN IMMEDIATE` double-entry settlement.

---

## Technical Stack

| Component | Technologies |
| :--- | :--- |
| **Backend API (`backend/`)** | Python 3.12, FastAPI, Uvicorn, Pydantic v2, `cryptography` (Ed25519), SQLite/PostgreSQL-ready atomic SQL, Server-Sent Events (SSE), `pytest`, Docker, GitHub Actions CI |
| **Mobile App (`pay/`)** | Flutter / Dart, `cryptography` (Ed25519), `flutter_secure_storage`, `local_auth` (Biometrics), `qr_flutter`, `mobile_scanner`, `google_maps_flutter` |
| **Bus Terminal (`pay/physical_bus_terminal/`)** | Python 3, OpenCV (`cv2`), `pyzbar`, `requests`, `espeak-ng` TTS |

---

## Repository Structure

```text
.
├── backend/                     # FastAPI settlement API, double-entry SQL schema, Dockerfile & pytest suite
│   ├── app/
│   │   ├── main.py              # REST + SSE endpoints
│   │   ├── security.py          # PBKDF2, Bearer JWT, Ed25519 verification, webhook secret check
│   │   ├── database.py          # Atomic ledger schema (integer paisa, replay & RRN uniqueness)
│   │   ├── schemas.py           # Pydantic request/response models
│   │   └── config.py            # Environment-driven configuration
│   ├── tests/test_api.py        # End-to-end auth, Ed25519, replay, tamper, webhook & SSE tests
│   ├── Dockerfile
│   └── requirements.txt
├── pay/                         # Flutter passenger/operator wallet, offline transit map & Pi terminal
│   ├── lib/                     # Wallet, Ed25519 signing, QR scanner, biometrics, transit planner
│   └── physical_bus_terminal/   # Raspberry Pi OpenCV/pyzbar scanner + espeak-ng TTS
└── .github/workflows/ci.yml     # Automated pytest CI on every push
```

---

## Quick Start (Backend & Tests)

```bash
cd backend
python3 -m venv .venv && source .venv/bin/activate
pip install -r requirements.txt

# Run the full test suite (auth, Ed25519 settlement, replay/tamper attacks, webhook idempotency, SSE)
pytest -v

# Start the FastAPI server (Swagger UI at http://localhost:8000/docs)
cp .env.example .env
uvicorn app.main:app --reload
```

Or run with Docker:
```bash
docker build -t nonet-ptc-api ./backend
docker run -p 8000:8000 --env-file ./backend/.env.example nonet-ptc-api
```

---

## API Surface (`/api/v1`)

| Method & Endpoint | Auth | Purpose |
| :--- | :--- | :--- |
| `POST /api/v1/auth/register` | Public | Register account, wallet & initial 32-byte Ed25519 public key |
| `POST /api/v1/auth/login` | Public | Verify PBKDF2 credentials and issue signed Bearer token |
| `PUT /api/v1/auth/public-key` | Bearer | Rotate authenticated user's Ed25519 public key & `device_id` |
| `GET /api/v1/wallet/me` | Bearer | Fetch current balance (paisa & NPR) and registered device key |
| `GET /api/v1/wallet/transactions` | Bearer | List double-entry ledger history for authenticated user |
| `POST /api/v1/payments/verify-qr` | Bearer (Operator) | Verify offline Ed25519 QR signature, freshness & replay guard; settle atomically |
| `POST /api/v1/topup/orders` | Bearer | Create pending top-up order reference |
| `POST /api/v1/topup/webhook` | `X-Webhook-Secret` | Idempotently ingest payment gateway callback (`UNIQUE(rrn)`) and credit wallet |
| `GET /api/v1/topup/orders/{ref}/events` | Bearer | Stream real-time Server-Sent Events (`text/event-stream`) on settlement |
