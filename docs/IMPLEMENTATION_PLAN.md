# Implementation Plan

- **Status:** Phase 0 review incorporated — awaiting final Phase 0 approval
- **Date:** 2026-12-09 (updated after user review)
- **Rule:** One phase per request. A phase is complete only when its acceptance criteria are met, checks are run and reported truthfully, security is reviewed, docs are updated, and the user approves the next phase.

## 0. Phase map

| Phase | Name | Primary outcome | Depends on |
|---|---|---|---|
| 0 | Discovery, boundaries, threat model | Agreed scope, architecture, data model, threat model, controls, plan | — |
| 1 | Project scaffold and quality baseline | React JSX + Vite app, lint/format/test/build/CI, shell and route placeholders | 0 |
| 2 | UI design system and public shop discovery | Presentation-ready mock UI, accessible and responsive | 1 |
| 3 | Supabase schema, auth, authorization | Secure backend foundation, RLS, cross-tenant denial tests | 1, 2 |
| 4 | Shop management and capacity | Authorized shop profile/hours/capacity/intake management | 3 |
| 5 | Reservation engine and concurrency | Atomic reservation submission and lifecycle | 3, 4 |
| 6 | Secure upload and document delivery | Private PDF upload, quarantine/scan, signed access, retention | 3, 5 |
| 7 | Student and shop workflows | End-to-end authorized workflows | 4, 5, 6 |
| 8 | Admin and abuse controls | Minimum audited admin operations and rate limits | 3, 5, 6, 7 |
| 8B | Optional browser push notifications (separate approval) | Server-side FCM push with opt-in, generic payloads, token lifecycle | 3, 7, 8 |
| 9 | Security hardening and verification | OWASP/ASVS review, scans, headers, recovery tests | 1–8B |
| 10 | Demo deployment and presentation | Safe synthetic demo, reset, limitations disclosed | 9 |
| 11 | Post-demo evaluation | Decision gate for real onboarding | 10 + feedback |

Phases 0–2 use mock data. No real backend credentials are required to view the safe demo shell.

## 1. Phase 0 — Discovery, boundaries, threat model

**Goal:** Establish scope and architecture without implementing product features.

### Deliverables

- `docs/ARCHITECTURE.md`: scope, roles, workflows, lifecycle, capacity model, stack, deployment.
- `docs/DATA_MODEL.md`: entities, constraints, relationships, RLS intent.
- `docs/THREAT_MODEL.md`: assets, boundaries, threats, mitigations, residual risks.
- `docs/SECURITY_CONTROLS.md`: authorization matrix and control requirements.
- `docs/PRIVACY_AND_RETENTION.md`: data inventory, retention, deletion, privacy risks.
- `docs/IMPLEMENTATION_PLAN.md`: this plan.
- `docs/ASSUMPTIONS_AND_DECISIONS.md`: assumptions, open decisions, limitations.
- ADRs for stack, authorization, document handling, capacity/holds.
- `docs/PHASE_LOG.md` with the Phase 0 entry.
- `SECURITY.md`.

### Acceptance criteria

- [x] Repository inspected; empty except `README.md`; no Git repo; no existing docs.
- [x] Prototype scope, roles, lifecycle, print options, capacity model, and demo assumptions documented.
- [x] Architecture and data-flow diagrams proposed.
- [x] Threat model covers document confidentiality, account takeover, cross-shop access, malicious uploads, booking abuse/races, secret leakage, and storage/service exhaustion.
- [x] Security controls and authorization boundaries documented.
- [x] Privacy/retention plan documented.
- [x] Free-tier restrictions and deployment target researched and documented with caveats.
- [x] Phased plan with acceptance criteria documented.
- [x] Assumptions, unresolved decisions, and limitations documented.
- [x] User review decisions (assumptions, architecture/security decisions, defaults, limitations, change control, glossary) incorporated.
- [x] JavaScript/JSX resolved in favor of JavaScript; README updated.
- [x] Phase 1 boundary recorded: scaffold only, no product features.
- [x] No application features, scaffold, dependencies, or migrations created.
- [ ] User gives final approval of Phase 0.
- [ ] User authorizes Phase 1.

### Checks

- Documentation review only. No code, tests, build, or deployment was run. Free-tier terms were checked on 2026-12-09 via provider pages; re-verify at deployment time.

### Exit gate

User approval of scope, architecture, data model, threat model, and plan before Phase 1.

## 2. Phase 1 — Project scaffold and quality baseline

**Goal:** Establish maintainable foundations without product features.

### Allowed

- React + JavaScript + JSX + Vite setup.
- Folder structure.
- Strict linting and formatting.
- Environment variable examples.
- Basic routing/layout foundation.
- Testing framework setup.
- Safe Supabase configuration placeholders.
- Documentation and initial checks.

### Not allowed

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

### Deliverables

- Vite React app using **JavaScript + JSX** (not TypeScript).
- Folder structure from `docs/ARCHITECTURE.md`; minimal route placeholders and accessible layout shell.
- ESLint + Prettier (or equivalent), environment validation, `.env.example` with placeholders only.
- Vitest + React Testing Library; one smoke test.
- `.gitignore`, lockfile, README run instructions.
- GitHub Actions: install, lint, format check, unit tests, build, secret scan, dependency audit.
- Basic security headers configuration for the chosen host, if applicable at this phase.
- `docs/PHASE_LOG.md` updated.

### Acceptance criteria

- [ ] `npm install`, `npm run dev`, `npm run lint`, `npm run test`, and `npm run build` succeed locally (exact commands recorded).
- [ ] App renders a responsive shell and placeholder routes; no backend credentials required.
- [ ] `.env.example` contains placeholders only; no secrets committed.
- [ ] CI runs lint, tests, and build on a pull request.
- [ ] No uploads, reservations, auth, or database calls implemented.
- [ ] Dependency provenance reviewed; no unreviewed skill/package installed.
- [ ] User approves Phase 1.

### Security gate

No service-role key, no privileged credential, no real data. Secret scan clean. CI uses least privilege.

## 3. Phase 2 — UI design system and public shop discovery

**Goal:** Presentation-ready interface using mock data only.

### Deliverables

- Student landing page, shop cards, shop detail, availability display, responsive navigation.
- Reusable accessible components: buttons, forms, dialogs, alerts, loading/empty/error states.
- Mock data module clearly labeled as demo; no persistence.
- Accessibility pass: keyboard, labels, focus, contrast, reduced motion.
- Responsive layouts for mobile/tablet/desktop.

### Acceptance criteria

- [ ] Mobile/tablet/desktop layouts verified (screenshots or manual checklist).
- [ ] Core navigation and forms usable by keyboard; visible focus states.
- [ ] Loading, empty, and error states implemented.
- [ ] Mock data clearly marked; no implication that availability is live.
- [ ] No uploads, reservations, auth, or database writes.
- [ ] Lint/test/build pass.
- [ ] User approves Phase 2.

### Security gate

No user content rendered as HTML. No secrets. No backend calls beyond safe public config.

## 4. Phase 3 — Supabase schema, authentication, authorization

**Goal:** Secure backend foundation before sensitive functionality.

### Deliverables

- Migrations for `profiles`, `platform_admins`, `shops`, `shop_members`, `shop_hours`, `capacity_slots`, `reservations`, `reservation_documents`, `reservation_status_history`, `audit_events`, `idempotency_keys` (as scoped).
- RLS enabled with deny-by-default policies.
- Helper functions with pinned `search_path`.
- Auth: email verification, password reset, session handling; MFA required for platform admins and shop owners where supported.
- Bootstrap admin procedure (manual/reviewed, not client).
- SQL/RLS tests for anonymous, student A/B, shop A/B, admin.
- Service-role usage restricted to server-side tests/functions.
- Demo seed data (synthetic).
- Notification tables are deferred to Phase 8B; no FCM setup in Phase 3.

### Acceptance criteria

- [ ] Anonymous access denied where intended.
- [ ] Student A cannot read/update Student B's profile, reservations, documents, or history.
- [ ] Shop A cannot access Shop B's reservations, capacity, members, or documents.
- [ ] Users cannot self-promote to shop owner/manager/staff or platform admin.
- [ ] MFA is enforced for platform admins and shop owners where supported, or a documented compensating control exists.
- [ ] Forged JWT metadata/role claims do not grant access.
- [ ] RLS tests run against the database/API, not just UI.
- [ ] Auth flows work with a synthetic account; no real data.
- [ ] Lint/test/build/CI pass.
- [ ] User approves Phase 3.

### Security gate

No broad `authenticated` read policies. No service-role key in client. Admin grant separate from profiles. Audit for membership/admin changes.

## 5. Phase 4 — Shop management and capacity

**Goal:** Authorized shop owners/staff manage intake.

### Deliverables

- Shop profile edit, hours, slot generation, capacity per slot/day, workload ceiling, pause/resume.
- Staff membership with constrained roles and revocation.
- Server validation for ownership, membership, and capacity values.
- Audit events for sensitive changes.
- UI for authorized shop staff only (server-enforced).

### Acceptance criteria

- [ ] Only authorized staff can manage their shop.
- [ ] Cross-shop edits denied by API/DB.
- [ ] Closed/paused slots cannot be booked or submitted.
- [ ] Capacity values validated server-side; negative/zero/oversized rejected.
- [ ] Membership changes audited; revoked staff lose access immediately.
- [ ] UI availability is informational; server revalidates.
- [ ] Lint/test/build/CI pass.
- [ ] User approves Phase 4.

### Security gate

Shop tenancy tests pass. No client-supplied shop ID trust. No direct table writes for capacity/membership.

## 6. Phase 5 — Reservation engine and concurrency

**Goal:** Reliable reservation creation and lifecycle.

### Deliverables

- State machine and transition RPC/trigger.
- Server-side workload calculation from validated document metadata and options.
- Atomic capacity allocation with row locking/conditional update.
- Idempotency for submission and release.
- Reliable server-side expiry cleanup for 15-minute holds (`pg_cron`, scheduled Edge Function, or approved job); idempotent release.
- Revalidation of shop status, intake, slot time, quotas, capacity, and document validity.
- Status history and audit events.
- Tests: races, retries, invalid transitions, double release, expiry cleanup, forged inputs.

### Acceptance criteria

- [ ] Simultaneous submissions cannot oversubscribe capacity.
- [ ] Client cannot forge workload, page count, color multiplier, shop assignment, slot, or status.
- [ ] Invalid transitions fail atomically with no partial writes.
- [ ] Cancel/reject/expire/fail releases capacity exactly once.
- [ ] Expired holds are released by the scheduled cleanup, and repeated cleanup does not double-release.
- [ ] Duplicate idempotent requests return the original result.
- [ ] Status history and audit events created for every transition.
- [ ] Concurrency tests pass repeatedly (not flaky).
- [ ] Lint/test/build/CI pass.
- [ ] User approves Phase 5.

### Security gate

RPC-only mutations. `SECURITY DEFINER` review. Capacity invariants. No client trust.

## 7. Phase 6 — Secure upload and document delivery

**Goal:** Handle files privately and safely.

### Deliverables

- PDF-only allowlist with size/page caps.
- Server-issued upload intent, opaque object keys, private bucket.
- Structural validation, page-count extraction, optional malware scanner with quarantine and fail-closed behavior.
- Per-user quotas and abandoned-draft cleanup.
- Short-lived signed download URLs after authorization.
- State-gated shop access: metadata before acceptance; file only in `accepted`, `queued`, `printing`, or `ready_for_pickup`.
- Retention/purge job; deletion verification.
- No logging of contents, signed URLs, tokens, or sensitive metadata.
- Demo fallback if no scanner: synthetic PDFs only and explicit "not malware-scanned" disclosure. Fail closed if validation is unavailable.
- Simplex only initially; duplex is out of scope.

### Acceptance criteria

- [ ] Public/anonymous storage access denied.
- [ ] Cross-student and cross-shop downloads denied.
- [ ] Shop staff are denied the document file before `accepted` and after terminal states.
- [ ] Wrong type, malformed, encrypted, oversized, and over-page-limit files rejected.
- [ ] Scanner/validation failure leaves the file quarantined or unavailable (fail closed).
- [ ] Signed URLs expire; expired/revoked access cannot be reused.
- [ ] Retention/deletion tested and documented.
- [ ] Storage policies and RLS tested directly.
- [ ] UI/API does not claim malware safety without a scanner.
- [ ] Lint/test/build/CI pass.
- [ ] User approves Phase 6.

### Security gate

Bucket private. No public URLs. No service-role key in client. No content/token logging. Quota and cleanup verified.

## 8. Phase 7 — Student and shop workflows

**Goal:** Connect authorized workflows end to end.

### Deliverables

- Student: upload, reservation history, status, cancel, document access.
- Shop: queue, accept/reject, processing states, authorized document access.
- Search/filter/pagination with server limits.
- Loading/error/empty states and user feedback.
- E2E flows with synthetic accounts and PDFs.

### Acceptance criteria

- [ ] Roles see only permitted data/actions.
- [ ] Server validates all mutations; UI hiding is not the control.
- [ ] Errors do not disclose secrets or stack traces.
- [ ] E2E student and shop flows pass with synthetic data.
- [ ] Cross-tenant denial tests still pass.
- [ ] Pagination limits enforced.
- [ ] Lint/test/build/CI pass.
- [ ] User approves Phase 7.

### Security gate

No role leakage. No document access beyond assigned shop. Safe error rendering. Audit for decisions/access.

## 9. Phase 8 — Admin and abuse controls

**Goal:** Minimum operational controls without unrestricted superuser UI.

### Deliverables

- Shop approval/suspension; account abuse handling.
- Strong authentication/MFA and explicit server-side authorization for admin actions.
- Audit for sensitive admin actions and exceptional document access, including a required reason.
- Rate limits for auth, uploads, reservations, expensive queries.
- Safe reporting/account restriction workflow.
- Admin UI limited to scoped actions; no routine document browsing.

### Acceptance criteria

- [ ] Admin privilege is not user-editable.
- [ ] Admin actions require authorization and record actor/action/target/time/outcome.
- [ ] Audit reads are audited and paginated.
- [ ] Rate limits tested.
- [ ] Admin document access is exceptional, reasoned, time-limited, explicitly authorized, and audited; routine browsing is denied.
- [ ] No unrestricted superuser UI or bulk export.
- [ ] Lint/test/build/CI pass.
- [ ] User approves Phase 8.

### Security gate

MFA/admin separation. No secrets in logs. Abuse controls do not create new data exposure.

## 10. Phase 8B — Optional browser push notifications (separate approval)

**Goal:** Add optional, privacy-preserving push notifications without making them authoritative.

**Gate:** This phase does not start without explicit approval after verifying current FCM terms, browser support, quotas, and data-processing terms.

### Deliverables

- Server-side notification outbox and dispatcher.
- Authenticated push-token registration, refresh, invalidation, and cleanup.
- Server-side preference/opt-out enforcement.
- Generic allowlisted templates; no document names, filenames, contents, or sensitive reservation details.
- FCM service-account credentials in server-only secret storage.
- Rate limiting, deduplication, retry/backoff, and attempt caps.
- Service worker that displays generic notifications and opens the app.
- Tests: token lifecycle, cross-user denial, opt-out, payload allowlist, delivery failure.

### Acceptance criteria

- [ ] No FCM credential or sending capability exists in frontend code.
- [ ] Push is opt-in and can be disabled; in-app status remains authoritative.
- [ ] Payloads contain no document or sensitive reservation details.
- [ ] Tokens are server-only, bound to authenticated users, and invalidated on unsubscribe/deletion.
- [ ] Quota/terms review completed and recorded.
- [ ] Lint/test/build/CI pass.
- [ ] User approves Phase 8B.

### Security gate

Server-only credentials. Generic payloads. Opt-out enforced. No sensitive data leaves the platform through push.

## 11. Phase 9 — Security hardening and verification

**Goal:** Verify before demo/public pilot.

### Deliverables

- OWASP Top 10 and selected ASVS review.
- Security headers/CSP configured and tested.
- CORS, session/cookies, CSRF strategy, XSS, injection, IDOR/BOLA, SSRF review.
- Dependency audit, secret scan, lint/typecheck (JS check), tests, build.
- OWASP ZAP against controlled staging only; manual triage.
- Backup/export/restore test, quota/log/incident/deletion review.
- Privacy review and residual-risk register.

### Acceptance criteria

- [ ] No unresolved critical/high finding without explicit documented acceptance and mitigation.
- [ ] Scan results reviewed; false positives justified.
- [ ] Authorization tests pass.
- [ ] Recovery/export and retention verified.
- [ ] Prototype limitations disclosed.
- [ ] User approves Phase 9.

### Security gate

Do not deploy to a public demo with unresolved critical/high findings. Do not claim "fully secure."

## 12. Phase 10 — Demo deployment and presentation

**Goal:** Controlled demonstration with synthetic data.

### Deliverables

- Hosting terms/free-tier limits verified at deployment time.
- Staging/demo deployed with synthetic data.
- Secrets in provider secret stores; HTTPS; security headers.
- Open registration disabled or demo accounts only, as appropriate.
- Prototype notice, privacy notice, support/contact path.
- Reset/reseed procedure.
- Presentation: architecture, journey, security controls, costs, limitations, next steps.

### Acceptance criteria

- [ ] Demo can be safely reset.
- [ ] No real student documents or sensitive data.
- [ ] Free-tier limits and inactivity behavior understood.
- [ ] No claim of production readiness or breach-proof security.
- [ ] Security headers and auth configuration verified.
- [ ] User approves the demo.

### Security gate

Terms reviewed. Secrets not exposed. Demo data synthetic. Incident contact defined.

## 13. Phase 11 — Post-demo evaluation (not automatic)

Proceed only after feedback and hosting/funding decisions.

Possible work:

- Real shop onboarding and consent.
- Privacy impact assessment and Philippine DPA/NPC review.
- Suitable hosting, backups, monitoring, malware scanning, support.
- Incident response and breach notification plan.
- Independent security assessment before handling real documents at scale.
- Payment/notification features only if explicitly approved.

### Acceptance criteria

- [ ] Written go/no-go decision.
- [ ] Legal/privacy review completed.
- [ ] Funding/hosting plan approved.
- [ ] Security assessment completed or explicitly scoped.
- [ ] User approves Phase 11.

## 14. Cross-phase definition of done

A phase is done only when:

1. Scope is implemented exactly; no unrelated features.
2. Acceptance criteria are checked off.
3. Lint, tests, and build are run; results and failures are reported truthfully.
4. Security implications are reviewed against `docs/THREAT_MODEL.md` and `docs/SECURITY_CONTROLS.md`.
5. No secrets, real documents, or sensitive data were added.
6. `docs/PHASE_LOG.md` is updated.
7. Relevant architecture/data/privacy docs are updated.
8. Known issues and residual risks are documented.
9. The user reviews and approves before the next phase.

## 15. Suggested check commands (to be finalized in Phase 1)

```bash
npm run lint
npm run format:check
npm run test
npm run build
npx supabase db reset
npx supabase test db
npx playwright test
npm audit --audit-level=high
```

Exact scripts and test commands will be defined in Phase 1. Do not claim a command passed unless it was run and its output reviewed.
