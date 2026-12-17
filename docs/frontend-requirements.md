# Health Records Wallet — Frontend (Flutter) Requirements

*v1 — MVP scope, aligned with finalized backend design*

## 1. Tech Stack

- **Framework:** Flutter (cross-platform mobile — Android first, iOS if time allows)
- **Local storage:** SQLite (via `sqflite` or `drift`) for offline-first data
- **Backend:** FastAPI (already built) — REST/JSON over HTTPS
- **Database (backend):** PostgreSQL
- **State management:** pick one and stay consistent — Riverpod or Bloc are both good fits for an offline-first app with sync state; Provider is fine too if the team wants something simpler for a 4-week MVP
- **Needed installs before starting:** Flutter SDK + Android Studio (or VS Code + Flutter/Dart plugins), PostgreSQL (for anyone running the backend locally), an emulator or physical test device

## 2. Navigation Structure

Bottom navigation with these tabs (per finalized scope):

1. **Home** — quick overview: upcoming medication reminders, recent documents, emergency card access
2. **Documents & Timeline** (combined tab) — list of uploaded documents + chronological medical history view
3. **Medications** — active reminders, taken/not-taken status (local-only), schedule
4. **Profile** — health profile, Emergency Health Card (nested here, not a separate tab), Fayda ID placeholder field, family profiles (stretch goal, only if time allows)

## 3. Core Screens

### 3.1 Auth

- Registration / login screen
- Fayda ID field is a **placeholder reference only** — no document upload/verification in MVP

### 3.2 Document Upload & Review

- Camera/gallery picker → upload
- **Document type is locked to "prescription" only** for MVP. If OCR/backend detects a non-prescription document, show a clear message asking the user to upload the correct type — do not attempt to process it
- After OCR extraction, show a **Review & Confirm** screen: extracted fields are editable, document type is not
- In-progress edits on this screen must survive the user leaving the screen or closing the app — persist as a local **review_drafts** record, separate from confirmed data, deleted once the backend confirms the save
- Uploads need to work offline: queue into a local **pending_uploads** table and sync when connectivity returns
- Use a client-generated document UUID on upload so re-sending a queued upload is idempotent (safe to retry without creating duplicates)

### 3.3 Medications

- Medications **only** come from confirmed scanned prescriptions — there is no "add medication manually" screen in MVP
- Reminder list, each with a recurring schedule (respect local device time, not just UTC)
- "Mark as taken" is **local-only** in MVP — it does not sync to the backend, and is stored separately from the reminder's active/inactive state
- A local **cached_medications** table should hold medication data for offline reminder display

### 3.4 AI Explanations

- Shown alongside document details — plain-language explanation of what a report/result means
- Must support **English and simple Amharic**
- UI must make clear these are explanations, not medical advice: the AI never diagnoses, prescribes, or invents missing information, and should visibly flag uncertainty rather than guess

### 3.5 Emergency Health Card

- Nested inside Profile (not its own tab)
- Should be viewable/shareable even when offline

### 3.6 Export / Share

- PDF export of records, with a share sheet (email, messaging apps, etc.)

## 4. Offline Behavior (priority, not a stretch goal)

- Viewing previously downloaded/synced records works fully offline
- Medication reminders fire and can be marked taken offline
- Document uploads queue offline and sync later
- On a fresh login on a new device, the app needs to run a **full initial sync** from the backend to populate local SQLite
- Every syncable table on the backend carries an `updated_at` timestamp — the frontend's sync logic should use this to pull only what's changed after the first sync

## 5. API Integration Notes

- All endpoints are scoped to the logged-in user; the frontend doesn't need to pass a user ID separately — auth token identifies the user, and the backend enforces ownership
- Handle standard error responses (validation errors, auth failures, conflict/duplicate-upload) with clear in-app messaging, not raw error dumps
- Loading and retry states matter more than usual here because of the offline-first design — every network call needs a visible pending/syncing state

## 6. Non-Functional Requirements

- **Localization:** English + Amharic (at least for AI explanations; full app localization is a nice-to-have if time allows)
- **Performance:** OCR upload and review flow should feel responsive even on a weak connection, given the queue-and-sync design
- **Accessibility:** readable font sizes/contrast for a healthcare app used by a general population, including older users

## 7. Open Questions / Needs From Backend Team

- Final, finalized endpoint list (routes, request/response shapes, auth header format, error shapes) — frontend work on API integration should wait until this is confirmed, even though UI/navigation and local SQLite schema work can start now
- Confirm exact `cached_medications`, `pending_uploads`, and `review_drafts` local schema shapes so the Flutter team doesn't guess at field names

## 8. Suggested Build Order

1. Flutter + emulator setup, project scaffolding, navigation shell
2. Local SQLite schema (cached_medications, pending_uploads, review_drafts) + offline-first data layer
3. Auth screens
4. Document upload + Review & Confirm screen (can be built against mock API responses before the real contract is wired in)
5. Medications tab + reminders
6. Documents & Timeline tab
7. AI explanation UI
8. Profile + Emergency Health Card
9. Export/share, polish, offline edge-case testing

## 9. Development Status

- [x] Theme system (`app_theme.dart` — AppColors + AppTheme.light)
- [x] Bottom navigation wrapper (`main_layout.dart`)
- [x] Home screen (UI only, mock data)
- [x] Documents screen (list + empty state, UI only)
- [x] Medications screen (UI only)
- [x] Profile screen (UI only)
- [x] Login screen
- [x] Register screen
- [x] Health Profile Setup screen (Step 2 of 2)
- [ ] Forgot password screen
- [ ] Add-prescription flow (camera/gallery picker, preview, processing, review & confirm, confirmed detail)
- [ ] Emergency card detail screen
- [ ] Edit reminders screen
- [ ] Wire screens to the real FastAPI endpoints
- [ ] Offline SQLite layer (cached_medications, pending_uploads, review_drafts)

### Known issues fixed along the way

- `main.dart` originally imported a wrong, unrelated package (`package:material_ui/material_ui.dart`) instead of `package:flutter/material.dart`, and wasn't pointed at any real screen. Fixed to import Flutter's own Material library and start at `LoginScreen`.
- Several screen and widget files existed locally but were never actually committed to GitHub, despite earlier commit messages claiming otherwise — being committed properly now.