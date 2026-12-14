# Collaboration extension endpoints, rank 992

The two GET routes, all-or-none query constraints, latest-version lookup, unsupported/not-found responses, download accounting before presigning, 307 redirect, and three-minute URL lifetime are translated. The updater lists every page, recognizes source manifest-key shapes, binary-searches the database's sorted known versions, logs and skips individual bad manifests, and inserts the accumulated versions once. Description/schema defaults and publication timestamp precision are retained.

PeriodicTask holds actual Arc owners for application/blob resources. An executor owns the task across each five-minute wait and resumes it; a fetch error is logged before scheduling that wait. Stopping/dropping the task releases those owners. Host calls are synchronous completion boundaries for the Rust awaits; an implementation must await real completion before returning.

Host provides external Axum routing, database calls, AWS listing/get/presign and body collection, cloud_api_types manifest decoding, Rust-compatible semver validation, timestamp conversion, executor scheduling, and logging. MissingHost reports unconnected operations instead of inventing successful downloads. A decoder must validate the source manifest enums and required fields. A timestamp converter must preserve nanoseconds and reject dates outside the time crate's supported range.

Focused tests cover constraint completeness, presigning order/expiry, not-found status, pagination, known-version exclusion, per-manifest failure continuation, and insertion defaults. They make no live network or database requests.
