# Extension API v0.1.0 ownership translation

Rank 596 translates the complete production `since_v0_1_0.rs` compatibility host:
33 functions, all versioned conversions and all nine original production comments.

Commands, labels, completion/symbol kinds and unknown numeric variants are retained.
Legacy settings-location conversion deliberately clears the absolute path. HTTP
request conversion borrows its input and creates independent request storage;
method, headers, body and redirect policy are preserved. HTTP header names and
values use token/control-byte validation; a typed native request-builder callback
performs the dependency's URI parsing during conversion, retaining the distinct
streaming trap boundary before send. Buffered fetch rejects
HTTP 4xx/5xx; streaming fetch preserves the original behavior of retaining those
responses. Reads request 8192-byte chunks. Native streams use real Arc-owned Drop
handles, and the resource table releases its retained owners on destruction.
The historical guest drop methods remain no-ops, as in the Rust v0.1.0 host.

`GuestResult[T]` separates extension-visible error strings from host traps. Table
lookup, stream request-conversion and executable-path errors retain their original
trap boundaries. Settings serialize the legacy language/LSP schema and reuse the
translated Unix relative-path normalization, including interior parent components
and literal backslashes. Download
selection preserves uncompressed, gzip, gzip-tar and zip branches and destination
validation before writing.

`NativeHost` declares missing Wasmtime/worktree delegates, HTTP I/O, settings,
archive extraction and native filesystem operations. HTTP body reads return owned
buffers; the embedding HTTP implementation serializes concurrent stream reads.
`LinkerHost` supplies native linking, and the embedding host retains `LinkerCache`
as its process singleton. Repeated lookups clone a shared owner of the same native
linker instead of returning an untracked static pointer.

Behavior tests cover conversions, request independence, status/error differences,
multiple stream reads, exact native release counts, settings, download dispatch,
trap/error separation and repeated linker lookup. Stream reads must retain no
extra Arc owners, and scoped stream tables and linker caches each release their
native handle exactly once. Ownership fixtures verify that
borrowed requests remain usable while consumed owning commands cannot be reused.
