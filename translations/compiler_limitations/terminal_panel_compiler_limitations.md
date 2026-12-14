# Terminal panel: measured ownership lowerings

The module uses unmodified V source `bcc7f9b287e07a8f2dbaaeed4b01c659445840a4`, ownership compiler SHA-256 `9c87c8061888a43757fcd8d3632dcc1c207e960c6b8b27628f1fe2031f788736`. Its actual `doc/ownership.md` SHA-256 is `a4529731125578331ba9428c4a22691b96b7f1a70f6bd4c8292948a717bbf1fd`. The module requires real `-ownership`. No compiler patches, generated-C modifications, unsafe blocks, lifetime bypasses, or diagnostic suppression were introduced.

Production operations are ordinary free functions with explicit borrowed, mutable or consuming parameters. Drop/IClone hooks forward to small ordinary functions where owner locals are involved. Owning optional values use zero-or-one owner arrays; scalar options remain V options. Shared state uses Arc plus shared storage. Returned owner collections use aggregate wrappers so ownership cleanup is explicit.

## Findings from this translation

1. **Owned locals in a destructor body were not reliably released.** The first cancellation lifetime regression observed the pending count correctly decrementing while a strong panel upgrade from `TaskCore.drop` survived indefinitely. This retained the panel, pane group, focus, filesystem and Host owners. Forwarding the destructor to ordinary `release_task_core` gives the upgraded owner a normal cleanup scope and restores exact final-release counts. The same form is used for executor and hosted native destruction.

2. **An owner collection inside a match branch with a loop break was retained.** The initial previous/next-pane action branch kept its `Natives` pane snapshot after dispatch. That retained two panes and a terminal even though their group had been released. An ordinary `cycle_pane` helper preserves the same index calculation and focus order and releases the snapshot on return. Generated C was inspected read-only when tracing cleanup; it was not patched.

3. **Direct projections from returned owning temporaries can omit cleanup.** Initial fixture expressions such as `upgrade_native(&weak).values.len`, `panel_snapshot(&panel).pending_terminals_to_add`, and `task_outcome(&task).kind` retained owners despite using only a scalar field. Named aggregate locals, or ordinary scalar-reading helpers that own their local snapshot, release them correctly. The pane-outcome case was particularly useful: it retained a newly created pane and its terminal even though the result kind was the only value being checked. Production reads bind snapshots before accessing fields; the ownership controls do the same.

4. **Taking an address inside an owning map lookup is rejected outside unsafe.** The deterministic PaneGroup fixture initially attempted to pass an indexed native directly by reference. It now clones the group snapshot to a named owner first, then borrows that owner's element. No unsafe access was added.

The translation also follows previously measured restrictions in `buffer_diff`, `context_menu`, `gpui_list`, `util_paths`, `vim_command`, and `wayland_client`: avoid owning map guards, owning optional projections, self-spread and partial outgoing transfers; explicitly clear custom-drop descendants; retain service owners for every asynchronous callback context; and use owned snapshots where escaping nested references are not soundly checked. Native and shared owners use true `sync.arc` strong/weak operations. Native factory results that need a service retain that parent in their original Arc resource, preserving Weak identity across clones.

## Gates and practical limits

The complete native gate uses `-ownership -enable-globals -nocache -no-parallel -no-skip-unused -shared`. Plain `-shared` can prune unused production bodies and does not satisfy this gate. The map includes ordinary methods, macros, closure lowering helpers, derive behavior and all support function symbols; every mapped name must exist in the generated library.

The exact-location negative fixtures cover native moves, consumed Task, recursively owning SpawnTask, a live whole-owner borrow, reassignment during a live borrow, moved WeakNative, and consuming RenderOnce. The positive fixture proves permitted borrow/clone/consume behavior, native parent-service retention, exact final release and failed Weak upgrade after destruction.

GCC ASan runs with `-gc none`, debug symbols, frame pointers, no PIE and `ASAN_OPTIONS=detect_leaks=0:halt_on_error=1`. Both AddressSanitizer reports and V's guarded duplicate-free diagnostics fail the gate. This is invalid-access/free testing of exercised paths, not a whole-program allocation-leak proof. Exact native acquisitions and final releases are asserted after each behavior scenario, including cancellation and objects outliving their panel/Host. The final validation JSON records fresh binary/source hashes so these claims can be tied to the tested source tree.
