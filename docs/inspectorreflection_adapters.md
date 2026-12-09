# Inspector reflection translation — rank 905

The V implementation owns the original macro's selection, expansion ordering,
method filtering, wrapper and metadata generation, crate-path choice, documentation
extraction, conditional attributes, and compile-error output. It emits Rust token
text because that is the original macro/tooling contract; this text is data owned
by V and is not treated as V source.

`Syntax` contains required typed adapters for `syn` parsing, AST printing and
`heck::ToSnakeCase`. `Styles.expand` is the boundary to the nine sibling style
macros. No default adapter silently succeeds. A parser supplies one owned trait
for a trait item, all method parameter/return metadata, literal attribute values,
and nested trait declarations. Its printer must preserve the original attributes,
generics, bounds, default bodies and all changes to nested declarations. Expanded
style tokens are wrapped in a dummy trait and parsed; invalid expansion panics,
matching `parse_quote!`. Unknown macros remain unchanged. Expanded items precede
all retained items, preserving order within both groups.

All tokens, AST aggregates and generated strings move under `-ownership`.
Borrowed parser/generator inputs are read through references; explicit clones
retain documentation, cfg attributes and macro tokens. The bounded unsafe array
address operations borrow stable arrays only while no mutation occurs.

Behavior tests cover every recognized macro name with and without its namespace,
nested visitation, exact receiver and return filtering, generated downcasts and
type-mismatch panic, cfg replication, precise doc trimming, both crate paths,
unknown macros, and parser/non-trait errors. Imported fixtures verify borrowing
and reject reuse of consumed tokens.
