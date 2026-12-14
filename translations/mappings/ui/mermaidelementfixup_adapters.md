# Mermaid element fixups

Rank 954 translates every production function and comment from the pinned source.
`process` consumes an event list and owns the theme CSS strings. `next` returns
independent owned events; using an event after the pipeline is destroyed is safe.
The optional string rewrite functions represent `Cow::Borrowed` with `none` and
`Cow::Owned` with an owned replacement, preserving the no-change distinction.

The missing quick-xml reader/writer is a typed event boundary. Attribute values
must provide normalized XML 1.0 values when they differ from their raw text;
malformed input is carried in `error_message`. The writer must escape new values.
The V state machine implements first-SVG-only background rewriting, exact/local
attribute-name distinctions, positive finite dimension checks, nested invalid
rectangle skipping, text-only hardcoded fill replacement, and font normalization.
Native SVG parsing/rendering is not claimed by the module tests.
