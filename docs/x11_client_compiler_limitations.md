# X11 client: measured ownership lowerings

The module uses unmodified V source `bcc7f9b287e07a8f2dbaaeed4b01c659445840a4`, ownership compiler SHA-256 `9c87c8061888a43757fcd8d3632dcc1c207e960c6b8b27628f1fe2031f788736`. The pinned `doc/ownership.md` SHA-256 is `a4529731125578331ba9428c4a22691b96b7f1a70f6bd4c8292948a717bbf1fd`. Actual `-ownership` is required. No compiler patches, generated-C modifications, unsafe blocks, diagnostic suppression or lifetime bypasses were introduced.

Production operations are ordinary functions with explicit borrowed, mutable or consuming parameters. Drop/IClone hooks are thin forwards where necessary. Owning optional values use zero-or-one arrays; copy-only options remain V options. Custom destructors explicitly release their descendants. Native factory results retain their original resource plus parent and service leases, and deferred callbacks own their context independently of their weak client target.

## Observed during this port

1. **A branch-local string could receive duplicate cleanup.** The deterministic `intern_atom` adapter initially cloned the atom name inside a match arm that returned a reply. Normal execution and GCC ASan emitted guarded `double string.free() detected` messages even though assertions and native counts passed. Moving the name calculation into ordinary `fixture_intern_atom` fixed the cleanup scope. The final gates reject guarded duplicate frees as well as ASan reports.

2. **An owned callback array returned by `map.values()` retained native captures.** The refresh regression initially ended with 13 native acquisitions and 10 final releases. The three retained owners were the callback's connection, loop and service context. A named returned array still retained them in this compiler. The test now gets copy-only map keys, then explicitly clones the checked indexed Callback. The same scenario now closes at 13/13, and expired-callback/context checks close at 11/11. Production code uses retained aggregate wrappers and checked indexed clones instead of this owned `map.values()` form.

3. **Direct owned-array globals could produce invalid generated cleanup names.** An early fixture used separate global owner arrays; the compiler emitted a reference to an unqualified global in generated cleanup. Grouping fixture state in one owning `Fixture` object avoids that lowering. Generated C was not edited.

4. **Borrowed map projections and aliases need explicit copies or clones.** The checker rejects taking addresses of mutable map values outside unsafe and can conservatively classify fields of a borrowed aggregate as moves. Checked membership plus indexed `.clone()`, named owner snapshots, and explicit copy-only point/scalar construction keep these operations within the checked model. No unsafe access was substituted.

The implementation also follows the prior measured rules in the buffer-diff, context-menu, GPUI-list, utility-paths, Vim-command, Wayland-client and terminal-panel guides: avoid owning Option/map guards, partial outgoing field transfers, owning self-spread assignments and projections from unnamed owning temporaries; release owned locals in ordinary functions; and retain callback/service parents through final native release. The source's consuming API is preserved while independently retained outgoing fields use explicit clones.

## Final gates

A complete module build uses `-ownership -enable-globals -nocache -no-parallel -no-skip-unused -shared`. Plain `-shared` can prune unused bodies. The symbol checks cover mapped functions, macros, closures, derives and the explicit support functions.

The eight negative controls validate the expected source file, line and move/borrow reason. They cover native, Client, Connection, WeakClient and Callback consumption, a live whole-owner borrow, and recursively owning clipboard/window-parameter payloads. The positive control compiles and runs permitted borrow/clone/consume behavior, shared client release, retained native parent service and expired weak upgrade.

Fifteen behavior tests exercise 16 native-balance scopes. Their final ordinary and GCC ASan executions each report 175 native acquisitions and 175 final releases. ASan uses `-gc none -cc gcc -g`, frame pointers, no PIE and `ASAN_OPTIONS=detect_leaks=0:halt_on_error=1`. It tests invalid access/free on exercised paths, not all allocation leakage in the standard library. The independent final runtime JSON, logs and their exact binary hashes are recorded in the validation/freeze records.

The early failing `build/x11_client/asan_gate.log` is historical diagnosis, not final evidence. It is superseded by `build/integration_82_84_86/independent_x11_runtime.json` and the independently replayed `x11client_asan_run.log`, both tied to the frozen current source. The final independent normal and ASan runs exit zero with no guarded duplicate-free or sanitizer diagnostics.
