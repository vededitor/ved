# Node runtime translation

Rank 180 maps `crates/node_runtime/src/node_runtime.rs` at Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`. Production lines 1–1369 are included;
the trailing inline Rust test module is excluded. The manifest records all 56
functions and trait declarations and all 76 real comment tokens. Original
production comments, including inline comments, are retained in
`noderuntime/source_comments.v` with their source line numbers.

## Executable behavior

The V implementation owns the runtime selection loop, options-change cache
invalidation, configured-path and PATH discovery, version checks, managed Node
download/install policy, cheap-error retries and expensive-error caching. It
also implements npm command construction, isolated prefix/current directories,
proxy rewriting decisions, environment selection, package version/executable
parsing, registry response compatibility, cutoff selection, requirement
filtering, prerelease handling, and installation decisions. The three Rust
`NodeRuntimeTrait` implementations are represented by the explicit
`RuntimeInstance.kind` branches; every trait method dispatches on that kind.

The semver value/parser and total ordering execute in V, including prerelease
identifier ordering and the Rust semver crate's build-metadata tie breakers.
`VersionStrategy` borrows the target version with an explicit lifetime. An npm
release requirement is a native, owned semver `VersionReq` handle plus a typed
`matches` callback; filtering, sorting and selection remain in this module.

## Native dependency contract

`Host` provides the imported filesystem, process, platform/environment, Tokio
watch/oneshot, HTTP, archive, `which`, URL and RFC3339 operations. Its operations
complete on the caller's worker/executor. A process adapter must honor
`NpmCommand.kill_on_drop`, apply the provided environment overrides and current
directory, and return exit status separately from process-launch errors. Only
launch/construction errors trigger the managed npm retry. File-not-found must
be returned as `FileError{kind: .not_found}` for package-version queries.

`which_in` must implement the native platform's PATH/PATHEXT search, including
explicit relative paths, and `absolute` must anchor paths without resolving
symlinks. `ProxyUrl` separates the parsed host from its serialized URL;
`proxy_with_ipv4` must preserve credentials, port, path and query while replacing
only the host. The V caller invokes it only for a domain equal to localhost
ignoring ASCII case. `get_download` follows redirects; `unpack_archive` performs
the selected gzip/tar or zip extraction into the supplied destination.

`MissingHost` reports the specific missing dependency for every unimplemented
native operation. Its logging implementation writes the original level and
message to stderr. A native `VersionRequirement` without a matcher fails
explicitly. No source-local branch is replaced by an unconditional success.

## Ownership and synchronization

`NodeRuntime` clones its `sync.arc.Arc[RuntimeCell]`; the ordinary owned payload
contains the HTTP Arc, watch receiver, shell signal, options and cached runtime.
The mutex is initialized after Arc allocation at its final address. A private
`RuntimeGuard['a] implements Owned, Drop` borrows the cell and releases the mutex
explicitly with `drop_owned` on every operation. The cell has no custom Drop,
so recursive destruction reaches its nested owners. Native resource leases
have idempotent destructors and call their release callbacks exactly once.

The Rust async mutex is represented by serialization across the synchronous
worker adapter calls. Host methods must not re-enter the same runtime while
initialization holds this guard. Shared HTTP clones are released before the
runtime owner dies; unavailable instances share their owned error text through
an Arc. All concrete Arc generic arguments are module qualified for combined
module compilation on current upstream V.

Nine behavior cases exercise semver/discovery errors, cutoff/requirement
selection, command/proxy/environment construction, package executables,
installation revalidation, retry versus unsuccessful-exit behavior, watched
options/cache invalidation, exact nested HTTP Arc release, and Rust-compatible lossy UTF-8 replacement. Validation uses
unmodified V 0.5.2 at `ec332e490be962418b1a9fabb43b1f763f8171a1` with
`-ownership -nocache -no-parallel -W`; the manifest records the full production
and AddressSanitizer commands and outcomes.
