# TypeScript language adapter translation

Rank 178, `crates/languages/src/typescript.rs`, at pinned Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb` is implemented by `typescriptlang`.
All 23 production methods, task templates, closures, version policies and the
three production comment lines have source mappings. Supplemental data-only
PackageJsonData construction and merging are included locally.

The native boundary is an immutable borrowed request handler retained by a
real `sync.arc.Arc[Native]`. It provides filesystem metadata/loading, Node
runtime and npm operations, grammar highlight identifiers and language server
settings. The default handler returns an explicit unavailable-service error.
`InstallTask` owns its cloned host, version values and destination; executing
it consumes the task. A typed BinaryResult distinguishes a cache miss from a
failed installation without combining V option and result return types.

The context provider holds its package cache in a real Arc. Its one unsafe
interior-mutability conversion is contained in `package_json_data`; all reads
and writes hold the cell's mutex, and the final Arc owner explicitly destroys cached entries,
the mutex, and its heap allocation. The initialized mutex stays at a stable
address while the Arc moves between tasks. Cached data is cloned while the read lock remains held.
Native I/O runs outside that lock. JSONC normalization retains quoted strings and supports comments/trailing commas.
mtime matching, ancestor ordering, nearest
package precedence, lexical script deduplication and lockfile fallback retain
the Rust behavior. The synchronous host boundary executes the same operations
in source order. The editor may schedule the consuming tasks on its executor;
the placeholder layer does not start an event loop.

Templates cover Jest, Vitest, Mocha, Jasmine, Bun, Node and package scripts.
Parameterized names preserve Rust regex replacement and escaping. Installation
pins TypeScript to the selected ^6 version while updating the language server,
then prefers cli.mjs over the legacy cli.js cache. Yarn SDK detection requires
tsserver.js; TypeScript 7 installations therefore do not supply an SDK path.

Borrowed source data stays available after label/configuration reads, while
returned labels, task variables, cached snapshots and JSON objects own their
storage. Inputs passed by value to task constructors are moved.

Use the batch build script with the latest unmodified upstream V and ownership
checking. Native application integration requires the typed services described
above. The batch validation record reports executed production and test gates.
