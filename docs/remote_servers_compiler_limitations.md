# Remote servers: pinned ownership compiler and measured lowerings

Compiler source: `bcc7f9b287e07a8f2dbaaeed4b01c659445840a4`.
Ownership binary SHA256: `9c87c8061888a43757fcd8d3632dcc1c207e960c6b8b27628f1fe2031f788736`.
Authoritative `doc/ownership.md` SHA256: `a4529731125578331ba9428c4a22691b96b7f1a70f6bd4c8292948a717bbf1fd`.

The port uses real `-ownership`, recursive owning aggregates and `sync.arc` from that unmodified compiler. No compiler source, generated C, ownership diagnostics or sanitizer policy was patched. No unsafe lifetime workarounds are present. Generated C was inspected read-only to locate one concrete cleanup defect.

## Measured findings

1. **A nested string-valued conditional in a request literal could clean up enclosing owners.** The initial Windows home-fallback path used `detail: if path_style == .unix { 'Unix' } else { 'Windows' }`. In generated `finish_create_project`, the Windows branch emitted cleanup of the surrounding `home` string and upgraded workspace before the native request, followed by cleanup again at the function return. Normal and ASan executions both printed `double string.free() detected` even though the process continued. The diagnostic was treated as a failure. `path_style_name` supplies the same literal through an ordinary function, which keeps the enclosing owners in their proper scope. The before-change generated C is retained under ignored `build/remote_servers/ownership_before.c` for inspection; it was never edited or used as a patched compiler output.

2. **Conditionally moving a constructor parameter omitted cleanup on unchosen branches.** `new_dev_container` initially moved its AppState/config parameters only on the immediate-start branch. The multiple-config and missing-context regression detected an unreleased AppState, and its release-order assertion prevented the Host context from being destroyed first. Passing independently retained clones into the start branch leaves the consuming constructor responsible for its original parameters on every branch. Its externally consuming API and weak AppState behavior are unchanged.

3. **Mutable array projection metadata can be too conservative.** Passing `mut state.tasks` through a local reference to shared modal state was rejected as moving a borrowed array. `remove_task_kind` borrows the whole mutable State and mutates its task field directly. This does not weaken borrow checks or introduce raw pointer operations.

4. **Borrowed moved Modal diagnostics can be duplicated.** The negative fixture taking `&owner` after consuming a Modal reports the same moved-owner violation at both the address expression and its operand on the same intended line. The checker requires the intended file/line and reason for every error and records the emitted column; unrelated compile failures do not count as ownership proof.

## Ownership forms used throughout

Production operations are ordinary functions with explicit borrowed/mutable/consuming inputs. Required Drop methods are thin forwards. Optional owned entities and results use zero-or-one owner collections with explicit presence fields where absence differs from empty text. Copy-only row/column/port options remain V options. Outgoing fields are independently cloned instead of partially moving through a consumed temporary; owning self-spread and owning map guards are avoided.

Native handles hold an actual Arc, not merely an ID. Every handle returned by a Host receives retained callback-context parents, including native editor items and worktree handles nested in replies. Lease destruction releases the resource before its parents; WeakLease preserves a weak target plus service parents. Modal, Task and Element custom destructors explicitly release owned descendants before service owners, because custom Drop suppresses automatic descendant cleanup. Escaped callbacks, detached work and standalone returned focus handles have dedicated regressions asserting exact native release and a live callback context at each release.

Full production native compilation uses `-no-skip-unused -shared` together with `-ownership -enable-globals -nocache -no-parallel`. Plain `-shared` can omit unreferenced bodies. The final symbol audit recursively checks every mapped body/macro/closure/derived-contract function in the complete library.

The GCC sanitizer gate uses `-gc none -g`, AddressSanitizer, frame pointers, no PIE and `ASAN_OPTIONS=detect_leaks=0:halt_on_error=1`. It rejects both sanitizer failures and V's guarded duplicate-free diagnostics. It does not claim whole-allocation leak freedom; native acquisition/final-release counts and release-order assertions are independent gates. The final validation JSON records the exact tested binaries, source hashes, test count and command results.
