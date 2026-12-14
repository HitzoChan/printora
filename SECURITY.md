# Security Policy

## Project status

Printora is a **security-first prototype** for a multi-shop document-printing reservation platform. It is not production-ready, has no production SLA, and must not be used with real student documents or sensitive personal data.

The prototype is intended for synthetic/demo data only until a privacy and security review, suitable hosting/provider terms, and a real-data readiness decision are completed.

## Reporting a vulnerability

Please report suspected vulnerabilities privately. Do **not** open a public issue with exploit details, personal data, documents, tokens, or screenshots containing secrets.

Preferred channels:

1. Open a **private GitHub security advisory** for this repository, if available.
2. Contact the project owner through the private channel agreed for the project.

Do not include real student documents, personal data, service-role keys, signed URLs, or access tokens in a report. Use synthetic examples and redact sensitive values.

There is no bug bounty program. Reports are handled on a best-effort basis for this prototype.

## What to include

- A short description of the issue and its impact.
- Affected component/route/function.
- Reproduction steps using synthetic data.
- Whether the issue is already public or actively exploited.
- Suggested mitigation, if known.
- A safe contact method.

## Scope

In scope:

- Authentication and session handling.
- Authorization, RLS, RPC, and storage access control.
- Cross-student and cross-shop data access.
- Reservation state, workload, and capacity integrity.
- Upload validation, quarantine, signed URL, and retention behavior.
- Secret leakage in the browser bundle, logs, or repository.
- Admin authorization and audit.
- Dependency and CI/CD security.
- Privacy issues involving synthetic data or accidental real-data exposure.

Out of scope for the prototype (still report if severe):

- Missing production features (payments, notifications, printer integration).
- Free-tier provider outages or quota limits.
- Social engineering unrelated to the app.
- Denial-of-service requiring large resources beyond the demo scope.
- Findings that require a compromised device or provider account, unless they reveal an app-level control gap.
- Cosmetic issues without a security impact.

## Security expectations for contributors

- Never commit secrets, service-role keys, tokens, or real documents.
- Never make the document bucket public.
- Never disable or weaken RLS, authentication, validation, rate limits, or tests to make a feature work.
- Never trust client-provided user ID, role, shop membership, page count, workload, price, status, capacity, or shop assignment.
- Use synthetic data for tests and demos.
- Review dependencies, GitHub Actions, and third-party skills before use.
- Run lint, tests, build, secret scan, and dependency audit before merging.
- Update `docs/PHASE_LOG.md` with security-relevant changes.

## Disclosure process

1. Acknowledge the report privately.
2. Triage severity and reproducibility.
3. Contain or mitigate; rotate exposed secrets immediately.
4. Fix and add a regression test where feasible.
5. Verify the fix and review for related issues.
6. Document the outcome in the phase log without exposing sensitive details.
7. Credit the reporter if they wish.

Do not claim the system is "unhackable," "fully secure," or "production ready." Security is a set of verifiable controls and residual risks, not a guarantee.

## Related documents

- `docs/THREAT_MODEL.md`
- `docs/SECURITY_CONTROLS.md`
- `docs/PRIVACY_AND_RETENTION.md`
- `docs/ASSUMPTIONS_AND_DECISIONS.md`
