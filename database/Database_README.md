# GoFare — Database Setup (Supabase)

The GoFare backend is hosted on Supabase Cloud and is automatically connected to by the APK. No database installation is required on the user's device. The full schema used to provision the backend is included in database/supabase_full_import.sql for documentation and reproducibility purposes (Option C steps included in Appendix).

This folder contains the SQL needed to provision the **GoFare** backend on
[Supabase](https://supabase.com). The Flutter app does **not** talk to a local
database; it connects to a Supabase project over HTTPS using the URL and anon
key configured in the app's `.env` file.

There is no "database installer.exe". To set up the backend you create a
Supabase project (or self-host one) and run the SQL in this folder.


---

## Contents

| File / folder | Purpose |
|---|---|
| `supabase_full_import.sql` | **Authoritative greenfield schema.** Drops GoFare objects, then creates every table, enum, trigger, RLS policy, and seed data the app expects. Run this once on an empty project. |
| `migrations/create_daily_assignment_log_table.sql` | Stand-alone migration for the `daily_assignment_log` table (already included in `supabase_full_import.sql`). |
| `migrations/unique_one_user_per_rfid_card.sql` | Stand-alone migration enforcing the one-user-per-card constraint (already included in `supabase_full_import.sql`). |
| `migrations/legacy/*.sql` | Historical migrations (RLS fixes, table creations, diagnostics). **Kept for reference only.** Do not run them after `supabase_full_import.sql` — the schema is already current. |

---

## What this schema depends on

This script targets **Supabase** specifically, not a vanilla PostgreSQL
installation. It uses:

- The built-in `auth.users` table and `auth.uid()` function.
- **Row Level Security (RLS)** policies on every public table.
- An **`AFTER INSERT` trigger on `auth.users`** (`on_auth_user_created`) that
  mirrors each new signup into `public.users`.
- Supabase **Storage** (separately configured — see below) for verification
  documents referenced by `verification_documents.document_url`.
- `gen_random_uuid()` (available in Supabase by default).

Plain PostgreSQL **will not** run this file successfully without modification.

---

## Quick start (Supabase Cloud)

1. **Create the project**
   - Go to <https://supabase.com> → **New project**.
   - Pick a region near your users, set a strong DB password, wait for the
     project to finish provisioning.

2. **Run the schema**
   - Open **SQL Editor → New query**.
   - Paste the entire contents of `supabase_full_import.sql`.
   - Click **Run**. Confirm the final notice:
     `Go Fare schema import finished. Register a test user, then seed rfid_cards as needed.`

3. **Enable email auth**
   - **Authentication → Providers → Email**: enable.
   - **Authentication → URL Configuration**: set your app's redirect / site
     URL if you use password reset deep links.

4. **Create the verification-documents Storage bucket**
   The schema does **not** create Storage buckets (Storage policies are
   managed separately by Supabase). Create the bucket the app uploads to:
   - **Storage → New bucket** → name it as the app expects (see
     `lib/core/features/auth/data/repositories/supabase_verification_repository.dart`
     for the exact bucket name).
   - Decide on **Public** vs **Private** (private is recommended; the app
     uses signed URLs / authenticated reads).
   - Add Storage policies appropriate for your bucket (e.g., users can read
     and write objects under their own `user_id` prefix; admins can read all).

5. **Wire the app to this project**
   - In Supabase: **Project Settings → API** → copy `URL` and `anon public` key.
   - In the repo: create `.env` at project root with:
     ```env
     SUPABASE_URL=https://<your-project-ref>.supabase.co
     SUPABASE_KEY=<anon-public-key>
     # Optional payment integration:
     PAYMONGO_PUBLIC_KEY=
     PAYMONGO_SECRET_KEY=
     ```
   - Rebuild the app (`flutter build apk --release`) so it ships with the new
     values, because `.env` is bundled as a Flutter asset.

6. **Create the first admin / operator (optional)**
   After you register a user through the app, promote them in SQL:
   ```sql
   UPDATE public.users
      SET user_role = 'Admin'              -- or 'Transport Operator'
    WHERE email = 'you@example.com';
   ```

7. **Seed RFID cards (optional)**
   Card IDs must exist in `public.rfid_cards` before a passenger can link
   one. Uncomment / adapt the seed at the bottom of `supabase_full_import.sql`,
   or:
   ```sql
   INSERT INTO public.rfid_cards (card_id, card_type) VALUES
       ('GFID001234567890', 'RFID'),
       ('17F29A66', 'RFID');
   ```

---

## Schema overview

### Enum types

| Type | Values |
|---|---|
| `user_role_enum` | `Passenger`, `Transport Operator`, `Admin` |
| `passenger_type_enum` | `Student`, `Person with Disability`, `Senior Citizen`, `Regular` |
| `verification_status_enum` | `Pending`, `Approved`, `Rejected` |
| `admin_role_enum` | `Super Admin`, `Verifier`, `Finance Admin` |

These values must stay in sync with `lib/core/constants/app_enums.dart`.

### Tables (all in `public`)

| Table | Purpose |
|---|---|
| `users` | Profile mirror of `auth.users` with role, passenger type, balance. |
| `verification_documents` | Uploaded ID/proof for discount eligibility. |
| `rfid_cards` | Card catalog (card_id, type, active flag). |
| `user_rfid_cards` | Link between a passenger and their RFID card(s). |
| `rfid_transactions` | Tap log (tap-in / tap-out, GPS, fare amount). |
| `spending_history` | Wallet + fare history surfaced in the Spending History page. |
| `geofences` | Bus stops, terminals, depots, fare zones (circular or polygonal JSONB). |
| `fare_matrix` | Active base fare and per-km rate. Single-active-row constraint. |
| `user_locations` | Live location per user (latest row, one per user). |
| `location_history` | Historical location samples. |
| `daily_assignment_log` | Driver / PAO / vehicle assignments per day. |

### Triggers & functions

- `handle_new_user()` + `on_auth_user_created`: copies new `auth.users` rows
  into `public.users`, applying `raw_user_meta_data` (`full_name`,
  `passenger_type`, `date_of_birth`, `user_role`).
- `update_user_discount_status()`: when a verification document is approved
  or rejected, the matching user's `discount_verification_status` is updated.
- `update_updated_at_column()` / `update_geofences_updated_at()` /
  `update_fare_matrix_updated_at()` /
  `update_daily_assignment_log_updated_at()`: keep `updated_at` fresh on
  their respective tables.
- `is_admin()`: `SECURITY DEFINER` helper used by RLS policies to avoid
  recursive lookups on `public.users`.

### Row Level Security (selected)

- Users can read/insert/update only **their own** rows in `users`,
  `verification_documents`, `user_rfid_cards`, `rfid_transactions`,
  `spending_history`, `user_locations`, `location_history`.
- **Admins** (`is_admin()`) can read and update all users, all verification
  documents, manage `fare_matrix` and `geofences`.
- **Transport Operators** can read RFID links and spending history across
  users, and manage `daily_assignment_log`.
- `rfid_cards`, active `geofences`, and active `fare_matrix` are readable by
  any authenticated user.

### Seed data

- One default fare matrix row (`base_fare = 12.00`, `rate_per_km = 2.50`) is
  inserted **only if no active fare matrix exists**.
- Two sample geofences are inserted (`bus_stop_001`, `terminal_001`).
  Remove the inserts at the bottom of `supabase_full_import.sql` if you do
  not want them in a production project.

---

## Re-running the schema

`supabase_full_import.sql` is **destructive for GoFare objects**. The first
section drops GoFare tables (`users`, `verification_documents`,
`rfid_cards`, `user_rfid_cards`, `rfid_transactions`, `spending_history`,
`geofences`, `fare_matrix`, `user_locations`, `location_history`,
`daily_assignment_log`), their enums, and the `on_auth_user_created`
trigger.

It does **not** delete:
- `auth.users` records,
- Storage buckets or objects,
- Anything outside `public` it didn't create.

To wipe all auth users too (e.g. resetting a dev project), use the Supabase
Dashboard **Authentication → Users** screen or call the admin API.

---

## Self-hosting (optional, for reviewers who need a local backend)

If a reviewer cannot use Supabase Cloud, they can run Supabase locally with
Docker:

1. Install **Docker Desktop** and the **Supabase CLI**
   (<https://supabase.com/docs/guides/cli>).
2. From any folder, run:
   ```bash
   supabase init
   supabase start
   ```
   The CLI prints a local `API URL`, `anon key`, and `service_role key`.
3. Open the printed **Studio URL** → **SQL Editor** → paste
   `supabase_full_import.sql` → **Run**.
4. Set those local URL / anon key values in the app's `.env`, then rebuild.

A locally-hosted instance does **not** share data with your cloud project.

---

## Troubleshooting

- **`permission denied for schema auth` when creating the trigger** — run
  the SQL from the Supabase SQL Editor (it runs as a privileged role).
  Personal `psql` sessions with the anon role cannot create triggers on
  `auth.users`.
- **`auth.uid() is null` in policies** — you're running queries from the
  SQL Editor without an authenticated session. Test policies through the
  app or by using the Supabase REST API with a user JWT.
- **`duplicate key value violates unique constraint
  "idx_fare_matrix_single_active"`** — you tried to insert a second active
  fare matrix. Update the existing row to `is_active = FALSE` first.
- **Discount status never updates** — confirm
  `trigger_update_user_discount_status` exists on
  `public.verification_documents` and that
  `update_user_discount_status()` is defined.
- **Storage uploads fail with 403** — Storage policies are separate from
  table RLS. Add policies on the verification bucket (see Quick start
  step 4).

---

## Where this aligns with the app code

| Concern | Code reference |
|---|---|
| Supabase client bootstrap | `lib/core/supabase/supabase_client_service.dart` |
| Env loading | `lib/main.dart` (loads `.env` via `flutter_dotenv`) |
| Enum labels (must match SQL) | `lib/core/constants/app_enums.dart` |
| User repository | `lib/core/features/auth/data/repositories/supabase_user_repository.dart` |
| Verification repository | `lib/core/features/auth/data/repositories/supabase_verification_repository.dart` |
| RFID repository / transactions | `lib/core/features/hardware/data/repositories/supabase_rfid_repository.dart`, `rfid_transaction_repository.dart` |
| Spending history | `lib/core/features/wallet/...` |
| Geofencing | `lib/core/features/geofencing/...` |
| Fare matrix | `lib/core/features/fare/...` |
| Location tracking | `lib/core/features/maps/data/services/supabase_location_service.dart` |
| Daily assignment log | `lib/core/features/auth/data/repositories/daily_assignment_repository.dart` |
