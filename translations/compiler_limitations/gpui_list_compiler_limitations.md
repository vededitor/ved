# GPUI list: ownership compiler lowerings and validation limits

The translation uses the unmodified V source at `bcc7f9b287e07a8f2dbaaeed4b01c659445840a4`. The standalone ownership compiler's SHA256 is `9c87c8061888a43757fcd8d3632dcc1c207e960c6b8b27628f1fe2031f788736`. Its actual `doc/ownership.md` is authoritative. No compiler patches or unsafe blocks were added to `gpuilist`.

These lowerings address behavior measured with this compiler, rather than claim that these are intended language rules:

1. Imported-module methods can lose cleanup metadata for owned locals and returned values. Production operations use ordinary free functions with explicit receivers. Required `clone`/`drop` methods delegate to free helpers; resource-count tests exercise their runtime behavior.
2. Extracting an owning Option or an owning map lookup can alias and destroy the original owner. Optional owning values use zero-or-one arrays. Optional bounds, pending offsets, sizes and booleans remain Copy Options.
3. Ownership cleanup of shared storage's descendants is not automatic. `StateCore.drop` explicitly drops the item-tree owner and clears stored callback owners before dropping the atomic borrow flag.
4. A conditional move into the visible-layout array suppressed cleanup of the unchosen branch in `accept_forward_item`. The non-visible branch now explicitly consumes its `ItemLayout`. The regression suite checks that measurement-only overdraw elements release before the prepaint state is destroyed.
5. A consumed array of nested focus-owner arrays could omit parameter cleanup; adding an explicit deferred consumption then produced false moved-field diagnostics for fresh nested values. `splice_focusable` therefore consumes an owning `FocusItems` aggregate and delegates to a borrowed helper. The generated ordinary wrapper destroys its nested collection; tests verify both exact clone counts and final native focus release after rebuilding, removal and deferred state destruction.
6. Returned owning-array temporaries can omit cleanup even after being assigned to a local. Weak upgrade results are passed directly to consuming ordinary helpers that explicitly drop the parameter. No returned borrowed-reference API depends on an unenforced inferred lifetime.
7. Self-spread of an owning struct can shallow-copy fields before destroying the original. The module updates owned fields directly and never uses owning self-spread.

The full-module native gate uses `-no-skip-unused -shared` in addition to `-ownership -enable-globals -nocache -no-parallel`. A successful shared build without `-no-skip-unused` is insufficient because unused bodies could otherwise be omitted. The source-map audit checks every mapped function name, and the native-symbol audit confirms that those symbols are present in the resulting library.

AddressSanitizer runs with GCC, `-gc none`, frame pointers and no PIE, using `ASAN_OPTIONS=detect_leaks=0:halt_on_error=1`. The runner also rejects guarded duplicate-free diagnostics. **This is not a general allocation-leak audit.** The pinned compiler and standard library retain their documented GC policy for some value-only containers and temporaries. Native resource correctness is checked separately by exact acquisition/release assertions: each test scenario must release every host lease once at scope exit, including discarded measurements, provisional backfill, autoscroll retries, cached focus handles and deferred listener captures.

The headless host is a behavioral test adapter. Real GPUI font/layout/rasterization, hit-testing and native transaction integration require the host callbacks described in `gpui_list_adapters.md`; they have not been exercised in a running Zed UI.
