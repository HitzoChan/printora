# ADR 0004 — Capacity and holds: reserve at review, 15-minute TTL, atomic RPC

- **Status:** Accepted in Phase 0 review; final Phase 0 approval pending
- **Date:** 2026-12-09 (updated after user review)
- **Deciders:** Project owner + implementation agent
- **Related:** `docs/ARCHITECTURE.md`, `docs/DATA_MODEL.md`

## Context

A reservation represents print workload, not just a booking. Shops configure capacity by slot/day and can pause intake. If capacity is checked only in the UI, concurrent requests can oversubscribe a shop. If capacity is held during upload/scan, abandoned or malicious drafts can block legitimate students. The server must be authoritative and release capacity exactly once.

## Decision

1. Capacity is measured in **monochrome printed-side units** per slot: `ceil(page_count × copies × (color ? color_multiplier : 1))`. The default color multiplier is **2.00**, configurable per shop in the range **1.00–5.00**, and snapshotted on the reservation.
2. The server extracts the page count from a validated PDF and computes workload; client page counts, multipliers, and workload values are ignored. Duplex is out of scope initially.
3. A reservation holds capacity only when it transitions to **`ready_for_review`**; drafts, uploads, scans, and `awaiting_capacity` do not hold capacity.
4. If a cleanly validated reservation cannot get capacity, it moves to the retryable **`awaiting_capacity`** state instead of being lost.
5. The default hold TTL is **15 minutes**. A reliable **server-side scheduled cleanup** (for example `pg_cron`, a scheduled Edge Function, or an approved scheduled job) releases expired holds idempotently. No indefinite or client-dependent holds.
6. Acceptance keeps the existing hold; it does not allocate again.
7. Rejection, cancellation, expiry, and failure release capacity **exactly once**. Completed work remains counted until the slot ends to prevent overbooking within the active window.
8. Allocation runs in a **single transactional RPC** that:
   - authenticates the caller and checks ownership;
   - verifies shop approval, intake, slot time, document validity, quota, and state;
   - locks the slot row (`SELECT ... FOR UPDATE`) or uses a conditional `UPDATE` with a capacity predicate;
   - recomputes workload server-side from the validated page count and snapshotted multiplier;
   - increments `reserved_workload_units` only if it stays within `max_workload_units`;
   - writes reservation state and status history atomically;
   - returns a typed result.
9. Use **idempotency keys** for submission and release to make retries safe.
10. A slot's `reserved_workload_units` never exceeds `max_workload_units`, enforced by a CHECK constraint and the RPC.
11. Expiry cleanup is monitored. Failure to release a hold must be detectable and manually recoverable.

## Consequences

### Positive

- Concurrent submissions cannot oversubscribe capacity.
- Abandoned drafts do not hold capacity.
- Clean documents are preserved when a slot is full.
- Capacity release is auditable and idempotent.
- Expiry does not depend on the client staying open.
- The model is explainable for a demo.

### Negative / risks

- A 15-minute review window may be too short for busy shops; configurable TTL is a follow-up.
- Completed work counted until slot end may reduce availability late in a slot.
- High contention can serialize submissions; acceptable for prototype scale.
- `awaiting_capacity` adds a state beyond the README's main path; documented and approved as an extension.
- The color multiplier is a simple approximation; a real shop may need per-option calibration.
- Expiry depends on a scheduled job; scheduler failure must be monitored.

## Alternatives considered

- **Reserve at draft creation:** rejected; abandoned drafts would hold capacity.
- **Check capacity in UI only:** rejected; race conditions and forgery.
- **No hold, accept-then-check:** rejected; shops could accept work beyond capacity.
- **Optimistic version-only update:** possible, but row locking/conditional update is simpler to reason about for this prototype.
- **Release completed capacity immediately:** rejected for the active slot; would allow overbooking.

## Follow-up

- Confirm capacity range, TTL, and multiplier configuration (U05–U07).
- Write concurrency tests with many simultaneous submissions and retries.
- Write expiry-cleanup tests, including repeated cleanup and scheduler failure handling.
- Verify release-once behavior for every terminal transition.
