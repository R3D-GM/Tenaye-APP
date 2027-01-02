# Tenaye (ጤናዬ) — Health Records Wallet

**Tenaye** is a mobile health records wallet. A person photographs a prescription, the app reads it, they check and confirm what was read, and from then on Tenaye keeps their medicines and reminders, explains their records in plain **English or Amharic**, and answers questions through an AI assistant (typed, spoken, or with a photo).

> Tagline: *ጤናዎን በእጅዎ ያድርጉ* — "Keep your health in your hands."

The app is built so that **the AI only suggests and the person decides**: nothing extracted from a document becomes part of a medical record until the person reviews and confirms it.

---

## Table of contents

1. [Features](#features)
2. [How it works](#how-it-works)
3. [Tech stack](#tech-stack)
4. [Repository structure](#repository-structure)
5. [Getting started](#getting-started)
6. [Configuration reference](#configuration-reference)
7. [API overview](#api-overview)
8. [Database](#database)
9. [Security and privacy](#security-and-privacy)
10. [Testing](#testing)
11. [Project status and roadmap](#project-status-and-roadmap)
12. [Troubleshooting](#troubleshooting)
13. [Contributing](#contributing)
14. [License](#license)

---

## Features

### Accounts and security
- Register, sign in, stay signed in, and sign out.
- Forgot password with a **6-digit code sent by email** (valid for 15 minutes by default), plus change password and delete account.
- Passwords must be at least 12 characters and are stored as Argon2 hashes.

### Health profile
- Blood type, date of birth, gender, height, weight, allergies, existing conditions, and an emergency contact (name, phone, relationship).
- Asked once after sign-up ("Step 2 of 2"), shown again after sign-in only if still empty, and editable any time from the Profile tab.

### Documents and prescriptions
- Add a prescription with the **camera or the photo gallery** (the phone asks for permission), with a preview before upload.
- The backend reads the text with **PaddleOCR**, then **Gemini** turns it into structured fields (medicine, dose, frequency, duration, hospital, doctor).
- **Review and confirm:** the person can edit every field, confirm the record, reject it, or report "Not a prescription?". A friendly screen appears when a document cannot be read.
- Documents list with search and status tags (*Needs review*, *Confirmed*), retry for failed processing, and a viewer for the **original uploaded file**.

### Medications and reminders
- Confirming a prescription creates the person's medicines automatically.
- Medicine detail pages, reminder times (add, edit, switch on or off, remove), and a "taken today" check.
- **Local phone notifications** for reminders. They are scheduled on the device, so they work offline.

### Explanations and the AI assistant
- "What this means" for every confirmed record, in **English or Amharic** (saved so the AI is not asked twice).
- **AI assistant on the Home screen:** type, speak, or attach a photo. It can read answers aloud (text-to-speech), remembers the last few turns of the chat, uses the person's confirmed records, and adds a medical disclaimer.
- AI **health tips**, with a built-in fallback list when the AI service is unavailable.
- A friendly Flo-style assistant popup on Home.

### Home, notifications and emergency tools
- Home with a greeting, the ask box, *Your Updates*, health tips, and a **notification bell** with an unread badge and a Notifications screen.
- **Emergency Health Card** (works offline) with blood type, allergies, conditions and emergency contact, exportable as a **PDF**. Confirmed prescriptions can also be exported as PDF.

### Offline first
- The phone keeps a local **SQLite** copy of profile, documents, records, medicines and reminders.
- Uploads made while offline are **queued** and sent later; review edits are saved as **drafts**.
- Incremental sync with `GET /api/v1/sync/pull`.

### Settings and polish
- Default AI language (English, Amharic or automatic), notification switch, and a reference-only **Fayda ID** stored on the device.
- A server address setting on the sign-in screen, for pointing a built app at a local network backend.
- Branded teal theme, app logo, and an Amharic splash screen (ጤናዬ) that stays on screen for a few seconds.

---

## How it works

```mermaid
flowchart LR
    User[Person] --> App[Flutter app]

    subgraph Phone[On the phone]
        App --> Local[(SQLite cache and queue)]
        App --> Notif[Local notifications]
    end

    App -->|HTTPS / JSON + bearer token| API[FastAPI backend]

    subgraph Server[Backend]
        API --> Auth[Auth and sessions]
        API --> Docs[Documents and records]
        API --> Meds[Medications and reminders]
        API --> Assist[Assistant]
        Docs --> OCR[PaddleOCR]
    end

    API --> DB[(PostgreSQL)]
    Docs --> Files[(Original files on disk)]
    Docs --> Gemini[Gemini API]
    Assist --> Gemini
```

### The journey of one prescription

1. **Upload.** The phone creates a UUID for the document and uploads the photo. If the same upload is repeated (for example after a lost connection), the server returns the existing document instead of creating a duplicate.
2. **Store.** The file is saved on disk, and a `documents` row and a queued `extraction_jobs` row are created.
3. **Read.** `POST /documents/{id}/process` runs PaddleOCR on the file.
4. **Understand.** Gemini converts the OCR text into structured JSON. It is saved as an `extracted_records` row with status `pending_review` (`raw_json` holds what the AI read).
5. **Review.** The person checks and edits the fields on the phone.
6. **Confirm.** `PATCH /records/{id}/confirm` saves `confirmed_json`, sets the status to `confirmed`, and creates the `medications` rows in **one database transaction**. Confirmed records are not edited afterwards.
7. **Use.** The person adds reminders, reads the English or Amharic explanation, and asks the assistant questions.

### How the assistant answers

The backend loads the signed-in person's profile, confirmed records and medicines, builds a prompt (rules, their data, the recent chat, and the new question), and asks Gemini for a JSON reply. Voice and photos are attached to the same request because Gemini is multimodal. A disclaimer is added to medical answers, and the reply can be turned into speech with `POST /assistant/speak`.

---

## Tech stack

| Area | Technology |
|---|---|
| Mobile app | Flutter (Dart), `http`, `sqflite`, `flutter_secure_storage`, `image_picker`, `record` and `audioplayers` (voice), `flutter_local_notifications`, `pdf` and `share_plus` |
| Backend | Python 3.13, FastAPI, SQLAlchemy 2, Alembic, Pydantic settings |
| Database | PostgreSQL 17 (Docker) |
| OCR | PaddleOCR |
| AI | Google Gemini (extraction, explanations, assistant, text-to-speech, tips) |
| Auth | Argon2 password hashing, signed JWT access tokens, rotating refresh sessions |
| Tests | pytest (backend), `flutter test` (mobile) |

---

## Repository structure

```text
backend/
  app/
    api/v1/         HTTP endpoints: auth, profile, documents, records,
                    medications, sync, assistant
    core/config.py  Settings read from .env
    db/             Database connection and base class
    models/         Database tables (SQLAlchemy)
    schemas/        Request and response shapes (Pydantic)
    services/       auth, email, ocr, gemini
  migrations/       Alembic database migrations (0001 to 0007)
  scripts/          Developer scripts (OCR comparison)
  storage/          Uploaded original files (not committed)
  tests/            Automated backend tests
mobile/
  lib/
    main.dart       Entry point
    theme/          Colors and styles
    models/         Data shapes used by the screens
    services/       API, auth, profile, local database, sync,
                    notifications, PDF export, preferences
    screens/        auth/, prescription/, medications/, home, documents,
                    profile, emergency card, notifications, splash
    widgets/        Reusable pieces (logo, cards, rows)
  assets/images/    App logo
  test/             Mobile tests
docs/               Database schema and frontend requirements
compose.yaml        PostgreSQL container for local development
```

---

## Getting started

### Prerequisites

- Python 3.13 and a virtual environment tool (`venv`)
- Docker Desktop (for PostgreSQL)
- Flutter SDK (Dart 3 or newer)
- A Gemini API key from Google AI Studio
- For Android: Android Studio, with an emulator or a phone with USB debugging
- For iPhone or the iOS simulator: a Mac with Xcode

### 1. Environment files

### 2. Database

From the repository root:

```bash
docker compose up -d
```

If port 5433 is already used by another project, change the left-hand port in `compose.yaml` and in `DATABASE_URL`.

### 3. Backend

```bash
cd backend
python -m venv .venv
```

Activate the virtual environment:

- Windows: `.venv\Scripts\activate`
- Mac or Linux: `source .venv/bin/activate`

Then:

```bash
pip install -r requirements.txt
alembic upgrade head
uvicorn app.main:app --reload
```

Run `alembic` and `uvicorn` **from inside the `backend` folder**. Then open:

- Interactive API docs: <http://127.0.0.1:8000/docs>
- Health check: <http://127.0.0.1:8000/health>

The first prescription you process downloads the OCR models, so it takes longer.

### 4. Mobile app

```bash
cd mobile
flutter pub get
```

| Where you run it | Command | Server address |
|---|---|---|
| Chrome | `flutter run -d chrome` | `http://localhost:8000` (default) |
| Android emulator | `flutter run` | `http://10.0.2.2:8000` is used automatically |
| Android phone with a USB cable | `adb reverse tcp:8000 tcp:8000`, then `flutter run --dart-define=API_BASE_URL=http://localhost:8000` | forwarded to your computer |
| Phone on the same Wi-Fi | start the backend with `--host 0.0.0.0`, then `flutter run --dart-define=API_BASE_URL=http://YOUR-PC-IP:8000` | your computer's local IP |
| iPhone simulator | `flutter run` (on a Mac) | `http://localhost:8000` |
| Real iPhone | `flutter run --dart-define=API_BASE_URL=http://YOUR-MAC-IP:8000` | your Mac's local IP |

You can also change the server address in the app, from the sign-in screen.

Notes:

- The camera and gallery need a real phone or emulator. In desktop Chrome, "Take a photo" opens a file picker instead.
- On iOS, camera and photo-library permission texts live in `ios/Runner/Info.plist`.
- After adding a package or a new asset, stop the app and run it again. Hot reload is not enough.
- Without SMTP settings, the password reset code is **printed in the backend terminal** (`[DEV] Password reset code ...`).


## API overview

All endpoints are under `/api/v1` and (except sign-in and registration) need the header `Authorization: Bearer <access token>`. Full, testable documentation is at `/docs`.

| Area | Endpoints |
|---|---|
| Auth | `POST /auth/register`, `/auth/login`, `/auth/refresh`, `/auth/logout`, `/auth/forgot-password`, `/auth/reset-password`, `/auth/change-password`; `GET /auth/me`; `DELETE /auth/me` |
| Profile | `GET /profile`, `PUT /profile` |
| Documents | `POST /documents` (upload), `GET /documents`, `GET /documents/{id}`, `POST /documents/{id}/process`, `GET /documents/{id}/file` |
| Records | `GET /records/by-document/{document_id}`, `GET /records/{id}`, `PATCH /records/{id}/confirm`, `PATCH /records/{id}/reject`, `GET /records/{id}/explanation?language=en\|am` |
| Medications | `GET /medications`, `GET /medications/reminders`, `POST /medications/{id}/reminders`, `PATCH /medications/reminders/{id}`, `DELETE /medications/reminders/{id}` |
| Sync | `GET /sync/pull?since=...` |
| Assistant | `POST /assistant/ask`, `POST /assistant/speak`, `GET /assistant/tips` |
| Health | `GET /health` (no prefix, no login) |

Uploads accept JPEG, PNG and PDF files up to 20 MB.

---

## Database

PostgreSQL, managed with Alembic migrations in `backend/migrations/versions`.

| Table | Holds |
|---|---|
| `users`, `auth_sessions`, `password_reset_tokens` | Accounts, login sessions, reset codes |
| `health_profiles` | Blood type, allergies, conditions, emergency contact, and so on |
| `documents`, `extraction_jobs` | Uploaded files and their processing attempts, including the raw OCR text |
| `extracted_records` | The AI's reading (`raw_json`) and the confirmed version (`confirmed_json`), with a status of `pending_review`, `confirmed` or `rejected` |
| `medications`, `reminders` | Medicines from confirmed prescriptions and their reminder times |
| `explanation` | Saved English and Amharic explanations |

Design decisions (details in `docs/database-schema.md`):

- UUID primary keys everywhere. Document ids are created on the phone, which makes retried uploads safe.
- Text columns with `CHECK` constraints instead of database enums.
- Every user-owned table has a `user_id`, and every query filters by it.
- Soft deletes (`deleted_at`) and `updated_at` (set by a database trigger) so the phone can sync changes.
- Files live on disk. The database stores only their path.
- Confirmed records are not edited afterwards.

---

## Security and privacy

- **Passwords:** Argon2 hashes, minimum 12 characters.
- **Sessions:** short-lived signed access tokens (15 minutes by default) plus refresh sessions. Only a hash of each refresh token is stored, and logout revokes the session.
- **Ownership:** every query is filtered by the signed-in user's id, so other people's records return "not found".
- **Secrets:** keys and passwords are read from `.env` files, which are gitignored. Never commit them or share them in a zip.
- **Uploads:** file type and size (20 MB) are checked before saving.
- **Human in the loop:** OCR and AI output stays a draft until the person confirms it.
- **AI safety:** the assistant is instructed never to diagnose, prescribe or change doses, and medical answers include a disclaimer. These rules are currently enforced through the prompt.
- **Local data:** the phone stores the refresh token in secure storage. The Fayda ID is stored only on the device.
- **Test data:** use fake documents only. No real patient data belongs in this repository.

---

## Testing

Backend (needs a running, migrated PostgreSQL and a `backend/.env`):

```bash
cd backend
pytest
```

Mobile:

```bash
cd mobile
flutter test
```

Backend tests cover authentication, profile, documents, records, explanations and medications, sync, and password reset. Mobile tests cover the auth service, the API service and the app's start-up.

---

## Project status and roadmap

### Done

- [x] FastAPI backend, health check, database models and migrations
- [x] Authentication, password reset by email code, change password, delete account
- [x] Health profile (onboarding step and editing)
- [x] Photo upload with real camera and gallery, preview, OCR (PaddleOCR) and Gemini extraction
- [x] Review, confirm, reject, and original document viewer
- [x] English and Amharic explanations
- [x] Medications, reminders and local notifications
- [x] AI assistant with text, voice, photo and spoken answers, plus health tips
- [x] Home screen, notification bell, assistant popup
- [x] Emergency Health Card and PDF export
- [x] Offline cache, upload queue, review drafts and sync
- [x] Amharic splash screen, branding and logo

### Planned

- [ ] **RAG for the assistant:** answers grounded in trusted medical sources (MedlinePlus, DailyMed, WHO and Ethiopian guidelines) using PostgreSQL with pgvector and Gemini embeddings, with visible sources and a clear "not enough reliable information" reply
- [ ] **Health section** (replacing the Meds tab): expandable health conditions that the person manages, each with related records, labs, prescriptions, medicines, recommendations and follow-ups
- [ ] **More document types:** lab, imaging, discharge, consultation and other reports, including PDFs, with a medical report date and "latest report" logic
- [ ] **AI safety hardening enforced in code:** rate limiting, server-side disclaimers, emergency guidance, and sending Gemini less personal data
- [ ] Background processing for OCR so uploads do not wait on the request

### Known limitations

- Only prescriptions are fully processed today.
- OCR and extraction run inside the processing request, so large batches are slow.
- The assistant sends the person's confirmed records to Gemini with each question.
- There is no rate limiting on the AI endpoints yet.

---

## Troubleshooting

| Problem | Likely cause and fix |
|---|---|
| "Could not reach the server" | The backend is not running, or the app points to the wrong address. Open `/health` in a browser, then check the table in [Mobile app](#4-mobile-app). |
| Saving works on a phone but fails in Chrome | The backend must allow the request method in its CORS settings (`backend/app/main.py`). |
| `docker compose up` says the port is already in use | Another container uses 5433. Change the port in `compose.yaml` and in `DATABASE_URL`. |
| `alembic` says "No script_location", or `uvicorn` says "No module named 'app'" | You are not in the `backend` folder. |
| Broken image box with crossed lines | The logo file is missing or `assets:` in `pubspec.yaml` is not indented under `flutter:`. Run `flutter clean`, then `flutter pub get`. |
| New package or asset is not picked up | Stop the app and run it again. Hot reload does not load new files. |
| Amharic text shows as empty boxes in Chrome | The web fonts are still downloading. Phones have Amharic fonts built in. |
| No reset email arrives | SMTP is not configured. The code is printed in the backend terminal. |

---

## Contributing

- Never push directly to `main`. Create a branch, then open a pull request.
- Never commit secrets (`.env` files) or a virtual environment (`.venv`).
- Use fake documents only. No real patient data anywhere in this repository.
- Run `pytest` (backend) and `flutter test` (mobile) before opening a pull request.

---

## License

MIT. See [LICENSE](LICENSE).
