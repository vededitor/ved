// Original logic/documentation comments, preserved with Rust source line numbers.
module windowa11y

// Rust source line 1
//! Accessibility support, provided by [AccessKit][accesskit].
// Rust source line 2
//!
// Rust source line 3
//! There are user-facing guide-level docs [here](crate::_accessibility).
// Rust source line 4
//!
// Rust source line 5
//! ## Architecture
// Rust source line 6
//!
// Rust source line 7
//! ```text
// Rust source line 8
//!                              ┌────────────────────────────────┐   ┌─────────────────────┐
// Rust source line 9
//!                           ┌─▶│ AccessKit Adapter (MacOS)      │◀─▶│ MacOS System APIs   │
// Rust source line 10
//!                           │  └────────────────────────────────┘   └─────────────────────┘
// Rust source line 11
//!                           │
// Rust source line 12
//! ┌──────┐   ┌───────────┐  │  ┌────────────────────────────────┐   ┌─────────────────────┐
// Rust source line 13
//! │ GPUI │◀─▶│ AccessKit │◀─┼─▶│ AccessKit Adapter (Windows)    │◀─▶│ Windows System APIs │
// Rust source line 14
//! └──────┘   └───────────┘  │  └────────────────────────────────┘   └─────────────────────┘
// Rust source line 15
//!                           │
// Rust source line 16
//!                           │  ┌────────────────────────────────┐   ┌─────────────────────┐
// Rust source line 17
//!                           └─▶│ AccessKit Adapter (Linux)      │◀─▶│ dbus                │
// Rust source line 18
//!                              └────────────────────────────────┘   └─────────────────────┘
// Rust source line 19
//! ```
// Rust source line 20
//!
// Rust source line 21
//! In order for GPUI apps to be usable for people using assistive technology,
// Rust source line 22
//! we must do a few things:
// Rust source line 23
//! - Inform the system when the UI changes meaningfully. This includes:
// Rust source line 24
//!   - Reporting new/removed/changed UI elements
// Rust source line 25
//!   - *Not* reporting irrelevant UI changes, e.g. an invisible `div()` being
// Rust source line 26
//!     added.
// Rust source line 27
//!   - Reporting the appearance and capabilities of each UI element. For example:
// Rust source line 28
//!     - What does this piece of text say?
// Rust source line 29
//!     - How far along is this progress bar?
// Rust source line 30
//!     - Can this node be focused?
// Rust source line 31
//!     - Can this node have a value directly assigned? (e.g. a slider)
// Rust source line 32
//! - Allowing the system to interact with the UI by dispatching actions to
// Rust source line 33
//!   nodes. Note that AccessKit has its own [`Action`] type, which is not the
// Rust source line 34
//!   [`crate::Action`] trait.
// Rust source line 35
//! - Activate and deactivate accessibility features when requested by the
// Rust source line 36
//!   system.
// Rust source line 37
//!
// Rust source line 38
//! Activating and deactivating at the right time is trivial, so I won't go into
// Rust source line 39
//! detail here. The other two are almost orthogonal in implementation.
// Rust source line 40
//!
// Rust source line 41
//! The state for both lives in the [`A11y`] struct in this module.
// Rust source line 42
//!
// Rust source line 43
//! ### Reporting UI changes
// Rust source line 44
//!
// Rust source line 45
//! Every frame, we build a [`TreeUpdate`] and send it to the platform-specific
// Rust source line 46
//! adapter. A [`TreeUpdate`] is a representation of a subset of the UI tree.
// Rust source line 47
//! When the adapter receives the update, it diffs it against the previous
// Rust source line 48
//! update, and calls platform-specific APIs to inform screen readers about the
// Rust source line 49
//! changes. Nodes may have been created, destroyed, or updated.
// Rust source line 50
//!
// Rust source line 51
//! Each node has an ID, and this ID *should* be stable across frames. If a
// Rust source line 52
//! node's ID changes, then, from AccessKit's point of view, it is a different
// Rust source line 53
//! node.
// Rust source line 54
//!
// Rust source line 55
//! We derive the node ID from the [`GlobalElementId`] in
// Rust source line 56
//! [`GlobalElementId::accesskit_node_id`]. Nodes without [`GlobalElementId`]s
// Rust source line 57
//! cannot produce an AccessKit [`NodeId`], and so are not included in the
// Rust source line 58
//! accessibility tree. We try to warn when using accessibility APIs on
// Rust source line 59
//! [`div()`] without setting an ID.
// Rust source line 60
//!
// Rust source line 61
//! This all happens in [`Drawable::prepaint`]. The [`A11y`] struct maintains a
// Rust source line 62
//! stack of nodes during prepainting, which we can use to calculate the
// Rust source line 63
//! [`NodeId`]s, and record parent-child relationships. Once all [`Element`]s in
// Rust source line 64
//! a frame have been prepainted, we send the resulting [`TreeUpdate`] object to
// Rust source line 65
//! the adapter and the screen reader can announce the changes.
// Rust source line 66
//!
// Rust source line 67
//! #### Synthetic children
// Rust source line 68
//!
// Rust source line 69
//! Additionally, some nodes can register "synthetic children" using
// Rust source line 70
//! [`Element::a11y_synthetic_children`]. Normally, one accesskit node is pushed
// Rust source line 71
//! for every [`Element`] with a role and id. However, sometimes a single
// Rust source line 72
//! element may want to produce many accesskit nodes. These extra nodes are
// Rust source line 73
//! referred to as "synthetic children" of the element providing a non-default
// Rust source line 74
//! [`Element::a11y_synthetic_children`] implementation.
// Rust source line 75
//!
// Rust source line 76
//! The user is provided a builder-style API using [`A11ySubtreeBuilder`], which
// Rust source line 77
//! allows them to create push nodes that are children of the current node, as
// Rust source line 78
//! well as modify the current node itself.
// Rust source line 79
//!
// Rust source line 80
//! GPUI calls this callback *after* prepainting (and just before popping the
// Rust source line 81
//! corresponding element), since this step may need prepaint information to be
// Rust source line 82
//! available. In the future, we may want to add prepaint information more
// Rust source line 83
//! generally to [`Element::write_a11y_info`], but for now that's not necessary.
// Rust source line 84
//!
// Rust source line 85
//! ### Responding to actions
// Rust source line 86
//!
// Rust source line 87
//! On adapter creation, we provide a callback to the adapter, which can be used
// Rust source line 88
//! to dispatch actions. This callback forwards to [`A11y::action_listeners`], a
// Rust source line 89
//! mapping from [`NodeId`]s to action handlers (basically just `Box<dyn
// Rust source line 90
//! Fn()>`).
// Rust source line 91
//!
// Rust source line 92
//! This is populated in:
// Rust source line 93
//! - [`Window::on_a11y_action`], which is called by:
// Rust source line 94
//! - [`Interactivity::paint`], which is called by:
// Rust source line 95
//! - [`StatefulInteractiveElement::on_a11y_action`], which is a public-facing API
// Rust source line 96
//!
// Rust source line 97
//! These are cleared at the start of a frame, and re-populated during painting.
// Rust source line 98
//!
// Rust source line 99
//! [`NodeId`]: accesskit::NodeId
// Rust source line 115
/// The fixed AccessKit node ID used for the root of every window's a11y tree.
// Rust source line 118
/// A listener for an accessibility action on a specific node.
// Rust source line 122
/// Per-window accessibility state.
// Rust source line 123
///
// Rust source line 124
/// Manages the AccessKit tree that is built each frame and the mappings
// Rust source line 125
/// needed to dispatch incoming action requests back to the right elements.
// Rust source line 127
/// Whether accessibility has been [forcibly disabled] for this window.
// Rust source line 128
///
// Rust source line 129
/// [forcibly disabled]: crate::Application::new_inaccessible
// Rust source line 131
/// Whether a11y features have been requested by the system.
// Rust source line 132
///
// Rust source line 133
/// Updated by AccessKit using callbacks provided to the adapter. Can change
// Rust source line 134
/// halfway through a frame.
// Rust source line 136
/// Whether a11y features are active for *this specific frame*.
// Rust source line 137
///
// Rust source line 138
/// At the start of each frame, we load [`Self::active_flag`] (using
// Rust source line 139
/// [`Self::sync_active_flag`]) and use this to determine whether we
// Rust source line 140
/// should construct a [`TreeUpdate`] for this frame. It's important that
// Rust source line 141
/// this value is stable within a frame, because the builder API exposed by
// Rust source line 142
/// this type maintains a stack of nodes and each must be pushed and popped
// Rust source line 143
/// exactly once.
// Rust source line 144
///
// Rust source line 145
/// At the end of the frame, we re-call [`Self::sync_active_flag`] to
// Rust source line 146
/// determine whether we should actually send the finished [`TreeUpdate`].
// Rust source line 152
/// The window's title, used to label the root node so assistive
// Rust source line 153
/// technology can tell windows apart.
// Rust source line 155
/// The focus id we most recently reported as having no accessibility node,
// Rust source line 156
/// used to log at most once per focus change rather than every frame.
// Rust source line 158
/// Retains the last tree update (and, in debug builds, per-node provenance)
// Rust source line 159
/// so it can be dumped via [`crate::Window::debug_a11y_tree_json`].
// Rust source line 161
/// Maps a view's [`EntityId`] to its `Render` type name
// Rust source line 188
/// Logs (once per focus change) that the focused element is not exposed to
// Rust source line 189
/// assistive technology because it has no accessibility node. When this
// Rust source line 190
/// happens, screen readers fall back to announcing the whole window instead
// Rust source line 191
/// of the focused element. The fix is to give the element both an
// Rust source line 192
/// `.id(...)` and a `.role(...)`.
// Rust source line 208
/// Ensures that [`Self::is_active`] returns up to date information.
// Rust source line 209
///
// Rust source line 210
/// See the docs for [`Self::active_flag`] and [`Self::active_this_frame`]
// Rust source line 211
/// for more commentary.
// Rust source line 228
/// Report `node_id` as the currently-focused node, if it is present in the
// Rust source line 229
/// tree.
// Rust source line 230
///
// Rust source line 231
/// Must only be called once per frame.
// Rust source line 233
// A focused node must have been registered as focusable this frame.
// Rust source line 245
// The focused element is properly exposed; reset the dedup so a
// Rust source line 246
// later focus on a node-less element logs again.
// Rust source line 250
// The element registered a focus handle and an id, but never got a
// Rust source line 251
// node because it has no role.
// Rust source line 259
// The active descendant must be a descendant of the focused container,
// Rust source line 260
// not the focused node itself.
// Rust source line 274
/// Clear per-frame state and push the root node to start a new frame.
// Rust source line 282
/// Finalize the tree and produce a [`TreeUpdate`] for the platform adapter.
// Rust source line 302
/// Builder API for synthetic children. See the docs for
// Rust source line 303
/// [`Element::a11y_synthetic_children`].
// Rust source line 307
/// Provenance of the real element whose `a11y_synthetic_children` is
// Rust source line 308
/// running.
// Rust source line 329
/// Derive a [`NodeId`] for a synthetic child.
// Rust source line 330
///
// Rust source line 331
/// The generated ID is based on the hash of `key`, as well as the parent's
// Rust source line 332
/// ID. This means that `key`s must be unique within the same
// Rust source line 333
/// [`Element::a11y_synthetic_children`] call, but may be duplicated across
// Rust source line 334
/// different calls.
// Rust source line 342
/// Append a synthetic leaf node as a child of this element's node.
// Rust source line 343
///
// Rust source line 344
/// Returns `false` if a node with this id is already present in the tree,
// Rust source line 345
/// in which case the node is discarded.
// Rust source line 363
/// A mutable reference to the parent node.
// Rust source line 374
/// This is the exact type required by accesskit, so we can't just make it a
// Rust source line 375
/// `HashMap<NodeId, Node>` to remove the need for `seen_ids`
// Rust source line 378
/// The node that GPUI considers focused. Note that this may be different to
// Rust source line 379
/// what is reported to accesskit - see [`Self::active_descendant`]
// Rust source line 381
/// If a node calls `.aria_active_descendant()`, AND an ancestor is focused,
// Rust source line 382
/// override it as the focused node. This supports the "active descendant"
// Rust source line 383
/// pattern, which allows a focused container to act as if a descendant is
// Rust source line 384
/// focused.
// Rust source line 404
/// Records provenance for a node already pushed this frame. Debug builds only.
// Rust source line 425
/// Push a new node onto the stack. It becomes a child of the current
// Rust source line 426
/// top-of-stack node.
// Rust source line 427
///
// Rust source line 428
/// Returns `true` if the node was successfully pushed.
// Rust source line 442
/// Add a leaf node as a child of the current top-of-stack node, without
// Rust source line 443
/// pushing it onto the stack. Semantically equivalent to a [`Self::push`]
// Rust source line 444
/// followed by a [`Self::pop`].
// Rust source line 445
///
// Rust source line 446
/// Returns `true` if the node was successfully pushed.
// Rust source line 463
/// Pop the current node off the stack and finalize it into the all_nodes
// Rust source line 464
/// list.
// Rust source line 473
/// Push the root node to start a new frame.
// Rust source line 492
/// Returns whether a node with the given ID has been pushed in this frame.
// Rust source line 497
/// Returns whether `id` is the node currently reported as focused.
// Rust source line 507
// The current node is on top of the stack; everything below it is an
// Rust source line 508
// ancestor.
// Rust source line 545
// Stack should contain only the root node
// Rust source line 557
// Pop remaining nodes (should just be the root).
// Rust source line 589
/// Accesskit panics on invalid [`TreeUpdate`]s. This function defensively
// Rust source line 590
/// checks invariants that accesskit panics on, and tries to fix them.
// Rust source line 594
// Focus must point to a node in the tree.
// Rust source line 605
// Every child reference must point to a node in the update.
