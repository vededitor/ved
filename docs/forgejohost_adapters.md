# Forgejo hosting provider translation

This module translates rank 765, `crates/git_hosting_providers/src/providers/forgejo.rs`,
at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. All fourteen production
functions and all six production comment tokens are retained. The provider,
remote parsing, URL construction, response validation, JSON decoding and avatar
selection are implemented in V.

## Ownership and asynchronous work

`Forgejo`, URL values, parsed remotes and permalink parameters own their strings.
Read operations borrow receivers; source operations taking owned Rust values
consume V values. Explicit clones make independent copies.

`AvatarTask` represents the pending avatar future. Creating the task consumes
the commit and one real `sync.arc.Arc[HttpClient]` owner. It takes immutable
snapshots of the provider and borrowed repository names so pending work can
safely outlive the creator. This replaces Rust future borrows because current V
does not reliably reject all escaped reference fields. `run()` consumes the
task, invokes the HTTP service, validates and decodes the response, and releases
its client owner on success or error. Dropping a pending task releases that
owner without making a request. It does not manufacture shared ownership with
raw pointers. Tests verify Arc counts after completion and Weak expiry after
cancellation, and that a task can run after its original input scope has ended.

The missing editor executor can schedule `run()` when ready. The typed HTTP
service's `send` callback returns the complete response and represents the
awaited transport operation; an unconnected service returns an explicit error.
No network requests are made by the default placeholder or by the tests.

## External boundaries

| Rust dependency | V representation |
| --- | --- |
| `url::Url` | Owned `Url`, absolute URL validation and V `net.urllib` resolution/escaping |
| `git::RemoteUrl` | Local parser for URL and scp-style Git remotes |
| Git permalink arguments | Owned typed structures and zero-based `LineSelection` |
| `SharedString` | Owned V string at task transfer |
| `Arc<dyn HttpClient>` | Actual `sync.arc.Arc[HttpClient]` with a typed send callback |
| `std::env::var` | Injectable environment reader, defaulting to `os.getenv_opt` |
| `serde_json` | Strict V `json2` decoding with required source fields |
| `Result<Option<T>>` | Result-returning `AuthorResult`/`AvatarResult` with optional payload |

The URL adapter follows V's RFC 3986 implementation. Hostnames are lowercased;
full WHATWG/IDNA normalization from Rust's external URL crate is not provided.
The self-hosting heuristic, Codeberg-only token header, redirect request flag,
4xx-only HTTP error branch, optional author, and replacement/removal of avatar
query parameters follow the source. Source branches containing `/` are added as
separate URL path segments.

## Validation

Unmodified V 0.5.3 d2e47e4 compiles the full production module with
`-ownership -gc none -no-skip-unused`. Seven behavior groups exercise remote
schemes, self-hosting, links, headers, avatar policies, errors and task lifetime.
Imported positive ownership controls and rejection fixtures cover task reuse
and client use after transfer. Native HTTP scheduling and live service behavior
require the external callback integration.
