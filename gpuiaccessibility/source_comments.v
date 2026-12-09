// SPDX-License-Identifier: GPL-3.0-or-later
// Exact upstream production comments; translated explanations accompany the implementation.
module gpuiaccessibility

// Rust source line 1
// //! # Accessibility in GPUI
// Rust source line 2
// //!
// Rust source line 3
// //! "Accessibility" refers to the ability of your application to be used by all
// Rust source line 4
// //! users, regardless of disability status. There are many aspects, all important, including:
// Rust source line 5
// //! - Ensuring sufficient text contrast.
// Rust source line 6
// //! - Providing a mechanism to disable animations.
// Rust source line 7
// //! - Providing a mechanism to increase text sizes.
// Rust source line 8
// //! - etc.
// Rust source line 9
// //!
// Rust source line 10
// //! This guide is focused on **programmatic accessibility**. This allows
// Rust source line 11
// //! assistive technology, such as screen readers or Braille displays, to inspect
// Rust source line 12
// //! and interact with your app. Docs for contributors working on accessibility
// Rust source line 13
// //! support can be found in the `a11y` module's doc comment.
// Rust source line 14
// //!
// Rust source line 15
// //! GPUI integrates with [AccessKit] to provide programmatic accessibility
// Rust source line 16
// //! features (referred to as simply "accessibility" for the rest of this guide).
// Rust source line 17
// //!
// Rust source line 18
// //! A minimal example can be found in the `examples/a11y` directory.
// Rust source line 19
// //!
// Rust source line 20
// //! ## Background
// Rust source line 21
// //!
// Rust source line 22
// //! Accessibility support is based on two key capabilities:
// Rust source line 23
// //! - Exposing information about the current UI state to assistive technology.
// Rust source line 24
// //! - Responding to actions requested by assistive technology.
// Rust source line 25
// //!
// Rust source line 26
// //! For example, a screen reader might want to announce to the user that a new
// Rust source line 27
// //! button has appeared. The user may then want to use a voice control program
// Rust source line 28
// //! to press that button.
// Rust source line 29
// //!
// Rust source line 30
// //! ### IDs in GPUI - [`ElementId`] and [`GlobalElementId`]
// Rust source line 31
// //!
// Rust source line 32
// //! In GPUI, each [`Element`] can have an [`id`][Element::id]:
// Rust source line 33
// //! ```rust
// Rust source line 34
// //! # use gpui::*;
// Rust source line 35
// //! let div_with_id = div().id("my-id").child(text!("hello"));
// Rust source line 36
// //!
// Rust source line 37
// //! // IDs are optional
// Rust source line 38
// //! let div_without_id = div().child(text!("hello"));
// Rust source line 39
// //! ```
// Rust source line 40
// //!
// Rust source line 41
// //! [`Element`]s with IDs are also assigned a [`GlobalElementId`]. This global
// Rust source line 42
// //! ID is formed by composing all the non-`None` IDs of its ancestors. For
// Rust source line 43
// //! example:
// Rust source line 44
// //! ```rust
// Rust source line 45
// //! # use gpui::*;
// Rust source line 46
// //! let inner = div().id("inner-id");
// Rust source line 47
// //! let middle = div().child(inner);  // no ID
// Rust source line 48
// //! let outer = div().id("outer-id").child(middle);
// Rust source line 49
// //! ```
// Rust source line 50
// //! In this example, `inner`s global ID is (roughly speaking) `["outer-id",
// Rust source line 51
// //! "inner-id"]`.
// Rust source line 52
// //!
// Rust source line 53
// //! Since `middle` doesn't have an ID itself, it has no global ID.
// Rust source line 54
// //!
// Rust source line 55
// //! [`GlobalElementId`]s should be unique per-frame. Duplicate global IDs in the
// Rust source line 56
// //! same frame will likely cause bugs.
// Rust source line 57
// //!
// Rust source line 58
// //! ### IDs and accessibility
// Rust source line 59
// //!
// Rust source line 60
// //! When GPUI renders a frame, it walks your UI tree, and finds nodes with
// Rust source line 61
// //! global IDs, and informs assistive technology about this node.
// Rust source line 62
// //!
// Rust source line 63
// //! In order for nodes to be reported, they must also have a non-`None`
// Rust source line 64
// //! [`role`][Element::a11y_role]. This is used to inform assistive technology
// Rust source line 65
// //! what *sort* of node it is (button, label, table, etc.). You can use
// Rust source line 66
// //! [`div().id(...).role()`][StatefulInteractiveElement::role] to set the role.
// Rust source line 67
// //!
// Rust source line 68
// //! Nodes with the same global ID *across frames* are considered to be "the
// Rust source line 69
// //! same" node. For example:
// Rust source line 70
// //! ```rust
// Rust source line 71
// //! # use gpui::*;
// Rust source line 72
// //! // The UI in frame 1
// Rust source line 73
// //! let frame_1 = div()
// Rust source line 74
// //!     .id("parent")
// Rust source line 75
// //!     .role(Role::Button)
// Rust source line 76
// //!     .child(
// Rust source line 77
// //!       div()
// Rust source line 78
// //!         .id("id-1")
// Rust source line 79
// //!         .role(Role::Label)
// Rust source line 80
// //!         .child(text!("hello"))
// Rust source line 81
// //!     );
// Rust source line 82
// //!
// Rust source line 83
// //! // The UI on the next frame
// Rust source line 84
// //! let frame_2 = div()
// Rust source line 85
// //!     .id("parent")
// Rust source line 86
// //!     .role(Role::Button)
// Rust source line 87
// //!     .child(
// Rust source line 88
// //!       div()
// Rust source line 89
// //!         .id("id-2")  // <- different ID
// Rust source line 90
// //!         .role(Role::Label)
// Rust source line 91
// //!         .child(text!("hello"))
// Rust source line 92
// //!     );
// Rust source line 93
// //! ```
// Rust source line 94
// //! Logically, the UI has not changed. But the screen reader has no way of
// Rust source line 95
// //! knowing that both child [`div`]s are "the same". So assistive technology
// Rust source line 96
// //! will interpret this as one node being removed, and another node being added.
// Rust source line 97
// //! This can be very disorienting for users, since announcements typically only
// Rust source line 98
// //! happen when something has *meaningfully* changed.
// Rust source line 99
// //!
// Rust source line 100
// //! In other words, by controlling the ID of an element, you can control whether
// Rust source line 101
// //! a change to a UI element is considered meaningful. You can also control
// Rust source line 102
// //! whether elements are reported to assistive technology *at all* by setting
// Rust source line 103
// //! the [`role`][Element::a11y_role], since nodes with no role are not reported.
// Rust source line 104
// //!
// Rust source line 105
// //! #### IDs and text
// Rust source line 106
// //!
// Rust source line 107
// //! Special care must be taken when dealing with text.
// Rust source line 108
// //!
// Rust source line 109
// //! GPUI provides the [`text!`] macro, which wraps strings in the [`Text`] type,
// Rust source line 110
// //! but automatically derives an ID. Usually, this is what you want. However,
// Rust source line 111
// //! the way it generates its ID is subtle and perhaps surprising.
// Rust source line 112
// //!
// Rust source line 113
// //! The ID of an invocation of the [`text!`] macro is derived from the
// Rust source line 114
// //! **location in the source code of that invocation**. For example:
// Rust source line 115
// //!
// Rust source line 116
// //! ```rust
// Rust source line 117
// //! # use gpui::*;
// Rust source line 118
// //! let a = text!("a");
// Rust source line 119
// //! let b = text!("b");
// Rust source line 120
// //!
// Rust source line 121
// //! // Different source locations, different IDs
// Rust source line 122
// //! assert_ne!(a.id(), b.id());
// Rust source line 123
// //!
// Rust source line 124
// //! // However:
// Rust source line 125
// //!
// Rust source line 126
// //! fn make_text(s: &str) -> Text { text!(s) }
// Rust source line 127
// //!
// Rust source line 128
// //! let a = make_text("a");
// Rust source line 129
// //! let b = make_text("b");
// Rust source line 130
// //!
// Rust source line 131
// //! // Both `a` and `b` are produced by the same `text!` invocation, so the IDs
// Rust source line 132
// //! // are the same
// Rust source line 133
// //! assert_eq!(a.id(), b.id());
// Rust source line 134
// //! ```
// Rust source line 135
// //! This can produce surprising behaviour. For example, this footgun:
// Rust source line 136
// //! ```rust
// Rust source line 137
// //! # use gpui::*;
// Rust source line 138
// //! let todos = vec!["eat lunch", "drink water", "go to gym"];
// Rust source line 139
// //! let todo_divs = todos.into_iter().map(|todo| {
// Rust source line 140
// //!     text!(todo)
// Rust source line 141
// //! });
// Rust source line 142
// //!
// Rust source line 143
// //! div()
// Rust source line 144
// //!     .id("todo-list")
// Rust source line 145
// //!     .role(Role::Document)
// Rust source line 146
// //!     .children(todo_divs);  // ERROR: multiple nodes with the same global ID
// Rust source line 147
// //! ```
// Rust source line 148
// //!
// Rust source line 149
// //! Here, when we map the iterator, since we have only written [`text!`] once,
// Rust source line 150
// //! there is only one ID. And since they have the same ancestors and the same
// Rust source line 151
// //! ID, they will have the same global ID. In release builds, this will mean
// Rust source line 152
// //! some nodes get silently dropped!
// Rust source line 153
// //!
// Rust source line 154
// //! To fix this, you can set an ID:
// Rust source line 155
// //! ```rust
// Rust source line 156
// //! # use gpui::*;
// Rust source line 157
// //! let todos = vec!["eat lunch", "drink water", "go to gym"];
// Rust source line 158
// //! let todo_divs = todos.into_iter().enumerate().map(|(index, todo)| {
// Rust source line 159
// //!     text!(todo).with_id(index)  // OR `text(id = index, todo)`
// Rust source line 160
// //! });
// Rust source line 161
// //!
// Rust source line 162
// //! div()
// Rust source line 163
// //!     .id("todo-list")
// Rust source line 164
// //!     .role(Role::Document)
// Rust source line 165
// //!     .children(todo_divs);
// Rust source line 166
// //! ```
// Rust source line 167
// //! Another possible solution is to wrap the [`text!`] in another node that
// Rust source line 168
// //! *does* have a unique global ID. For example:
// Rust source line 169
// //! ```rust
// Rust source line 170
// //! # use gpui::*;
// Rust source line 171
// //! let todos = vec!["eat lunch", "drink water", "go to gym"];
// Rust source line 172
// //! let todo_divs = todos.into_iter().enumerate().map(|(index, todo)| {
// Rust source line 173
// //!     div().id(index).child(text!(todo))
// Rust source line 174
// //! });
// Rust source line 175
// //!
// Rust source line 176
// //! div()
// Rust source line 177
// //!     .id("todo-list")
// Rust source line 178
// //!     .role(Role::Document)
// Rust source line 179
// //!     .children(todo_divs);
// Rust source line 180
// //! ```
// Rust source line 181
// //! Since the AccessKit [`NodeId`][accesskit::NodeId] is derived from the global
// Rust source line 182
// //! ID, and the global ID takes into account the IDs of all ancestors, this
// Rust source line 183
// //! works too.
// Rust source line 184
// //!
// Rust source line 185
// //! Occasionally, you will need to create a [`Text`] element with *no* ID. You
// Rust source line 186
// //! can achieve this with [`Text::new_inaccessible`]. If you are creating a
// Rust source line 187
// //! custom UI component (e.g. a button), you may want this so that you can set a
// Rust source line 188
// //! label property on a parent [`div`] without duplicating the text in the
// Rust source line 189
// //! accessibility tree.
// Rust source line 190
// //!
// Rust source line 191
// //! ### Handling actions
// Rust source line 192
// //!
// Rust source line 193
// //! Assistive technology can dispatch actions to the UI. While many users of
// Rust source line 194
// //! assistive technology use traditional input devices (e.g. a keyboard), some
// Rust source line 195
// //! use more specialized systems. For example, users with limited mobility may
// Rust source line 196
// //! use voice control to interact with your app.
// Rust source line 197
// //!
// Rust source line 198
// //! When a user dispatches an action, it is dispatched *to a specific node*. It
// Rust source line 199
// //! is your responsibility to tell the UI elements how they should respond when
// Rust source line 200
// //! a request comes in.
// Rust source line 201
// //!
// Rust source line 202
// //! Note, these actions are **totally unrelated** to GPUI's [`Action`] trait.
// Rust source line 203
// //! AccessKit exposes [`accesskit::Action`]. In GPUI, this is re-exported as
// Rust source line 204
// //! [`AccessibleAction`].
// Rust source line 205
// //!
// Rust source line 206
// //! To respond to an accessible action, use
// Rust source line 207
// //! [`div().on_a11y_action()`][InteractiveElement::on_a11y_action]:
// Rust source line 208
// //! ```rust,ignore
// Rust source line 209
// //! div()
// Rust source line 210
// //!     .id("my-slider")
// Rust source line 211
// //!     .role(Role::Slider)
// Rust source line 212
// //!     .on_a11y_action(AccessibleAction::Increment, |_extra, _window, _cx| {
// Rust source line 213
// //!         position += 1;
// Rust source line 214
// //!         cx.notify();
// Rust source line 215
// //!     })
// Rust source line 216
// //!     .child(my_cool_slider());
// Rust source line 217
// //! ```
// Rust source line 218
// //!
// Rust source line 219
// //! Note that some common actions are automatically registered. For example,
// Rust source line 220
// //! [`.on_click()`][StatefulInteractiveElement::on_click] adds an
// Rust source line 221
// //! [`AccessibleAction::Click`] handler that calls the click handler.
// Rust source line 222
// //!
// Rust source line 223
// //! ## Synthetic children
// Rust source line 224
// //!
// Rust source line 225
// //! Sometimes, a custom [`Element`] may want to appear as if it is really made
// Rust source line 226
// //! of multiple nodes. For example, a totally hypothetical custom text editor
// Rust source line 227
// //! element may want to have [`Role::TextInput`], while presenting children
// Rust source line 228
// //! consisting of [`Role::TextRun`]s.
// Rust source line 229
// //!
// Rust source line 230
// //! This is possible using [`Element::a11y_synthetic_children`]. For example:
// Rust source line 231
// //! ```rust,ignore
// Rust source line 232
// //! # use gpui::*;
// Rust source line 233
// //! impl Element for MyCustomTextField {
// Rust source line 234
// //!
// Rust source line 235
// //!     // ...
// Rust source line 236
// //!     
// Rust source line 237
// //!     fn a11y_role(&self) -> Option<Role> {
// Rust source line 238
// //!         Some(Role::TextInput)
// Rust source line 239
// //!     }
// Rust source line 240
// //!     
// Rust source line 241
// //!     fn a11y_synthetic_children(
// Rust source line 242
// //!         &mut self,
// Rust source line 243
// //!         _prepaint: &mut Self::PrepaintState,
// Rust source line 244
// //!         builder: &mut A11ySubtreeBuilder,
// Rust source line 245
// //!     ) {
// Rust source line 246
// //!         // Create the synthetic child node
// Rust source line 247
// //!         let mut run = accesskit::Node::new(Role::TextRun);
// Rust source line 248
// //!         run.set_value(self.text.clone());
// Rust source line 249
// //!         run.set_character_lengths(
// Rust source line 250
// //!             self.text.chars().map(|c| c.len_utf8() as u8).collect::<Vec<_>>(),
// Rust source line 251
// //!         );
// Rust source line 252
// //!
// Rust source line 253
// //!         // Insert it as a child of `MyCustomTextField`
// Rust source line 254
// //!         let run_id = builder.synthetic_node_id(0);
// Rust source line 255
// //!         builder.push_child(run_id, run);
// Rust source line 256
// //!
// Rust source line 257
// //!         // You can also mutate the parent (i.e. the `MyCustomTextField`)
// Rust source line 258
// //!         let caret = accesskit::TextPosition {
// Rust source line 259
// //!             node: run_id,
// Rust source line 260
// //!             character_index: self.cursor,
// Rust source line 261
// //!         };
// Rust source line 262
// //!         builder.parent_node().set_text_selection(accesskit::TextSelection {
// Rust source line 263
// //!             anchor: caret,
// Rust source line 264
// //!             focus: caret,
// Rust source line 265
// //!         });
// Rust source line 266
// //!     }
// Rust source line 267
// //! }
// Rust source line 268
// //! ```
// Rust source line 269
// //!
// Rust source line 270
// //! Notably, synthetic children are added *after* an element is
// Rust source line 271
// //! [prepainted][Element::prepaint], so prepaint state can be used (for example,
// Rust source line 272
// //! to determine what is visible on screen).
// Rust source line 273
// //!
// Rust source line 274
// //! ## Further reading
// Rust source line 275
// //!
// Rust source line 276
// //! Designing high-quality accessible interfaces can be challenging, in the same
// Rust source line 277
// //! way that designing high-quality traditional interfaces can be. The
// Rust source line 278
// //! following pages have useful information:
// Rust source line 279
// //!
// Rust source line 280
// //! - [AccessKit]: The cross-platform accessibility toolkit GPUI uses
// Rust source line 281
// //!   internally.
// Rust source line 282
// //! - [MDN WAI-ARIA basics][mdn-aria]: Introduction to roles, properties, and
// Rust source line 283
// //!   states.
// Rust source line 284
// //! - [ARIA Authoring Practices Guide][apg]: W3C patterns for accessible
// Rust source line 285
// //!   widgets.
// Rust source line 286
// //!
// Rust source line 287
// //! Note that, while GPUI mimics web APIs, it doesn't necessarily behave
// Rust source line 288
// //! *exactly* as a web browser would with the same attributes.
// Rust source line 289
// //!
// Rust source line 290
// //! [AccessKit]: https://accesskit.dev/
// Rust source line 291
// //! [mdn-aria]: https://developer.mozilla.org/en-US/docs/Learn_web_development/Core/Accessibility/WAI-ARIA_basics
// Rust source line 292
// //! [apg]: https://www.w3.org/WAI/ARIA/apg/
// Rust source line 295
// // so I don't have to qualify every type :)
