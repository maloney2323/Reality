\set ON_ERROR_STOP on
-- Passive runtime routines only. Requires existing Calendar/evidence base,
-- delegation, capability schedule/execution and owner evidence-feed schemas.
-- Caller owns the single transaction. Never run on a hosted database for qualification.
\ir reality-external-universe-inquiry-v1.sql
\ir reality-exact-standing-capability-inquiry-broker-v1.sql
