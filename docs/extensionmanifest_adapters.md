# Extension manifest translation

Pinned source: `crates/extension/src/extension_manifest.rs`, rank 489, revision
`1ee5d079e0c70319134f3579db345be210b808bb`.

All production functions are implemented: schema versions, snippet paths,
provided-feature sets, capability dispatch, remote-load language dependencies,
debug schema paths, deprecated/current language configuration, TOML/legacy JSON
loading, directory-derived defaults and legacy migration. Directory discovery
preserves source order and deduplicates new paths; schema zero clears and
rebuilds its specified computed fields, while other fields remain intact.

`SharedText` uses actual atomically counted string ownership for manifest IDs and
versions. Manifests own their collections, and the remote-load view has an
explicit lifetime borrowing its manifest. Snippet paths and opt-in language
collections also expose named borrows. The filesystem wrapper owns a real Arc of
its typed filesystem interface; a `LoadTask` owns that Arc and a path copy until
completion. `run` is the explicit polling boundary for the missing executor;
`load` executes the same operation immediately. `populate_defaults` uses a scoped
mutable manifest borrow and consumes its filesystem handle.

The native filesystem adapter performs actual file operations. Tests supply an
in-memory implementation through the same interface. Language-config filename,
cloud feature enums and semver are typed dependency representations; feature
ordering follows the pinned cloud API enum. Relative paths use the separately
translated `relpath` module. TOML and JSON2 parse actual manifest text and retain
all declared fields. Process capabilities call a typed matcher and include the
pinned process wildcard adapter; nonprocess capability configuration is retained
for its sibling implementation and never grants process execution permission.

Generic serialization/equality derives are integration boundaries. The source's
explicit parsing, migration and manifest behavior are implemented in V. Cargo
library detection deliberately checks the actual local `Cargo.toml`, matching
the source's direct `Path::exists` call rather than consulting the abstract Fs.

Tests cover TOML/JSON loading and precedence, migration ordering, features,
language opt-ins, capability wildcards, task lifetimes, repeat default discovery,
schema overrides, native library detection and malformed input. Ownership
fixtures reject moved manifest access and exercise valid borrowed remote views.

Deserialization checks the node types of every nested manifest record, rejects
duplicate grammar revision aliases, and distinguishes omitted legacy fields
from explicitly null nonoptional fields. Library versions use strict SemVer 2
validation with the same unsigned 64-bit core range as Rust's version type.
Native path component comparisons retain parent segments while removing
repeated separators and interior dots. Directory-entry errors remain separate
from opening a directory and preserve mutations from earlier successful entries.
Legacy migration consumes the old manifest and explicitly clones retained fields
before its destructor runs. This avoids the current compiler's premature
cleanup of fields projected from a consumed aggregate; shared versions retain
the same Arc allocation, with reference-count regressions checking scope exit.
Loaded file strings move into named owning parser helpers so each success/error
path releases its input exactly once. Task execution and default discovery also
forward filesystem owners to named owning helper parameters. This avoids the
current compiler's omitted Arc cleanup after field projection; exact counts
cover successful loads, failed loads, discovery and partial discovery failure.
After loading produces its independently owned manifest or error, task execution
consumes the input path with the upstream `drop_owned` intrinsic on both paths.
This explicitly releases the path payload that the compiler's conservative
escape handling would otherwise retain.
Generated C releases those contents once per branch; the compiler-created
string-header allocation remains retained by the current backend.

The current unmodified compiler conservatively retains the heap-promoted path
string in the task's owning load helper. Diagnostic C shows no generated free
for that path allocation. The filesystem Arc and loaded manifest contents have
verified cleanup on success and failure. ASAN/UBSAN passes with leak detection
disabled; this port does not claim leak freedom for that compiler-generated
allocation.
