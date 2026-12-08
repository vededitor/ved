// SPDX-License-Identifier: GPL-3.0-or-later
module uilabel

// Original documentation retained beside the translated API. Rust usage examples
// are archival; docs/uilabel.md contains the corresponding V usage.

// crates/ui/src/components/label/label.rs:8
// /// A struct representing a label element in the UI.

// crates/ui/src/components/label/label.rs:9
// ///

// crates/ui/src/components/label/label.rs:10
// /// The `Label` struct stores the label text and common properties for a label element.

// crates/ui/src/components/label/label.rs:11
// /// It provides methods for modifying these properties.

// crates/ui/src/components/label/label.rs:12
// ///

// crates/ui/src/components/label/label.rs:13
// /// # Examples

// crates/ui/src/components/label/label.rs:14
// ///

// crates/ui/src/components/label/label.rs:15
// /// ```

// crates/ui/src/components/label/label.rs:16
// /// use ui::prelude::*;

// crates/ui/src/components/label/label.rs:17
// ///

// crates/ui/src/components/label/label.rs:18
// /// Label::new("Hello, World!");

// crates/ui/src/components/label/label.rs:19
// /// ```

// crates/ui/src/components/label/label.rs:20
// ///

// crates/ui/src/components/label/label.rs:21
// /// **A colored label**, for example labeling a dangerous action:

// crates/ui/src/components/label/label.rs:22
// ///

// crates/ui/src/components/label/label.rs:23
// /// ```

// crates/ui/src/components/label/label.rs:24
// /// use ui::prelude::*;

// crates/ui/src/components/label/label.rs:25
// ///

// crates/ui/src/components/label/label.rs:26
// /// let my_label = Label::new("Delete").color(Color::Error);

// crates/ui/src/components/label/label.rs:27
// /// ```

// crates/ui/src/components/label/label.rs:28
// ///

// crates/ui/src/components/label/label.rs:29
// /// **A label with a strikethrough**, for example labeling something that has been deleted:

// crates/ui/src/components/label/label.rs:30
// ///

// crates/ui/src/components/label/label.rs:31
// /// ```

// crates/ui/src/components/label/label.rs:32
// /// use ui::prelude::*;

// crates/ui/src/components/label/label.rs:33
// ///

// crates/ui/src/components/label/label.rs:34
// /// let my_label = Label::new("Deleted").strikethrough();

// crates/ui/src/components/label/label.rs:35
// /// ```

// crates/ui/src/components/label/label.rs:44
// /// Creates a new [`Label`] with the given text.

// crates/ui/src/components/label/label.rs:45
// ///

// crates/ui/src/components/label/label.rs:46
// /// # Examples

// crates/ui/src/components/label/label.rs:47
// ///

// crates/ui/src/components/label/label.rs:48
// /// ```

// crates/ui/src/components/label/label.rs:49
// /// use ui::prelude::*;

// crates/ui/src/components/label/label.rs:50
// ///

// crates/ui/src/components/label/label.rs:51
// /// let my_label = Label::new("Hello, World!");

// crates/ui/src/components/label/label.rs:52
// /// ```

// crates/ui/src/components/label/label.rs:61
// /// When enabled, text wrapped in backticks (e.g. `` `code` ``) will be

// crates/ui/src/components/label/label.rs:62
// /// rendered in the buffer (monospace) font.

// crates/ui/src/components/label/label.rs:68
// /// Sets the text of the [`Label`].

// crates/ui/src/components/label/label.rs:73
// /// Truncates the label from the start, keeping the end visible.

// crates/ui/src/components/label/label.rs:79
// /// Truncates overflowing text with an ellipsis (`…`) in the middle if needed.

// crates/ui/src/components/label/label.rs:85
// /// Wraps the text and truncates it with an ellipsis (`…`) at the end of

// crates/ui/src/components/label/label.rs:86
// /// the last visible line if it exceeds the given number of lines.

// crates/ui/src/components/label/label.rs:93
// // Style methods.

// crates/ui/src/components/label/label.rs:138
// /// Sets the size of the label using a [`LabelSize`].

// crates/ui/src/components/label/label.rs:139
// ///

// crates/ui/src/components/label/label.rs:140
// /// # Examples

// crates/ui/src/components/label/label.rs:141
// ///

// crates/ui/src/components/label/label.rs:142
// /// ```

// crates/ui/src/components/label/label.rs:143
// /// use ui::prelude::*;

// crates/ui/src/components/label/label.rs:144
// ///

// crates/ui/src/components/label/label.rs:145
// /// let my_label = Label::new("Hello, World!").size(LabelSize::Small);

// crates/ui/src/components/label/label.rs:146
// /// ```

// crates/ui/src/components/label/label.rs:152
// /// Sets the weight of the label using a [`FontWeight`].

// crates/ui/src/components/label/label.rs:153
// ///

// crates/ui/src/components/label/label.rs:154
// /// # Examples

// crates/ui/src/components/label/label.rs:155
// ///

// crates/ui/src/components/label/label.rs:156
// /// ```

// crates/ui/src/components/label/label.rs:157
// /// use gpui::FontWeight;

// crates/ui/src/components/label/label.rs:158
// /// use ui::prelude::*;

// crates/ui/src/components/label/label.rs:159
// ///

// crates/ui/src/components/label/label.rs:160
// /// let my_label = Label::new("Hello, World!").weight(FontWeight::BOLD);

// crates/ui/src/components/label/label.rs:161
// /// ```

// crates/ui/src/components/label/label.rs:167
// /// Sets the line height style of the label using a [`LineHeightStyle`].

// crates/ui/src/components/label/label.rs:168
// ///

// crates/ui/src/components/label/label.rs:169
// /// # Examples

// crates/ui/src/components/label/label.rs:170
// ///

// crates/ui/src/components/label/label.rs:171
// /// ```

// crates/ui/src/components/label/label.rs:172
// /// use ui::prelude::*;

// crates/ui/src/components/label/label.rs:173
// ///

// crates/ui/src/components/label/label.rs:174
// /// let my_label = Label::new("Hello, World!").line_height_style(LineHeightStyle::UiLabel);

// crates/ui/src/components/label/label.rs:175
// /// ```

// crates/ui/src/components/label/label.rs:181
// /// Sets the color of the label using a [`Color`].

// crates/ui/src/components/label/label.rs:182
// ///

// crates/ui/src/components/label/label.rs:183
// /// # Examples

// crates/ui/src/components/label/label.rs:184
// ///

// crates/ui/src/components/label/label.rs:185
// /// ```

// crates/ui/src/components/label/label.rs:186
// /// use ui::prelude::*;

// crates/ui/src/components/label/label.rs:187
// ///

// crates/ui/src/components/label/label.rs:188
// /// let my_label = Label::new("Hello, World!").color(Color::Accent);

// crates/ui/src/components/label/label.rs:189
// /// ```

// crates/ui/src/components/label/label.rs:195
// /// Sets the strikethrough property of the label.

// crates/ui/src/components/label/label.rs:196
// ///

// crates/ui/src/components/label/label.rs:197
// /// # Examples

// crates/ui/src/components/label/label.rs:198
// ///

// crates/ui/src/components/label/label.rs:199
// /// ```

// crates/ui/src/components/label/label.rs:200
// /// use ui::prelude::*;

// crates/ui/src/components/label/label.rs:201
// ///

// crates/ui/src/components/label/label.rs:202
// /// let my_label = Label::new("Hello, World!").strikethrough();

// crates/ui/src/components/label/label.rs:203
// /// ```

// crates/ui/src/components/label/label.rs:209
// /// Sets the italic property of the label.

// crates/ui/src/components/label/label.rs:210
// ///

// crates/ui/src/components/label/label.rs:211
// /// # Examples

// crates/ui/src/components/label/label.rs:212
// ///

// crates/ui/src/components/label/label.rs:213
// /// ```

// crates/ui/src/components/label/label.rs:214
// /// use ui::prelude::*;

// crates/ui/src/components/label/label.rs:215
// ///

// crates/ui/src/components/label/label.rs:216
// /// let my_label = Label::new("Hello, World!").italic();

// crates/ui/src/components/label/label.rs:217
// /// ```

// crates/ui/src/components/label/label.rs:223
// /// Sets the alpha property of the color of label.

// crates/ui/src/components/label/label.rs:224
// ///

// crates/ui/src/components/label/label.rs:225
// /// # Examples

// crates/ui/src/components/label/label.rs:226
// ///

// crates/ui/src/components/label/label.rs:227
// /// ```

// crates/ui/src/components/label/label.rs:228
// /// use ui::prelude::*;

// crates/ui/src/components/label/label.rs:229
// ///

// crates/ui/src/components/label/label.rs:230
// /// let my_label = Label::new("Hello, World!").alpha(0.5);

// crates/ui/src/components/label/label.rs:231
// /// ```

// crates/ui/src/components/label/label.rs:242
// /// Truncates overflowing text with an ellipsis (`…`) if needed.

// crates/ui/src/components/label/label.rs:261
// /// Styles the label to look like inline code.

// crates/ui/src/components/label/label.rs:300
// /// Parses backtick-delimited code spans from a string.

// crates/ui/src/components/label/label.rs:301
// ///

// crates/ui/src/components/label/label.rs:302
// /// Returns `None` if there are no matched backtick pairs.

// crates/ui/src/components/label/label.rs:303
// /// Otherwise returns the text with backticks stripped and the byte ranges

// crates/ui/src/components/label/label.rs:304
// /// of the code spans in the stripped string.
