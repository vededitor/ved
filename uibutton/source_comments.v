// SPDX-License-Identifier: GPL-3.0-or-later
module uibutton

// Original production commentary; executable translations live beside this file.
// Rust source line 11
// /// An element that creates a button with a label and optional icons.
// Rust source line 12
// ///
// Rust source line 13
// /// Common buttons:
// Rust source line 14
// /// - Label, Icon + Label: [`Button`] (this component)
// Rust source line 15
// /// - Icon only: [`IconButton`]
// Rust source line 16
// /// - Custom: [`ButtonLike`]
// Rust source line 17
// ///
// Rust source line 18
// /// To create a more complex button than what the [`Button`] or [`IconButton`] components provide, use
// Rust source line 19
// /// [`ButtonLike`] directly.
// Rust source line 20
// ///
// Rust source line 21
// /// # Examples
// Rust source line 22
// ///
// Rust source line 23
// /// **A button with a label**, is typically used in scenarios such as a form, where the button's label
// Rust source line 24
// /// indicates what action will be performed when the button is clicked.
// Rust source line 25
// ///
// Rust source line 26
// /// ```
// Rust source line 27
// /// use ui::prelude::*;
// Rust source line 28
// ///
// Rust source line 29
// /// Button::new("button_id", "Click me!")
// Rust source line 30
// ///     .on_click(|event, window, cx| {
// Rust source line 31
// ///         // Handle click event
// Rust source line 32
// ///     });
// Rust source line 33
// /// ```
// Rust source line 34
// ///
// Rust source line 35
// /// **A toggleable button**, is typically used in scenarios such as a toolbar,
// Rust source line 36
// /// where the button's state indicates whether a feature is enabled or not, or
// Rust source line 37
// /// a trigger for a popover menu, where clicking the button toggles the visibility of the menu.
// Rust source line 38
// ///
// Rust source line 39
// /// ```
// Rust source line 40
// /// use ui::prelude::*;
// Rust source line 41
// ///
// Rust source line 42
// /// Button::new("button_id", "Click me!")
// Rust source line 43
// ///     .start_icon(Icon::new(IconName::Check))
// Rust source line 44
// ///     .toggle_state(true)
// Rust source line 45
// ///     .on_click(|event, window, cx| {
// Rust source line 46
// ///         // Handle click event
// Rust source line 47
// ///     });
// Rust source line 48
// /// ```
// Rust source line 49
// ///
// Rust source line 50
// /// To change the style of the button when it is selected use the [`selected_style`][Button::selected_style] method.
// Rust source line 51
// ///
// Rust source line 52
// /// ```
// Rust source line 53
// /// use ui::prelude::*;
// Rust source line 54
// /// use ui::TintColor;
// Rust source line 55
// ///
// Rust source line 56
// /// Button::new("button_id", "Click me!")
// Rust source line 57
// ///     .toggle_state(true)
// Rust source line 58
// ///     .selected_style(ButtonStyle::Tinted(TintColor::Accent))
// Rust source line 59
// ///     .on_click(|event, window, cx| {
// Rust source line 60
// ///         // Handle click event
// Rust source line 61
// ///     });
// Rust source line 62
// /// ```
// Rust source line 63
// /// This will create a button with a blue tinted background when selected.
// Rust source line 64
// ///
// Rust source line 65
// /// **A full-width button**, is typically used in scenarios such as the bottom of a modal or form, where it occupies the entire width of its container.
// Rust source line 66
// /// The button's content, including text and icons, is centered by default.
// Rust source line 67
// ///
// Rust source line 68
// /// ```
// Rust source line 69
// /// use ui::prelude::*;
// Rust source line 70
// ///
// Rust source line 71
// /// let button = Button::new("button_id", "Click me!")
// Rust source line 72
// ///     .full_width()
// Rust source line 73
// ///     .on_click(|event, window, cx| {
// Rust source line 74
// ///         // Handle click event
// Rust source line 75
// ///     });
// Rust source line 76
// /// ```
// Rust source line 77
// ///
// Rust source line 97
// /// Creates a new [`Button`] with a specified identifier and label.
// Rust source line 98
// ///
// Rust source line 99
// /// This is the primary constructor for a [`Button`] component. It initializes
// Rust source line 100
// /// the button with the provided identifier and label text, setting all other
// Rust source line 101
// /// properties to their default values, which can be customized using the
// Rust source line 102
// /// builder pattern methods provided by this struct.
// Rust source line 122
// /// Sets the color of the button's label.
// Rust source line 128
// /// Sets the label announced by assistive technology.
// Rust source line 129
// /// Defaults to the button's visible label.
// Rust source line 135
// /// Sets the supplementary description announced by assistive technology
// Rust source line 136
// /// after the button's name, role, and value.
// Rust source line 142
// /// Sets the current value reported to assistive technology. Use this when
// Rust source line 143
// /// the button represents a control with a value, such as a combobox
// Rust source line 144
// /// trigger whose value is the current selection.
// Rust source line 150
// /// Overrides the role reported to assistive technology.
// Rust source line 151
// /// Defaults to [`gpui::Role::Button`].
// Rust source line 157
// /// Sets the expanded state reported to assistive technology, for buttons
// Rust source line 158
// /// that control a popup (e.g. dropdown or disclosure triggers).
// Rust source line 164
// /// Registers a handler for an accessibility action (e.g.
// Rust source line 165
// /// [`gpui::accesskit::Action::Expand`]) dispatched by assistive technology.
// Rust source line 175
// /// Defines the size of the button's label.
// Rust source line 181
// /// Sets the label used when the button is in a selected state.
// Rust source line 187
// /// Sets the label color used when the button is in a selected state.
// Rust source line 193
// /// Sets an icon to display at the start (left) of the button label.
// Rust source line 194
// ///
// Rust source line 195
// /// The icon's color will be overridden to `Color::Disabled` when the button is disabled.
// Rust source line 201
// /// Sets an icon to display at the end (right) of the button label.
// Rust source line 202
// ///
// Rust source line 203
// /// The icon's color will be overridden to `Color::Disabled` when the button is disabled.
// Rust source line 209
// /// Display the keybinding that triggers the button action.
// Rust source line 215
// /// Lets the keybinding wrap onto its own line when the button is too narrow
// Rust source line 216
// /// to fit it next to the label, growing the button to fit both lines.
// Rust source line 222
// /// Sets the position of the keybinding relative to the button label.
// Rust source line 223
// ///
// Rust source line 224
// /// This method allows you to specify where the keybinding should be displayed
// Rust source line 225
// /// in relation to the button's label.
// Rust source line 231
// /// Sets the alpha property of the color of label.
// Rust source line 237
// /// Truncates overflowing labels with an ellipsis (`…`) if needed.
// Rust source line 238
// ///
// Rust source line 239
// /// Buttons with static labels should _never_ be truncated, ensure
// Rust source line 240
// /// this is only used when the label is dynamic and may overflow.
// Rust source line 246
// /// Displays a rotating loading spinner in place of the `start_icon`.
// Rust source line 247
// ///
// Rust source line 248
// /// When `loading` is `true`, any `start_icon` is ignored. and a rotating
// Rust source line 249
// /// loading spinner is shown instead.
// Rust source line 257
// /// Sets the selected state of the button.
// Rust source line 258
// ///
// Rust source line 259
// /// # Examples
// Rust source line 260
// ///
// Rust source line 261
// /// Create a toggleable button that changes appearance when selected:
// Rust source line 262
// ///
// Rust source line 263
// /// ```
// Rust source line 264
// /// use ui::prelude::*;
// Rust source line 265
// /// use ui::TintColor;
// Rust source line 266
// ///
// Rust source line 267
// /// let selected = true;
// Rust source line 268
// ///
// Rust source line 269
// /// Button::new("toggle_button", "Toggle Me")
// Rust source line 270
// ///     .start_icon(Icon::new(IconName::Check))
// Rust source line 271
// ///     .toggle_state(selected)
// Rust source line 272
// ///     .selected_style(ButtonStyle::Tinted(TintColor::Accent))
// Rust source line 273
// ///     .on_click(|event, window, cx| {
// Rust source line 274
// ///         // Toggle the selected state
// Rust source line 275
// ///     });
// Rust source line 276
// /// ```
// Rust source line 284
// /// Sets the style for the button in a selected state.
// Rust source line 285
// ///
// Rust source line 286
// /// # Examples
// Rust source line 287
// ///
// Rust source line 288
// /// Customize the selected appearance of a button:
// Rust source line 289
// ///
// Rust source line 290
// /// ```
// Rust source line 291
// /// use ui::prelude::*;
// Rust source line 292
// /// use ui::TintColor;
// Rust source line 293
// ///
// Rust source line 294
// /// Button::new("styled_button", "Styled Button")
// Rust source line 295
// ///     .toggle_state(true)
// Rust source line 296
// ///     .selected_style(ButtonStyle::Tinted(TintColor::Accent));
// Rust source line 297
// /// ```
// Rust source line 305
// /// Disables the button, preventing interaction and changing its appearance.
// Rust source line 306
// ///
// Rust source line 307
// /// When disabled, the button's icon and label will use `Color::Disabled`.
// Rust source line 308
// ///
// Rust source line 309
// /// # Examples
// Rust source line 310
// ///
// Rust source line 311
// /// Create a disabled button:
// Rust source line 312
// ///
// Rust source line 313
// /// ```
// Rust source line 314
// /// use ui::prelude::*;
// Rust source line 315
// ///
// Rust source line 316
// /// Button::new("disabled_button", "Can't Click Me")
// Rust source line 317
// ///     .disabled(true);
// Rust source line 318
// /// ```
// Rust source line 342
// /// Sets a fixed width for the button.
// Rust source line 343
// ///
// Rust source line 344
// /// # Examples
// Rust source line 345
// ///
// Rust source line 346
// /// Create a button with a fixed width of 100 pixels:
// Rust source line 347
// ///
// Rust source line 348
// /// ```
// Rust source line 349
// /// use ui::prelude::*;
// Rust source line 350
// ///
// Rust source line 351
// /// Button::new("fixed_width_button", "Fixed Width")
// Rust source line 352
// ///     .width(px(100.0));
// Rust source line 353
// /// ```
// Rust source line 359
// /// Makes the button take up the full width of its container.
// Rust source line 360
// ///
// Rust source line 361
// /// # Examples
// Rust source line 362
// ///
// Rust source line 363
// /// Create a button that takes up the full width of its container:
// Rust source line 364
// ///
// Rust source line 365
// /// ```
// Rust source line 366
// /// use ui::prelude::*;
// Rust source line 367
// ///
// Rust source line 368
// /// Button::new("full_width_button", "Full Width")
// Rust source line 369
// ///     .full_width();
// Rust source line 370
// /// ```
// Rust source line 382
// /// Sets the visual style of the button.
// Rust source line 388
// /// Sets the size of the button.
// Rust source line 394
// /// Sets a tooltip that appears on hover.
// Rust source line 395
// ///
// Rust source line 396
// /// # Examples
// Rust source line 397
// ///
// Rust source line 398
// /// Add a tooltip to a button:
// Rust source line 399
// ///
// Rust source line 400
// /// ```
// Rust source line 401
// /// use ui::{Tooltip, prelude::*};
// Rust source line 402
// ///
// Rust source line 403
// /// Button::new("tooltip_button", "Hover Me")
// Rust source line 404
// ///     .tooltip(Tooltip::text("This is a tooltip"));
// Rust source line 405
// /// ```
// Rust source line 450
// // Announce the displayed keybinding to assistive technology via
// Rust source line 451
// // `aria-keyshortcuts` so screen-reader users hear the same shortcut
// Rust source line 452
// // sighted users see next to the button.
// Rust source line 459
// // A combobox's value is its visible text, so expose it as the
// Rust source line 460
// // accessible value by default. This lets combobox triggers announce
// Rust source line 461
// // their current selection without each caller wiring it up.
// Rust source line 537
// // Wrapping follows child order even in a reversed row, so order the
// Rust source line 538
// // children instead to keep a `Start` keybinding on the first line.
