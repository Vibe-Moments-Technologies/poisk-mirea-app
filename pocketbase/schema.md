# PocketBase schema and updates

PocketBase is the active backend. Do not create collections from the old manual tables below; migrations in `pb_migrations/` are the source of truth.

## Product schema

- `1796600000_product_v2.js` creates `academic_groups` and `content_types`, adds audience targeting, and tightens organization/user/post access rules.
- `1796600100_form_templates.js` adds owner-scoped form templates.
- `1796600200_form_once_atomic.js` enforces one response per device with a unique database index.
- `1796600300_interest_categories.js` adds optional interest categories.
- `1796600400_test_academic_groups.js` inserts temporary mappings for local/demo testing. Replace them with verified MIREA data before production use.
- `1796600500_security_hardening.js` installs the idempotent anonymous metrics event table and counter triggers.
- `1796600600_form_purposes.js` normalizes empty form kinds to `application`, classifies existing responses by their form and keeps orphans as `unknown`. Existing submissions stay unconfirmed.
- `1796600700_participation.js` splits surveys and survey_answers, application_forms and applications, registration_forms and registrations. A read-only forms index supports post expansion and older clients. The legacy form_responses endpoint dispatches to the same validated insert transaction. Install pb_hooks with this migration and retire form-once.pb.js. Back up the entire PocketBase directory while stopped before migrating. Restore the backup for rollback.
- POST /api/participation/{survey_answers|applications|registrations} accepts form, post (required for applications and registrations), answers and device_id. The client stores the returned receipt locally for applications and registrations. Only its hash is stored on the server. POST status and cancel require the receipt and row ID. Staff review applications and check in registrations using their scoped console session. QR codes contain the ticket code and form ID only.
- When migrating existing covers, copy the old survey files to the corresponding surveys storage directories. The offline demo script handles that copy and then adds sample content. Run it only on a demonstration instance.

Role and post-write policy is enforced both by PocketBase collection API rules and `pb_hooks/lib/access.js`. The web console is only a client; hiding a button does not grant security.

## Safe update procedure

1. Back up the entire PocketBase data directory, including SQLite and uploaded files.
2. Test the migration and hooks on a disposable copy using the same PocketBase version as production.
3. Run `node tools/check-product.cjs` and `pnpm --dir admin test:security`; build the console with `pnpm --dir admin build`.
4. Apply migrations and matching hooks as one release. Keep a rollback backup; destructive access-rule or data changes are rolled back by restoring that backup.
5. Verify anonymous reads, student response creation, and each staff role through the API. Never test destructive operations against production.

The repository does not contain a production database copy or a local PocketBase executable. A source migration is not proof that a live database has been migrated.
