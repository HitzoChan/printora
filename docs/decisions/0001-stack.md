# ADR 0001 — Stack: React (JSX) + Vite + Supabase + Cloudflare Pages

- **Status:** Accepted in Phase 0 review; final Phase 0 approval pending
- **Date:** 2026-12-09 (updated after user review)
- **Deciders:** Project owner + implementation agent
- **Related:** `docs/ARCHITECTURE.md`, `docs/ASSUMPTIONS_AND_DECISIONS.md`

## Context

The README requires a secure, presentation-ready prototype built in reviewable phases. It specifies React + JavaScript (ES modules) + JSX + Vite, Supabase for data/auth/storage, and a free-tier host. The README's Phase 1 task list originally contained a conflicting "React + TypeScript" line; the stack section and master prompt required JSX. That conflict is resolved in favor of JavaScript/JSX and the README has been corrected. Free-tier terms must be verified and are not a production guarantee.

## Decision

1. Use **React with JavaScript and JSX** (not TypeScript) and **Vite** as the build tool.
2. Use **Supabase** for PostgreSQL, Auth, Storage, and Edge Functions.
3. Use **Cloudflare Pages Free** as a tentative static host for the prototype, subject to current terms and compatibility review before deployment; the host choice is not permanently final.
4. Use **Vitest + React Testing Library + Playwright** and SQL/RLS tests for verification.
5. Pin current stable dependency versions at Phase 1 after review; commit the lockfile.
6. Keep Supabase access in a dedicated client/service layer; only the URL and anon key are public.
7. Use **Firebase Cloud Messaging (FCM)** only as a proposed, separately approved Phase 8B service for optional browser push; it is not part of the Phase 1 scaffold. Verify FCM terms, support, quotas, and data processing before implementation.

## Consequences

### Positive

- Matches the explicit JSX requirement and avoids a TypeScript migration.
- Minimal infrastructure for a prototype; Postgres + RLS + private storage are available.
- Cloudflare Pages static hosting has generous free static request limits and no known non-commercial clause in the reviewed docs.
- Supabase RLS and SQL functions support server-authoritative authorization.
- FCM can provide optional browser push later without replacing Supabase as the system of record.

### Negative / risks

- Supabase Free pauses after 7 days of inactivity, has no automatic backups, and retains logs for 1 day.
- Vercel Hobby is not a fallback for commercial use.
- RLS and `SECURITY DEFINER` functions require careful review and tests.
- Free-tier quotas (500 MB DB, 1 GB storage, 50 MB/file) constrain demo data.
- Provider terms can change; re-verify at deployment.
- FCM adds an external processor and credential/token lifecycle work; push is best-effort and never authoritative.

## Alternatives considered

- **TypeScript:** rejected for Phase 1 because the README stack section and master prompt explicitly require JSX; may be reconsidered only with explicit user approval.
- **Custom API server:** rejected for the prototype; adds hosting, auth, and operational complexity. SQL RPCs + Edge Functions cover transactional and file operations.
- **Firebase:** weaker relational constraints/RLS fit for capacity and multi-tenant authorization.
- **Vercel Hobby:** rejected as default because of the non-commercial restriction.
- **Self-hosted Postgres/object storage:** rejected for cost/operational burden in a prototype.

## Follow-up

- JavaScript/JSX is resolved in favor of JavaScript; do not introduce TypeScript without explicit approval.
- Verify Cloudflare Pages, Supabase, and FCM terms at Phase 1 (only as applicable), again before Phase 8B, and at Phase 10.
- Record exact versions and commands in `docs/PHASE_LOG.md`.
