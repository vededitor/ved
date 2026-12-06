# Available-language registry ownership translation

All production registration, replacement, lookup, loading-state, removal and best-match precedence logic is implemented. Registration creates a globally unique ID using an actual atomic shared owner. Extensions cannot replace native entries; native replacement retains its name and returns the previous loaded state. Reverse registration order and custom-vs-default suffix tie rules follow the source.

Names, grammars, matchers and loader objects use actual `sync.arc.Arc` owners. Cloning a language retains these shared allocations; getters borrow with explicit lifetimes. The registry owns its entry vector and replacement/removal destroys the old values. `Loader` is an injected interface for the sibling asynchronous loader; the default missing loader returns an unavailable error.

`MatchServices` is the typed boundary for Rust `regex`, `globset` and Unicode `UniCase` dependencies. Without an adapter, ASCII name comparisons work exactly, while requests for non-ASCII case-fold matching, regular expressions or custom globs explicitly report the missing adapter. The module does not silently substitute incompatible pattern semantics. Modeline lowercase matching uses V's Unicode lowercase routine. UTF-8 source text is clipped to the first line and 256-byte boundary, as with the source Rope's point clipping.
