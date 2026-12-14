# Privacy and Retention

- **Status:** Phase 0 review incorporated — awaiting final Phase 0 approval
- **Date:** 2026-12-09 (updated after user review)
- **Scope:** Prototype using synthetic/demo data only. This is not legal advice and is not a privacy impact assessment for real student data.

## 1. Privacy position

The prototype must use synthetic student accounts, demo shops, and non-sensitive sample PDFs. It must not store real student documents, identity documents, grades, medical information, or other sensitive personal information until:

1. A privacy and security review is completed.
2. Hosting and processor terms are confirmed suitable for the intended use.
3. Philippine Data Privacy Act / National Privacy Commission obligations are reviewed with qualified advice.
4. Retention, deletion, incident response, and data subject request processes are operational.

The UI and demo materials must clearly state that this is a prototype and that real documents should not be uploaded.

## 2. Data inventory

| Data | Where stored | Purpose | Classification | Minimum needed |
|---|---|---|---|---|
| Account ID | `auth.users`, `profiles.id` | Identity and ownership | Internal identifier | Yes |
| Email address | `auth.users` | Sign-in, verification, reset | Personal data | Yes |
| Display name | `profiles.display_name` | UI identity | Personal data | Yes |
| Password hash | Supabase Auth | Authentication | Secret credential | Managed by provider |
| Shop name/description/address/city | `shops` | Public discovery | Business data; may be personal if sole proprietor | Yes |
| Shop contact email/phone | `shops` | Operations | Personal/business contact | Optional |
| Shop membership/role | `shop_members` | Authorization | Internal/role data | Yes |
| Capacity/hours | `shop_hours`, `capacity_slots` | Scheduling | Business data | Yes |
| Reservation metadata | `reservations` | Service delivery | Personal data (behavior/history) | Yes |
| Print options/page count | `reservations`, documents | Workload | Personal data (may reveal document size) | Yes |
| PDF document | Private bucket | Printing | Potentially high-sensitivity personal data | Yes, but synthetic only |
| Original filename | `reservation_documents` | Display/debug | May contain personal data | Avoid displaying; optional |
| Scan status/engine | `reservation_documents` | Security | Security metadata | Yes |
| Status history | `reservation_status_history` | Accountability | Personal/behavioral | Yes |
| Audit events | `audit_events` | Security/accountability | Personal data (actor, coarse device) | Yes |
| IP hash | `audit_events` | Abuse investigation | Pseudonymous | Optional |
| Signed URLs/tokens | Not stored | Temporary access | Secret | Never stored/logged |
| Rate-limit keys | `rate_limit_counters` | Abuse prevention | Pseudonymous | Optional |
| Push preference | `notification_preferences` | Opt-in/opt-out | Preference data | Yes, if push enabled |
| Push subscription token | `push_subscriptions` | Browser push delivery | Device identifier / personal data | Yes, if push enabled; encrypted server-side |
| Notification outbox | `notification_outbox` | Reliable dispatch | Event metadata | Minimal; no document data |
| CI/deployment secrets | Secret stores | Operations | Secret | Never in app data |

## 3. Data classification

| Class | Examples | Handling |
|---|---|---|
| **Critical secret** | Service-role key, FCM service-account credentials, scanner API key, CI deploy token, passwords | Secret store only; never browser, logs, Git, or screenshots |
| **High-sensitivity personal data** | Real student PDFs, identity documents, grades, medical data | **Prohibited in prototype.** Synthetic PDFs only |
| **Personal data** | Email, display name, reservation history, shop contact, push subscription token | Minimize, restrict, retain only as needed; encrypt push tokens server-side |
| **Internal** | Membership, capacity, audit metadata | Role-restricted |
| **Public** | Approved shop name/description/city, safe listing fields | Publishable; review for accidental personal data |

## 4. Data minimization

- Collect only email, display name, and authentication data for students.
- Do not collect phone number, address, student number, school ID, birthdate, or government ID in the prototype.
- Do not ask for document titles or descriptions; the file is enough.
- Do not display original filenames by default in shop queues; show page count, size, and document ID.
- Store only coarse device information in audit events; hash/truncate IP addresses.
- Do not add analytics, advertising pixels, session recording, or heatmaps.
- Do not store signed URLs, tokens, passwords, or document contents in logs or database rows.
- Do not duplicate auth email into `profiles`.
- Push notifications are optional and opt-in. Their payloads contain generic text only; no document names, filenames, contents, or sensitive reservation details.
- Store push tokens server-side only, with hashed lookup and encrypted value; invalidate on unsubscribe, logout where supported, or account deletion.

## 5. Retention schedule (provisional)

| Data | Retention | Trigger | Notes |
|---|---|---|---|
| Draft reservation + uploaded document | 24 hours after last activity, or 7 days maximum | Cleanup job | Abandoned drafts purged; object deleted first, then metadata |
| Document for active reservation | Until reservation reaches a terminal state | Completion/rejection/cancel/failure/expiry | Then retention clock starts |
| Document after terminal state | 24 hours (demo) / 7 days maximum | Terminal state | Configurable; shorter is better |
| Quarantined/infected document | Delete immediately after security review; metadata retained without content | Scan failure | Do not serve; do not keep longer than needed |
| Reservation metadata | 90 days after terminal state | Terminal state | Export/support needs; shorter for demo |
| Status history | 90 days after terminal state | Terminal state | Accountability |
| Audit events | 180 days | Event time | Security review; free-tier DB size limits |
| Idempotency keys | 24 hours | Creation | Cleanup job |
| Rate-limit counters | 1–24 hours | Window expiry | Cleanup job |
| Notification preferences | Until account deletion or opt-out | Change/deletion | Minimal row; deleted/invalidated with account |
| Push subscription tokens | Until invalidation, unsubscribe, or account deletion; stale tokens purged after a short grace period | Invalidation | Encrypted server-side; no client access |
| Notification outbox | 30 days after sent/failed/cancelled (provisional) | Terminal outbox status | No document content; purge job |
| Provider logs | Per provider (Supabase Free: 1 day) | Provider | Export security events to `audit_events` if needed |
| Backups | None on Supabase Free | — | Manual export before demo; document limitation |
| Account data | Until account deletion + 30 days | Deletion request | Then purge or anonymize; audit may retain actor ID pseudonymously |

Approved prototype defaults (not final production commitments): documents are deleted **24 hours after a terminal reservation state** (7-day maximum), reservation metadata and status history are retained **90 days** after terminal state, and audit events are retained **180 days**. Revisit before production or any real student data.

Retention values are implementation defaults, not legal commitments. They must be configurable and documented in the UI/privacy notice before any real data is accepted.

## 6. Deletion and purge workflow

### 6.1 Document deletion

1. Mark document `deleted_at` and set `upload_status = 'deleted'`.
2. Delete the storage object (or move to a quarantine/deletion prefix if provider lifecycle rules require it).
3. Verify the object is gone.
4. Retain minimal metadata (document ID, reservation ID, size, deletion time) for audit/accounting if needed; otherwise purge the row.
5. Write an audit event without filename/content.

### 6.2 Account deletion

1. Revoke sessions and memberships.
2. Cancel/close non-terminal reservations according to policy; release capacity.
3. Delete documents and storage objects.
4. Delete or anonymize profile and reservation metadata after the retention window.
5. Retain audit events with actor ID pseudonymized or removed, as required for security.
6. Confirm completion to the user through the support path.

### 6.3 Demo reset

- Drop/recreate the demo database or run a reviewed reset script.
- Delete all objects in the private bucket.
- Reseed synthetic shops, accounts, slots, and PDFs.
- Confirm no real data remains.
- Record the reset date and operator in the phase log.

## 7. Access and disclosure

- Students can access only their own profile, reservations, history, and documents.
- Shop staff can access only reservations/documents assigned to their shop. They may see necessary reservation metadata before acceptance, but document-file access is limited to `accepted`, `queued`, `printing`, or `ready_for_pickup`, and only as needed for the workflow.
- Administrators can access aggregate/security data. Routine document browsing is prohibited; document access is exceptional, reasoned, explicitly authorized, time-limited, and audited.
- No sale, advertising, or unrelated secondary use of data.
- No third-party analytics.
- If a scanner or push provider processes data, disclose the processor, purpose, and retention in the privacy notice; prefer providers that do not retain documents or sensitive payloads.
- FCM receives only generic notification text and push tokens; it must not receive document names, filenames, contents, or sensitive reservation details.
- Legal requests are handled by the project owner with advice; do not disclose without a valid legal basis.

## 8. Privacy risks and mitigations

| Risk | Impact | Mitigation |
|---|---|---|
| Real documents uploaded during demo | High | Synthetic-only notice; demo uploads disabled or restricted; seed data review; reset |
| PDF metadata/filename reveals identity | Medium | Opaque object keys; don't display filenames; strip metadata if feasible; minimal UI |
| Shop staff overreach | High | Membership-scoped access; state-gated document access; audit; least privilege; no bulk download |
| Admin overreach | High | Routine browsing prohibited; exceptional access with reason, explicit authorization, time limit, audit, MFA |
| Signed URL sharing | High | 60-second TTL; no logging; referrer policy; revoke on membership change |
| Push notification exposes document/sensitive details | High | Generic server-rendered templates; allowlist; no filenames/content; payload tests |
| Push token tracking or leakage | Medium | Server-only encrypted storage; hashed lookup; no client listing; invalidate on opt-out/deletion |
| Retention failure | High | Automated purge job; deletion verification; monitoring; documented schedule |
| Backup exposure | High | No automatic backups on free tier; secure manual exports; encrypt exports; delete after use |
| Provider data retention | Medium | Review terms; synthetic data only; minimize; prefer no-retention scanner |
| Log leakage | High | Allowlist logging; redaction; no request bodies; log review |
| Account enumeration | Medium | Generic errors; rate limits |
| Cross-tenant leakage | High | RLS/RPC/storage tests; cross-shop/cross-student denial |
| Data subject request failure | Medium | Support contact; export/delete procedure; prototype limitation notice |
| Free-tier outage/data loss | High | Export before demo; document no-backup limitation; avoid real data |

## 9. Philippine Data Privacy Act considerations (for later phases)

Before handling real personal data, review with qualified counsel:

- Lawful basis for processing (consent, contract, legitimate interest, etc.).
- Transparency notice: what is collected, why, retention, sharing, contact.
- Data subject rights: access, correction, erasure/blocking, objection, portability where applicable, complaint.
- Security measures: organizational, physical, and technical safeguards.
- Breach notification obligations and timelines to the NPC and affected individuals.
- Data processing agreements with Supabase, hosting, scanner, Firebase Cloud Messaging, and any other processor.
- Data localization/transfer considerations.
- Records of processing and retention schedule.
- Privacy impact assessment for processing sensitive document content.
- Whether the platform is a personal information controller or processor, and the shop/student relationship.
- Push notification consent, token retention, and FCM data-processing terms.

This prototype does not claim compliance. The free-tier demo must remain synthetic.

## 10. Incident response and breach handling

1. **Detect:** monitor auth failures, scan failures, denied access, capacity anomalies, unexpected storage usage, and abnormal push sending.
2. **Contain:** disable uploads/notifications, revoke sessions/tokens, rotate keys (including FCM credentials), suspend affected accounts/shops, make the bucket private.
3. **Assess:** determine what data, whose data, how much, and whether notification is required.
4. **Notify:** follow applicable law and provider terms; involve the project owner and qualified advice.
5. **Recover:** restore from exports if available; verify authorization; reseed demo if needed.
6. **Review:** document root cause, controls, and follow-up actions in `docs/PHASE_LOG.md`.
7. **Preserve evidence:** export audit events and relevant logs; do not copy document contents unnecessarily.

## 11. User-facing privacy notice (draft outline)

Before the demo:

- This is a prototype for a class/demo; do not upload real or sensitive documents.
- We collect account email, display name, reservation details, and the demo PDF you upload.
- Demo documents are private and accessible only to you and the authorized staff of the assigned demo shop; they are deleted after the retention period.
- Browser push notifications are optional. If you enable them, we store a device push token and send generic status messages. You can disable them at any time, and in-app status is always available.
- We do not sell data or use advertising analytics.
- Free-tier hosting may pause or lose data; the demo can be reset.
- Contact: `<project owner contact>` for access/deletion questions.
- No claim of production security or legal compliance.

## 12. Open privacy decisions

- Whether to strip PDF metadata on upload.
- Whether to store original filenames at all.
- Exact scanner approach and retention terms, or explicit synthetic-only mode.
- Exact FCM terms, token-retention grace period, and notification-outbox retention (proposal: 30 days).
- Whether account deletion is self-service or manual in the prototype.
- Whether audit events need further pseudonymization on account deletion.
- Which legal entity/contact is responsible for privacy requests.

Resolved for the prototype: documents are deleted 24 hours after a terminal state (7-day maximum); metadata and status history are retained 90 days; audit events are retained 180 days. Shop document-file access is limited to authorized processing states. Push is optional and generic. These are prototype defaults, not final production commitments.
