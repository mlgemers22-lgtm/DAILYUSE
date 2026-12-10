# Panduan Setup Backend — DailyUse (Supabase + PowerSync + FCM)

Ikuti langkah berurutan ini saat project Supabase dan PowerSync Anda sudah siap.

---

## 1. Setup Supabase Database & RLS

1. Buat project baru di [Supabase Dashboard](https://supabase.com/dashboard).
2. Buka **SQL Editor** lalu jalankan file migrasi secara berurutan:
   - `supabase/migrations/20261211000001_initial_schema.sql` (membuat 16 tabel, index wajib, trigger onboarding otomatis, guard Personal Workspace, dan publikasi `powersync`).
   - `supabase/migrations/20261211000002_rls_and_rpcs.sql` (mengaktifkan RLS di seluruh tabel + fungsi RPC `create_project_workspace`, `accept_workspace_invite`, `transfer_workspace_ownership`).
3. **Verifikasi RLS (wajib sesuai Definition of Done PRD)**:
   - Jalankan `supabase/tests/verify_rls.sql` di **SQL Editor**.
   - Pastikan seluruh pesan `NOTICE: PASS: ...` muncul tanpa error (skrip diakhiri `ROLLBACK`, sehingga database tetap bersih).

### Konfigurasi Auth & Storage
- **Auth**: Buka **Authentication → Providers**, aktifkan **Email** dan (jika sudah siap) **Google Sign-In**.
- **Storage** (untuk avatar profil): buat bucket `avatars` (public read, authenticated upload hanya ke folder `{user_id}/*`).

---

## 2. Setup PowerSync

1. Buat instance baru di [PowerSync Dashboard](https://dashboard.powersync.com/) dan hubungkan ke PostgreSQL Supabase Anda (gunakan **Direct Connection** atau **Session Pooler** dengan user yang memiliki hak replikasi).
2. Aktifkan **Supabase Auth** di pengaturan Client Auth PowerSync (gunakan JWT Secret / JWKS dari Supabase).
3. Buka menu **Sync Rules** di PowerSync Dashboard, tempel isi `powersync/sync-rules.yaml`, lalu klik **Validate & Deploy**.

---

## 3. Setup Push Notification (Edge Function + FCM)

1. Install [Supabase CLI](https://supabase.com/docs/guides/cli) lalu login & link project:
   ```bash
   supabase login
   supabase link --project-ref YOUR_PROJECT_REF
   ```
2. Set secret untuk Edge Function (ambil Service Account JSON dari Firebase Console → Project Settings → Service Accounts):
   ```bash
   supabase secrets set FIREBASE_SERVICE_ACCOUNT_JSON='{"type":"service_account",...}'
   supabase secrets set WEBHOOK_SECRET='ganti-dengan-secret-acak-anda'
   ```
3. Deploy Edge Function:
   ```bash
   supabase functions deploy task-notifications --no-verify-jwt
   ```
4. Buat **Database Webhook** di Supabase Dashboard (**Database → Webhooks → Create a new hook**):
   - **Table**: `public.tasks`
   - **Events**: `Insert`, `Update`
   - **Type**: Supabase Edge Functions → pilih `task-notifications`
   - **HTTP Headers**: tambahkan `x-webhook-secret: ganti-dengan-secret-acak-anda`

---

## 4. Hubungkan ke Aplikasi Flutter

1. Salin `.env.example` menjadi `.env`:
   ```bash
   cp .env.example .env
   ```
2. Isi `SUPABASE_URL`, `SUPABASE_ANON_KEY`, dan `POWERSYNC_URL`.
3. File `.env` sudah masuk di `.gitignore` agar kredensial tidak pernah ikut ter-commit.
