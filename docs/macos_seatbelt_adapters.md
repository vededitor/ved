# macOS Seatbelt translation (rank 154)

The production portion of `crates/sandbox/src/macos_seatbelt.rs` at Zed
`1ee5d079e0c70319134f3579db345be210b808bb` is translated in `macosseatbelt`.
The six function bodies and the source-local `directories_above` closure are
implemented. All 206 production Rust comment lines and all 19 policy string
blocks, including their Scheme comments, are retained. Lines 702–2103 form the
upstream inline test module and are excluded by the ranking list's scope.

## API and ownership

The eight policy arguments are grouped in `ConfigRequest`; the generator borrows
the request with `&ConfigRequest`. Paths are read verbatim from the validated
caller input. No symlink resolution or filesystem canonicalization occurs here.
Strings, arrays, policy output and wrapped argv are owned V values. The small
network payload uses a copyable tag and port, preserving Rust's scalar enum
semantics. An immutable borrowed request remains reusable after generation.

`SeatbeltConfigFile implements Drop` exclusively owns its descriptor and path.
It has no clone operation. Returning it transfers ownership; leaving scope closes
and removes the temporary file, including when policy generation or writing fails.
`path()` returns a checked borrow of the owner. Call `path().clone()` when an
independent path string is needed; this copy does not keep the file alive.

`WrappedInvocation` owns the returned program, argv and config file. Keep this
whole value alive until the launched command no longer needs its config file.
Program and argument inputs are borrowed and copied into argv, just as Rust
clones them. The module constructs the invocation; it does not execute it.

## External boundaries

The missing sibling `sandbox::ProtectedFileName` is represented by a small typed
adapter that enforces the sibling's single nonempty component invariant and
provides a borrowed string view. It rejects empty names, dot components, slashes,
NULs and invalid UTF-8. This does not port any earlier-ranked source file.

The Rust `tempfile::NamedTempFile` dependency uses a POSIX adapter with exclusive
`mkstemp` creation, mode 0600, close-on-exec, complete writes with interruption
handling and destructor cleanup. Native C calls are confined to that adapter;
all source-local policy decisions are V. POSIX creation can be exercised on
Linux, but only macOS executes Seatbelt policies. Windows returns an explicit
unsupported-host error for temporary file creation.

The generator preserves the last-matching-rule order for read exceptions,
overlapping write exceptions, protected paths, protected names and ancestor
rename/create restrictions. Network grants, optional system-service access and
Unix sockets retain their independent conditions. The source's text escaping
and ASCII-only protected-name case folding are unchanged.

## Validation

Run `bash scripts/update_v.sh`, set `V_COMPILER` to the emitted compiler path, and
run `bash scripts/build_ranks_151_155.sh`. Compilation must use the latest
unmodified upstream V with `-ownership`; production declarations are compiled
with `-no-skip-unused -shared`.

Focused tests cover policy order, component boundaries, escaping, malformed
input, network modes, wrapped argv, path-copy independence and automatic file
removal after ownership leaves scope. Compiler and runtime results are recorded
separately; this document does not claim pending checks have passed.
