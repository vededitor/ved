# GPUI web prime-counting example ownership port

Rank 782 translates all ten production functions and all comments from the pinned GPUI web example. Prime counting, comma formatting, all presets, twelve-way partitioning, progress, history, button state, complete declarative layout, backend query precedence, font error handling, and application lifecycle are represented.

`PrimeJob` is move-only. `TaskHandle` has Drop cancellation and retains an Arc owner of its executor. `ApplicationHandle` similarly retains the web runtime and releases the application on drop; the embedding host retains this value in place of Rust's thread-local application handle. Both custom destructors explicitly release their runtime owner after native cleanup. Restarted runs cancel their prior task guards. Completion delivery ignores cancelled generations.

`TaskRuntime` is the explicit worker/UI-executor boundary; scheduling does not manufacture completed work. `WebRuntime` is the browser/font/window boundary. A host renderer consumes the full Node/Style tree, including enabled actions, colors, spacing, progress dots and historical ordering. The C ownership build validates the translated logic; it does not claim to be a native WASM browser build.

Five behavior groups cover prime boundaries, task cancellation, chunk completion, render states, backend parsing, startup failures and handle cleanup. Runtime reference-count assertions verify that cancellation and application shutdown also release the retained owner. Ownership misuse is rejected, and the positive control and behavior suites pass ASAN/UBSAN with the latest unmodified compiler recorded in the receipt. Leak detection is disabled.
