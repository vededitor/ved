// Original production comments from crates/ui/src/components/keybinding.rs.
module uikeybinding

// Rust source line 19
// /// A keybinding consists of a set of keystrokes,

// Rust source line 20
// /// where each keystroke is a key and a set of modifier keys.

// Rust source line 21
// /// More than one keystroke produces a chord.

// Rust source line 22
// ///

// Rust source line 23
// /// This should always contain at least one keystroke.

// Rust source line 51
// /// The [`PlatformStyle`] to use when displaying this keybinding.

// Rust source line 53
// /// Determines whether the keybinding is meant for vim mode.

// Rust source line 55
// /// Indicates whether the keybinding is currently disabled.

// Rust source line 59
// /// Controls how a [`KeyBinding`] is presented.

// Rust source line 62
// /// Render each key using compact key dimensions and muted colors.

// Rust source line 65
// /// Render keys and modifier symbols using the same metrics and colors as a [`Label`].

// Rust source line 82
// /// Returns the highest precedence keybinding for an action. This is the last binding added to

// Rust source line 83
// /// the keymap. User bindings are added after built-in bindings so that they take precedence.

// Rust source line 88
// /// Like `for_action`, but lets you specify the context from which keybindings are matched.

// Rust source line 109
// /// Returns whether keybindings use Vim-style notation.

// Rust source line 114
// /// Sets the application-wide visibility of keybindings.

// Rust source line 120
// /// Returns whether keybindings are visible application-wide.

// Rust source line 152
// /// Sets the [`PlatformStyle`] for this [`KeyBinding`].

// Rust source line 158
// /// Sets the size for this [`KeyBinding`].

// Rust source line 164
// /// Sets how this keybinding is presented.

// Rust source line 170
// /// Sets the color used to render the keybinding.

// Rust source line 176
// /// Sets whether this keybinding is currently disabled.

// Rust source line 177
// /// Disabled keybinds will be rendered in a dimmed state.

// Rust source line 188
// /// Resolves this keybinding's keystrokes the same way rendering does

// Rust source line 189
// /// (matching the visible accelerator). Returns `None` when there is no

// Rust source line 190
// /// binding.

// Rust source line 211
// /// Resolves this keybinding to a human-readable shortcut string in the same

// Rust source line 212
// /// platform format shown to sighted users (e.g. `"Ctrl-S"`, `"Command-S"`,

// Rust source line 213
// /// or `"Ctrl-K Ctrl-S"` for a chord), matching the visible accelerator. This

// Rust source line 214
// /// is the format AccessKit's `keyboard_shortcut` property expects. Returns

// Rust source line 215
// /// `None` when there is no binding.

// Rust source line 647
// /// Returns a textual representation of the key binding for the given [`Action`].

// Rust source line 690
// /// Returns a textual representation of the given [`Keystroke`].

