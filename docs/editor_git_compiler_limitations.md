# Editor Git compiler and ownership notes

The original validation baseline used unmodified V source `bcc7f9b287e07a8f2dbaaeed4b01c659445840a4`, ownership compiler SHA256 `9c87c8061888a43757fcd8d3632dcc1c207e960c6b8b27628f1fe2031f788736`. The regular formatter binary SHA256 was `1870bab64cb36f32af6f21e87193dca9287953103c3a45d5f5c90dc7777bb950`. Current follow-up compilation and ownership evidence is recorded separately in `editor_git_revalidation.json`; those historical binary hashes must not be read as a claim about the current run. The pinned ownership document is authoritative: aggregate ownership is recursively inferred for strings, arrays, maps and owning fields.

## Measured in this port

1. **Optional Arc storage needs explicit per-slot release.** A bare default `Arc[T]`/`Weak[T]` cannot be initialized without an actual allocation. Native and editor handles therefore store zero-or-one Arc/Weak slots. A custom Drop that only cleared the slot array retained a strong count, causing a weak-upgrade regression to remain live after the final owner was removed. Explicitly dropping each slot before clearing fixes this without unsafe access. Arc/Weak drop clears its pointer, so the subsequent container cleanup is harmless. The positive lifetime control and behavior suite verify actual expiry.

2. **Branch-local owned-string cleanup can be emitted twice.** The initial folded DisplayDiffHunk Debug branch created a local string and immediately returned a formatted string. Generated C inspection showed two consecutive frees of that same local, and V printed its guarded double-free diagnostic even though the process exited 0. Moving the folded branch into an ordinary helper fixed the lowering. Runtime gates reject guarded diagnostics independently of exit status. Generated C was inspected only and was never edited.

3. **Assigning an owning global fixture aggregate emitted an invalid C identifier.** Replacing the entire test fixture generated cleanup using an unqualified global name. The deterministic test harness now clears/resets individual fields. Production code does not depend on global aggregate replacement.

4. **Conditional owning append affects return ownership metadata.** Returning a mutable DisplayHunks accumulator after different owning append branches was rejected as moved. Returning an independently cloned outgoing wrapper preserves the consuming API and compiles. This also follows the established rule of cloning outgoing aggregate fields before a consumed source is destroyed.

5. **`spawn` is a language keyword at call sites.** The ordinary native executor helper is named `spawn_task`; the Host field remains `spawn` and represents a typed external executor operation. Source scheduling is implemented by `poll_task`, not V thread spawning.

## Applied constraints from prior ports

Production ownership logic is in ordinary functions; required Clone/Drop and renderer methods are thin forwards. Owning options use zero-or-one arrays; copy-only options are retained. No owning map guard is borrowed as a mutable address. Collection results use explicit owned wrappers, and outgoing values clone before source aggregate cleanup. Original Arc allocation identity is preserved when parents are attached. Native children release before their callback-context parent. Task/callback cleanup runs through ordinary functions and releases descendants explicitly before Host ownership.

The task executor contract prevents polling an editor callback reentrantly during its originating mutable borrow. Completion clears owned captures immediately, even if a cancellation/shared ticket remains alive. Tests verify this by retaining the completed uncommitted-diff Task while its WeakEditor becomes un-upgradeable.

## Validation scope

The complete module is built with `-ownership -enable-globals -nocache -no-parallel -no-skip-unused -shared`, and every mapped concrete body/helper is checked against `nm -a --defined-only`. Merely building `-shared` without the no-skip flag is insufficient.

The test runner command is not used by this ownership compiler. The `_test.v` is compiled directly, then its executable is run. The current ownership gate contains nine negative fixtures, including the owned supplied-buffer iterator; each requires the intended exact file, line and ownership diagnostic and rejects unrelated errors. A separate positive fixture is compiled and executed. Runtime checks reject guarded duplicate-free messages as well as AddressSanitizer diagnostics.

GCC ASan uses `-gc none`, frame pointers, debug information and non-PIE linkage, with `detect_leaks=0:halt_on_error=1`. Native ownership is independently counted with exact acquisition/final-release balance and child-before-service checks. No whole-process heap leak audit is claimed. No compiler patches, diagnostic suppression, unsafe lifetime bypasses or generated-C edits were used.
