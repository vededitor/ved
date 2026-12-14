# Built-in agent tools, rank 990

The built-in registry retains the macro's exact 24-tool order and checks name uniqueness. Known provider/restricted-mode queries delegate to typed sibling AgentTool contracts; unknown names return false for provider support and true for restricted-mode permission. Tool metadata is converted to a function request after the translated toolschema normalizer runs. The feature-flag gate is shared by agent selection and the UI2 agent-profile host.

`deserialize_maybe_stringified[T]` parses the outer JSON, first attempts the caller's typed decoder, and only retries parsing when that attempt failed and the raw value is a string. Invalid outer JSON receives the original prefix; nonstring failures retain the first decoder error. T is returned by ownership transfer, and decoders borrow the JSON tree.

`ToolHost` is the external boundary for the concrete sibling tool implementations. Its unconnected implementation reports errors or panics before fabricating policy/metadata. The translated file does not reimplement each tool. The Rust compile-time macro uniqueness assertion is exposed as a checked registry construction invariant, with an independently checked fixed constant list.
