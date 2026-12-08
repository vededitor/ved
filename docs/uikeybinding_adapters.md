# Keybinding component (#468)

The port preserves action/context precedence, the focused-context fallback, empty binding handling, visibility and Vim settings, accessibility shortcut formatting, platform modifier ordering, key icons, compact/label metrics, disabled colors, and the component preview. The source's rendering/accessibility platform distinction is retained explicitly.

`BindingWindow` is the typed adapter for GPUI's action/keymap lookup, with entries supplied in insertion order. `RenderedBinding` and `KeyElement` are complete owned rendering instructions; a UI host draws them and resolves theme colors and absolute lengths. The port contains no native GPUI widget allocation. `App` carries the external global-setting and window-refresh boundary.

An action source owns its cloned action identifier and optional focus handle. Keystroke sources use `sync.arc.Arc[KeystrokeList]`, preserving Rust's shared `Rc` cloning without copying its payload. Read operations borrow `&KeyBinding`; consuming builders and render transfer ownership. Tests cover sharing, fallback precedence, shortcut formatting, separators, metrics, and visibility; ownership fixtures check the consuming render boundary.
