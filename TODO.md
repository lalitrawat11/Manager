# WorkOps — Upcoming To-Do List

## 1. Company Outlook Email + 6-Digit OTP Login (Passwordless)
*Deferred until initial testing accounts are finished.*

- **Flow:**
  - User enters their company Outlook email on the login screen.
  - Go backend verifies the email exists and `is_active = true` in `wms.users`.
  - Backend generates a 6-digit OTP, stores its SHA-256 hash in PostgreSQL (`wms.email_otps`) with 5–10 min expiry, max 5 verification attempts, and per-IP + per-email rate limiting.
  - Backend sends the OTP via company sender mailbox (`noreply@company.com`) using **Microsoft 365 SMTP** (`smtp.office365.com:587`, requires `SMTP AUTH` enabled on sender mailbox) or **Microsoft Graph API**.
  - On valid OTP, backend issues JWT access token + long-lived refresh token.
- **Persistent Login (Long-term):**
  - Increase `REFRESH_TOKEN_TTL_DAYS` in `server/.env` (e.g. `90` or `180` days).
  - Add sliding session renewal on `/api/v1/auth/refresh` (extend `expires_at` on active use; still revocable instantly via Admin → Disable login).
  - Switch mobile token storage from temp cache (`browser_helpers_stub.dart`) to `flutter_secure_storage` so Android/iOS OS cache cleanup doesn't log users out.
- **Optional:** Keep password login as a fallback or Admin-only option during rollout.

## 2. Production Server & Deployment Setup
- Put Nginx or Caddy reverse proxy with HTTPS/TLS in front of the Go API (`:8080`).
- Set `ENV=production`, a strong `JWT_SECRET` (>= 32 chars), and explicit `CORS_ORIGINS` (no `*`) in `server/.env`.
- Set `android:usesCleartextTraffic="false"` in `android/app/src/main/AndroidManifest.xml` once HTTPS is live.
- Build Flutter Web release (`flutter build web --release --dart-define=API_BASE_URL=https://<domain>/api/v1`) and Android APK release (`flutter build apk --release --dart-define=API_BASE_URL=https://<domain>/api/v1`).
- Ensure `UPLOAD_DIR` is on a persistent volume and backed up alongside PostgreSQL (`pg_dump`).
- Run migrations in order on the production DB (`schema_backup.sql`, `002_ui_alignment.sql`, `004_comment_replies.sql`) and bootstrap the first Admin via `POST /api/v1/auth/register` (skip dev seed users).
