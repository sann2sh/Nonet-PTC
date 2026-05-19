# Nonet: Advanced Offline-First Transit & Payment Ecosystem

Nonet is a cutting-edge public transport companion application capable of operating in disconnected environments. It leverages asymmetric cryptography to facilitate secure, offline payments and provides a comprehensive transit planning suite. Designed for reliability, security, and speed, Nonet ensures a seamless commuting experience.

## Key Features

### Smart Offline Payment System
*   **QR offline Payments**: Execute fare payments without an active internet connection. Transactions are cryptographically signed.
*   **Offline QR Generation**: Generate dynamic, secure QR codes for payments instantly.
*   **Secure Asymmetric Cryptography**: Utilizes public-key cryptography (ECC/RSA) to ensure that offline transactions are tamper-proof and authentic.
*   **Fonepay Integration**: Seamless top-up experience with integrated (mock) Fonepay API support.

### Intelligent Transit Planner
*   **Transit Planner**: Comprehensive route planning with direct and transfer route suggestions.
*   **Integrated Maps**: Visualizes routes, and stops using Google Maps integration.

### Enterprise-Grade Security
*   **Biometric Login**: Supports Fingerprint and Face ID for fast, secure authentication.
*   **Online/Offline Login**: Robust authentication system that works seamlessly whether you are online or offline.

### User-Centric Management
*   **Quick Login Page**: Optimized login flow for rapid access to core features.
*   **Profile Picture Upload**: Users can personalize their profiles with image uploads.
*   **Forgot Password**: Secure recovery mechanism for lost credentials.

### Analytics & History
*   **Full Account Statement**: Detailed breakdown of all financial activities, including top-ups and expenses.
*   **Easy History**: intuitive access to travel logs and transaction history.

### Performance & UX
*   **Faster Load Times**: Heavily optimized codebase for near-instant app launch and screen transitions.
*   **Improved UI Responsiveness**: Adaptive layouts that provide a fluid experience across a wide range of devices.
*   **Auto Update**: Intelligent update mechanism to ensure the app is always running the latest version with new features and security patches.

---

## Technical Specifications

### Architecture & Security
*   **Cryptography**: Implements **Asymmetric Cryptography** (using `cryptography` package) for offline transaction signing and verification.
*   **Authentication**: Hybrid online/offline auth mechanism with **Biometric** support (via `local_auth`).
*   **Data Persistence**: Encrypted local storage for sensitive tokens and transaction queues.

### Integration Modules
*   **Maps Service**: **Google Maps Flutter** integration for rendering vector maps and transit routes.
*   **QR Engine**: High-performance QR rendering and scanning capabilities (via `qr_flutter` & `mobile_scanner`).
