# Tenaye Health Records Wallet

Tenaye is a health records wallet that lets users securely upload, store, and view medical records from a mobile application. It reads uploaded documents with OCR and explains them in simple English and Amharic.

## Architecture

```mermaid
flowchart LR
    User[User]

    subgraph Mobile[Mobile Application]
        Flutter[Flutter App]
    end

    subgraph Backend[Backend Services]
        API[FastAPI REST API]
        Auth[Authentication]
        Records[Records Service]
        OCR[OCR Service]
        Explain[Explanation Service]
        Storage[Object or File Storage]
    end

    subgraph Data[Data Services]
        PostgreSQL[(PostgreSQL)]
    end

    subgraph Providers[External Providers]
        OCRProvider[OCR Provider]
        LLMProvider[LLM Provider]
    end

    User --> Flutter
    Flutter -->|HTTP or HTTPS / REST| API
    API --> Auth
    API --> Records
    Records --> PostgreSQL
    Records --> Storage
    Records --> OCR
    Records --> Explain
    OCR --> OCRProvider
    Explain --> LLMProvider
```

### Component responsibilities

- **Flutter app:** Provides the mobile user interface and communicates with the backend over HTTP(S). Handles offline storage and medication reminders on the device.
- **FastAPI API:** Exposes REST endpoints for authentication, health checks, and health record operations.
- **Authentication:** Handles account identity and protected API access.
- **Records service:** Manages health record metadata and coordinates storage, OCR, and explanations.
- **OCR service and provider:** Extracts text and structured information from uploaded documents.
- **Explanation service and LLM provider:** Explains confirmed records in English and Amharic. It explains what is written and never diagnoses.
- **PostgreSQL:** Stores application and health record metadata.
- **Object or file storage:** Stores original uploaded documents.

### Planned request flow

1. The user uploads a health document in the Flutter app.
2. The mobile app sends the document to the FastAPI backend.
3. The backend stores the original file and record metadata.
4. OCR extracts information from the document.
5. The user reviews and confirms the extracted information.
6. The confirmed record is saved and can be explained in English or Amharic.

## Repository structure

```text
backend/    FastAPI backend and database migrations
mobile/     Flutter mobile application
docs/       API contracts, schemas, architecture, and project documentation
samples/    Fake documents for testing (never real patient data)
```

## Versions

| Tool | Version |
|---|---|
| Python | 3.13.18 |
| PostgreSQL | 17 (planned) |
| Flutter | Confirm the exact SDK version with the mobile teammate |
| Docker | Confirm Docker Engine or Docker Desktop setup with the team |

## Getting started

### Backend

```bash
cd backend
python -m venv .venv
```

Activate the virtual environment:

- Mac or Linux: `source .venv/bin/activate`
- Windows: `.venv\Scripts\activate`

Then install and run:

```bash
pip install -r requirements.txt
uvicorn app.main:app --reload
```

Then open:

- API documentation: `http://127.0.0.1:8000/docs`
- Health check: `http://127.0.0.1:8000/health`

### Mobile

```bash
cd mobile
flutter pub get
flutter run
```

Note: the Android emulator reaches your computer at `10.0.2.2` instead of `localhost`. A real phone needs your computer's local network IP on the same Wi-Fi.

Development Roadmap

The project is being developed incrementally, with separate stages for mobile development, backend implementation, and intelligent document processing.

Backend Development

FastAPI application initialization.

Basic health check endpoint.

Complete database models.

Database migrations.

Authentication and authorization.

Health record management APIs.

Document upload and storage.

OCR service integration.

Explanation service integration.

Mobile Development

Initial Flutter application.

Authentication interfaces.

Health profile interface.

Home screen interface.

Complete backend integration.

Health document upload integration.

OCR review and confirmation integration.

Medication management.

Medication reminders.

Offline synchronization.

AI and Document Processing

OCR provider evaluation.

Structured information extraction.

English document explanations.

Amharic document explanations.

Explanation accuracy evaluation.

Safety and reliability testing.


<<<<<<< HEAD
=======
- [x] FastAPI health endpoint is available at `GET /health`.
- [x] Database models and migrations.
- [x] OCR provider selection and integration (PaddleOCR + Gemini extraction).
- [x] Authentication (register, login, refresh, logout, forgot/reset password, change password, delete account) and health profile.
- [x] Upload, review, confirm/reject flow, and original document viewer.
- [x] English and Amharic explanations, AI assistant chat, voice mode, and AI health tips.
- [x] Medications, reminders, local notifications, Emergency Health Card, and PDF export.
- [x] Offline SQLite cache, pending uploads queue, review drafts, and `/api/v1/sync/pull`.
>>>>>>> origin/main


## Contributing

- Never push directly to `main`. Create a branch, then open a pull request.
- Never commit secrets. Keep keys in `.env`, which is gitignored.
- Use fake documents only. No real patient data anywhere in this repo.