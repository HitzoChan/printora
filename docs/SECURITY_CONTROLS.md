# Security Controls

- **Status:** Phase 0 review incorporated — awaiting final Phase 0 approval
- **Date:** 2026-12-09 (updated after user review)
- **Related:** `docs/THREAT_MODEL.md`, `docs/DATA_MODEL.md`, `docs/ARCHITECTURE.md`
- **Rule:** A control is not considered implemented until it is verified by a test, configuration check, or reviewed manual procedure. UI hiding is not authorization.

## 1. Control principles

1. **Deny by default.** No access unless an explicit policy or server check allows it.
2. **Server-authoritative.** Identity, role, membership, workload, page count, capacity, ownership, and status are derived or verified server-side.
3. **Least privilege.** Separate roles for `anon`, `authenticated`, service tasks, and administrators. No broad `authenticated` read-all policies.
4. **Defense in depth.** RLS + RPC validation + storage policy + Edge authorization + UI restrictions. Any one layer may fail; the others must still deny.
5. **Fail closed.** Scan failure, authorization ambiguity, invalid state, or missing configuration denies access rather than allowing it.
6. **No secrets in the browser.** Only the Supabase URL and anon key are public. The service-role key never leaves the server/CI secret store.
7. **Auditable.** Sensitive actions produce append-only events without secrets or document contents.
8. **Test the boundary.** Authorization tests exercise the database/API directly, not just the UI.

## 2. Role and permission matrix

### 2.1 Application actions

| Action | Anonymous | Student (own) | Shop staff (own shop) | Admin | Enforcement |
|---|---|---|---|---|---|
| View approved shop directory | Allow (safe fields) | Allow | Allow | Allow | Public view + RLS |
| View private shop contact details | Deny | Deny | Allow | Allow | View/RLS |
| Create reservation | Deny | Allow | Deny | Deny | RPC |
| Upload document | Deny | Allow (own draft) | Deny | Deny | Edge + storage policy |
| Read own reservation/document | Deny | Allow | — | — | RLS |
| Read shop's reservations/documents | Deny | Deny | Allow metadata; document file only in `accepted`, `queued`, `printing`, or `ready_for_pickup` | Exceptional, reasoned, time-limited, audited | RLS/RPC |
| Accept/reject reservation | Deny | Deny | Allow | Deny | RPC |
| Change reservation status | Deny | Only cancel via RPC | Only allowed transitions | Only audited admin actions | RPC/state machine |
| Manage shop hours/capacity | Deny | Deny | Owner/manager (staff if granted) | Deny | RPC |
| Pause shop intake | Deny | Deny | Owner/manager | Deny | RPC |
| Manage shop membership | Deny | Deny | Owner (manager if granted) | Deny | RPC |
| Approve/suspend shop | Deny | Deny | Deny | Allow, audited | Admin RPC |
| Restrict/suspend account | Deny | Deny | Deny | Allow, audited | Admin RPC |
| Read audit events | Deny | Deny | Deny | Allow, audited | Admin RPC |
| Access another shop's document | Deny | Deny | Deny | Exceptional, reasoned, time-limited, audited | Edge + RPC |
| Change platform admin grant | Deny | Deny | Deny | Bootstrap/manual only | DB/migration |
| Register/manage own push subscription | Deny | Own, opt-in | Own, opt-in | Own, opt-in | Authenticated Edge/RPC |

### 2.2 Data access rules

- A student may read only rows where `student_id = auth.uid()` (reservations) or the document's reservation belongs to them.
- A shop member may read only rows where the row's `shop_id` is in their active memberships.
- Admin reads are not a blanket RLS bypass exposed to the client; they go through audited RPCs with pagination and purpose.
- A suspended account is denied mutating actions even if its JWT is still valid. The RPC checks `profiles.account_status`.
- A revoked membership is denied immediately because authorization queries the membership table, not a cached JWT role.
- Deleted/expired reservations remain readable by their owner for the retention window unless account deletion removes them.

## 3. Authentication and session controls

| ID | Control | Requirement | Verification |
|---|---|---|---|
| AC-01 | Mature auth provider | Supabase Auth; no custom password storage | Configuration review |
| AC-02 | Email verification | Required before upload/reservation; demo accounts pre-verified | E2E + config |
| AC-03 | Password policy | Minimum length and breached-password protection where available | Auth config |
| AC-04 | Password reset | Short-lived, single-use tokens; no account enumeration | Auth config + manual test |
| AC-05 | MFA for privileged roles | Required for platform admins and shop owners where supported; recommended for shop managers/staff | Auth config + policy |
| AC-06 | Session lifetime | Reasonable access/refresh lifetime; sign-out invalidates refresh token | Auth config |
| AC-07 | Session storage | Avoid unnecessary persistence; document XSS risk; consider HttpOnly cookie + CSRF in hardening | Code review |
| AC-08 | Rate limiting | Login, reset, signup, upload intent, reservation submission, push registration | Edge + provider |
| AC-09 | Account suspension | Server-side check on sensitive actions; session revocation where supported | Integration test |
| AC-10 | No role trust from JWT | Authorization queries DB tables | RLS/RPC test |
| AC-11 | Admin re-authentication | Sensitive admin actions require recent/MFA session | Edge test |
| AC-12 | Generic auth errors | Do not reveal whether an email exists | Manual test |
| AC-13 | Session assurance check | Privileged RPCs/Edge checks verify the session assurance level where the provider exposes it; otherwise document the compensating control | Integration test |

## 4. Authorization controls

| ID | Control | Requirement | Verification |
|---|---|---|---|
| AZ-01 | RLS enabled | Every exposed table has RLS enabled in the same migration | Schema test |
| AZ-02 | Deny-by-default | No permissive policy without an explicit allow; no `USING (true)` on sensitive tables | Policy review |
| AZ-03 | Ownership checks | Student rows scoped to `auth.uid()` | Two-user tests |
| AZ-04 | Shop tenancy checks | Shop rows scoped to active `shop_members` | Two-shop tests |
| AZ-05 | Admin separation | Admin grant in `platform_admins`, not `profiles` | Schema + RPC test |
| AZ-06 | RPC-only mutations | Direct insert/update/delete revoked for reservations, capacity, membership, status history | Privilege test |
| AZ-07 | State machine | Allowed transitions enforced server-side; invalid transitions fail atomically | Transition tests |
| AZ-08 | Composite FK | Reservation slot belongs to the same shop | Constraint test |
| AZ-09 | Capacity revalidation | Shop, slot, intake, capacity, document, quota rechecked under lock | Concurrency tests |
| AZ-10 | Idempotency | Duplicate submissions return the original result; conflicting hash returns conflict | Retry tests |
| AZ-11 | Account status | Suspended/deleted accounts denied sensitive actions | Integration test |
| AZ-12 | Admin audit | Admin reads/writes require reason where exceptional and produce audit events | Admin tests |
| AZ-13 | Storage authorization | Private bucket; signed access only after server authorization | Storage tests |
| AZ-14 | Helper function safety | `SECURITY DEFINER`, pinned `search_path`, least privilege, no dynamic SQL | Function review |
| AZ-15 | View safety | Views use `security_invoker` or are not exposed; no RLS bypass views | Schema test |
| AZ-16 | State-gated document access | Shop file access allowed only in authorized reservation states; metadata exposure is separate | State-matrix tests |

## 5. Input validation controls

| ID | Control | Requirement |
|---|---|---|
| IV-01 | Server validation | Every RPC/Edge input validated for type, length, range, and format; client validation is UX only |
| IV-02 | Allowlists | Statuses, roles, paper sizes, color modes, sort columns, and actions use allowlists |
| IV-03 | Identifier validation | UUID format; ownership/membership checked after parsing |
| IV-04 | Filename handling | Original filename sanitized for display only; not displayed by default; never used in a path; length capped; no HTML |
| IV-05 | Numeric bounds | Pages 1–100; copies 1–5; size ≤ 10 MB; color multiplier 1.00–5.00; workload positive and capped at 2500 |
| IV-06 | Text rendering | React escapes by default; no `dangerouslySetInnerHTML` for user content |
| IV-07 | Query parameterization | No string-concatenated SQL; RPC parameters bound; dynamic SQL prohibited |
| IV-08 | Pagination | Default 20, max 50; stable ordering; bounded filters |
| IV-09 | Error handling | Generic client errors; detailed logs server-side; no stack traces or secrets |
| IV-10 | JSON metadata | Allowlisted keys; size cap; no nested arbitrary payloads in audit/history |

## 6. Upload and document controls

| ID | Control | Requirement | Verification |
|---|---|---|---|
| UP-01 | PDF-only allowlist | Extension + declared MIME + magic bytes + structure; reject mismatches | Upload tests |
| UP-02 | Size limit | 10 MB per file; enforce at Edge and storage policy | Boundary tests |
| UP-03 | Page limit | 1–100 pages; extracted server-side; reject encrypted/unsupported PDFs | Parser tests |
| UP-04 | Opaque object key | Generated server-side; no user path segments; UUID-based | Storage test |
| UP-05 | Private bucket | No public access; no `getPublicUrl`; bucket policy reviewed | Config test |
| UP-06 | Quarantine | New object unavailable until validation/scan clean | Workflow test |
| UP-07 | Malware scanning | Configured scanner before normal uploads; fail closed on error | Scanner integration |
| UP-08 | Demo fallback | If no scanner: synthetic PDFs only; structural validation; UI/API discloses "not malware-scanned" | Manual review |
| UP-09 | Per-user quota | Max 3 active drafts, 1 active capacity hold, and bounded total bytes; cleanup abandoned drafts | Quota tests |
| UP-10 | Signed upload | Short-lived, single-use intent after ownership/state check | Upload tests |
| UP-11 | Signed download | 60-second TTL; authorized per request; no permanent URL | Download tests |
| UP-12 | No logging | No contents, signed URLs, upload tokens, or sensitive filenames in logs | Log review |
| UP-13 | Retention | `retention_delete_after`; purge job; deletion verification; quarantine deletion | Job tests |
| UP-14 | Revocation | Membership removal/account suspension blocks new signed URLs; existing URLs expire quickly | Integration test |
| UP-15 | Bulk download prevention | No list/bulk endpoint for documents; one object per authorized request |
| UP-16 | Pre-acceptance restriction | Shop staff may see metadata but not the file until `accepted`, `queued`, `printing`, or `ready_for_pickup` |
| UP-17 | No malware-free claim | UI/API must not claim files are malware-free unless a reviewed scanner supports the claim |
| UP-18 | Deletion order | Remove and verify the storage object before deleting metadata; never rely on FK cascade for objects | API review |

## 7. API and database controls

| ID | Control | Requirement |
|---|---|---|
| DB-01 | Least-privilege roles | `anon` and `authenticated` have only required grants; service role server-only |
| DB-02 | RLS tests | SQL tests run as different users and assert allow/deny |
| DB-03 | Function security | `SECURITY DEFINER` reviewed; `search_path = ''`; `EXECUTE` revoked from `PUBLIC` |
| DB-04 | No dynamic SQL | No `EXECUTE format(...)` with user input; no unsafe `SECURITY DEFINER` helpers |
| DB-05 | Constraints | FKs, checks, unique indexes, and composite FKs enforce invariants |
| DB-06 | Transactions | Multi-row state/capacity/history changes are atomic |
| DB-07 | Row locking | Capacity allocation uses `FOR UPDATE` or conditional update |
| DB-08 | Idempotency | Reservation submit and capacity release are deduplicated |
| DB-09 | Audit writes | Sensitive actions write audit events in the same transaction where possible |
| DB-10 | Error codes | Typed, stable error codes; no internal schema disclosure |
| DB-11 | Enumeration resistance | Opaque IDs; no sequential public IDs; generic not-found behavior |
| DB-12 | CORS | Explicit allowed origins; no wildcard with credentials |
| DB-13 | Connection limits | Use pooler where appropriate; avoid exhausting free-tier connections |
| DB-14 | Migrations | Reviewed, ordered, non-destructive by default; destructive changes require explicit approval, export/backup consideration, and rollback plan |
| DB-15 | Backups | Free tier has none; export before demos/migrations; document recovery limits |
| DB-16 | Capacity expiry | Server-side scheduled cleanup releases expired holds idempotently; monitored and manually recoverable |

## 8. Logging, monitoring, and audit controls

| ID | Control | Requirement |
|---|---|---|
| LG-01 | Audit events | Actor, role, action, target, reservation/document reference, time, outcome, request ID, reason where exceptional; no secrets/content |
| LG-02 | Append-only | No client update/delete; restricted reasoned admin read |
| LG-03 | Redaction | Allowlist metadata; no signed URLs, tokens, passwords, filenames, document text |
| LG-04 | IP handling | Salted/truncated hash only; no raw IP in app logs |
| LG-05 | Security events | Auth failures, denied access, rate limits, scan failures, capacity anomalies, admin actions |
| LG-06 | Retention | Audit table retention defined (provisional 180 days); provider logs 1 day on free tier |
| LG-07 | Alerting | Manual review for prototype; document thresholds for abuse/quota |
| LG-08 | Incident response | Documented steps: contain, rotate secrets, assess, notify, recover, review |
| LG-09 | Log access | Least privilege; admin log reads are audited |
| LG-10 | No sensitive analytics | No third-party analytics that capture document metadata or PII |

## 9. Frontend controls

| ID | Control | Requirement |
|---|---|---|
| FE-01 | No privileged keys | Only `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY`; never service role |
| FE-02 | Safe rendering | React escaping; no raw HTML for user content; validate URLs |
| FE-03 | Auth guards | Route guards for UX, backed by server authorization |
| FE-04 | Error UX | Generic errors; no stack traces or internal IDs beyond safe references |
| FE-05 | File input | `accept="application/pdf"`; client size check; server remains authoritative |
| FE-06 | Download UX | Fetch signed URL on demand; do not persist URLs; no referrer leakage |
| FE-07 | Session handling | Clear session on sign-out; avoid unnecessary persistence |
| FE-08 | Accessibility | Keyboard, labels, focus, contrast, reduced motion; security errors are understandable |
| FE-09 | Mock-data labeling | Phase 2 mock availability clearly marked; no implication of live backend |
| FE-10 | Dependency hygiene | Lockfile committed; audit; no unreviewed packages/skills |
| FE-11 | Push opt-in | Browser notification permission requested only after explicit user action; denial does not block core features |
| FE-12 | No sensitive push content | Service worker displays only generic server-provided text; never document names, filenames, contents, or sensitive reservation details |

## 10. Operational and supply-chain controls

| ID | Control | Requirement |
|---|---|---|
| OP-01 | Secret storage | GitHub Actions secrets + Supabase function secrets; never Git/browser/logs |
| OP-02 | Secret scanning | CI + GitHub secret scanning; rotate on exposure |
| OP-03 | Dependency audit | `npm audit` or equivalent; review high/critical findings |
| OP-04 | Pinned CI actions | Pin third-party actions to reviewed versions/commits |
| OP-05 | Least-privilege CI | Minimal `GITHUB_TOKEN`; protected environments for deploy secrets |
| OP-06 | Environment separation | One Supabase project for the prototype; local CLI stack; no shared secrets with any future production; no production environment exists |
| OP-07 | HTTPS | Enforced by host; HSTS where appropriate |
| OP-08 | Security headers | CSP, `X-Content-Type-Options`, `Referrer-Policy`, `frame-ancestors`, `Permissions-Policy` |
| OP-09 | Demo reset | Seed/reset procedure; purge synthetic documents; no real data; restricted to authorized demo operations |
| OP-10 | Monitoring | Quota usage, auth failures, scan failures, capacity anomalies, expired-hold cleanup, push delivery failures, error rates |
| OP-11 | Incident response | Contact path, severity levels, containment, rotation, post-incident review |
| OP-12 | Deletion process | Account/document deletion verified; storage objects removed; audit retained without content; push tokens invalidated |
| OP-13 | Provider review | Current free-tier terms, data processing, retention, and acceptable use checked before deployment |
| OP-14 | Third-party skills | Inspect source, permissions, license, maintenance; record version; no auto-install |
| OP-15 | Backups/exports | Manual export before demo; documented restore test; no claim of automatic backup |
| OP-16 | FCM secrets | Service-account credentials only in server-side secret storage; least privilege; rotation plan; never in SPA, Git, or logs |

### 10.1 Push notification controls (proposed Phase 8B)

| ID | Control | Requirement | Verification |
|---|---|---|---|
| PN-01 | Server-side dispatch | All sends occur through a secured Edge Function/backend job; no sending credentials in the browser | Code/config review |
| PN-02 | Authentication and binding | Token registration requires an authenticated user; tokens are bound to that user and cannot be reassigned by a client | Integration test |
| PN-03 | Token protection | Store tokens server-side with hashed lookup and encrypted value; never log or return them to the client | Schema/log review |
| PN-04 | Token lifecycle | Support refresh, invalid-token cleanup, unsubscribe, and account-deletion invalidation | Lifecycle tests |
| PN-05 | Recipient authorization | Re-check the recipient's authorization and current reservation/shop relationship before sending | Send-path tests |
| PN-06 | Preferences | Enforce server-side opt-in/opt-out before every send; opt-out is immediate | Preference tests |
| PN-07 | Generic payloads | Allowlisted templates only; no PDF contents, filenames, document names, or sensitive student/reservation details | Payload tests |
| PN-08 | Rate limiting and dedupe | Deduplicate events, limit per-user frequency, back off on failure, cap attempts | Abuse/retry tests |
| PN-09 | Best-effort disclosure | UI states that push is optional and not guaranteed; in-app status is authoritative | UI review |
| PN-10 | Provider review | Verify current FCM terms, quotas, browser support, and data processing before implementation | Phase 8B review |

## 11. Security headers baseline

Proposed baseline for the static host (exact CSP tuned in Phase 9 after the app's asset/auth domains are known):

```text
Content-Security-Policy: default-src 'self'; script-src 'self'; style-src 'self' 'unsafe-inline'; img-src 'self' data: blob:; connect-src 'self' https://<project-ref>.supabase.co wss://<project-ref>.supabase.co; frame-ancestors 'none'; base-uri 'self'; form-action 'self'; object-src 'none'
X-Content-Type-Options: nosniff
Referrer-Policy: no-referrer
Permissions-Policy: camera=(), microphone=(), geolocation=()
Strict-Transport-Security: max-age=31536000; includeSubDomains
```

`style-src 'unsafe-inline'` may be required by the styling system; review and tighten in Phase 9. Do not add `unsafe-eval`. If Supabase Auth uses a different origin or websocket, add only the exact origins.

## 12. Phase-by-phase control gates

| Phase | Control gate |
|---|---|
| 1 | Scaffold only; no features; no secrets committed; env validation; lockfile; CI lint/test/build; dependency/secret scan |
| 2 | No uploads/reservations persisted; mock data labeled; accessible UI; safe rendering |
| 3 | RLS enabled; deny-by-default; cross-user/cross-shop tests; admin separation; MFA where supported; no role trust from JWT |
| 4 | Shop-scoped authorization; capacity/intake server validation; audit for sensitive changes |
| 5 | Atomic capacity; reliable expiry cleanup; state machine; idempotency; race tests; no client workload/status trust |
| 6 | Private bucket; PDF allowlist; size/page/quota; quarantine; signed URLs; state-gated access; retention; fail-closed scan |
| 7 | Role-scoped workflows; server validation; safe errors; E2E with synthetic data |
| 8 | Admin authorization/MFA; exceptional access reason/time limit; audit; rate limits; abuse controls; no unrestricted superuser UI |
| 8B | Separate FCM approval: server-only credentials, token lifecycle, generic payloads, opt-out, quotas verified |
| 9 | OWASP/ASVS review; headers/CSP; dependency/secret scans; ZAP in controlled staging; backup/restore test |
| 10 | Demo reset; synthetic data only; terms verified; prototype notice; no production claim |

## 13. Verification methods

- **SQL/RLS tests:** run as anonymous, student A, student B, shop A staff, shop B staff, admin; assert allow/deny.
- **RPC tests:** valid/invalid transitions, forged inputs, idempotency, capacity races, expired-hold cleanup.
- **Storage tests:** anonymous/public access denied; owner/shop access allowed only through signed URL; pre-acceptance and expired-state denial; expired URL denied.
- **Upload tests:** valid PDF, wrong extension, wrong magic bytes, oversized, encrypted, malformed, page-limit, scanner failure.
- **E2E tests:** synthetic student + shop + admin flows; cross-tenant denial.
- **Push tests (Phase 8B):** token registration/refresh/invalidation, opt-out enforcement, generic payload allowlist, cross-user denial, retry/backoff.
- **Manual review:** RLS policies, `SECURITY DEFINER` functions, storage policies, CSP, auth/MFA settings, logs.
- **Scans:** dependency audit, secret scan, OWASP ZAP against controlled staging only; findings manually triaged.
- **Evidence:** record commands, results, and unresolved findings in `docs/PHASE_LOG.md`.

## 14. Non-negotiable prohibitions

- Do not disable RLS or add `USING (true)` to make a feature work.
- Do not expose the service-role key, FCM service-account credentials, or any secret to the browser.
- Do not make the document bucket public.
- Do not trust client-provided role, user ID, shop ID, slot ID, status, page count, color multiplier, workload, price, or capacity.
- Do not allow routine platform-administrator browsing of student documents.
- Do not grant shop staff document-file access before the authorized reservation state.
- Do not log document contents, signed URLs, tokens, passwords, or sensitive metadata.
- Do not put document names, filenames, contents, or sensitive reservation details in push notifications.
- Do not claim files are malware-free without a reviewed scanner.
- Do not use real student documents or sensitive personal data for development or demos.
- Do not weaken tests or security controls to make a build pass.
- Do not claim the system is unhackable, fully secure, or production-ready.
- Do not perform destructive migrations without explicit approval and an export/rollback plan.
