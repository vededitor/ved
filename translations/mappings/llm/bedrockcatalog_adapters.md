# Bedrock model catalog adapters

Rank 674 translates all production functions from the pinned `model_catalog.rs`.
Catalog construction preserves streamed-text eligibility, unsupported model
prefixes, active-profile filtering, last duplicate foundation metadata, stable
sorting by destination count and profile id, sorted system model ids, application
ARN identity, all route aliases, global/geographic preference and capability
catalog enrichment. `bedrockcapabilities` supplies the existing sibling logic.

Owned strings and arrays transfer at constructor and result boundaries. Catalog
queries borrow their inputs and clone only returned owned model values. Sorting
uses scalar indices; bounded temporary references into the borrowed arrays are
created in `unsafe` because V rejects addressing an `&[]T` element directly.
These arrays are not mutated or retained. The ownership checker remains enabled.

The AWS SDK client is an explicit `ControlPlane` interface. `start` initiates all
three operations before polling. Profiles use a continuation-token paginator;
listing completion is checked before the deadline, matching biased selection.
The adapter must use nonblocking polls, preserve SDK error details (the translated
`list_error` supplies the source formatting), and cancel outstanding requests on
`cancel`. `MissingControlPlane` reports an explicit missing-adapter error.
The polling driver waits 1 ms between pending polls. AWS authentication, HTTP
requests and the SDK's scheduler remain external dependencies; no network listing
is claimed by these tests.

The comments ledger preserves every original production comment. Behavior tests
cover filtering, geographic ordering/tie breaking, global fallback, application
ARNs, alias lookup, paginator continuation, concurrent request startup, cancellation
on deadline and permission diagnostics. Imported fixtures verify borrowed catalog
reuse and rejection after ownership moves.
