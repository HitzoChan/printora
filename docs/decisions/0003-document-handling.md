# ADR 0003 — Document handling: private bucket, one PDF, quarantine, signed URLs

- **Status:** Accepted in Phase 0 review; final Phase 0 approval pending
- **Date:** 2026-12-09 (updated after user review)
- **Deciders:** Project owner + implementation agent
- **Related:** `docs/THREAT_MODEL.md`, `docs/PRIVACY_AND_RETENTION.md`, `docs/SECURITY_CONTROLS.md`

## Context

Student documents are the highest-sensitivity asset. Public buckets, permanent URLs, client-chosen paths, unchecked uploads, and missing retention controls create confidentiality and abuse risks. The prototype may not have a certified malware scanner on the free tier.

## Decision

1. Use a **private Supabase Storage bucket** (`reservation-documents`); no public access and no `getPublicUrl`.
2. Allow **one PDF per reservation** in the prototype.
3. Enforce **PDF-only** with layered checks: extension, declared MIME, magic bytes, PDF structure, page count, size limit (10 MB), and page limit (100).
4. Generate **opaque object keys** server-side: `reservations/{reservation_id}/{document_id}.pdf`; never use user filenames or email addresses in paths.
5. Issue a **short-lived upload intent** only after ownership/state/quota checks. The client uploads directly to the private bucket using the scoped token; storage RLS also restricts access.
6. **Quarantine** new objects: they are unavailable until validation and scan are clean.
7. **Fail closed** on validation/scan failure; the document remains unavailable and is purged per policy.
8. If no scanner is configured, allow only **controlled synthetic/demo PDFs** with structural validation and disclose "not malware-scanned" in the UI/API. Do not claim malware safety. If required validation fails or is unavailable, **fail closed**.
9. Serve downloads only through an **Edge Function** that authorizes the owner or the assigned shop, writes an audit event, and returns a **60-second signed URL**. Never log or store the URL.
10. Shop staff may see necessary reservation **metadata** before acceptance, but document-file access is limited to `accepted`, `queued`, `printing`, or `ready_for_pickup`. The check is server-side on every request and protected against IDOR/BOLA.
11. Platform administrators have **no routine document access**. Exceptional access requires a reason, explicit authorization, a limited duration, and an audit event.
12. Enforce **retention**: delete documents 24 hours after a terminal state (demo default; 7-day maximum), verify deletion, and clean abandoned drafts.
13. Do not display original filenames by default; do not store document bytes in database rows.
14. Only simplex printing is in scope initially; duplex is out of scope.

## Consequences

### Positive

- Documents are not public or permanently linkable.
- Cross-student/cross-shop access is blocked by RLS, storage policy, and server authorization.
- Validation limits malicious/malformed uploads and storage exhaustion.
- Retention/deletion is explicit and testable.
- The no-scanner fallback is honest rather than unsafe.
- Pre-acceptance metadata access supports triage without exposing the file.
- Admin routine browsing is prohibited by design.

### Negative / risks

- Direct-to-storage upload requires careful token/path scoping and a finalize step.
- PDF parsing can be CPU-intensive or buggy; limits/timeouts are required.
- Signed URLs are bearer-like until expiry; keep TTL short and avoid leakage.
- Free-tier storage (1 GB) and no backups limit demo size; deletion errors are possible.
- Without a scanner, the prototype cannot claim malware protection.

## Alternatives considered

- **Public bucket:** rejected outright.
- **Upload through an Edge Function:** possible but constrained by request size/memory; direct signed upload + finalize is more practical.
- **Store files in Postgres:** rejected; bloat, backup, and access-control problems.
- **Permanent signed URLs:** rejected; leakage risk.
- **Client-chosen object keys:** rejected; path traversal/overwrite risk.
- **Pre-signed URLs without audit:** rejected; access must be attributable.

## Follow-up

- Decide scanner provider/terms or explicitly use synthetic-only mode (U03/U04).
- Test anonymous, owner, cross-student, cross-shop, pre-acceptance denial, expired-state denial, expired URL, and quota cases.
- Verify bucket privacy and storage policies in staging.
