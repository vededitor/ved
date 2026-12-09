# REPL JSON viewer adapters

Rank 913 translates the full production JSON viewer. `Value` is an owned JSON
tree with explicit recursive cloning; `parse_value` converts current V `json2`
values into this representation. Objects retain serde_json's default sorted
key order. A `JsonView` consumes the root and owns its expansion map. Render
methods borrow it, and return owned node descriptions including disclosure
identity, toggle paths, labels, colors, spacing, hierarchy and exact preview
text. `toggle_path` increments the notification count for the GPUI host to
forward; all expansion and rendering decisions execute within the module.

The disclosure hash implements Rust's current zero-key SipHash-1-3
`DefaultHasher`, including the string terminator. `Node.path` gives the native
host an independently owned callback payload; activating it calls `toggle_path`.
The host must retain the view entity or use a weak entity callback as usual.
`Renderer` owns and attaches the resulting node description. `MissingRenderer`
returns an explicit error until the GPUI renderer is connected.

`BufferHost` consumes a plain-text, read-only buffer description and returns its
native entity identity. Missing attachment returns an error, which maps to the
original optional buffer result. Clipboard formatting is executable local code
with JSON escaping and two-space indentation. Native clipboard attachment and
language::Buffer creation remain sibling operations. The focused tests cover
ordering, nested expand/collapse, primitive colors, distinct indentation rules,
empty containers, escaping, read-only buffer metadata and independent clones.
