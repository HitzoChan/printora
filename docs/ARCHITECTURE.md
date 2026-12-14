# Architecture

- **Status:** Phase 0 review incorporated — awaiting final Phase 0 approval
- **Date:** 2026-12-09 (updated after user review)
- **Scope:** Secure, presentation-ready prototype. No production-readiness claim.

## 1. Purpose and scope

Printora is a multi-shop document-printing reservation platform. Students upload a document, choose print options, and reserve print capacity at a participating shop. Shops manage capacity and process their own queues. A platform administrator handles shop approval and abuse/security operations.

### In scope for the prototype

- Student sign-in and controlled account provisioning (open registration disabled initially), shop discovery, PDF upload, reservation, status tracking, cancellation within policy, and history.
- Shop profile, operating hours, capacity slots, intake pause, accept/reject, queue and job-state updates.
- Platform administration limited to shop approval/suspension, account restriction, and audited review of security events.
- Private document storage with short-lived authorized access.
- Server-authoritative reservation lifecycle and capacity enforcement.
- Audit events for sensitive actions.
- Optional browser push notifications via FCM in a separately approved later phase; in-app status remains authoritative.

### Explicitly out of scope unless a later phase is approved

- Payments, refunds, pricing, or financial ledgers.
- Real student documents or sensitive personal data.
- Native mobile applications.
- Printer hardware integration, driver control, or automatic spooling.
- Public APIs for third parties.
- Production SLA, guaranteed uptime, backups, or 24/7 support.
- Email and SMS notifications (out of scope). Browser push via FCM is proposed for a later approved phase.
- Multi-region deployment, analytics profiling, or advertising.
- Real shop onboarding and commercial operation.

## 2. Roles

| Role | Primary capabilities | Hard boundaries |
|---|---|---|
| Anonymous visitor | View approved shop directory and public shop details; sign in/register | No reservation, document, capacity, or account data |
| Student | Manage own profile; browse shops; create draft reservations; upload one PDF per reservation; submit, track, cancel within policy; view own history | Cannot read another student's data; cannot set statuses, workload, shop assignment, or capacity |
| Shop owner | Everything a manager can do, plus manage shop membership and shop-level settings | Scoped to owned shop(s); cannot access other shops or platform administration |
| Shop manager | Manage shop profile, hours, capacity, intake pause; review and process reservations assigned to the shop | Cannot manage platform accounts; cannot grant themselves platform roles |
| Shop staff | View assigned shop queue; accept/reject and update job states as permitted by shop policy | Scoped to shop; no implicit trust; all actions remain server-authorized, state-validated, and audited |
| Platform administrator | Approve/suspend shops; restrict abusive accounts; review audited security events | No routine document browsing; exceptional access only with reason, authorization, time limit, and audit; no unrestricted superuser UI |
| Service/automation | Perform tightly scoped server tasks (scan finalization, expiry, cleanup) | Uses server-only credentials; never exposed to the browser |

Role claims in a JWT are treated as a cache of identity, not as authorization. Authorization is re-derived from database membership and admin tables on the server.

## 3. Core workflows

### 3.1 Student reservation workflow

1. Student signs in and browses approved shops.
2. Student selects a shop, slot, and print options.
3. Student creates a `draft` reservation.
4. Student requests an upload intent and uploads one PDF directly to a private bucket.
5. Server finalizes the upload: validates size, detected type, structure, page count, and scan state.
6. Server attempts to reserve capacity atomically and moves the reservation to `ready_for_review`; if capacity is unavailable, it moves to `awaiting_capacity`.
7. Shop reviews the reservation and either accepts or rejects it.
8. Accepted work moves through the shop queue (`queued` → `printing` → `ready_for_pickup` → `completed`).
9. Student can cancel before printing, within policy; the server releases capacity exactly once.
10. Student can view status history and, while retained, their own document.

### 3.2 Shop workflow

1. Shop owner/staff signs in.
2. Staff sees only reservations for shops where they have an active membership.
3. Staff reviews `ready_for_review` reservations within the capacity hold window.
4. Staff accepts or rejects with a reason.
5. Staff moves accepted work through the permitted states.
6. Staff can pause intake or adjust capacity for future slots.
7. Staff may see reservation metadata before acceptance, but may request a short-lived signed URL for the document only when the reservation is in `accepted`, `queued`, `printing`, or `ready_for_pickup`, is assigned to their shop, and the workflow requires it. Access is server-authorized and audited.

### 3.3 Administrator workflow

1. Administrator signs in with MFA.
2. Administrator reviews pending/suspended shops and abuse/security events.
3. Administrator approves or suspends a shop, or restricts an account, with a reason.
4. Every sensitive action produces an audit event with actor, action, target, reservation/document reference where applicable, time, outcome, and reason.
5. Routine document browsing is prohibited. Exceptional access requires a stated reason, explicit authorization, a limited duration, and an audit event.

## 4. Reservation lifecycle

### 4.1 States

| State | Meaning | Capacity held? | Terminal? |
|---|---|---|---|
| `draft` | Reservation exists; upload not started or not finalized | No | No |
| `uploading` | Upload intent issued; object may be in flight | No | No |
| `pending_scan` | Upload finalized; validation/scan in progress | No | No |
| `awaiting_capacity` | Document validated; no capacity available for the selected slot | No | No |
| `ready_for_review` | Capacity reserved; shop review pending | Yes | No |
| `accepted` | Shop accepted the job | Yes | No |
| `rejected` | Shop rejected the job | Released | Yes |
| `queued` | Accepted job placed in the shop queue | Yes | No |
| `printing` | Job is being printed | Yes | No |
| `ready_for_pickup` | Print output is ready | Yes | No |
| `completed` | Student picked up / job closed | Yes, until slot end | Yes |
| `cancelled` | Student or shop cancelled within policy | Released | Yes |
| `expired` | Capacity hold or reservation expired | Released | Yes |
| `failed` | Validation, scan, capacity, or processing failure | Released | Yes |

`awaiting_capacity` is an additional state approved in the Phase 0 review. It is retryable and exists so a cleanly validated document is not lost when the selected slot is full. The README permits other states.

### 4.2 Permitted transitions

All transitions are enforced server-side in a single transactional RPC or trigger. Clients request an action; they never write a status directly.

| From | To | Actor | Notes |
|---|---|---|---|
| `draft` | `uploading` | Student (owner) | Creates upload intent; no capacity |
| `draft` | `cancelled` / `expired` | Student / system | Cleanup |
| `uploading` | `pending_scan` | System | Upload finalized; object exists |
| `uploading` | `failed` | System | Upload/validation failure |
| `pending_scan` | `awaiting_capacity` | System | Scan clean; no capacity |
| `pending_scan` | `ready_for_review` | System | Scan clean; capacity reserved atomically |
| `pending_scan` | `failed` | System | Scan infected, scan failed, or invalid PDF |
| `awaiting_capacity` | `ready_for_review` | Student/system | Retry submission; capacity reserved |
| `awaiting_capacity` | `cancelled` / `expired` | Student / system | Cleanup |
| `ready_for_review` | `accepted` | Shop staff | Within hold window; audit |
| `ready_for_review` | `rejected` | Shop staff | Reason required; releases capacity |
| `ready_for_review` | `cancelled` | Student / shop / system | Releases capacity |
| `ready_for_review` | `expired` | System | Hold TTL elapsed; releases capacity |
| `accepted` | `queued` | Shop staff | Enters queue |
| `accepted` | `cancelled` | Student / shop / admin | Policy-dependent; releases capacity |
| `queued` | `printing` | Shop staff | Cannot cancel once printing starts |
| `queued` | `cancelled` | Student / shop / admin | Policy-dependent; releases capacity |
| `printing` | `ready_for_pickup` | Shop staff | Print completed |
| `printing` | `failed` | Shop staff / system | Printer/processing failure; releases capacity |
| `ready_for_pickup` | `completed` | Shop staff | Closes job |
| `completed` | — | — | Terminal |
| `rejected` | — | — | Terminal |
| `cancelled` | — | — | Terminal |
| `expired` | — | — | Terminal |
| `failed` | — | — | Terminal |

Every transition writes `reservation_status_history` in the same transaction. Capacity release is idempotent: a reservation can release its hold at most once, enforced by the state transition and a database constraint/guard.

### 4.3 Cancellation policy (provisional)

- Student may cancel in `draft`, `uploading`, `pending_scan`, `awaiting_capacity`, `ready_for_review`, `accepted`, or `queued`.
- Student may not cancel in `printing`, `ready_for_pickup`, or `completed`; these require shop/admin handling.
- A shop may cancel with a reason before `ready_for_pickup`.
- Cancellation after `accepted` may be recorded as an abuse signal but does not incur a payment obligation in the prototype.

## 5. Print options and workload model

### 5.1 Prototype limits (provisional)

- One PDF per reservation.
- Maximum upload size: 10 MB (below Supabase Free's 50 MB per-file cap, to conserve the 1 GB storage quota).
- Maximum pages: 100 per document.
- Copies: 1–5.
- Paper size: A4 or Letter.
- Color mode: monochrome or color.
- Sides: simplex only initially. Duplex is out of scope.
- No payments; no price calculation.

### 5.2 Workload calculation

The server extracts the page count from the validated PDF and computes:

```text
workload_units = ceil(page_count × copies × (color_mode = 'color' ? color_multiplier : 1))
```

The workload unit is **one monochrome printed side** (A4 or Letter). The default color multiplier is **2.00**, configurable per shop in the range **1.00–5.00**. The multiplier used is snapshotted on the reservation for audit. Duplex is out of scope initially and does not affect this calculation. Paper size does not change units in the prototype.

The client may display an estimate, but the server recomputes the workload from stored, validated values. Any client-supplied page count, workload, price, shop ID, slot ID, or status is ignored or rejected.

### 5.3 Capacity unit

A capacity unit is one monochrome printed-side equivalent, not a duration. One monochrome side equals 1 unit; a color side equals the shop's configured multiplier (default 2.00). A shop slot has a maximum number of units it can accept.

## 6. Capacity model

### 6.1 Shop hours and slots

- Each shop has weekly operating hours in its configured timezone (default `Asia/Manila`).
- `capacity_slots` are generated from hours for a rolling horizon (for example, 14 days).
- Each slot has a start/end time, a maximum workload, a reserved workload, and an intake status (`open`, `paused`, `closed`).
- Slots are per shop. A reservation's slot must belong to the same shop; this is enforced by a composite foreign key and the reservation RPC.

### 6.2 Hold and commit

- A reservation holds capacity only when it becomes `ready_for_review`.
- The hold TTL is 15 minutes by default. A reliable server-side cleanup (for example `pg_cron`, a scheduled Edge Function, or an approved scheduled job) releases expired holds idempotently; the client is never responsible for release.
- Shop acceptance keeps the same hold; it does not add a second allocation.
- Rejection, cancellation, expiry, and failure release capacity exactly once.
- `accepted`, `queued`, `printing`, and `ready_for_pickup` keep capacity. `draft`, `uploading`, `pending_scan`, and `awaiting_capacity` hold no capacity.
- `completed` work keeps its units counted for the slot until the slot ends; this prevents overbooking inside the active window.
- Expiry release is monitored and tested for duplicate-release and missed-release cases.
- A student may have at most **three drafts** and **one active capacity hold** at a time; the limits are enforced server-side.
- A shop can pause intake at shop level or slot level. Paused/closed slots cannot be booked or submitted.
- UI availability is informational only. The reservation RPC rechecks shop approval, intake status, slot time, capacity, document validity, and quota under a row lock.

### 6.3 Oversubscription protection

The capacity allocation function must:

1. Lock the target slot row (`SELECT ... FOR UPDATE`) or use a single conditional `UPDATE` with a capacity predicate.
2. Re-read shop and slot state inside the transaction.
3. Verify the document is clean and the reservation is in a submittable state.
4. Compute workload server-side.
5. Increment `reserved_workload_units` only if `reserved + delta <= max`.
6. Insert/update the reservation and status history atomically.
7. Return a typed result (`ok`, `slot_full`, `slot_closed`, `invalid_state`, `invalid_document`, `quota_exceeded`).

If any check fails, no capacity is consumed.

## 7. System architecture

### 7.1 Context diagram

```mermaid
flowchart LR
    Student[Student browser]
    Shop[Shop staff browser]
    Admin[Administrator browser]
    SPA[React SPA<br/>Cloudflare Pages]
    Auth[Supabase Auth]
    API[PostgREST<br/>RLS-enforced]
    RPC[SQL RPC functions]
    Edge[Supabase Edge Functions]
    DB[(PostgreSQL)]
    Storage[(Private object storage)]
    Scanner[Malware/PDF scanner<br/>optional]
    FCM[Firebase Cloud Messaging<br/>proposed Phase 8B]
    SW[Service worker<br/>browser]
    CI[GitHub Actions]

    Student --> SPA
    Shop --> SPA
    Admin --> SPA
    SPA --> Auth
    SPA --> API
    SPA --> Edge
    SPA -->|signed upload / short-lived download| Storage
    API --> DB
    RPC --> DB
    Edge --> RPC
    Edge --> Storage
    Edge --> Scanner
    Edge -->|server-side send| FCM
    FCM -->|push delivery| SW
    DB --> Storage
    CI --> SPA
```

### 7.2 Components

| Component | Responsibility | Trust level |
|---|---|---|
| React SPA | UI, routing, client-side validation, session handling | Untrusted |
| Supabase Auth | Identity, email verification, password reset, MFA for privileged users | Trusted provider, verify configuration |
| PostgREST + RLS | Scoped reads/writes for ordinary data | Trusted boundary, policies must be tested |
| SQL RPC functions | Transactional reservation, capacity, membership, and admin operations | Trusted server code; least privilege |
| Supabase Edge Functions | Upload finalization, scan orchestration, signed download, external calls | Trusted server code; secrets server-only |
| PostgreSQL | Source of truth for identities, membership, capacity, reservations, audit | Trusted |
| Private storage bucket | Document objects; no public access | Trusted storage, access via short-lived URLs |
| Optional scanner | Malware/PDF validation | Untrusted output; fail closed |
| Notification dispatcher | Server-side outbox processing and FCM send; token cleanup | Trusted server code; credentials server-only; proposed Phase 8B |
| Firebase Cloud Messaging | Browser push delivery | External processor; best-effort; terms/privacy review required |
| Service worker | Receives push and displays a generic notification; opens the app | Untrusted browser context; no sensitive payload |
| Cloudflare Pages | Static hosting of the built SPA | Untrusted delivery, HTTPS required |
| GitHub Actions | Lint, test, build, secret/dependency checks | Trusted CI with least-privilege secrets |

### 7.3 Why not a custom API server

The prototype has no separate Node/Python server. Supabase provides authentication, database access, and storage. Transactional operations live in reviewed SQL functions because they need database locks and atomicity. File-related operations and external calls live in Edge Functions. This keeps the free-tier surface small, but it raises the importance of RLS and function review. If a future phase needs complex server logic, a dedicated API can be added without changing the trust model.

## 8. Data flows

### 8.1 Document upload and scan

```mermaid
sequenceDiagram
    participant S as Student SPA
    participant E as Edge Function
    participant DB as PostgreSQL
    participant ST as Private Storage
    participant SC as Scanner

    S->>E: Request upload intent (reservation_id, filename, size)
    E->>DB: Verify owner, state=draft, quota
    E->>DB: Create reservation_documents row (pending_upload)
    E-->>S: Short-lived upload token + opaque object key
    S->>ST: Upload PDF to private bucket
    S->>E: Finalize upload
    E->>ST: Read object metadata / limited bytes
    E->>E: Validate size, magic bytes, PDF structure, page count
    E->>SC: Submit object for scanning (if configured)
    alt clean
        SC-->>E: clean
        E->>DB: Mark document clean; attempt capacity; -> ready_for_review or awaiting_capacity
    else infected/failed
        SC-->>E: infected/failed
        E->>DB: Mark document failed, reservation -> failed
        E->>ST: Quarantine/delete object per policy
    end
```

If no scanner is configured, the prototype must not claim files are malware-safe. Uploads remain disabled by default or limited to controlled synthetic test PDFs with structural validation, and the UI/API must state the limitation. Public uploads remain disabled until Phase 6 acceptance. If validation is unavailable or fails, the file is quarantined or rejected (fail closed).

### 8.2 Reservation submission

```mermaid
sequenceDiagram
    participant S as Student SPA
    participant R as SQL RPC
    participant DB as PostgreSQL

    S->>R: submit_reservation(reservation_id, slot_id, idempotency_key)
    R->>DB: Authenticate auth.uid(); load reservation and document
    R->>DB: Verify owner, state, clean document, approved shop, open slot
    R->>DB: Lock slot row and check remaining capacity
    R->>DB: Compute workload server-side
    R->>DB: Reserve capacity + set ready_for_review + history + idempotency record
    R-->>S: reservation state / typed error
```

### 8.3 Authorized document access

```mermaid
sequenceDiagram
    participant U as Student or shop staff
    participant E as Edge Function
    participant DB as PostgreSQL
    participant ST as Private Storage

    U->>E: Request document access (document_id, reason?)
    E->>DB: Verify identity, ownership or active shop membership, reservation assignment, workflow state
    E->>DB: Write audit event (actor, action, target, outcome)
    E->>ST: Create signed URL (short TTL, single object)
    E-->>U: Signed URL
    U->>ST: Download before expiry
```

No permanent public URL is created. Signed URLs are not logged or stored. A signed URL is a bearer capability scoped to one object and a short TTL; authorization is enforced before signing, not by the URL itself. Storage RLS applies to direct client operations; do not treat a signed URL as an RLS-enforced download.

### 8.4 Optional browser push notifications (proposed Phase 8B)

```mermaid
sequenceDiagram
    participant C as Client (opt-in)
    participant E as Edge Function
    participant DB as PostgreSQL
    participant F as Firebase Cloud Messaging
    participant SW as Service worker

    C->>E: Register push token (authenticated)
    E->>DB: Associate token with user; store server-side
    Note over DB: Reservation event creates a notification outbox record
    E->>DB: Read pending outbox events (server job)
    E->>DB: Re-check recipient authorization and preferences
    E->>F: Send generic notification (server credentials)
    F-->>SW: Browser push delivery (best-effort)
    SW-->>C: Show generic notification / open app
```

- Push is optional and permission-based; in-app reservation status is authoritative.
- Payloads contain generic text only: no PDF contents, filenames, document names, or sensitive student/reservation details.
- Tokens are stored server-side, associated with authenticated users, refreshed, and cleaned up when invalid.
- FCM service-account credentials live only in server-side secret storage.
- Notification dispatch is rate-limited and audit-relevant events are recorded server-side.

## 9. Technology stack

| Layer | Choice | Notes |
|---|---|---|
| Language | JavaScript (ES modules) + JSX | README requires JSX; the TypeScript contradiction is resolved in favor of JavaScript. See `docs/ASSUMPTIONS_AND_DECISIONS.md`. |
| UI | React + Vite | Current stable versions pinned at Phase 1 after review. |
| Styling | Tailwind CSS or an equivalent consistent system | Decide in Phase 1; accessible patterns required. |
| Routing | React Router | Route-level code splitting where useful. |
| Server state | Supabase JS client + a small query layer | Keep Supabase access in `src/lib`/services; no privileged keys. |
| Forms/validation | Lightweight schema validation (for example Zod) | Validate on client for UX; always revalidate on server. |
| Backend | Supabase PostgreSQL, Auth, Storage, Edge Functions | Free tier, prototype use only. |
| Database security | RLS deny-by-default + security-definer RPCs | Policies and functions tested directly. |
| Push notifications | Firebase Cloud Messaging (FCM) + service worker | Proposed Phase 8B; optional, server-side send only; verify terms/quotas and data processing before implementation. |
| Testing | Vitest, React Testing Library, Playwright, SQL/RLS tests | Unit, integration, E2E, security. |
| CI | GitHub Actions | Lint, format check, tests, build, secret scan, dependency audit. |
| Hosting | Cloudflare Pages (tentative candidate) | Static SPA; free static requests. Verify terms before deployment; not permanently finalized. |
| Source control | GitHub private repository | No secrets committed. |

### 9.1 Hosting decision

- **Cloudflare Pages Free** is the tentative prototype host: static asset requests are free and unlimited, 500 builds/month, 100,000 Functions requests/day if Functions are used, and no non-commercial clause was found in the reviewed Pages/Workers docs. This is not permanently finalized.
- **Vercel Hobby** is not the default because its terms restrict use to personal, non-commercial projects. It may be used only if the project is confirmed non-commercial or the user chooses Vercel Pro.
- **Supabase Free** constraints (verified 2026-12-09): 500 MB database, 1 GB file storage, 50 MB maximum file upload, 5 GB egress, 50,000 MAU, 500,000 Edge Function invocations/month, no automatic backups, 1-day log retention, and projects pause after 7 days of low activity. See `docs/ASSUMPTIONS_AND_DECISIONS.md`.

## 10. Target repository structure

```text
printora/
├── README.md
├── SECURITY.md
├── docs/
│   ├── ARCHITECTURE.md
│   ├── DATA_MODEL.md
│   ├── THREAT_MODEL.md
│   ├── SECURITY_CONTROLS.md
│   ├── PRIVACY_AND_RETENTION.md
│   ├── IMPLEMENTATION_PLAN.md
│   ├── ASSUMPTIONS_AND_DECISIONS.md
│   ├── PHASE_LOG.md
│   └── decisions/
│       ├── 0001-stack.md
│       ├── 0002-authorization-model.md
│       ├── 0003-document-handling.md
│       └── 0004-capacity-and-holds.md
├── src/
│   ├── app/
│   ├── components/
│   ├── features/
│   │   ├── auth/
│   │   ├── student/
│   │   ├── shops/
│   │   ├── reservations/
│   │   ├── documents/
│   │   ├── notifications/
│   │   └── admin/
│   ├── lib/
│   ├── hooks/
│   ├── types/
│   └── styles/
├── supabase/
│   ├── migrations/
│   ├── functions/
│   └── tests/
├── tests/
│   ├── unit/
│   ├── integration/
│   ├── e2e/
│   └── security/
├── public/
└── .env.example
```

Phase 0 creates only documentation. Application directories are created in later approved phases.

## 11. Deployment topology

- **Staging/demo:** static SPA on Cloudflare Pages; one Supabase project for database/auth/storage; secrets only in GitHub Actions and Supabase function secrets.
- **Local:** Vite dev server + Supabase CLI local stack; synthetic seed data.
- **Environments:** the prototype uses one Supabase project (A04). Local development uses the Supabase CLI local stack. Do not create additional remote projects without approval; no production environment exists in the prototype.
- **Secrets:** never in the SPA bundle, `VITE_*` variables, browser storage, logs, or Git. Only the Supabase URL and anon key may be public; they are not authorization. FCM service-account credentials and sending secrets are server-only.
- **Registration:** open registration is disabled initially (A22); demo accounts are seeded/provisioned through an approved controlled process.
- **Reset:** demo data can be reseeded and synthetic files purged, but destructive resets are restricted to authorized development/demo operations and recorded.

## 12. Non-goals and architectural constraints

- No client-authoritative status, role, workload, capacity, page count, or shop assignment.
- No implicit trust in shop staff; every privileged action is server-authorized, state-validated, and audited.
- No routine platform-administrator document browsing; exceptional access is justified, authorized, time-limited, and audited.
- No public document bucket.
- No service-role key or FCM service-account credential in browser code.
- No sensitive data in push notification payloads.
- No "authenticated users can read all rows" policies.
- No custom cryptography.
- No promise of malware safety without a reviewed scanner.
- No promise of backup/recovery on the free tier; export before demos.
- No production claims. This is a prototype with documented residual risk.
