# Data Model

- **Status:** Phase 0 review incorporated — awaiting final Phase 0 approval
- **Date:** 2026-12-09 (updated after user review)
- **Database:** Supabase PostgreSQL
- **Conventions:** `snake_case`; UUID primary keys (`gen_random_uuid()`); `timestamptz` in UTC; status values as `text` + `CHECK` constraints (easier to evolve than PostgreSQL enums); soft deletion only where explicitly noted.

## 1. Design principles

1. The database is the source of truth for identity, membership, roles, capacity, workload, and reservation state.
2. No document bytes are stored in ordinary tables. Files live in a private object-storage bucket; the database stores only controlled metadata and opaque object keys.
3. Authorization is deny-by-default. RLS is enabled on every exposed table. Mutating privileged operations go through reviewed `SECURITY DEFINER` functions or server-only Edge Functions.
4. A reservation's shop and slot are related by a composite foreign key so a reservation cannot point at another shop's slot.
5. Workload is computed server-side from validated document metadata and validated print options. Client-supplied workload or page counts are never trusted.
6. Status changes are transactional and recorded in an append-only history table.
7. Audit events are append-only and contain no document contents, signed URLs, tokens, passwords, or secrets.

## 2. Entity overview

| Entity | Purpose |
|---|---|
| `profiles` | Application profile for an authenticated account |
| `platform_admins` | Separate, audited platform administrator grants |
| `shops` | Shop listing, approval state, operating metadata |
| `shop_members` | User membership and role scoped to a shop |
| `shop_hours` | Weekly operating windows per shop |
| `capacity_slots` | Bookable time window with workload capacity and intake state |
| `reservations` | Student print job with validated options, workload, and state |
| `reservation_documents` | Private document metadata, scan state, and retention |
| `reservation_status_history` | Append-only state-transition history |
| `audit_events` | Append-only sensitive-action and security-event log |
| `idempotency_keys` | Deduplication of reservation submissions and retries |
| `rate_limit_counters` | Optional server-side rate-limit buckets |
| `notification_preferences` | Per-user push opt-in/opt-out (proposed Phase 8B) |
| `push_subscriptions` | Server-only browser push tokens (proposed Phase 8B) |
| `notification_outbox` | Server-only notification dispatch queue (proposed Phase 8B) |

## 3. ER diagram

```mermaid
erDiagram
    profiles ||--o{ shops : creates
    profiles ||--o{ shop_members : has
    profiles ||--o{ reservations : places
    profiles ||--o{ platform_admins : may_be
    shops ||--o{ shop_members : has
    shops ||--o{ shop_hours : opens
    shops ||--o{ capacity_slots : offers
    shops ||--o{ reservations : receives
    capacity_slots ||--o{ reservations : allocates
    reservations ||--o| reservation_documents : contains
    reservations ||--o{ reservation_status_history : records
    profiles ||--o{ audit_events : acts
    profiles ||--o{ idempotency_keys : owns
    profiles ||--o| notification_preferences : configures
    profiles ||--o{ push_subscriptions : registers
    profiles ||--o{ notification_outbox : receives
    reservations ||--o{ notification_outbox : triggers
    shops ||--o{ notification_outbox : scopes

    profiles {
        uuid id PK
        text display_name
        text account_status
        timestamptz created_at
        timestamptz updated_at
    }
    platform_admins {
        uuid user_id PK
        uuid granted_by FK
        timestamptz granted_at
        timestamptz revoked_at
        text reason
    }
    shops {
        uuid id PK
        text slug UK
        text name
        text status
        text intake_status
        text timezone
        numeric color_multiplier
        uuid created_by FK
        timestamptz created_at
        timestamptz updated_at
    }
    shop_members {
        uuid id PK
        uuid shop_id FK
        uuid user_id FK
        text role
        text status
        timestamptz created_at
    }
    shop_hours {
        uuid id PK
        uuid shop_id FK
        smallint day_of_week
        time opens_at
        time closes_at
        boolean is_closed
    }
    capacity_slots {
        uuid id PK
        uuid shop_id FK
        timestamptz starts_at
        timestamptz ends_at
        int max_workload_units
        int reserved_workload_units
        text intake_status
        int version
    }
    reservations {
        uuid id PK
        text reference UK
        uuid student_id FK
        uuid shop_id FK
        uuid slot_id FK
        text status
        int page_count
        smallint copies
        text color_mode
        text paper_size
        int workload_units
        numeric color_multiplier_snapshot
        timestamptz hold_expires_at
        timestamptz created_at
        timestamptz updated_at
    }
    reservation_documents {
        uuid id PK
        uuid reservation_id FK
        uuid uploader_id FK
        text object_key UK
        text upload_status
        text scan_status
        int page_count
        bigint size_bytes
        timestamptz retention_delete_after
    }
    reservation_status_history {
        bigint id PK
        uuid reservation_id FK
        text from_status
        text to_status
        uuid actor_id FK
        text actor_role
        text reason
        timestamptz created_at
    }
    audit_events {
        bigint id PK
        timestamptz occurred_at
        uuid actor_id FK
        text actor_role
        text action
        text target_type
        uuid target_id
        uuid reservation_id
        uuid document_id
        text outcome
        text reason
        jsonb metadata
    }
    idempotency_keys {
        uuid id PK
        uuid user_id FK
        text idempotency_key
        text request_hash
        uuid reservation_id FK
        timestamptz expires_at
    }
```

## 4. Tables

### 4.1 `profiles`

Application profile for an authenticated user. Created by an `auth.users` trigger; not the source of elevated role claims.

| Column | Type | Constraints / notes |
|---|---|---|
| `id` | `uuid` | PK; `REFERENCES auth.users(id) ON DELETE CASCADE` |
| `display_name` | `text` | `NOT NULL`; length 1–80 |
| `account_status` | `text` | `NOT NULL DEFAULT 'active'`; `CHECK IN ('active','suspended','deletion_pending','deleted')` |
| `created_at` | `timestamptz` | `NOT NULL DEFAULT now()` |
| `updated_at` | `timestamptz` | `NOT NULL DEFAULT now()` |

- No `role` column. Platform admin is in `platform_admins`; shop role is in `shop_members`.
- No email duplication; email lives in `auth.users` and is not exposed in public listings.
- Direct client updates are not allowed. `update_own_profile` RPC may update only `display_name`; `account_status` is server/admin-controlled.
- RLS: a user may select their own row. Shop staff do not need broad access to other students' profiles. Shop queue display names must come from a narrow `SECURITY DEFINER` function or safe view that returns only `display_name` for students with a reservation at the caller's shop; do not grant shop staff a broad `profiles` SELECT policy.

### 4.2 `platform_admins`

Separate grant table so administrator privilege is never a user-editable profile field.

| Column | Type | Constraints / notes |
|---|---|---|
| `user_id` | `uuid` | PK; `REFERENCES profiles(id) ON DELETE CASCADE` |
| `granted_by` | `uuid` | `REFERENCES profiles(id) ON DELETE SET NULL`; nullable only for the bootstrap grant |
| `granted_at` | `timestamptz` | `NOT NULL DEFAULT now()` |
| `revoked_at` | `timestamptz` | Nullable; active if null |
| `reason` | `text` | `NOT NULL`; length 1–500 |

- RLS enabled; no direct client `SELECT/INSERT/UPDATE/DELETE`.
- `is_platform_admin()` is a `SECURITY DEFINER` function with a pinned `search_path`, executable by `authenticated`.
- Bootstrap: the first administrator is created by a reviewed migration/manual SQL step, never by the app.
- Admin actions require MFA where the provider supports it; the database cannot prove MFA alone, so the server/Edge layer checks the session assurance level and records it in audit metadata.

### 4.3 `shops`

| Column | Type | Constraints / notes |
|---|---|---|
| `id` | `uuid` | PK |
| `slug` | `text` | `NOT NULL UNIQUE`; lowercase `[a-z0-9-]`, 3–60 chars |
| `name` | `text` | `NOT NULL`; 1–120 chars |
| `description` | `text` | Nullable; 0–2000 chars; rendered as text, never HTML |
| `address_line` | `text` | Nullable; 0–200 chars |
| `city` | `text` | Nullable; 0–100 chars |
| `contact_email` | `text` | Nullable; validated format; not exposed in public view |
| `contact_phone` | `text` | Nullable; length cap; not exposed in public view |
| `status` | `text` | `NOT NULL DEFAULT 'pending'`; `CHECK IN ('pending','approved','suspended','closed')` |
| `intake_status` | `text` | `NOT NULL DEFAULT 'open'`; `CHECK IN ('open','paused','closed')` |
| `timezone` | `text` | `NOT NULL DEFAULT 'Asia/Manila'`; validated against a known timezone list |
| `color_multiplier` | `numeric(3,2)` | `NOT NULL DEFAULT 2.00`; `CHECK (color_multiplier >= 1.00 AND color_multiplier <= 5.00)`; used for color workload; snapshotted on reservations |
| `created_by` | `uuid` | `REFERENCES profiles(id) ON DELETE SET NULL`; nullable for seeded demo shops |
| `created_at` | `timestamptz` | `NOT NULL DEFAULT now()` |
| `updated_at` | `timestamptz` | `NOT NULL DEFAULT now()` |
| `approved_at` | `timestamptz` | Nullable |
| `approved_by` | `uuid` | `REFERENCES profiles(id) ON DELETE SET NULL`; nullable |

- Only `status = 'approved'` shops appear in the public directory.
- Shops are suspended/closed, not hard-deleted, while reservations exist; preserving history is preferred to cascading deletion.
- Public discovery must not expose the base `shops` row directly. Use a safe projection (a `SECURITY DEFINER` RPC or a view with `security_invoker = true` plus column-level grants) that returns only `id`, `slug`, `name`, `description`, `city`, `timezone`, and `intake_status`, and filters `status = 'approved'`. Direct `SELECT` on `contact_email`/`contact_phone` is not granted to `anon` or students. If a `security_invoker` view is used, verify that underlying grants and RLS still enforce the same limitations; never create a view that bypasses RLS.
- Shop staff may select their own shop regardless of approval status (for onboarding), but cannot accept reservations unless approved.

### 4.4 `shop_members`

| Column | Type | Constraints / notes |
|---|---|---|
| `id` | `uuid` | PK |
| `shop_id` | `uuid` | `NOT NULL REFERENCES shops(id) ON DELETE CASCADE` |
| `user_id` | `uuid` | `NOT NULL REFERENCES profiles(id) ON DELETE CASCADE` |
| `role` | `text` | `NOT NULL`; `CHECK IN ('owner','manager','staff')` |
| `status` | `text` | `NOT NULL DEFAULT 'invited'`; `CHECK IN ('invited','active','revoked')` |
| `invited_by` | `uuid` | `REFERENCES profiles(id) ON DELETE SET NULL`; nullable |
| `created_at` | `timestamptz` | `NOT NULL DEFAULT now()` |
| `updated_at` | `timestamptz` | `NOT NULL DEFAULT now()` |

- `UNIQUE (shop_id, user_id)`.
- Partial unique index: at most one active `owner` per shop. Multiple managers/staff are allowed.
- Membership changes are performed by RPCs. A user cannot insert or update their own membership.
- On revocation, existing sessions remain authenticated but all membership checks fail immediately because authorization queries the table, not a JWT claim.
- RLS: a user may select their own membership; an active owner/manager may select memberships for their shop. No direct writes.

### 4.5 `shop_hours`

| Column | Type | Constraints / notes |
|---|---|---|
| `id` | `uuid` | PK |
| `shop_id` | `uuid` | `NOT NULL REFERENCES shops(id) ON DELETE CASCADE` |
| `day_of_week` | `smallint` | `NOT NULL`; `CHECK BETWEEN 0 AND 6`; 0 = Sunday (PostgreSQL `dow`) |
| `opens_at` | `time` | `NOT NULL` |
| `closes_at` | `time` | `NOT NULL`; `CHECK (closes_at > opens_at)` |
| `is_closed` | `boolean` | `NOT NULL DEFAULT false` |

- `UNIQUE (shop_id, day_of_week, opens_at)`; multiple windows per day are allowed.
- Overnight windows are not supported in the prototype; a shop that crosses midnight must split the window. Documented limitation.
- RLS: public/student may select hours for approved shops; shop staff manage their own hours via RPC.

### 4.6 `capacity_slots`

| Column | Type | Constraints / notes |
|---|---|---|
| `id` | `uuid` | PK |
| `shop_id` | `uuid` | `NOT NULL REFERENCES shops(id) ON DELETE CASCADE` |
| `starts_at` | `timestamptz` | `NOT NULL` |
| `ends_at` | `timestamptz` | `NOT NULL`; `CHECK (ends_at > starts_at)` |
| `max_workload_units` | `integer` | `NOT NULL`; `CHECK (max_workload_units > 0 AND max_workload_units <= 100000)`; upper bound also enforced by RPC |
| `reserved_workload_units` | `integer` | `NOT NULL DEFAULT 0`; `CHECK (reserved_workload_units >= 0)`; `CHECK (reserved_workload_units <= max_workload_units)` |
| `intake_status` | `text` | `NOT NULL DEFAULT 'open'`; `CHECK IN ('open','paused','closed')` |
| `version` | `integer` | `NOT NULL DEFAULT 0`; optimistic-lock aid; incremented on capacity/intake changes |
| `created_at` | `timestamptz` | `NOT NULL DEFAULT now()` |
| `updated_at` | `timestamptz` | `NOT NULL DEFAULT now()` |
| `UNIQUE (shop_id, starts_at)` | | Prevents duplicate slots |
| `UNIQUE (id, shop_id)` | | Supports composite FK from `reservations` |
| `EXCLUDE USING gist (shop_id WITH =, tstzrange(starts_at, ends_at, '[)') WITH &&)` | | Prevents overlapping slots for the same shop; requires `btree_gist` |

- `reserved_workload_units` counts active/committed work for the slot. Completed work remains counted until the slot ends to avoid overbooking the active window.
- A slot is bookable only when `starts_at > now()`, `intake_status = 'open'`, the shop is approved and open, and remaining capacity is sufficient.
- Slot generation is a server task from `shop_hours`; an admin/shop can also create slots through a constrained RPC.
- RLS: public/student may select future open slots for approved shops; shop staff select/manage their own; admin via audited RPC. No direct writes.
- Indexes: `(shop_id, starts_at)`, `(starts_at)` for cleanup, `(shop_id, intake_status, starts_at)`.

### 4.7 `reservations`

| Column | Type | Constraints / notes |
|---|---|---|
| `id` | `uuid` | PK |
| `reference` | `text` | `NOT NULL UNIQUE`; human-readable short code, generated server-side |
| `student_id` | `uuid` | `NOT NULL REFERENCES profiles(id) ON DELETE RESTRICT`; must equal `auth.uid()` on creation |
| `shop_id` | `uuid` | `NOT NULL REFERENCES shops(id)` |
| `slot_id` | `uuid` | `NOT NULL`; composite FK `(slot_id, shop_id) REFERENCES capacity_slots(id, shop_id)` |
| `status` | `text` | `NOT NULL DEFAULT 'draft'`; `CHECK IN (...)`; see state list |
| `page_count` | `integer` | `NOT NULL DEFAULT 0`; `CHECK (page_count >= 0 AND page_count <= 100)`; set from validated document |
| `copies` | `smallint` | `NOT NULL`; `CHECK (copies BETWEEN 1 AND 5)` |
| `color_mode` | `text` | `NOT NULL`; `CHECK IN ('mono','color')` |
| `paper_size` | `text` | `NOT NULL DEFAULT 'A4'`; `CHECK IN ('A4','Letter')` |
| `color_multiplier_snapshot` | `numeric(3,2)` | `NOT NULL DEFAULT 2.00`; `CHECK (color_multiplier_snapshot >= 1.00 AND color_multiplier_snapshot <= 5.00)`; set by the server from the shop at submission |
| `workload_units` | `integer` | `NOT NULL DEFAULT 0`; `CHECK (workload_units >= 0 AND workload_units <= 2500)`; server-calculated |
| `options_snapshot` | `jsonb` | `NOT NULL DEFAULT '{}'`; server-generated immutable snapshot for audit/display |
| `hold_expires_at` | `timestamptz` | Nullable; set when capacity is held at `ready_for_review`; the expiry job applies only to that state |
| `submission_error` | `text` | Nullable; sanitized code/message, e.g. `slot_full` |
| `rejection_reason` | `text` | Nullable; shop-provided, length cap |
| `cancellation_reason` | `text` | Nullable; actor-provided, length cap |
| `failure_reason` | `text` | Nullable; sanitized system reason |
| `accepted_at` | `timestamptz` | Nullable |
| `rejected_at` | `timestamptz` | Nullable |
| `cancelled_at` | `timestamptz` | Nullable |
| `completed_at` | `timestamptz` | Nullable |
| `created_at` | `timestamptz` | `NOT NULL DEFAULT now()` |
| `updated_at` | `timestamptz` | `NOT NULL DEFAULT now()` |

Status check:

```text
CHECK (status IN (
  'draft','uploading','pending_scan','awaiting_capacity','ready_for_review',
  'accepted','rejected','queued','printing','ready_for_pickup','completed',
  'cancelled','expired','failed'
))
```

Additional constraints and behavior:

- `page_count` and `workload_units` are 0 until a clean document is validated; the submission RPC requires a positive page count and workload.
- `workload_units = ceil(page_count * copies * (color_mode = 'color' ? color_multiplier_snapshot : 1))` is computed server-side; the server snapshots the shop's `color_multiplier`. A trigger or RPC overwrites any client value. Duplex is out of scope initially.
- The unit is one monochrome printed side; color uses the shop's configured multiplier (default 2.00, range 1.00–5.00).
- `hold_expires_at` is set only when `status = 'ready_for_review'`. The expiry job filters `status = 'ready_for_review' AND hold_expires_at < now()`; accepted/queued/printing jobs are not expired by the hold clock.
- The composite FK guarantees the slot belongs to the same shop.
- Direct inserts/updates/deletes are revoked from `anon` and `authenticated`; all mutations go through RPCs. This is stricter than row-level policies alone.
- RLS: a student may select their own reservations; active shop members may select reservations for their shop; admin via audited RPC.
- Indexes: `(student_id, created_at DESC)`, `(shop_id, status, created_at)`, `(slot_id)`, `(status, hold_expires_at)` for expiry jobs, `(reference)`.

### 4.8 `reservation_documents`

| Column | Type | Constraints / notes |
|---|---|---|
| `id` | `uuid` | PK |
| `reservation_id` | `uuid` | `NOT NULL REFERENCES reservations(id) ON DELETE CASCADE`; `UNIQUE` (one PDF per reservation in prototype) |
| `uploader_id` | `uuid` | `NOT NULL REFERENCES profiles(id) ON DELETE RESTRICT`; must equal reservation owner |
| `bucket_id` | `text` | `NOT NULL DEFAULT 'reservation-documents'`; fixed for the prototype |
| `object_key` | `text` | `NOT NULL UNIQUE`; opaque generated key, no user-controlled path segments |
| `original_filename` | `text` | Nullable; sanitized display only, 1–120 chars; never used as a storage path |
| `declared_mime_type` | `text` | Nullable; client claim, untrusted |
| `detected_mime_type` | `text` | Nullable; server-detected |
| `size_bytes` | `bigint` | `NOT NULL`; `CHECK (size_bytes > 0 AND size_bytes <= 10485760)` |
| `sha256` | `text` | Nullable; hex digest computed server-side |
| `page_count` | `integer` | Nullable; `CHECK (page_count > 0 AND page_count <= 100)` after validation |
| `upload_status` | `text` | `NOT NULL DEFAULT 'pending_upload'`; `CHECK IN ('pending_upload','uploaded','validated','rejected','deleted')` |
| `scan_status` | `text` | `NOT NULL DEFAULT 'not_started'`; `CHECK IN ('not_started','pending','scanning','clean','infected','failed','skipped')` |
| `scan_engine` | `text` | Nullable; provider/version label, no secrets |
| `scanned_at` | `timestamptz` | Nullable |
| `retention_delete_after` | `timestamptz` | `NOT NULL`; calculated from policy; used by cleanup job |
| `deleted_at` | `timestamptz` | Nullable; set after object deletion |
| `created_at` | `timestamptz` | `NOT NULL DEFAULT now()` |
| `updated_at` | `timestamptz` | `NOT NULL DEFAULT now()` |

- No file bytes, signed URLs, or tokens in this table.
- `object_key` is generated server-side, for example `reservations/{reservation_id}/{document_id}.pdf`; it contains no email, name, or original filename.
- `scan_status = 'skipped'` is allowed only for explicitly labeled synthetic-demo mode and blocks any claim of malware safety. Prefer `failed` and fail closed for normal operation.
- RLS: owner may select own metadata; active shop members may select metadata for reservations assigned to their shop; admin via audited RPC. Writes only via Edge Function/RPC.
- Storage policy mirrors these rules. The bucket is private.
- Indexes: `(reservation_id)`, `(scan_status, created_at)`, `(retention_delete_after)` for purge jobs.

### 4.9 `reservation_status_history`

| Column | Type | Constraints / notes |
|---|---|---|
| `id` | `bigserial` | PK |
| `reservation_id` | `uuid` | `NOT NULL REFERENCES reservations(id) ON DELETE CASCADE` |
| `from_status` | `text` | Nullable (creation) |
| `to_status` | `text` | `NOT NULL` |
| `actor_id` | `uuid` | Nullable for system transitions; `REFERENCES profiles(id) ON DELETE SET NULL` |
| `actor_role` | `text` | `NOT NULL`; `CHECK IN ('student','shop_owner','shop_manager','shop_staff','admin','system')` |
| `reason` | `text` | Nullable; sanitized, length cap |
| `metadata` | `jsonb` | `NOT NULL DEFAULT '{}'`; allowlisted, no secrets/content |
| `created_at` | `timestamptz` | `NOT NULL DEFAULT now()` |

- Append-only. `UPDATE`/`DELETE` revoked from all client roles. A trigger/security-definer function inserts rows.
- RLS: student may select history for own reservations; shop members may select history for their shop's reservations; admin via audited RPC.
- Index: `(reservation_id, created_at)`.

### 4.10 `audit_events`

| Column | Type | Constraints / notes |
|---|---|---|
| `id` | `bigserial` | PK |
| `occurred_at` | `timestamptz` | `NOT NULL DEFAULT now()` |
| `actor_id` | `uuid` | Nullable; `REFERENCES profiles(id) ON DELETE SET NULL`; null for anonymous/system |
| `actor_role` | `text` | `NOT NULL`; `CHECK IN ('anonymous','student','shop_owner','shop_manager','shop_staff','admin','system')` |
| `action` | `text` | `NOT NULL`; stable action code, e.g. `reservation.accept` |
| `target_type` | `text` | `NOT NULL`; e.g. `reservation`, `document`, `shop`, `account` |
| `target_id` | `uuid` | Nullable |
| `reservation_id` | `uuid` | Nullable; affected reservation reference; no FK so audit survives deletion |
| `document_id` | `uuid` | Nullable; affected document reference; no FK so audit survives deletion |
| `outcome` | `text` | `NOT NULL`; `CHECK IN ('success','denied','error')` |
| `reason` | `text` | Nullable; required for exceptional admin document access and privileged actions by RPC validation; length cap |
| `request_id` | `text` | Nullable; correlation ID, no secrets |
| `ip_hash` | `text` | Nullable; salted/truncated hash, not raw IP |
| `user_agent_family` | `text` | Nullable; coarse label, no full fingerprint |
| `metadata` | `jsonb` | `NOT NULL DEFAULT '{}'`; allowlisted fields only |

- Append-only. No client `SELECT/INSERT/UPDATE/DELETE`; admin reads go through `admin_list_audit_events` with pagination, filters, and an audit event for the read itself.
- Routine admin browsing of student documents is prohibited. Exceptional access requires a reason, explicit authorization, a time limit, and an audit event recording actor, action, reservation/document reference, time, outcome, and reason.
- Never store document contents, filenames if they may contain PII, signed URLs, tokens, passwords, or full IP addresses.
- Indexes: `(occurred_at DESC)`, `(actor_id, occurred_at DESC)`, `(action, occurred_at DESC)`, `(target_type, target_id)`, `(reservation_id)`, `(document_id)`.

### 4.11 `idempotency_keys`

| Column | Type | Constraints / notes |
|---|---|---|
| `id` | `uuid` | PK |
| `user_id` | `uuid` | `NOT NULL REFERENCES profiles(id) ON DELETE CASCADE` |
| `idempotency_key` | `text` | `NOT NULL`; client-generated UUID/opaque value; length 8–128 |
| `request_hash` | `text` | `NOT NULL`; hash of normalized request parameters |
| `reservation_id` | `uuid` | Nullable; `REFERENCES reservations(id)` |
| `created_at` | `timestamptz` | `NOT NULL DEFAULT now()` |
| `expires_at` | `timestamptz` | `NOT NULL DEFAULT now() + interval '24 hours'` |
| `UNIQUE (user_id, idempotency_key)` | | Prevents duplicate retries |

- Stored only by RPCs; no client access.
- If the same key is replayed with the same request hash, the server returns the original result. If the hash differs, it returns a conflict.
- Cleanup job deletes expired rows.

### 4.12 `rate_limit_counters` (optional)

| Column | Type | Constraints / notes |
|---|---|---|
| `bucket_key` | `text` | PK component; hashed/opaque key such as `auth:login:<ip-hash>` |
| `window_start` | `timestamptz` | PK component; fixed window |
| `count` | `integer` | `NOT NULL DEFAULT 0` |
| `expires_at` | `timestamptz` | `NOT NULL` |

- Server-only; no client access.
- Used only if the chosen rate-limit mechanism needs a shared store. Supabase Auth/provider limits and Edge-layer checks may be sufficient.
- Store hashed identifiers, not raw IPs or emails.

### 4.13 `notification_preferences` (proposed Phase 8B)

| Column | Type | Constraints / notes |
|---|---|---|
| `user_id` | `uuid` | PK; `REFERENCES profiles(id) ON DELETE CASCADE` |
| `push_enabled` | `boolean` | `NOT NULL DEFAULT false`; explicit opt-in only |
| `updated_at` | `timestamptz` | `NOT NULL DEFAULT now()` |

- RLS: a user may select their own preference; updates go through an RPC/Edge function. No direct writes.
- Push is optional; disabling it must not affect in-app status or core functionality.

### 4.14 `push_subscriptions` (proposed Phase 8B)

| Column | Type | Constraints / notes |
|---|---|---|
| `id` | `uuid` | PK |
| `user_id` | `uuid` | `NOT NULL REFERENCES profiles(id) ON DELETE CASCADE` |
| `token_hash` | `text` | `NOT NULL UNIQUE`; SHA-256 of the token for lookup/cleanup |
| `token_ciphertext` | `text` | `NOT NULL`; token encrypted server-side; never returned to the client |
| `user_agent_family` | `text` | Nullable; coarse label only |
| `created_at` | `timestamptz` | `NOT NULL DEFAULT now()` |
| `last_seen_at` | `timestamptz` | Nullable |
| `invalidated_at` | `timestamptz` | Nullable; set when FCM reports an invalid token or the user unsubscribes |

- Server-only table. No client `SELECT/INSERT/UPDATE/DELETE`; registration/refresh/cleanup via authenticated Edge Function/RPC.
- Tokens are associated with an authenticated user and can be revoked.
- Encryption keys and FCM service-account credentials live only in server-side secret storage.
- Retention: remove revoked/invalid tokens after a short grace period; remove all tokens on account deletion.

### 4.15 `notification_outbox` (proposed Phase 8B)

| Column | Type | Constraints / notes |
|---|---|---|
| `id` | `uuid` | PK |
| `event_type` | `text` | `NOT NULL`; `CHECK IN ('reservation.submitted','reservation.accepted','reservation.rejected','reservation.ready_for_pickup','reservation.completed','reservation.cancelled','shop.approved','shop.rejected')` |
| `recipient_user_id` | `uuid` | `NOT NULL REFERENCES profiles(id) ON DELETE CASCADE` |
| `shop_id` | `uuid` | Nullable; `REFERENCES shops(id) ON DELETE SET NULL` |
| `reservation_id` | `uuid` | Nullable; `REFERENCES reservations(id) ON DELETE SET NULL` |
| `payload_template_key` | `text` | `NOT NULL`; generic template identifier, no sensitive content |
| `payload_data` | `jsonb` | `NOT NULL DEFAULT '{}'`; allowlisted, generic fields only |
| `status` | `text` | `NOT NULL DEFAULT 'pending'`; `CHECK IN ('pending','processing','sent','failed','cancelled')` |
| `attempts` | `integer` | `NOT NULL DEFAULT 0`; `CHECK (attempts >= 0)` |
| `next_attempt_at` | `timestamptz` | Nullable; backoff scheduling |
| `created_at` | `timestamptz` | `NOT NULL DEFAULT now()` |
| `sent_at` | `timestamptz` | Nullable |
| `last_error` | `text` | Nullable; sanitized provider error, no token or secret |

- Server-only table. No client access. Dispatch is server-side and re-checks recipient authorization and notification preferences before sending.
- Payloads must never contain PDF contents, document names, filenames, or sensitive student/reservation details. Use generic text such as "Your reservation status changed. Open the app for details."
- Delivery is best-effort; in-app reservation status is authoritative.
- Retention: purge delivered/failed outbox rows after the prototype notification-retention period (proposed 30 days).
- Indexes: `(status, next_attempt_at)`, `(recipient_user_id, created_at DESC)`.

## 5. Authorization matrix (RLS intent)

Legend: `—` no access; `own` row owner only; `shop` active member of the row's shop; `admin` via audited RPC; `write` only through RPC/Edge.

| Table | Anonymous | Student | Shop staff | Admin | Direct writes |
|---|---|---|---|---|---|
| `profiles` | — | select own; update own via RPC (narrow) | — | via RPC | No; RPC |
| `platform_admins` | — | — | — | via RPC | No |
| `shops` | select approved safe projection (view/RPC) | select approved safe projection | select own | via RPC | No; RPC |
| `shop_members` | — | select own | select own shop (owner/manager) | via RPC | No; RPC |
| `shop_hours` | select approved | select approved | select/manage own | via RPC | No; RPC |
| `capacity_slots` | select open future approved | select open future approved | select/manage own | via RPC | No; RPC |
| `reservations` | — | select own | select own shop | via RPC | No; RPC |
| `reservation_documents` | — | select own metadata | select own shop metadata; file only in authorized states | via audited RPC | No; Edge/RPC |
| `reservation_status_history` | — | select own | select own shop | via RPC | No; trigger |
| `audit_events` | — | — | — | via audited RPC | No |
| `idempotency_keys` | — | — | — | — | No; RPC |
| `rate_limit_counters` | — | — | — | — | No; server |
| `notification_preferences` | — | select own; update via RPC | — | — | No; RPC |
| `push_subscriptions` | — | — | — | — | No; Edge/RPC |
| `notification_outbox` | — | — | — | — | No; server |

### 5.1 Helper functions

All helper functions are `SECURITY DEFINER`, owned by a least-privilege role, with `SET search_path = ''` and fully qualified object names. Execute is revoked from `PUBLIC` and granted only to the roles that need it.

| Function | Returns | Purpose |
|---|---|---|
| `is_platform_admin()` | boolean | Active `platform_admins` row for `auth.uid()` |
| `is_shop_member(shop_id)` | boolean | Active membership for `auth.uid()` |
| `has_shop_role(shop_id, roles[])` | boolean | Active membership with one of the roles |
| `is_reservation_owner(reservation_id)` | boolean | Reservation belongs to `auth.uid()` |
| `can_view_reservation(reservation_id)` | boolean | Owner or active member of the reservation's shop |
| `can_view_document(document_id)` | boolean | Owner or authorized shop member for the document's reservation; metadata only if the state does not permit file access |
| `can_access_document_file(document_id)` | boolean | Owner, or active shop member when the reservation is in `accepted`, `queued`, `printing`, or `ready_for_pickup`; admin via exceptional audited path |
| `current_actor_role()` | text | Role used for audit/history, derived server-side |

### 5.2 Storage policies

- Bucket: `reservation-documents`; **private**.
- Upload: either an authenticated client upload constrained by storage RLS to a server-allocated object path, or a server-issued signed upload token scoped to one object. In both cases the server finalizes and validates the object; a signed token is not a substitute for validation. Signed URLs are bearer capabilities: authorization happens before signing, and storage RLS covers direct client operations. Do not assume a signed URL enforces RLS.
- Download: only through an Edge Function that authorizes and audits, then issues a short-lived signed URL (default 60 seconds). No public URL. Shop staff file access is limited to the authorized reservation states; admin file access is exceptional, reasoned, time-limited, and audited.
- Object path: `reservations/{reservation_id}/{document_id}.pdf`; no user names, emails, or original filenames.
- Deletion: server job or authorized RPC only; storage policy prevents client deletion outside the workflow.

## 6. Referential integrity and invariants

1. A reservation's `student_id` must match the authenticated creator on insert.
2. A reservation's `shop_id` must match its slot's `shop_id` (composite FK).
3. A document's `uploader_id` must match the reservation owner.
4. A reservation has at most one document in the prototype.
5. Only a clean, validated document can move a reservation to `awaiting_capacity` or `ready_for_review`.
6. Only a reservation in a submittable state with sufficient capacity can become `ready_for_review`.
7. Capacity release happens at most once per reservation; terminal states cannot transition again.
8. A shop member cannot accept/reject a reservation for another shop.
9. A user cannot change their own shop role or platform admin status.
10. `reserved_workload_units` never exceeds `max_workload_units`.
11. Status history rows are append-only and created in the same transaction as the state change.
12. Audit events are append-only and contain no secrets or document contents. Exceptional admin access records a reason plus reservation/document references.
13. Once a reservation is `ready_for_review`, its document, page count, print options, workload, shop, and slot are immutable. Changes require cancellation and a new reservation; shop processing may only change status/reason fields through allowed transitions.
14. Account deletion is a controlled workflow: because `reservations.student_id` and `reservation_documents.uploader_id` use `ON DELETE RESTRICT`, the workflow must first cancel/anonymize/remove those rows and delete storage objects, then remove the auth user. `auth.users` deletion cascades to `profiles`; it must not be attempted before dependent rows are resolved. Audit/history actor references use `ON DELETE SET NULL` so security history is retained without the account identity. Notification preferences/tokens/outbox entries are removed or invalidated as part of the same workflow.
15. Foreign-key cascades delete metadata rows only. Deleting a document or reservation row never deletes the storage object automatically; the deletion workflow must remove the object first and verify it is gone.
16. Notification payloads contain only generic, allowlisted fields; no PDF contents, document names, filenames, or sensitive student/reservation details.
17. A student may have at most three drafts and one active capacity hold at a time; the RPC enforces both limits, with a partial unique index for the active hold where practical.

## 7. Query and pagination guidance

- All list endpoints use explicit server-side limits (default 20, max 50) and stable ordering (`created_at DESC, id`).
- Shop queue filters: `status`, `slot date`, `reference`; no arbitrary column sorting from the client.
- Student history filters: `status`, date range; always scoped to `auth.uid()`.
- Search on shop name/city uses parameterized queries or PostgREST filters with allowlisted columns; no raw SQL from the client.
- Count queries are bounded; expensive admin queries require pagination and an audit event.
- Avoid exposing sequential IDs in public URLs; reservations use opaque UUID plus a short reference for human use.

## 8. Migration and seed strategy

- Migrations are ordered, reviewed SQL files in `supabase/migrations/`.
- RLS is enabled in the same migration that creates each table; no table is left unprotected between migrations.
- Seed data is synthetic: demo shops, demo staff accounts, demo students, and sample PDFs created for testing.
- Baseline migration includes: extensions, tables, constraints, indexes, helper functions, RLS policies, storage bucket, and seed guards.
- Destructive changes require explicit approval and a rollback/backup plan. The free tier has no automatic backups; export before any destructive migration.
- Schema changes that affect capacity, workload, or status transitions require updated tests and documentation.

## 9. Open data-model decisions

See `docs/ASSUMPTIONS_AND_DECISIONS.md` for the full list. Key open items:

- Scanner/validation approach and provider selection (or explicit synthetic-only mode).
- FCM terms, browser support, quotas, and data-processing review; Phase 8B approval.
- Whether cancellation after `accepted` should affect a reputation/abuse score.
- Whether to store coarse contact details on `shops` or keep them in a separate private table.
- Whether to add `document_access_events` separate from `audit_events` or keep exceptional access in the audit log.
- Exact notification-retention period; proposed 30 days for outbox rows.
- Whether account deletion should anonymize or delete audit actor references beyond the current `ON DELETE SET NULL` behavior.
- Accessibility audit scope and timing.
