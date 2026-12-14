# Assumptions, Decisions, and Limitations

- **Status:** Phase 0 review incorporated — awaiting final Phase 0 approval
- **Date:** 2026-12-09 (updated after user review)
- **Source of truth:** `README.md`
- **Scope:** Synthetic/demo prototype only. No production deployment or real student documents.
- **Phase 1 status:** Not started.

## 1. Status legend and approval record

| Status | Meaning |
|---|---|
| **Approved** | Confirmed as written or as summarized here |
| **Approved with limitation** | Confirmed for the prototype with an explicit constraint |
| **Approved with clarification** | Confirmed, with the interpretation recorded below |
| **Revised** | Replaced by an explicit decision recorded below |
| **Pending** | Genuinely unresolved; not silently guessed |

The user reviewed Phase 0 on 2026-12-09 and supplied approvals, clarifications, and revisions. Those decisions are incorporated below. **Final Phase 0 approval is still pending**, and Phase 1 has not started.

No security requirement was weakened relative to the Phase 0 proposal. In particular:
- Shop staff are authorized for their own shop but are **not implicitly trusted**.
- Platform administrators may **not routinely browse** student documents.
- Uploads remain **disabled or synthetic-only** until validation and scanning controls exist.
- Failed or unavailable validation **fails closed**.
- Privileged operations are authorized **server-side**, not by client-side role checks.

## 2. Assumptions

| ID | Status | Recorded decision |
|---|---|---|
| A01 | **Approved** | The initial implementation is a prototype and must not be presented as production-ready. |
| A02 | **Approved** | Use synthetic students, shops, reservations, and PDFs. No real student personal information or sensitive documents. |
| A03 | **Approved** | Support current modern desktop browsers. Mobile responsiveness is expected; a dedicated mobile application is out of scope. |
| A04 | **Approved** | Use one Supabase project for the prototype. |
| A05 | **Approved** | Limit initial scope to one campus or city. No nationwide or multi-campus operations. |
| A06 | **Approved** | Only PDF documents are supported initially. |
| A07 | **Approved** | Each reservation may contain one PDF document only. |
| A08 | **Revised** | **Workload unit = one monochrome printed side** (A4 or Letter). Formula: `workload_units = ceil(page_count × copies × (color_mode = 'color' ? shop.color_multiplier : 1))`. The default color multiplier is **2.00**, configurable per shop in the range **1.00–5.00**. Duplex is out of scope initially. The server computes the workload and stores the multiplier used; client values are ignored. |
| A09 | **Approved** | Use one-hour time slots with configurable shop capacity. |
| A10 | **Approved** | Use `Asia/Manila` for displayed scheduling times. Store database timestamps consistently in UTC and convert at the boundary. |
| A11 | **Approved with clarification** | Use email/password authentication. Require MFA for platform administrators and shop owners where supported. Privileged operations must not rely on client-side role checks; authorization is server-side. |
| A12 | **Approved** | Payments are out of scope for the initial prototype. |
| A13 | **Revised** | **Browser push notifications via Firebase Cloud Messaging (FCM) are included as a proposed later phase**, subject to verification of current Firebase terms, browser support, setup, quotas, and security. They must be optional, permission-based, and never the only way to learn about reservation updates. In-app status remains authoritative. Email and SMS notifications remain out of scope. No FCM implementation or Firebase credential setup in Phase 0 or Phase 1. |
| A14 | **Revised** | Shop staff may manage their own shop's operations, but that role **never bypasses** server-side authorization, RLS, document-access restrictions, state validation, rate limits, or audit requirements. There is no implicit trust in shop staff. |
| A15 | **Approved** | Keep platform administrators limited and manually provisioned. |
| A16 | **Approved with limitation** | Free-tier services may be used for demonstration and testing only. Verify current provider limits and terms. Do not assume free-tier hosting is suitable for production. |
| A17 | **Approved with limitation** | Cloudflare Pages may be used as the prototype hosting candidate, subject to current terms and compatibility. The hosting choice is not permanently final. |
| A18 | **Revised** | Do not claim uploaded files are malware-free without scanning. Keep uploads **disabled or restricted to controlled synthetic PDFs** until file validation and security controls are implemented. If required validation fails or is unavailable, **fail closed**. |
| A19 | **Approved** | Demo data may be reset. Destructive resets must be restricted to authorized development/demo operations and recorded. |
| A20 | **Approved** | Use a private repository. Never commit credentials, service-role keys, real student documents, or sensitive personal data. |
| A21 | **Approved** | Avoid logging document contents, credentials, sensitive information, or unnecessary personal data. |
| A22 | **Approved** | Keep open registration disabled initially. Accounts are seeded or provisioned through controlled processes. Enabling registration requires an approved change. |
| A23 | **Approved** | A user may have memberships in multiple shops, but access is limited to authorized memberships. |
| A24 | **Approved** | Initially permit one designated owner per shop, with authorized manager/staff roles as needed. |
| A25 | **Approved** | Students may cancel according to the reservation lifecycle, provided printing has not started and capacity/state transitions remain consistent. |

## 3. Architecture and security decisions

| ID | Status | Recorded decision |
|---|---|---|
| D01 | **Approved** | Use React + JavaScript + JSX + Vite. Do not introduce TypeScript unless explicitly approved. This resolves the README contradiction in favor of JavaScript. |
| D02 | **Approved** | Use Supabase for PostgreSQL, Auth, private Storage, Edge Functions, and RPC where appropriate. |
| D03 | **Approved** | Use deny-by-default RLS. Critical mutations and authorization-sensitive operations are enforced server-side. |
| D04 | **Approved** | Use a secure, separate authorization mechanism for platform administrators. Never trust a client-provided role or editable profile field. |
| D05 | **Approved** | Documents remain in private storage. Generate short-lived signed URLs only after server-side authorization. |
| D06 | **Approved** | Keep one PDF per reservation. |
| D07 | **Revised** | A capacity hold may last **15 minutes** at `ready_for_review`. Expiry must be reliable through a **server-side scheduled cleanup** (for example `pg_cron`, a scheduled Edge Function, or an approved scheduled job) that releases expired holds idempotently. Capacity checks and reservation creation/submission must be atomic to prevent overbooking and race conditions. No indefinite or client-dependent holds. |
| D08 | **Approved** | Use `awaiting_capacity` when a validated reservation cannot immediately secure capacity. It consumes no capacity, is retryable, and has defined transitions to `ready_for_review`, `cancelled`, or `expired`. |
| D09 | **Revised** | Workload is calculated server-side in **monochrome printed-side units**. Formula: `ceil(page_count × copies × (color_mode = 'color' ? color_multiplier : 1))`. Default color multiplier is **2.00**, configurable per shop (1.00–5.00). Duplex is out of scope. Store the multiplier used for audit. Do not trust client-submitted workload or page counts. |
| D10 | **Approved** | Use unpredictable UUID-based storage object keys. Never use user filenames as storage paths. |
| D11 | **Approved** | Use appropriate validation and database constraints (`CHECK`, foreign keys, unique/exclusion constraints). Application validation does not replace database constraints. |
| D12 | **Approved with limitation** | Use Cloudflare Pages as a tentative prototype hosting option only. Recheck current terms, quotas, and deployment requirements before deployment. |
| D13 | **Revised** | Require MFA for platform administrators and shop owners where supported. Enforce privileged access and authorization on the server. If MFA cannot be enforced for a role, document the compensating control and do not expose privileged operations through client-only checks. |
| D14 | **Approved** | Use synthetic accounts, shops, reservations, and documents only. |
| D15 | **Approved with clarification** | Reject files when required validation fails or is unavailable. Do not state that a PDF is malware-free unless an appropriate scanning process supports that claim. |
| D16 | **Approved** | Critical state changes must use secure server-side operations/RPCs rather than unrestricted direct client writes. |
| D17 | **Approved** | Use `security_invoker` views where appropriate and verify their authorization behavior. Do not create views that bypass RLS. |
| D18 | **Revised** | Audit sensitive document access and privileged actions with actor, action, affected reservation/document reference, timestamp, outcome, and reason where exceptional access is granted. **Routine platform-administrator browsing of student documents is prohibited.** Exceptional access must be justified, time-limited, authorized, and audited. |
| D19 | **Approved as proposed architecture; implementation pending Phase 8B approval** | Use **Firebase Cloud Messaging (FCM)** as the proposed no-cost browser push delivery service, subject to verification of current Firebase terms, web support, quotas, and setup. Supabase remains the primary database, authentication, and storage backend. Dispatch must be server-side through a secured Supabase Edge Function or approved backend; FCM service-account credentials and sending secrets never appear in frontend code. Store notification tokens securely, associate them with authenticated users, support refresh/invalid-token cleanup, and provide opt-out/unsubscribe. Payloads use generic text and never expose PDF contents, document names, or sensitive student/reservation details. Do not implement FCM in Phase 0 or Phase 1. |

## 4. Unresolved questions and approved defaults

| ID | Status | Recorded decision/default | Remaining work |
|---|---|---|---|
| U01 | **Approved default** | Treat the initial version as an academic prototype. Use hosting only within applicable terms. Production/commercial use requires separate review. | Recheck hosting terms at deployment. |
| U02 | **Approved default** | Use seeded or manually provisioned demo accounts. Keep public registration disabled. | Define seed accounts in Phase 3. |
| U03 | **Approved default with clarification** | Use synthetic PDFs only until secure validation and scanning are available. Clearly document that the prototype does not guarantee malware-free files. | Select validation/scanning approach before Phase 6. |
| U04 | **Approved default** | Do not introduce a third-party scanning service until privacy, retention, security, and terms are reviewed. | Provider decision remains open. |
| U05 | **Approved default** | Initial limits: 10 MB, 100 pages, 5 copies. Enforce server-side and test later. | Tests in Phases 5–6. |
| U06 | **Approved default** | Use one-hour slots with configurable capacity. | Tests in Phase 4. |
| U07 | **Revised** | Capacity lifecycle: hold at `ready_for_review` for 15 minutes; `accepted`, `queued`, `printing`, and `ready_for_pickup` keep capacity; `completed` keeps capacity until slot end; `rejected`, `cancelled`, `expired`, and `failed` release exactly once; `draft`, `uploading`, `pending_scan`, and `awaiting_capacity` hold no capacity. Expired holds are released by a reliable server-side cleanup. No indefinite holds. | Concurrency/expiry tests in Phase 5. |
| U08 | **Approved default** | One owner per shop with authorized manager/staff roles. | UI/role tests in Phase 4. |
| U09 | **Approved default** | One PDF per reservation. | Enforce in Phase 6. |
| U10 | **Approved with clarification** | Shop users may see necessary reservation **metadata** before acceptance, but must not access the document itself until the reservation is in an authorized state: `accepted`, `queued`, `printing`, or `ready_for_pickup`. Access is server-authorized on every request and protected against IDOR/BOLA. | Cross-tenant/storage tests in Phases 6–7. |
| U11 | **Approved default** | Allow cancellation before printing begins, subject to a validated state transition and capacity release. | State tests in Phase 5. |
| U12 | **Approved for prototype, not final production** | Prototype defaults: delete documents 24 hours after terminal reservation state; retain metadata 90 days; retain audit events 180 days. Review before production or real student data. | Retention job tests in Phase 6/9. |
| U13 | **Approved default** | Sanitize filenames and do not display original filenames by default. | Implement in Phase 6. |
| U14 | **Approved default** | Avoid exposing unnecessary PDF metadata. Strip it where safely supported or do not disclose it to unauthorized users. | Implement/test in Phase 6. |
| U15 | **Approved default** | Use controlled manual account deletion for the prototype, with documented handling of associated data. | Procedure in Phase 8/10. |
| U16 | **Approved with limitation** | Database audit logs are acceptable for the prototype, but privileged database actors may alter them. Do not represent them as tamper-proof. | Document; no hash chain in prototype. |
| U17 | **Revised** | Require MFA for platform administrators and shop owners where supported. | Verify provider MFA support in Phase 3/8. |
| U18 | **Revised** | No email or SMS notifications initially. Include optional browser push via FCM, pending verification of support, terms, setup, and quotas. Users can opt out. Payloads must not expose document names, PDF contents, or sensitive student/reservation details. | Requires separate Phase 8B approval. |
| U19 | **Approved with strict control** | Platform administrators must not routinely browse student documents. Exceptional access requires a valid reason, explicit authorization, limited duration, and an audit trail. | Implement/test in Phase 8. |
| U20 | **Approved default** | Use a clearly marked privacy contact placeholder during development. Do not deploy publicly until a valid privacy/support contact is supplied. | Required before public deployment. |
| U21 | **Approved default** | No custom domain is required for the prototype. | Revisit at deployment. |
| U22 | **Approved default** | No native mobile app or public API initially. The web interface should be responsive. | — |
| U23 | **Approved with clarification** | Use provider-level and server-side rate limiting where appropriate. Do not rely solely on frontend restrictions. | Implement in Phase 8. |
| U24 | **Approved default** | Do not implement hash-chained logs in the initial prototype. Clearly document the audit-integrity limitation. | Documented. |
| U25 | **Approved default** | Seed one approved demo shop and one pending demo shop for testing approval workflows. | Seed in Phase 3/8. |
| U26 | **Approved default** | Allow up to three drafts and one active capacity hold per student initially. Enforce limits server-side. | Implement in Phase 5/6. |
| U27 | **Approved default** | Do not expose private shop contact information unnecessarily. Use platform-mediated communication or approved contact fields. | Implement in Phase 2/7. |
| U28 | **Approved default** | Use a support contact placeholder during development. Require a valid support contact before public deployment. | Required before public deployment. |

## 5. Limitations

| ID | Status | Recorded limitation / decision |
|---|---|---|
| L01 | **Approved** | Supabase Free may pause after inactivity. Document the behavior, verify current policy, and keep the demo active before use. |
| L02 | **Approved** | No automatic backups on the free tier. Export manually before demos, and do not use the prototype as the sole repository for important real data. |
| L03 | **Approved** | Provider log retention is limited (about 1 day on Supabase Free in the reviewed terms). Persist security-relevant events in `audit_events`. |
| L04 | **Approved** | Storage, egress, database, function, and build quotas are finite. Verify current provider limits before implementation/deployment. |
| L05 | **Approved** | No certified malware scanning. State this clearly and restrict documents to controlled synthetic files until validation/scanning is implemented. |
| L06 | **Approved** | No production SLA, DDoS guarantee, or comprehensive support on free-tier infrastructure. |
| L07 | **Approved** | Browser session storage can be exposed by XSS. Use secure authentication/session practices, CSP, and safe rendering; never store privileged secrets in browser storage. |
| L08 | **Approved** | PDF parsing and page counting may vary. Reject malformed or unsupported documents safely and fail closed. |
| L09 | **Approved** | Prototype constraints: one PDF, one shop, and one slot per reservation. |
| L10 | **Revised** | Payments, email/SMS, and printer integration remain out of scope. Browser push via FCM is proposed; it requires permission, service-worker setup, server-side sending, token lifecycle management, and compatible browsers/devices. Delivery is not guaranteed, and in-app status is authoritative. Verify current provider terms and limits before implementation. |
| L11 | **Approved** | No legal privacy certification. Technical controls do not by themselves establish legal compliance; conduct an appropriate privacy/legal review before real deployment. |
| L12 | **Approved** | Provider terms, quotas, and features may change and must be rechecked. |
| L13 | **Approved** | Database-only audit logs are not tamper-proof against privileged actors. Do not represent them as immutable. |
| L14 | **Approved** | Account deletion is manual in the prototype. Verify associated storage objects, metadata, and push tokens are cleaned up. |
| L15 | **Approved** | No multi-region or comprehensive disaster-recovery guarantee. |
| L16 | **Approved with clarification** | Perform basic accessibility checks during development. Comprehensive accessibility auditing has not yet been completed. |

## 6. Phase 0 change control

**Approved in full.**

- Changes to scope, roles, reservation lifecycle, capacity, retention, or hosting require documentation updates.
- Third-party services and packages require provenance, terms, and license review.
- Do not weaken RLS, authentication, validation, rate limits, or tests without explicit approval.
- Destructive migrations require approval, backup/export consideration, and rollback planning.

## 7. Glossary

**Approved in full**, with additions for the revised scope:

| Term | Meaning |
|---|---|
| RLS | PostgreSQL Row Level Security |
| RPC | A database function called through the API |
| Signed URL | A short-lived, scoped storage URL; a bearer capability |
| IDOR/BOLA | Insecure direct object reference / broken object-level authorization |
| Quarantine | A state where an uploaded file is stored but not available for use |
| Synthetic data | Fake data created for testing/demo, not real personal data |
| OWASP ASVS | OWASP Application Security Verification Standard |
| Philippine Data Privacy Act | Philippine data protection law; review required before real data |
| Workload unit | One monochrome printed side; color uses a configurable multiplier |
| Capacity hold | Capacity reserved for a `ready_for_review` reservation until it is accepted or expires |
| FCM | Firebase Cloud Messaging, the proposed browser push delivery service |
| Push subscription/token | A browser/device registration token used by the server to send push messages |
| Notification outbox | A server-only queue of notification events awaiting dispatch |

## 8. Push notification scope (approved as proposed; implementation pending)

### 8.1 Proposed events

- Reservation submitted → notify the relevant shop.
- Reservation accepted or rejected → notify the student.
- Reservation ready for pickup → notify the student.
- Reservation completed → notify the student.
- Reservation cancelled → notify the shop when applicable.
- Shop approval or rejection → notify the shop owner.

### 8.2 Required controls

- Optional, explicit browser permission; no notification is required to use the platform.
- In-app reservation status remains authoritative; push delivery is best-effort.
- Server-side dispatch only; FCM service-account credentials and sending secrets never reach the frontend.
- Store tokens server-side, associate with authenticated users, support refresh, invalid-token cleanup, and opt-out.
- Authorization-check every event recipient and payload.
- Generic payload text: no PDF contents, document names, filenames, or sensitive student/reservation details.
- Rate-limit notifications and prevent notification spam.
- Verify current Firebase terms, browser support, quotas, and data-processing/retention terms.
- Do not implement FCM or configure Firebase credentials in Phase 0 or Phase 1.

### 8.3 Implementation gate

FCM work belongs to a separately approved **Phase 8B** (after core workflows and admin controls, before hardening), not Phase 0 or Phase 1. It requires its own review and acceptance criteria.

## 9. Phase 1 boundary

**Approved with strict limitation.**

Phase 1 may include:

- React + JavaScript + JSX + Vite setup.
- Folder structure.
- Strict linting and formatting.
- Environment variable examples.
- Basic routing/layout foundation.
- Testing framework setup.
- Safe Supabase configuration placeholders.
- Documentation and initial checks.

Phase 1 must **not** implement:

- Full authentication workflows.
- Shop onboarding/approval features.
- Reservation lifecycle.
- Document uploads.
- Signed URL workflows.
- Capacity management.
- Messaging.
- Full dashboards.
- Production deployment.
- FCM/push notification implementation or Firebase credential setup.

Do not proceed beyond Phase 1 without explicit user review and approval.

## 10. README consistency

1. **JavaScript vs TypeScript is resolved in favor of JavaScript.** `README.md` Phase 1 has been corrected from "TypeScript" to "JavaScript (JSX)"; the stack section and master prompt already required JSX. TypeScript/typecheck wording in the plan was changed to JavaScript/static checks.
2. **Push notifications are a later optional addition.** The README's "Notifications, if later added" language remains compatible; it now also notes an optional, separately approved Phase 8B for FCM. FCM is not implemented in Phase 1.
3. **Free-tier and hosting statements remain tentative.** The README already requires rechecking provider terms; this document adds the specific limits observed on 2026-12-09.
4. **Phase boundaries remain aligned with the README.** Phase 1 is scaffold-only; backend, uploads, reservations, and FCM are later phases.
5. **Lifecycle and capacity wording is aligned.** The README lifecycle line now includes `awaiting_capacity`, and the plan documents the 15-minute hold with reliable server-side expiry.
6. **Synthetic-data rule remains in force.** No real student documents or personal data in any phase of the prototype.

## 11. Remaining blockers and open items

### 11.1 Blocking final Phase 0 approval

- None technical. The review decisions are incorporated; **final Phase 0 approval is pending**.

### 11.2 Blocking Phase 1

- None technical, other than final Phase 0 approval.
- Phase 1 must stay within the boundary in Section 9.

### 11.3 Blocking or required before later phases

| Item | Needed by | Status |
|---|---|---|
| FCM terms, browser support, quotas, and security review | Phase 8B approval | Open |
| Scanner/validation approach, or explicit synthetic-only mode | Phase 6 | Open |
| Privacy contact placeholder replaced with a valid contact | Public deployment | Open |
| Support contact placeholder replaced with a valid contact | Public deployment | Open |
| Hosting terms and quotas rechecked | Phase 10 | Open |
| MFA availability for shop owners verified | Phase 3/8 | Open |
| Accessibility audit | Phase 9/10 | Open; basic checks only in development |
| Audit-integrity limitation disclosed | Phase 8/9/10 | Accepted limitation |
| No production/real-data readiness | All phases | Explicitly out of scope |

### 11.4 Known limitations retained

- Supabase Free may pause after 7 days of inactivity and has no automatic backups.
- Provider logs have limited retention (currently about 1 day on Supabase Free).
- Free-tier storage, egress, database, and function quotas are finite.
- No certified malware scanning; uploads are disabled or synthetic-only until Phase 6.
- No production SLA, DDoS guarantee, or comprehensive support.
- Browser session storage can be exposed by XSS; CSP and safe rendering reduce but do not eliminate the risk.
- PDF parsing/page count may vary; malformed/unsupported documents are rejected.
- One PDF, one shop, one slot per reservation.
- No payments, email/SMS, or printer integration. FCM push is proposed and best-effort.
- No legal privacy certification; review required before real data.
- Provider terms may change.
- Database-only audit logs are not tamper-proof against privileged actors.
- Manual account deletion is not scalable.
- No multi-region disaster recovery.
- Accessibility testing is basic, not a comprehensive audit.
- Push notifications require browser permission and compatible devices; delivery is not guaranteed.

## 12. Final approval checklist

- [x] User review decisions incorporated.
- [x] Revised items recorded as explicit decisions.
- [x] Limitations L01–L16 recorded with approvals/clarifications.
- [x] JavaScript chosen over TypeScript.
- [x] Shop staff implicit-trust assumption removed.
- [x] Routine admin document browsing prohibited.
- [x] Upload fail-closed/synthetic-only rule retained.
- [x] Push notifications recorded as proposed Phase 8B, not Phase 1.
- [x] Phase 1 boundary recorded.
- [x] Remaining open items kept visible.
- [ ] Final Phase 0 approval.
- [ ] Phase 1 authorization to begin.
