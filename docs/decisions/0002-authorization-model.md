# ADR 0002 — Authorization: deny-by-default RLS + DB-derived roles + separate admins

- **Status:** Accepted in Phase 0 review; final Phase 0 approval pending
- **Date:** 2026-12-09 (updated after user review)
- **Deciders:** Project owner + implementation agent
- **Related:** `docs/DATA_MODEL.md`, `docs/SECURITY_CONTROLS.md`, `docs/THREAT_MODEL.md`

## Context

The platform has three privilege domains: student-owned data, shop-scoped data, and platform administration. Clients are untrusted. A common failure is authorizing from a JWT role claim or a profile field, which enables self-promotion and cross-tenant access. The README requires deny-by-default authorization, tested RLS, and restricted/audited admin access.

## Decision

1. Enable **RLS on every exposed table** in the same migration that creates it.
2. Use **deny-by-default policies**; no `USING (true)` on sensitive tables and no broad "authenticated can read all" policies.
3. Derive authorization from database relations:
   - Student ownership: `student_id = auth.uid()`.
   - Shop scope: active `shop_members` row for the shop.
   - Platform admin: active `platform_admins` row.
4. Store platform admin grants in a **separate `platform_admins` table**, never in `profiles`.
5. Use **`SECURITY DEFINER` RPCs** for multi-row/privileged mutations, with `SET search_path = ''`, fully qualified names, least-privilege ownership, and `EXECUTE` revoked from `PUBLIC`.
6. **Revoke direct writes** on reservations, capacity, membership, status history, and audit tables; mutate only through RPCs/Edge Functions.
7. Use `security_invoker` views for public projections (for example, shop listings) so underlying RLS still applies.
8. Test authorization as anonymous, student A/B, shop A/B, and admin through the database/API, not by hiding UI.
9. Require MFA for **platform administrators and shop owners** where the provider supports it; check session assurance server-side for privileged operations and record it in audit metadata.
10. Do not treat shop staff as implicitly trusted. Membership grants shop scope only; every action still passes server authorization, state validation, and audit.
11. Prohibit routine platform-administrator browsing of student documents. Exceptional access requires a reason, explicit authorization, a limited duration, and an audit event.

## Consequences

### Positive

- Cross-student and cross-shop access is denied by construction, not by UI.
- Role changes and membership revocation take effect immediately.
- Admin privilege is explicit, separate, and auditable.
- RPC-only mutations create a small, reviewable attack surface.

### Negative / risks

- RLS policies and security-definer functions are security-critical and must be reviewed/tested.
- Complex queries may need RPCs or carefully designed views.
- Performance can suffer if policies call expensive helpers; helpers should be stable and indexed.
- Admin access is powerful; audit and MFA reduce but do not eliminate insider risk.
- Not all providers expose equivalent MFA/session-assurance controls; a documented compensating control is required where MFA cannot be enforced.

## Alternatives considered

- **JWT custom claims for roles:** rejected as the source of truth; claims can become stale and are harder to revoke. May be used only as a cache if revalidated.
- **Profile `role` column:** rejected; user-editable and mixes shop/platform roles.
- **Application-only authorization:** rejected; the database/API must enforce it.
- **Single admin superuser with service-role client:** rejected; violates least privilege and exposes keys.

## Follow-up

- Write RLS tests before building workflows.
- Review every `SECURITY DEFINER` function for search-path and privilege issues.
- Document the admin bootstrap and revocation procedure.
- Verify MFA/session-assurance support for admin and shop-owner accounts; document any limitation.
