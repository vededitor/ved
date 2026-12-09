# Utility macro translation (rank 968)

All five production functions are translated. Path, file-URI and line-ending
transforms preserve the original Windows-specific replacement rules and return
independent owned strings. Non-Windows values are copied without changes.

V has no Rust `proc_macro`/`syn`/`quote` ABI. Parsed literals, `PerfArgument` and
`FunctionDefinition` are the explicit typed parsing/emission boundary. `perf`
consumes the input function, preserves its attributes/visibility/signature/body,
adds a test attribute only when the last attribute path segment is not already
`test`, and adds the non-snake-case allowance. With performance mode disabled
it emits one function. With performance mode enabled it emits the renamed
iteration-loop test and a separate metadata test with a fresh, zero-argument
signature and independent attributes.

The metadata uses the existing `perfrunner` protocol constants, default weight
50, default average importance, optional iteration expression, and version 0.
Expressions are retained as strings for the host emitter to resolve in the
test's lexical scope. Runtime iteration parsing rejects missing, negative,
overflowing and malformed values. The actual compiler-plugin registration and
AST/source-token emitter remain external placeholders; this module does not
claim to install a V procedural macro facility.

The protocol-facing `name` preserves the upstream uppercase suffixes. The host
emits the lowercase V function identifier returned by `v_name()` and registers
the protocol name separately. V rejects uppercase function names; this explicit
mapping keeps the upstream harness identity while leaving normal compiler and
ownership checks enabled. A focused generated-program check compiles and runs
the emitted loop and metadata bodies as V code.

Owned input definitions move into the expansion; copied fields use explicit
cloning. Parsing borrows argument metadata. Tests cover platform edge cases,
argument validation/overrides, both expansion branches, preservation of UI2 test
attributes, metadata signature isolation, and iteration parsing. All 111 source
comments (including original usage examples) are retained for provenance.
