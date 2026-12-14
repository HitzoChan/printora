# Threat Model

- **Status:** Phase 0 review incorporated — awaiting final Phase 0 approval
- **Date:** 2026-12-09 (updated after user review)
- **Method:** STRIDE-informed threat enumeration, asset/trust-boundary analysis, and risk rating. This is a design-time model, not a penetration test.
- **Important limitation:** No system is "unhackable" or production-secure. This model identifies risks and controls for a prototype; it does not prove safety.

## 1. Security objectives

1. **Confidentiality:** Only the document owner and authorized staff of the assigned shop can access a document, and shop staff only after the reservation reaches an authorized processing state. No public or cross-shop access. Platform administrators have no routine document access.
2. **Integrity:** Reservation state, workload, shop assignment, capacity, membership, and audit history cannot be forged or silently altered by a client.
3. **Availability:** A single user or bot cannot exhaust storage, capacity, database, function, or push quotas in a way that blocks normal demo use.
4. **Accountability:** Sensitive actions (membership changes, shop approval, reservation decisions, document access, exceptional admin access) are attributable and auditable, with a reason where exceptional access is granted.
5. **Least privilege:** Every actor, token, database role, function, and service has the minimum access required. Shop staff and administrators are privileged but never implicitly trusted.
6. **Privacy:** The prototype uses synthetic data only; retention and deletion are defined and testable before real data is considered. Push notification payloads contain no document or sensitive reservation details.

## 2. Assets

| Asset | Why it matters | Sensitivity |
|---|---|---|
| Student PDF documents | May contain personal, academic, or confidential content | High |
| Student account and profile data | Identity, contact, history | Medium–High |
| Shop staff accounts and membership | Control over queues and documents | High |
| Platform admin capability | Broad operational control | Critical |
| Reservation state and status history | Correctness of service and disputes | Medium–High |
| Capacity and workload counters | Fair allocation; oversubscription prevention | Medium–High |
| Audit events | Incident investigation and accountability | High integrity |
| Supabase service-role key / function secrets | Full backend compromise if leaked | Critical |
| Signed URLs and upload tokens | Temporary document access | High |
| FCM service-account credentials | Ability to send push messages as the platform | Critical |
| Push subscription tokens | Device/browser push targeting; potential tracking | Medium–High |
| Notification outbox and preferences | Notification integrity, opt-out enforcement, limited metadata | Medium |
| Source code and CI secrets | Supply-chain and deployment compromise | High |
| Demo availability and quotas | Presentation continuity | Medium |

## 3. Actors and motivations

| Actor | Motivation / capability | Trust |
|---|---|---|
| Anonymous visitor | Browse; may probe endpoints; low capability | Untrusted |
| Malicious student | Read other documents, skip capacity, forge workload/status, abuse storage | Untrusted, authenticated |
| Legitimate student | Use the service; may make mistakes | Untrusted client, legitimate intent |
| Malicious shop staff | Access documents beyond assigned shop or need; manipulate queue | Untrusted, privileged within shop |
| Legitimate shop staff | Process jobs efficiently | Untrusted client, legitimate intent |
| Malicious platform admin | Abuse broad access | High risk insider |
| Compromised account | Attacker with valid credentials | Untrusted session |
| Automated bot / scraper | Enumeration, credential stuffing, quota exhaustion | Untrusted |
| External attacker | Exploit misconfiguration, dependencies, or leaked secrets | Untrusted |
| Third-party provider (scanner, host, auth) | Processes data; may fail or be compromised | Contractual/technical trust, verify |
| Firebase Cloud Messaging (FCM) | Delivers browser push; processes tokens and generic payloads | External processor; verify terms, quotas, retention |
| Malicious push sender / spoofed notification | Imitates platform notifications or abuses a stolen token | Untrusted |
| Stolen browser/device | Access to an authenticated push subscription or session | Untrusted |
| Insider developer | Access to code, CI, secrets | Trusted but audited; least privilege |
| Supply-chain attacker | Compromised package, action, or skill | Untrusted until reviewed |

## 4. Trust boundaries

```mermaid
flowchart TB
    subgraph Browser["Browser (untrusted)"]
        UI[React SPA]
        LS[Session storage]
        SW[Service worker]
    end

    subgraph Edge["Supabase edge / server (trusted code)"]
        EF[Edge Functions]
        AUTH[Supabase Auth]
        NOTIF[Notification dispatcher]
    end

    subgraph Data["Data plane (trusted)"]
        PG[(PostgreSQL + RLS + RPC)]
        ST[(Private storage bucket)]
    end

    subgraph External["External / less controlled"]
        SC[Scanner provider]
        HOST[Static host]
        FCM[Firebase Cloud Messaging]
        CI[GitHub Actions]
    end

    subgraph People["People / operations"]
        ADM[Platform admin]
        STAFF[Shop staff]
        DEV[Developer]
    end

    UI -->|JWT + anon key| AUTH
    UI -->|JWT + anon key| PG
    UI -->|JWT| EF
    UI -->|signed URL| ST
    EF --> PG
    EF --> ST
    EF --> SC
    NOTIF --> PG
    NOTIF -->|server-side send| FCM
    FCM -->|best-effort push| SW
    SW --> UI
    CI -->|deploy token| HOST
    DEV -->|dashboard / secrets| EF
    ADM -->|MFA session| EF
    STAFF -->|MFA where supported| PG
```

### Boundary notes

- **B1: Browser ↔ Supabase API/Auth.** Everything from the browser is attacker-controlled: user IDs, roles, shop IDs, statuses, page counts, filenames, MIME types, and idempotency keys. Only the JWT identity is trusted after verification.
- **B2: Browser ↔ private storage.** Upload/download must be mediated by short-lived tokens issued after server authorization. The bucket must not be public.
- **B3: Edge Functions ↔ database/storage.** Server code holds secrets and can perform privileged operations. It must validate inputs and never trust caller-supplied authorization.
- **B4: Shop ↔ other shops.** Membership is a hard tenant boundary.
- **B5: Student ↔ shop staff.** Shop staff may see reservation metadata before acceptance, but may access the document only when the reservation is in `accepted`, `queued`, `printing`, or `ready_for_pickup`, the reservation belongs to their shop, and access is server-authorized and audited.
- **B6: Admin ↔ everyone.** Admin access is powerful but not routine document browsing. It must be narrowly scoped, MFA-protected, reasoned, time-limited, and audited.
- **B7: CI/CD ↔ deployment.** Workflow tokens, environment secrets, and third-party actions are high-value supply-chain targets.
- **B8: Third-party scanner/host.** Data leaving the boundary must be minimized; provider terms and retention must be reviewed.
- **B9: Server ↔ FCM ↔ browser.** FCM credentials and sending capability are server-only. Push payloads contain generic text only. The browser service worker is untrusted; in-app status is authoritative.

## 5. Threat scenarios and controls

Risk ratings are qualitative: Likelihood (L) and Impact (I) are Low/Medium/High; the rating is the combination. "Phase" points to the implementation phase where the control is built or verified.

### 5.1 Spoofing / authentication

| ID | Threat | L | I | Controls | Phase | Residual risk |
|---|---|---|---|---|---|---|
| T01 | Credential stuffing or password spraying against student/shop accounts | M | H | Supabase Auth rate limits; strong password policy; email verification; MFA required for platform admins and shop owners where supported; monitor failed logins; generic error messages; lockout/backoff at Edge | 3, 8, 9 | Determined attackers may still succeed; MFA remains optional for ordinary students |
| T02 | Account takeover via password-reset poisoning or email compromise | M | H | Reset tokens short-lived and single-use; no user enumeration; verify email ownership; notify on reset; MFA for privileged roles | 3, 9 | Email provider compromise outside control |
| T03 | Session theft via XSS or shared device | M | H | Strict CSP; no `dangerouslySetInnerHTML` for user content; short session lifetime; sign-out everywhere; avoid logging tokens; consider HttpOnly cookie sessions with CSRF protection in a later hardening pass | 3, 7, 9 | Supabase default browser storage is readable by XSS; documented residual risk |
| T04 | Forged JWT claims / self-promotion to shop or admin | L | H | Never authorize from `user_metadata` or client claims; query `shop_members`/`platform_admins`; RLS on every table; tests for forged role claims | 3 | None known if implemented correctly; requires review |
| T05 | Phishing of shop staff or admin | M | H | MFA; clear sender/domain guidance; no secrets in emails; admin actions require re-auth | 8, 9 | User susceptibility remains |
| T06 | Open registration abused by bots to create accounts | M | M | Email verification; rate limits; CAPTCHA/turnstile if needed; disable open registration for demo; monitor signups | 3, 8, 10 | Free-tier abuse controls are limited |

### 5.2 Tampering / integrity

| ID | Threat | L | I | Controls | Phase | Residual risk |
|---|---|---|---|---|---|---|
| T07 | Client forges reservation status (`accepted`, `completed`) | H if unguarded | H | Revoke direct table writes; state machine in RPC/trigger; transition allowlist; status history; tests for every invalid transition | 3, 5 | None known if RPC is the only path |
| T08 | Client forges page count, copies, color mode, color multiplier, or workload to underpay/overbook | H if unguarded | H | Server extracts page count; server computes `ceil(page_count × copies × (color ? color_multiplier : 1))`; multiplier snapshotted from the shop; validated options; immutable snapshot; reject mismatches | 5, 6 | PDF parser discrepancies; require revalidation and tests |
| T09 | Client assigns a reservation to another shop or slot | H if unguarded | H | `student_id = auth.uid()`; composite FK `(slot_id, shop_id)`; RPC rechecks shop/slot; no client shop ID trust | 3, 5 | None known if constraints exist |
| T10 | Shop staff modifies another shop's capacity or reservations | M | H | Membership-scoped RLS; RPC checks `has_shop_role(shop_id,...)`; tests for cross-shop denial | 3, 4, 5 | A compromised staff account can affect its own shop only |
| T11 | Membership removal does not revoke access | M | H | Authorization queries membership table per request; no cached role claims; revocation is immediate; session revocation where supported | 3, 4 | Existing signed URLs remain valid until expiry (short TTL) |
| T12 | Admin privilege granted through profile update or UI | L | Critical | Separate `platform_admins` table; no client writes; bootstrap via migration; MFA; audit | 3, 8 | Insider with DB access can still grant; audited |
| T13 | Capacity counter manipulated directly or released twice | M | H | RPC-only writes; row lock/conditional update; release guard; idempotent transitions; tests for double release | 5 | Requires careful concurrency review |
| T14 | Audit/history rows altered or deleted | M | H | Append-only tables; revoke update/delete; admin read-only RPC; reasoned exceptional access; database-only integrity limitation disclosed | 3, 8 | DB superuser/provider access can alter records; no hash chain in the prototype |
| T15 | Malicious shop rejects jobs to manipulate capacity or reputation | M | M | Reason required; audit; abuse reporting; admin review; rate limits | 7, 8 | Business-policy issue, not fully preventable |

### 5.3 Repudiation

| ID | Threat | L | I | Controls | Phase | Residual risk |
|---|---|---|---|---|---|---|
| T16 | Actor denies accepting/rejecting a job or viewing a document | M | M | Append-only status history and audit events with actor, action, target, time, outcome; request ID; clock sync | 3, 5, 8 | Logs can be incomplete; no legal-grade non-repudiation |
| T17 | Admin denies an abusive action | L | H | Admin actions audited; reason required; separate admin identity; review | 8 | Insider with DB access could tamper; mitigated by external log sink later |
| T18 | Free-tier logs expire before investigation | H | M | Persist security-relevant events in `audit_events`; export before demos; 1-day provider log retention is a known limitation | 8, 9, 10 | Long-term investigation is limited on free tier |

### 5.4 Information disclosure

| ID | Threat | L | I | Controls | Phase | Residual risk |
|---|---|---|---|---|---|---|
| T19 | Student A reads Student B's reservation or document (IDOR/BOLA) | H if unguarded | H | RLS owner checks; RPC ownership checks; opaque IDs; tests with two students; no sequential public IDs | 3, 6, 7 | A logic bug could still leak; tests required |
| T20 | Shop A reads Shop B's reservations or documents | H if unguarded | H | Membership-scoped RLS; storage policies; signed URLs only after shop check; cross-shop tests | 3, 6, 7 | Compromised shop account affects its own shop |
| T21 | Public storage bucket or permanent public URL exposes documents | M | Critical | Private bucket; no public policies; short-lived signed URLs; bucket configuration test; no `getPublicUrl` for documents | 6 | Misconfiguration is possible; verify in staging |
| T22 | Signed URL leaked via logs, referrer, chat, or browser history | M | H | 60-second TTL; no logging; `Referrer-Policy`; download via app; audit access; revoke on membership change where feasible | 6, 9 | URL is bearer-like until expiry; minimize TTL |
| T23 | Service-role key or function secret shipped to the browser | M | Critical | Only anon key in client; service role only in Edge/CI secret store; bundle scan; secret scanning; `.env` ignored; no `VITE_` service keys | 1, 3, 9 | Developer mistake possible; CI checks required |
| T24 | Document contents, filenames, or signed URLs written to logs | M | H | Structured logging allowlist; redact; no request-body logging for uploads; audit metadata allowlist; log review | 6, 9 | Third-party provider logs may capture more; review terms |
| T25 | Enumeration of users, shops, reservations, or documents | M | M | Opaque IDs; generic 404/403 behavior; rate limits; no email-existence disclosure; pagination caps | 3, 7, 8 | Some public shop listing is intentional |
| T26 | XSS via shop description, display name, filename, or rejection reason | M | H | Render as text; no raw HTML; CSP; sanitize display values; validate length; React escaping | 2, 7, 9 | Stored XSS if `dangerouslySetInnerHTML` is introduced |
| T27 | Data leakage through PostgREST filters, joins, or views | M | H | RLS on base tables; `security_invoker` views; reviewed RPCs; no broad `SELECT` policies; tests | 3, 9 | Complex views can bypass intent; review required |
| T28 | Admin document access abused or overbroad | M | H | Routine browsing prohibited; exceptional access only with a stated reason, explicit authorization, time-limited signed URL, audit event; no bulk download; MFA | 8 | Admin is a high-trust insider |
| T29 | Cross-tenant leakage via signed URL object path guessing | L | H | Opaque keys; UUIDs; authorization before signing; storage policy; no listing | 6 | UUID guessing is impractical but not cryptographic proof |
| T30 | PII in filenames exposed in shop queue | M | M | Do not display original filename by default; show document ID/type/size/pages; optional sanitized label; never use filename as path | 6, 7 | Users may still upload PII; synthetic-data rule |

### 5.5 Denial of service / resource exhaustion

| ID | Threat | L | I | Controls | Phase | Residual risk |
|---|---|---|---|---|---|---|
| T31 | Oversized uploads exhaust 1 GB storage or 5 GB egress | H | H | 10 MB cap; per-user active-document quota; delete rejected/quarantined objects; retention job; monitor usage; disable uploads if quota near limit | 6, 8 | Free tier has no hard spend cap; provider may restrict |
| T32 | Many small uploads/abandoned drafts exhaust storage | H | M | Per-user draft limit (e.g., 3); TTL cleanup; require verified account; rate limit upload intents | 6, 7 | Determined attacker with many accounts |
| T33 | PDF bomb / decompression / parser CPU exhaustion | M | H | Size/page caps; parser timeouts; run parsing in a constrained Edge/worker; reject encrypted/unsupported PDFs; fail closed | 6 | Parser vulnerabilities are possible |
| T34 | Booking races oversubscribe capacity | H if unguarded | H | Atomic RPC with row lock/conditional update; capacity constraint; concurrency tests; idempotency | 5 | High contention may reduce throughput |
| T35 | Reservation spam holds capacity | M | H | Capacity hold only after clean scan; 15-min TTL; reliable server-side expiry cleanup; per-user active hold limit (one); rate limit; abuse signals | 5, 8 | Shops may still be flooded during a demo |
| T36 | Auth/email/Edge Function quota exhaustion | M | M | Rate limits; CAPTCHA; disable open registration for demo; monitor; fallback demo accounts | 3, 8, 10 | Free-tier quotas are finite |
| T37 | Expensive admin queries or exports | L | M | Pagination caps; timeouts; indexes; audit; no unbounded exports | 8, 9 | Admin misuse possible |
| T38 | Supabase project pauses after 7 days idle | M | H | Keep-alive activity before demo; documented recovery; export data; paid plan only if justified | 10 | Outside app control; demo can go offline |
| T39 | Free-tier quota exhaustion causes read-only/402/pause | M | H | Monitor; synthetic data volume; cleanup; export; documented limits | 9, 10 | No production SLA |
| T40 | Realtime/broadcast abuse (if added) | L | M | Avoid Realtime for sensitive data; authorize channels; rate limits | 7+ | Not used in prototype unless justified |

### 5.6 Elevation of privilege

| ID | Threat | L | I | Controls | Phase | Residual risk |
|---|---|---|---|---|---|---|
| T41 | Student becomes shop staff/owner without authorization | M | H | Membership writes only via owner/admin RPC; no self-insert; role checks; tests | 3, 4 | Compromised owner can invite malicious staff |
| T42 | Shop staff becomes platform admin | L | Critical | Separate admin table; no client write; MFA; audit; least-privilege DB roles | 3, 8 | Insider/database compromise |
| T43 | SQL injection via filters, RPC parameters, or dynamic SQL | M | H | Parameterized queries; no dynamic SQL from input; allowlisted sort/filter columns; RPC input validation; least-privilege functions | 3, 5, 9 | Review required for every RPC |
| T44 | `SECURITY DEFINER` function search-path hijack | M | H | `SET search_path = ''`; fully qualified names; owned by non-superuser; revoke `EXECUTE` from `PUBLIC`; review | 3 | Requires disciplined review |
| T45 | Storage policy bypass via object path manipulation | M | H | Server-generated keys; storage RLS; signed upload token scope; no client-chosen paths | 6 | Misconfiguration risk |
| T46 | SSRF via scanner/webhook URL fetching | L | H | No user-supplied URLs; fixed provider endpoints; allowlist; no metadata endpoints; egress restrictions | 6 | Provider-side issues |
| T47 | Dependency/action/skill supply-chain compromise | M | H | Lockfiles; dependency audit; pinned actions; review third-party skills; no auto-install; provenance checks | 1, 9 | Upstream compromise possible |
| T48 | CI workflow token abused to deploy or read secrets | M | H | Least-privilege `GITHUB_TOKEN`; environment protection; no secrets in PR workflows; review workflows; branch protection | 1, 9 | CI misconfiguration risk |
| T49 | CORS or host-header misconfiguration enables token abuse | L | M | Explicit allowed origins; HTTPS; no wildcard with credentials; host validation | 9 | Provider defaults must be verified |
| T50 | Clickjacking / UI redress | L | M | `X-Frame-Options`/`frame-ancestors` CSP; no embedding | 9 | Low impact for prototype |

### 5.7 Privacy and data lifecycle

| ID | Threat | L | I | Controls | Phase | Residual risk |
|---|---|---|---|---|---|---|
| T51 | Real student documents used in development or demo | M | H | Synthetic-data rule; seed data review; no real uploads in dev; demo notice; deletion/reset | 0, 10 | Human error |
| T52 | Documents retained after completion or account deletion | M | H | `retention_delete_after`; purge job; deletion verification; audit; documented policy | 6, 9 | Free-tier backups absent; deletion errors possible |
| T53 | PII in audit metadata or logs | M | M | Allowlist; hash/coarsen IP and user agent; no filenames/content; retention cap | 8, 9 | Debug logs may leak if misconfigured |
| T54 | Third-party scanner retains or sells documents | M | H | Synthetic PDFs only; review provider terms/retention; minimize data; prefer a scanner that does not retain; disclose in privacy doc | 6, 9 | Provider policy risk |
| T55 | Data subject rights cannot be honored | M | M | Export/delete process; contact path; prototype limitation disclosure; no real data | 8, 10 | Manual process on free tier |

### 5.8 Document access and capacity lifecycle

| ID | Threat | L | I | Controls | Phase | Residual risk |
|---|---|---|---|---|---|---|
| T56 | Shop staff accesses a document before the reservation is in an authorized processing state | M | H | File access RPC checks `accepted`, `queued`, `printing`, or `ready_for_pickup`; metadata-only view before that; storage policy mirrors the check; cross-state tests | 6, 7 | A logic error could still leak; tests required |
| T57 | Expired capacity hold is not released, or is released twice | M | H | 15-minute TTL; server-side scheduled cleanup; idempotent release guard; row lock/conditional update; monitoring for stuck holds; expiry and double-release tests | 5 | Scheduler failure must be detected; manual recovery documented |
| T58 | Privileged role bypasses MFA or session-assurance is not checked | M | H | Require MFA for platform admins and shop owners where supported; server checks assurance level for privileged operations; document any provider limitation and compensating control | 3, 8 | Provider support and session-assurance semantics must be verified |
| T59 | Workload rounding or color-multiplier mismatch is exploited | M | H | Server-side `ceil`; multiplier snapshotted per reservation; range constraint 1.00–5.00; no client values; boundary tests | 5, 6 | Business policy may still need tuning |
| T60 | Shop staff reads broader student profile data than needed | M | M | No broad `profiles` SELECT for shop staff; queue display name via narrow `SECURITY DEFINER` function or safe view; column-level grants; tests | 3, 4 | A careless view could over-expose; review required |

### 5.9 Push notification threats (proposed Phase 8B)

| ID | Threat | L | I | Controls | Phase | Residual risk |
|---|---|---|---|---|---|---|
| T61 | FCM service-account credentials leak and are used to send spoofed push or exhaust quota | L | Critical | Server-only secret storage; least-privilege service account; never in SPA, logs, or Git; secret scanning; rotation plan; send-anomaly monitoring | 8B, 9 | A server compromise could still send messages |
| T62 | Notification payload exposes document names, filenames, PDF contents, or sensitive reservation details | M | H | Server-side generic templates; allowlisted payload fields; no document data; payload tests; no client-supplied message text | 8B | User device/OS notification display is outside platform control |
| T63 | Push token stolen, replayed, or registered to the wrong user | M | H | Authenticated registration; token bound to user; hashed lookup plus encrypted storage; no client listing; invalidate on logout/opt-out; rate limits; no token logging | 8B | A stolen device with an active session remains a risk |
| T64 | Notification spam or FCM quota exhaustion via event loops or abuse | M | M | Outbox deduplication; per-user and per-event rate limits; retry backoff; attempt caps; monitor quotas; disable nonessential events if exhausted | 8B, 10 | Free-tier quotas are finite |
| T65 | Spoofed notification impersonates the platform (phishing) | M | M | Consistent generic wording; deep link only to the official app origin; no sensitive data or credentials in notifications; user guidance | 8B, 9 | Users may still trust look-alike messages |
| T66 | User opts out but still receives push, or the platform relies on push as the only status channel | M | M | Server-side preference check before every send; opt-out honored immediately; in-app status authoritative; opt-out and delivery-failure tests | 8B | Best-effort delivery is not guaranteed |
| T67 | Invalid or stale tokens are retained indefinitely, or token cleanup fails | M | M | Invalidate on FCM error/unsubscribe; retention limit; scheduled cleanup; account-deletion cascade/invalidation; verification | 8B | Provider error semantics may vary |
| T68 | Notification outbox or preferences leak metadata or allow cross-user enumeration | L | M | Server-only tables; no client access; opaque IDs; minimal payload metadata; audited admin access | 8B | Internal server bugs remain possible |

## 6. Highest-priority risks

These require explicit design and tests before any document upload is enabled:

1. **T19/T20/T21/T29/T56 — document confidentiality and cross-tenant access.** Private bucket, RLS, state-gated shop access, signed URLs, cross-student/cross-shop/cross-state denial tests.
2. **T23/T61 — service-role and FCM credential leakage.** Server-only secrets, bundle scan, CI secret scanning, rotation plan.
3. **T07/T08/T09/T13/T34/T57/T59 — reservation integrity, workload, and capacity races.** RPC-only writes, server workload, atomic allocation, idempotent expiry cleanup, idempotency, concurrency tests.
4. **T31/T32/T33 — upload abuse and resource exhaustion.** Size/page/quota caps, parser limits, cleanup, fail-closed behavior.
5. **T04/T12/T41/T42/T44/T58 — privilege escalation and MFA bypass.** Membership/admin separation, MFA enforcement where supported, pinned search paths, RLS tests.
6. **T22/T24 — signed URL/token/log leakage.** Short TTL, no logging, redaction.
7. **T38/T39/T64 — free-tier availability, quotas, and push limits.** Monitoring, exports, demo reset, disclosed limitations.
8. **T62/T63/T66 — notification privacy and consent.** Generic payloads, token lifecycle, opt-out enforcement.

## 7. Security test obligations derived from this model

- Anonymous access denied to all non-public tables, RPCs, and storage objects.
- Student A cannot read/update Student B's profile, reservations, documents, or status history.
- Shop A cannot read/update Shop B's reservations, capacity, members, or documents.
- Shop staff are denied document-file access before `accepted` and after terminal/deleted states, but may see authorized metadata.
- A user cannot self-promote to shop role or platform admin.
- Privileged actions require MFA/session assurance where the provider supports it.
- Forged JWT metadata/role claims do not grant access.
- Every invalid reservation transition returns an error and leaves state unchanged.
- Concurrent submissions cannot exceed slot capacity; double release does not free capacity twice.
- Expired holds are released by the scheduled cleanup; repeated cleanup does not double-release.
- Client-supplied workload/page count/color multiplier/shop/slot/status is ignored or rejected.
- Oversized, wrong-type, malformed, encrypted, and infected files are rejected; scanner failure fails closed.
- Signed URLs expire; expired/revoked URLs do not work; URLs are not logged.
- Audit events exist for accepts/rejects, membership changes, shop approvals, admin actions, document access, and exceptional admin access with a reason.
- Push registration requires authentication; tokens cannot be listed or reassigned by clients; opt-out is honored.
- Push payloads contain generic text only and never document names, filenames, contents, or sensitive reservation details.
- RLS is tested through the database/API, not by hiding UI controls.
- Secret scanning and dependency audit run in CI.

## 8. Residual risks accepted for the prototype

These are not "solved"; they are accepted only for a synthetic-data demo and must be revisited before real use:

- Free-tier Supabase has no automatic backups, 1-day logs, and pauses after inactivity. Data loss or demo downtime is possible.
- The prototype may lack a certified malware scanner; uploads are limited to synthetic PDFs and structural validation, and the UI must say so.
- Browser session storage may be readable by XSS; CSP and React escaping reduce but do not eliminate the risk.
- Shop staff are privileged within their shop but are not implicitly trusted; a compromised staff account can access that shop's authorized documents and metadata.
- Administrators are highly privileged; routine document browsing is prohibited, but audit reduces rather than eliminates insider risk.
- Database-only audit logs are not tamper-proof against privileged database actors; no hash chain in the prototype.
- Expired capacity holds depend on a reliable scheduled cleanup; failure must be monitored and manually recoverable.
- Email deliverability and account recovery depend on the auth provider and email setup.
- No legal/privacy compliance certification; Philippine Data Privacy Act/NPC obligations require review before real data.
- No DDoS protection beyond provider defaults; no production SLA.
- Open registration is disabled for the demo, which changes the intended onboarding flow.
- PDF parsing behavior may vary; parser bugs are possible even with limits.
- Push notifications via FCM are optional and best-effort; delivery is not guaranteed, provider terms/quotas may change, and in-app status is authoritative.

## 9. Review triggers

Revisit this threat model when any of the following changes:

- Real documents or personal data are introduced.
- Payments, notifications, public APIs, or third-party integrations are added.
- A new role, membership rule, or admin capability is added.
- Storage becomes public or a CDN/public URL is introduced.
- The hosting provider or auth provider changes.
- A scanner or external processor is added.
- A security incident, penetration test, or dependency advisory occurs.
- The prototype moves from demo to pilot.
