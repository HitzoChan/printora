# Printora — AI Build Guide

> **Purpose:** This is the compact source of truth for AI coding agents. Read this first. Consult linked docs only when the active task needs their details. Prototype only; synthetic data only; not production-ready.

## Goal

Build a responsive multi-shop student print-reservation web prototype. Students discover print shops, submit PDF print jobs, reserve capacity, and track status. Each shop manages its own queue/capacity. Platform admins approve shops and handle abuse/security—not routine document browsing.

## Product boundaries

- Web app only; no native mobile app.
- Roles: Student; Shop Owner/Staff scoped to assigned shop(s); Platform Administrator.
- One PDF per reservation; PDF only; initial server-enforced limits: 10 MB, 100 pages, 5 copies.
- One-hour slots; shop-configurable capacity.
- Store timestamps in UTC; display in `Asia/Manila`.
- Initial prototype excludes payments, printer integration, public API, email, and SMS.
- Optional browser push (FCM) is a separate later decision/phase, not assumed.
- Synthetic users, shops, reservations, and PDFs only. Do not use real student data.

## Stack (do not change without explicit approval)

- React + JavaScript ES modules + JSX + Vite (not TypeScript).
- Supabase: PostgreSQL, Auth, private Storage, Edge Functions/RPC.
- Tentative demo hosting: Cloudflare Pages Free; verify current terms/quotas before deployment.
- Tests: Vitest, React Testing Library, Playwright, SQL/RLS/API authorization tests.
- Private GitHub repository.

## Must-follow security/integrity rules

1. Deny by default. Enable and test RLS for every exposed table at DB/API level.
2. Resolve identity, role, shop membership, ownership, and admin permissions from trusted server/database relations—not client input.
3. Never trust client-provided IDs/roles, shop assignment, status, page count, workload, price, or capacity.
4. Secrets/service-role keys stay server-side. Frontend may contain only public Supabase URL and anon key.
5. Document bucket is private; opaque object keys; short-lived scoped signed URLs only after server authorization. Never log contents, tokens, or signed URLs.
6. Validate and quarantine uploads; fail closed. Until an approved safe scanner/validation path exists, keep uploads disabled or synthetic-only. Never claim malware-free without evidence.
7. Shop staff access only their shop’s records; document download only in allowed reservation states. Admin document access is exceptional, justified, limited, and audited—not routine.
8. Use reviewed server-side RPC/Edge Functions for sensitive mutations; least privilege, idempotency, audit records, server validation.
9. Never disable/weaken RLS, auth, validation, rate limits, or tests to make features work. Never claim “unhackable,” “fully secure,” or “production ready.”
10. Do not commit secrets/real documents; do not destructively reset/migrate data without explicit approval and rollback plan; do not install unreviewed skills/packages/scripts automatically.

## Reservation and capacity invariants

- Server owns lifecycle; clients cannot freely set state.
- States include `draft`, `uploading`, `pending_scan`, `ready_for_review`, `awaiting_capacity`, `accepted`, `rejected`, `queued`, `printing`, `ready_for_pickup`, `completed`, `cancelled`, `expired`, `failed`.
- Hold capacity for 15 minutes at `ready_for_review`; draft/upload/scan/awaiting-capacity consume none.
- Accepted/queued/printing/ready-for-pickup retain capacity. Completed work counts until slot end.
- Rejected/cancelled/expired/failed release capacity exactly once.
- Allocate atomically (transaction/locking or safe RPC), recheck capacity server-side, and use idempotency keys. Reliable server-side cleanup releases expired holds.
- Workload = `ceil(page_count × copies × (color ? color_multiplier : 1))` monochrome printed-side units. Default color multiplier 2.00; shop-configurable 1.00–5.00 and snapshotted. Server computes page count/workload. Duplex is out of scope.

## Phased delivery — strictly one phase at a time

0. **Discovery/design:** confirm scope, architecture, data model, threat/privacy/security docs. Owner approval required.
1. **Scaffold:** Vite React JSX shell, lint/format/static checks/tests/build, env placeholders, Git/CI baseline. No product workflows.
2. **Mock UI:** accessible responsive shell and public shop discovery using mock data; no persisted uploads/reservations.
3. **Backend/auth:** schema, Supabase Auth, RLS, authorization. Prove cross-student/cross-shop denial and no self-promotion.
4. **Shop management:** shop profile/hours/capacity/intake; shop-scoped authorization.
5. **Reservation engine:** states, atomic capacity, expiry, idempotency, release-once.
6. **Documents:** private upload, validation/quarantine, controlled downloads, retention/deletion. Synthetic-only if scanning not approved.
7. **Workflows:** student/shop flows and synthetic E2E tests.
8. **Admin/abuse:** approvals, rate limits, audit, exceptional access.
8B. **Optional FCM push:** separate explicit approval; verified terms/support/quotas, opt-in, token lifecycle, generic payloads; never authoritative.
9. **Hardening:** OWASP checks, scans, accessibility, recovery/privacy verification; document residual risks.
10. **Demo deployment:** synthetic-only resettable demo, HTTPS, verified terms/quotas and valid privacy/support contacts.
11. **Post-demo decision:** real-data use requires separate legal/privacy/security/hosting readiness approval.

## Open gates—do not invent answers

- Phase 0 is documented but final approval is pending; Phase 1 must not start until explicitly authorized.
- Scanner/validation decision or synthetic-only/no-upload mode before Phase 6.
- Verify MFA/session assurance for privileged roles and document compensating controls if unsupported.
- Recheck hosting terms/quotas before deployment.
- Replace privacy/support placeholders before public deployment.
- FCM requires separate review/approval.

## Agent workflow (mandatory)

For every request:
1. Identify the exact authorized phase and inspect repository/current phase log.
2. Read this guide plus only the relevant referenced doc(s); do not load every Markdown file by default.
3. Before coding, summarize current state, scope, plan, likely files, assumptions, and security implications. Ask for approval if phase/scope is not explicitly authorized.
4. Implement only that phase; avoid scope creep and do not jump ahead.
5. Run relevant tests/lint/static checks/build; report exact commands and truthful results. Never fabricate successful checks/deployments/scans.
6. Review diff for secrets, access-control defects, unsafe behavior, and unrelated changes.
7. Update `docs/PHASE_LOG.md` and relevant documentation.
8. Report changes, checks/results, unresolved risks/limitations, and proposed next phase. Stop and wait for approval.

## Documentation lookup (read on demand)

- `docs/IMPLEMENTATION_PLAN.md`: detailed tasks and phase acceptance criteria (consult for current phase).
- `docs/ARCHITECTURE.md`: component/system flows.
- `docs/DATA_MODEL.md`: tables, relationships, constraints, authorization intent.
- `docs/THREAT_MODEL.md` + `docs/SECURITY_CONTROLS.md`: threat scenarios and control verification.
- `docs/PRIVACY_AND_RETENTION.md`: data lifecycle and retention.
- `docs/ASSUMPTIONS_AND_DECISIONS.md` and `docs/decisions/`: defaults, decisions, limitations, ADRs.
- `docs/PHASE_LOG.md`: actual progress and approvals; always inspect before continuing.
- `SECURITY.md`: vulnerability reporting/contributor expectations.

## Immediate next step

Ask the owner to explicitly approve Phase 0. Once approved, ask for authorization to start **Phase 1 only** (scaffold and quality baseline; no auth, DB workflows, reservations, or uploads).
