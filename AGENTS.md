# Garaj

Implement `docs/approved-plan.md` within the reduced scope noted at its top. Public Android/iOS Flutter application, Turkish UI, Supabase backend, manual fuel entry, cloud confirmed fields. Receipt OCR, maps/location and the appraisal UI are out of scope.

## Working rules
- Do not place real credentials or personal data in Git.
- Keep UI, application state, pure domain rules, and local/remote repositories separate.
- Money is integer kurus in Dart and database. Fuel volume uses thousandths of a litre in Dart, exact numeric in SQL. Typed numbers are read exactly or refused, never repaired.
- Use Europe/Istanbul when converting timestamps to reporting dates.
- Keep unknown maintenance data unknown; do not manufacture service history or motor diagnoses.
- Preserve operation IDs on retries and use optimistic versions for edits.
- Only vehicle photos (and appraisal files, whose data model remains) may use private Storage.
- `work/`, SDKs, build outputs and local environment files must not be committed.
- Verify with format, analyze, focused tests and available platform builds. Report external integrations that cannot yet be verified.

## Tools
On the development machine the Flutter SDK is under `../tools/flutter`; the environment it needs is in `docs/DEVAM.md`.

## Collaboration
Respect file ownership assigned to agents; do not rewrite another agent's files without coordination.
