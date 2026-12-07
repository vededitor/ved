# Compliance GitHub models and client

Port of rank 625, `tooling/compliance/src/github.rs`, pinned to Zed `1ee5d079e0c70319134f3579db345be210b808bb`. The map includes all 53 production declarations, 725 lines and four comment tokens, including the feature-gated Octocrab implementation.

## Behavior

Models preserve optional users, labels, bodies, review states and associations; consuming body replacement; login formatting; author equality (compare logins when both exist, otherwise matching name OR email); signatures; primary-author filtering; metadata defaults; nodes extraction; and removal of exactly one `commit` prefix.

GraphQL errors take precedence over data, join with `; `, and distinguish missing data from empty errors. Queries preserve the original fragment, aliases, SHA order, fields, limits, spacing and newline removal. Typed wire structures preserve renamed/defaulted fields. Generic serde parsing is an external decoder boundary.

The Octocrab branch preserves TLS setup, memory-cache selection, RSA/application setup, first matching installation, error contexts, page size 100, conversions, and stream collection that stops at the first false predicate. It enumerates all organization members before permission fallback, constructs the exact collaborator endpoint, accepts lowercase admin/write, normalizes missing file lists, and writes one label. Native client and stream handles release on success and failure.

## Ownership and native boundaries

Runtime and client leases use upstream sync.arc. Erased retained native implementations enter through an explicit unsafe factory requiring owned captures. Other native arguments are synchronous borrows and results must be independently owned. UnavailableNative provides compilable declarations and explicit missing-service errors.

Cold Task[T] and ClientInitTask owners retain immutable request snapshots and a client/runtime lease. Consuming runners execute local control flow through the host's awaited native-operation boundary. Dropping an unrun task makes no request. HTTP, authentication, serde and actual event-loop suspension remain native services; this module does not supply a network executor or resumable V polling state machine.

Repositories, coauthor iterators and tasks own snapshots rather than storing references inside returned aggregates. This handles the current compiler's aggregate-reference escape limitation conservatively. Named-lifetime accessors borrow their actual owning storage. Coauthor iteration yields owned values; filtering, equality and order are unchanged. Some consuming conversions reconstruct through scoped clones because direct partial aggregate moves released nested owners prematurely in probes. Generic operation/result scopes explicitly release retained payloads where implicit generic cleanup is incomplete.

## Validation

Ten behavior groups cover optional accessors, associations, equality/display, coauthors, defaults, aliases, GraphQL errors/queries, installation selection/cleanup, cold execution/cancellation, native release counters, pagination, predicate stopping, stream errors, API dispatch, parse contexts, files, labels and permission branches. Tests perform no real HTTP or label writes. Full production compilation, normal and ASan/UBSan behavior and imported positive controls use unmodified V ownership mode. Real-API negatives cover a repository view escape, consuming review reuse and native admission. Sanitizer leak detection is disabled; no whole-program leak-free claim is made.
