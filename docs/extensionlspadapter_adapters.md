# Extension LSP adapter translation

The port maps every production function of the pinned
`crates/language_extension/src/extension_lsp_adapter.rs` source. It preserves
worktree forwarding, registry registration/removal/status updates, WASI Windows
path normalization, manifest-based capability defaults, JSON configuration/error
handling, completion/symbol conversion, and byte-range highlight reconstruction.

`ExtensionApi` is the required extension/WASM boundary. Its implementations await
the corresponding native futures. `LspAdapterDelegate` supplies filesystem and
environment operations. `RegistryServices` supplies native LSP store lookup and
stop jobs; removal starts every available stop job and awaits all of them before
returning the first error. `Highlighter` supplies the imported language grammar.
No native command, schema or highlighted output is fabricated by these adapters.

`ExtensionLspAdapter` and `WorktreeDelegateAdapter` retain true `sync.arc` owners
for shared service handles. Calls borrow adapters; consuming conversions move
completion data. Returned labels own their text and runs, so source buffers may
be released after reconstruction. Invalid UTF-8 byte boundaries and invalid
filter ranges are rejected. Unknown integer completion kinds preserve their
numeric values. The unreachable installer fallback reports the same explanatory
message as a recoverable V error.

The validation receipt covers production ownership compilation, worktree and
command behavior, option/schema handling, path normalization boundaries,
reordered highlight ranges, UTF-8 rejection, enum conversions, move rejection,
positive borrowing, and ASAN/UBSAN runs. Native WASM, GPUI registry lifecycles and
language grammar implementations remain integration boundaries.
