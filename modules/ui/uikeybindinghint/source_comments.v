// SPDX-License-Identifier: GPL-3.0-or-later
// Original production comments from crates/ui/src/components/keybinding_hint.rs.
// Rust documentation code is retained as provenance; equivalent V examples are exercised by the module tests.
module uikeybindinghint

// Source line 6
// /// Represents a hint for a keybinding, optionally with a prefix and suffix.

// Source line 7
// ///

// Source line 8
// /// This struct allows for the creation and customization of a keybinding hint,

// Source line 9
// /// which can be used to display keyboard shortcuts or commands in a user interface.

// Source line 10
// ///

// Source line 11
// /// # Examples

// Source line 12
// ///

// Source line 13
// /// ```no_run

// Source line 14
// /// use gpui::{App, Hsla, KeybindingKeystroke, Keystroke};

// Source line 15
// /// use ui::prelude::*;

// Source line 16
// /// use ui::{KeyBinding, KeybindingHint};

// Source line 17
// ///

// Source line 18
// /// # fn example(cx: &App) {

// Source line 19
// /// let hint = KeybindingHint::new(

// Source line 20
// ///     KeyBinding::from_keystrokes(vec![KeybindingKeystroke::from_keystroke(Keystroke::parse("ctrl-s").unwrap())].into(), false),

// Source line 21
// ///     Hsla::black()

// Source line 22
// /// )

// Source line 23
// ///     .prefix("Save:")

// Source line 24
// ///     .size(Pixels::from(14.0));

// Source line 25
// /// # }

// Source line 26
// /// ```

// Source line 37
// /// Creates a new `KeybindingHint` with the specified keybinding.

// Source line 38
// ///

// Source line 39
// /// This method initializes a new `KeybindingHint` instance with the given keybinding,

// Source line 40
// /// setting all other fields to their default values.

// Source line 41
// ///

// Source line 42
// /// # Examples

// Source line 43
// ///

// Source line 44
// /// ```no_run

// Source line 45
// /// use gpui::{App, Hsla, KeybindingKeystroke, Keystroke};

// Source line 46
// /// use ui::prelude::*;

// Source line 47
// /// use ui::{KeyBinding, KeybindingHint};

// Source line 48
// ///

// Source line 49
// /// # fn example(cx: &App) {

// Source line 50
// /// let hint = KeybindingHint::new(

// Source line 51
// ///     KeyBinding::from_keystrokes(vec![KeybindingKeystroke::from_keystroke(Keystroke::parse("ctrl-c").unwrap())].into(), false),

// Source line 52
// ///     Hsla::black()

// Source line 53
// /// );

// Source line 54
// /// # }

// Source line 55
// /// ```

// Source line 66
// /// Creates a new `KeybindingHint` with a prefix and keybinding.

// Source line 67
// ///

// Source line 68
// /// This method initializes a new `KeybindingHint` instance with the given prefix and keybinding,

// Source line 69
// /// setting all other fields to their default values.

// Source line 70
// ///

// Source line 71
// /// # Examples

// Source line 72
// ///

// Source line 73
// /// ```no_run

// Source line 74
// /// use gpui::{App, Hsla, KeybindingKeystroke, Keystroke};

// Source line 75
// /// use ui::prelude::*;

// Source line 76
// /// use ui::{KeyBinding, KeybindingHint};

// Source line 77
// ///

// Source line 78
// /// # fn example(cx: &App) {

// Source line 79
// /// let hint = KeybindingHint::with_prefix(

// Source line 80
// ///     "Copy:",

// Source line 81
// ///     KeyBinding::from_keystrokes(vec![KeybindingKeystroke::from_keystroke(Keystroke::parse("ctrl-c").unwrap())].into(), false),

// Source line 82
// ///     Hsla::black()

// Source line 83
// /// );

// Source line 84
// /// # }

// Source line 85
// /// ```

// Source line 100
// /// Creates a new `KeybindingHint` with a keybinding and suffix.

// Source line 101
// ///

// Source line 102
// /// This method initializes a new `KeybindingHint` instance with the given keybinding and suffix,

// Source line 103
// /// setting all other fields to their default values.

// Source line 104
// ///

// Source line 105
// /// # Examples

// Source line 106
// ///

// Source line 107
// /// ```no_run

// Source line 108
// /// use gpui::{App, Hsla, KeybindingKeystroke, Keystroke};

// Source line 109
// /// use ui::prelude::*;

// Source line 110
// /// use ui::{KeyBinding, KeybindingHint};

// Source line 111
// ///

// Source line 112
// /// # fn example(cx: &App) {

// Source line 113
// /// let hint = KeybindingHint::with_suffix(

// Source line 114
// ///     KeyBinding::from_keystrokes(vec![KeybindingKeystroke::from_keystroke(Keystroke::parse("ctrl-v").unwrap())].into(), false),

// Source line 115
// ///     "Paste",

// Source line 116
// ///     Hsla::black()

// Source line 117
// /// );

// Source line 118
// /// # }

// Source line 119
// /// ```

// Source line 134
// /// Sets the prefix for the keybinding hint.

// Source line 135
// ///

// Source line 136
// /// This method allows adding or changing the prefix text that appears before the keybinding.

// Source line 137
// ///

// Source line 138
// /// # Examples

// Source line 139
// ///

// Source line 140
// /// ```no_run

// Source line 141
// /// use gpui::{App, Hsla, KeybindingKeystroke, Keystroke};

// Source line 142
// /// use ui::prelude::*;

// Source line 143
// /// use ui::{KeyBinding, KeybindingHint};

// Source line 144
// ///

// Source line 145
// /// # fn example(cx: &App) {

// Source line 146
// /// let hint = KeybindingHint::new(

// Source line 147
// ///     KeyBinding::from_keystrokes(vec![KeybindingKeystroke::from_keystroke(Keystroke::parse("ctrl-x").unwrap())].into(), false),

// Source line 148
// ///     Hsla::black()

// Source line 149
// /// )

// Source line 150
// ///     .prefix("Cut:");

// Source line 151
// /// # }

// Source line 152
// /// ```

// Source line 158
// /// Sets the suffix for the keybinding hint.

// Source line 159
// ///

// Source line 160
// /// This method allows adding or changing the suffix text that appears after the keybinding.

// Source line 161
// ///

// Source line 162
// /// # Examples

// Source line 163
// ///

// Source line 164
// /// ```no_run

// Source line 165
// /// use gpui::{App, Hsla, KeybindingKeystroke, Keystroke};

// Source line 166
// /// use ui::prelude::*;

// Source line 167
// /// use ui::{KeyBinding, KeybindingHint};

// Source line 168
// ///

// Source line 169
// /// # fn example(cx: &App) {

// Source line 170
// /// let hint = KeybindingHint::new(

// Source line 171
// ///     KeyBinding::from_keystrokes(vec![KeybindingKeystroke::from_keystroke(Keystroke::parse("ctrl-f").unwrap())].into(), false),

// Source line 172
// ///     Hsla::black()

// Source line 173
// /// )

// Source line 174
// ///     .suffix("Find");

// Source line 175
// /// # }

// Source line 176
// /// ```

// Source line 182
// /// Sets the size of the keybinding hint.

// Source line 183
// ///

// Source line 184
// /// This method allows specifying the size of the keybinding hint in pixels.

// Source line 185
// ///

// Source line 186
// /// # Examples

// Source line 187
// ///

// Source line 188
// /// ```no_run

// Source line 189
// /// use gpui::{App, Hsla, KeybindingKeystroke, Keystroke};

// Source line 190
// /// use ui::prelude::*;

// Source line 191
// /// use ui::{KeyBinding, KeybindingHint};

// Source line 192
// ///

// Source line 193
// /// # fn example(cx: &App) {

// Source line 194
// /// let hint = KeybindingHint::new(

// Source line 195
// ///     KeyBinding::from_keystrokes(vec![KeybindingKeystroke::from_keystroke(Keystroke::parse("ctrl-z").unwrap())].into(), false),

// Source line 196
// ///     Hsla::black()

// Source line 197
// /// )

// Source line 198
// ///     .size(Pixels::from(16.0));

// Source line 199
// /// # }

// Source line 200
// /// ```

