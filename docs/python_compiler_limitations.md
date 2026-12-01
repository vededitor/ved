# Python ownership lowerings

Compiler: unmodified V `bcc7f9b287e07a8f2dbaaeed4b01c659445840a4`, using `-ownership -enable-globals -nocache -no-parallel`.

- A function-returned struct containing `&'a map[string]string` did not prevent a later move of its source map. Reduced returned-wrapper and borrowed-array-field probes also admitted the move. No dangling probe was executed. Production `EnvironmentApi` stores no such reference: it owns its cache and takes scoped `&map`/`&Host` parameters per method. Its constructor, override/fallback and cache logic remain executable. Fixtures check actual owning API moves and direct borrows, not the unsupported retained-loan pattern.
- A conditional owning string temporary inside the large test callback's match arm produced duplicate `string.free()` diagnostics. A scoped path-parent helper removed these. No compiler patch, unsafe block or ownership-disable flag was used. Regular and sanitizer gates reject duplicate-free diagnostics as well as process failures.
- Native scheduling uses synchronous typed host operations. Adapter/provider owners remain borrowed for each complete operation; callbacks wait for actual completion and cannot retain borrowed Requests. PyLSP initialization uses exclusive mutable borrowing and caches success and failure. This is a documented scheduling/API lowering, not an implementation of GPUI's executor.

No unsafe blocks evade ownership checks. Owning values, Arc final release, unique guard consumption and direct loans are checked using positive and negative compiler fixtures.

The Ruff guard regression also established that its native lease must sit in a named owning Request, rather than an inline addressed Request literal. The command-resolution helper now has an explicit cleanup scope, and the regression asserts the final release occurs before process execution.
