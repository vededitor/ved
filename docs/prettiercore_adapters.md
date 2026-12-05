# Prettier ownership translation

`prettiercore` translates rank 283, `crates/prettier/src/prettier.rs`, from Zed
`1ee5d079e0c70319134f3579db345be210b808bb`. All eleven production function bodies
and four production comment tokens are mapped in `prettiercore_translation.json`.
The test-only variant and inline Rust test module are excluded. The embedded
`prettier_server.js` asset is copied verbatim from the same source revision.

Path traversal, the node_modules early stop, installed-directory caches,
package validation, nearest package selection, workspace errors, ignore-file
symlink distinctions, parser selection, plugin resolution and Tailwind ordering,
default options, range offsets, JSON field names, startup order, cache clearing,
and formatting/diff ordering execute in V. An absent metadata or package value
is represented by `exists: false`, since V does not directly model Rust's
`Result<Option<T>>` using a single result/option return annotation.

## Dependency contracts

`Filesystem` supplies native diagnostics, imported filesystem operations and native PathMatcher /
RelPath glob matching. `Host` adds missing GPUI buffer snapshots, background Node
resolution, language-server creation/initialization/request futures, and buffer
diff computation. Its `await_*` calls finish the corresponding external future
before returning; native implementations may schedule and suspend internally.
They must propagate failures, preserve the timeout argument, and retain owned
request parameters for the future's duration. No local algorithm is delegated
to an adapter. Tests use deterministic filesystem and LSP fixtures.

`ServerBinary` records the exact Node arguments and working directory; native
startup uses empty environment overrides, default initialization/configuration,
and the two disabled initialization flags from the source. The deployment must
place the embedded script at `<default_prettier_dir>/prettier_server.js`.

## Ownership

`Prettier` owns its directory and an actual `sync.arc.Arc[LanguageServer]`.
Cloning retains server identity. The last Arc invokes `LanguageServer.drop`,
which releases the native server through its owned `ServerRelease` adapter.
Directory/server accessors use explicit apostrophe lifetimes tied to `Prettier`.
Formatting owns its request payload and replacement text; it borrows the server
through the awaited call. Optional parser projections are explicitly cloned
before request construction; source buffer storage remains borrowed.

Behavior tests cover discovery, error propagation, symlink rules, parsers,
startup ordering and cleanup, plugin priority, options, JSON ranges, diff order,
and formatting failures. POSIX tests retain backslashes as filename bytes; Windows
normalizes its accepted separators. Diagnostics tests cover invalid workspace
values and missing plugins. Ownership controls reject request reuse after a move
and escaping a borrowed directory, and verify shared server identity and
exactly-once native release in an imported positive control.

Run `python3 scripts/validate_top400_batch5.py --module prettiercore` with the
latest unmodified V compiler built by `scripts/update_v.sh`.
