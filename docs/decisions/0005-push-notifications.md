# ADR 0005 — Optional browser push notifications via Firebase Cloud Messaging

- **Status:** Architecture approved in Phase 0 review; implementation deferred to a separately approved Phase 8B
- **Date:** 2026-12-09
- **Deciders:** Project owner + implementation agent
- **Related:** `docs/ARCHITECTURE.md`, `docs/THREAT_MODEL.md`, `docs/SECURITY_CONTROLS.md`, `docs/PRIVACY_AND_RETENTION.md`, `docs/ASSUMPTIONS_AND_DECISIONS.md`

## Context

The prototype needs a way to tell users that a reservation status changed, without adding email or SMS infrastructure. Browser push is optional and useful, but it introduces an external processor, browser service-worker behavior, device tokens, server-side sending credentials, and new privacy and abuse risks. Push delivery is never guaranteed, and the platform must not depend on it for important updates.

## Decision

1. Use **Firebase Cloud Messaging (FCM)** as the proposed no-cost browser push delivery service, subject to verification of current terms, browser support, quotas, and data-processing requirements before implementation.
2. Keep **Supabase** as the primary database, authentication, storage, and authorization backend. FCM is delivery-only.
3. Dispatch notifications **server-side** from a secured Edge Function or approved backend job. FCM service-account credentials and sending secrets live only in server-side secret storage.
4. Store push tokens server-side, associated with an authenticated user, with hashed lookup and encrypted value. Provide refresh, invalidation, unsubscribe, and account-deletion cleanup.
5. Make push **optional and permission-based**. In-app reservation status remains authoritative. Users can opt out at any time.
6. Use **generic, allowlisted payloads** only: no PDF contents, document names, filenames, or sensitive student/reservation details.
7. Rate-limit, deduplicate, and retry with backoff. Do not promise delivery.
8. Do not implement FCM, configure Firebase credentials, or add notification tables in Phase 0 or Phase 1.

## Consequences

### Positive

- Adds a low-cost status channel without email/SMS infrastructure.
- Keeps consequential data in Supabase; only generic notification text leaves the platform.
- Opt-out and in-app status preserve user control and reliability.

### Negative / risks

- Another processor and credential to secure, review, and rotate.
- Browser permission and service-worker behavior vary by browser/device.
- Tokens can be stolen, stale, or invalid; cleanup is required.
- FCM quotas/terms may change; delivery is best-effort.

## Alternatives considered

- **Email notifications:** deferred; requires provider, deliverability, and template review.
- **SMS notifications:** rejected for cost and privacy.
- **In-app only:** simplest and remains the authoritative fallback; insufficient for background awareness.
- **Self-hosted push service:** rejected for operational burden in a prototype.

## Follow-up

- Verify FCM terms, browser support, quotas, and data processing before Phase 8B.
- Design and test token lifecycle, opt-out enforcement, payload allowlists, and retry behavior.
- Record the Phase 8B approval and evidence in `docs/PHASE_LOG.md`.
