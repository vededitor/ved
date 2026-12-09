# Settings action schemas (rank 926)

The transparent Rust String newtypes become owning V structs with `IClone`.
Constructors consume their strings, formatting returns independent text, and
`as_ref['a]` borrows the original string for the receiver's lifetime. Schemas
are serialized JSON values; registered-name order, explicit deprecation-message
precedence, documentation, namespace exclusions, and boolean runtime placeholders
match the source. JSON escaping uses V's standard encoder.

The Rust schemars generator and GPUI registry are sibling dependencies. Their
runtime inputs are explicit borrowed arrays/maps; no registry is fabricated.
The three static `json_schema` functions deliberately return `true`, as in Rust.
No external service placeholder is needed for this source's production logic.
