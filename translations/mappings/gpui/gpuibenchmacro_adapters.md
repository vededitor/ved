# GPUI benchmark macro translation — rank 890

This V module implements every benchmark option, validation branch, function
signature rule, RNG placement, seed iteration, input grouping, report lifetime,
context setup/teardown and generated benchmark wrapper. It emits the original
Rust token contract as owned text for the macro/tooling boundary. Generation is
implemented in V; it is not delegated to a placeholder.

`Syntax` requires typed implementations of the missing `syn` metadata, integer,
expression, literal-string and function parsers, plus a `quote`-equivalent printer
that preserves the original function and changes only its identifier. The metadata
adapter preserves source order, recognizes assignment/list syntax, and reports
syntax errors. Integer adapters implement `LitInt::base10_parse` for the selected
u64 or target-usize width, including overflow errors and supported literal syntax.
The printer must preserve visibility, attributes, generics, parameter patterns,
return type and function body. No default parser silently accepts unsupported data.

Token streams, AST aggregates, parsed options and expansion strings are owning V
values. Read-only syntax and type inspection borrows references; retained values
are explicitly cloned. The generated closures preserve Rust's original `move`,
report cloning, by-value RNG and borrowed input/context forms.

Tests exercise default and configured benchmarks; all RNG argument positions;
input/report grouping; explicit, empty and implicit seeds; repeated settings;
every option restriction; invalid signatures; parser errors; and emitted context
teardown. Ownership fixtures check a retained borrowed type and reject a consumed
token stream's reuse.
