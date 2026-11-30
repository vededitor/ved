# `utilpaths`: measured ownership lowerings

Validated with unmodified V source `bcc7f9b287e07a8f2dbaaeed4b01c659445840a4`, ownership compiler SHA256 `9c87c8061888a43757fcd8d3632dcc1c207e960c6b8b27628f1fe2031f788736`. The pinned `doc/ownership.md` SHA256 is `a4529731125578331ba9428c4a22691b96b7f1a70f6bd4c8292948a717bbf1fd`.

Production operations use ordinary functions with explicit borrowed or consuming receivers. `Drop`/`IError` methods are thin interface forwards. Owning optional outputs use `PathChoice`, `TextChoice` and `WslPathChoice` aggregates; scalar row/column options remain normal V options. Shared ownership uses the compiler-supported `sync.arc` implementation.

The initial position parser placed owning capture strings in a return branch before fallback locals. Generated C emitted duplicate cleanup for a promoted capture header, causing an ASan use-after-free. Splitting capture and fallback into ordinary free functions fixes the lifetime without changing capture selection. A nested fallback column return also emitted two `string__free` calls for one variable; the column construction now lives in its own named helper. The original generated-C diagnostic snapshot is kept under ignored `build/utilpaths/`; generated C was inspected, never patched.

Some test fixtures that created owners in bare lexical blocks after earlier result-error branches omitted final cleanup or emitted names outside C scope. Those scenarios now use real function scopes. The tests retain the same successes, failures and exact final-release assertions. `HomeState`'s custom destructor explicitly clears its owned path storage before destroying its mutex, because custom destructors suppress descendant cleanup.

No compiler source changes, diagnostic suppression, unsafe blocks, raw-pointer ownership bypasses or generated-C edits are used. Full library builds use `-no-skip-unused -shared`; plain `-shared` can prune unreferenced production bodies. The published mapping is checked against native symbols.

The sanitizer gate uses `-ownership -gc none -cc gcc -g`, ASan/frame pointers/no PIE and `detect_leaks=0:halt_on_error=1`. Both sanitizer errors and V's guarded duplicate-free diagnostics are failures. This establishes invalid access/free checks for exercised behavior, not a whole-program allocation leak proof. Native host/compiled-pattern/set owners additionally have exact final-release counters, and ownership negative fixtures are accepted only at their intended source file and line.
