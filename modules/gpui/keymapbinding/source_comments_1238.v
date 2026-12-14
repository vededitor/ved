module keymapbinding

// Source-comment reference for rank 1238.
// Upstream: crates/gpui/src/keymap/binding.rs
// Revision: 1ee5d079e0c70319134f3579db345be210b808bb
// Original prose retained as V comments for review. Rust examples, if present,
// are references, not executable V; implementation adaptations are in the port.

// L9: A keybinding and its associated metadata, from the keymap.
// L15: The json input string used when building the keybinding, if any
// L32: Constructs a static keybinding with explicit modifiers. Panics on parse error.
// L33:
// L34: Use [`Self::load`] for dynamic input or to resolve `secondary-` using the host OS.
// L50: Load a keybinding from the given raw data.
// L100: Set the metadata for this binding.
// L106: Set the metadata for this binding.
// L111: Check if the given keystrokes match this binding.
// L126: Get the keystrokes associated with this binding
// L131: Get the action associated with this binding
// L136: Get the predicate used to match this binding
// L141: Get the metadata for this binding
// L146: Get the action input associated with the action for this binding
// L162: A unique identifier for retrieval of metadata associated with a key binding.
// L163: Intended to be used as an index or key into a user-defined store of metadata
// L164: associated with the binding, such as the source of the binding.
