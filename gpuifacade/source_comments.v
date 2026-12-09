// SPDX-License-Identifier: Apache-2.0
module gpuifacade

// Original production comments from the pinned Rust source. Adapted explanations
// accompany the corresponding V logic; this ledger preserves exact provenance.

// Rust source line 3
// Not useful, GPUI makes heavy use of callbacks

// Rust source line 9
/// Subsecond entry points for hot-patching callbacks outside GPUI's render boundaries.

// Rust source line 101
/// Do not touch, here be dragons for use by gpui_macros and such.

// Rust source line 167
/// A mechanism for restricting implementations of a trait to only those in GPUI.

// Rust source line 168
/// See: <https://predr.ag/blog/definitive-guide-to-sealed-traits-in-rust/>

// Rust source line 172
/// The context trait, allows the different contexts in GPUI to be used

// Rust source line 173
/// interchangeably for certain operations.

// Rust source line 175
/// Create a new entity in the app context.

// Rust source line 182
/// Reserve a slot for a entity to be inserted later.

// Rust source line 183
/// The returned [Reservation] allows you to obtain the [EntityId] for the future entity.

// Rust source line 186
/// Insert a new entity in the app context based on a [Reservation] previously obtained from [`reserve_entity`].

// Rust source line 187
///

// Rust source line 188
/// [`reserve_entity`]: Self::reserve_entity

// Rust source line 195
/// Update a entity in the app context.

// Rust source line 204
/// Update a entity in the app context.

// Rust source line 209
/// Read a entity from the app context.

// Rust source line 214
/// Update a window for the given handle.

// Rust source line 220
/// Run `f` against the entity's *current* window — the most recently

// Rust source line 221
/// rendered window that referenced the entity. Returns `None` if the

// Rust source line 222
/// entity has no current window or that window is unavailable. See

// Rust source line 223
/// [`App::with_window`] for the underlying lookup.

// Rust source line 230
/// Read a window off of the application context.

// Rust source line 239
/// Spawn a future on a background thread

// Rust source line 244
/// Read a global from this app context

// Rust source line 250
/// Returned by [Context::reserve_entity] to later be passed to [Context::insert_entity].

// Rust source line 251
/// Allows you to obtain the [EntityId] for a entity before it is created.

// Rust source line 255
/// Returns the [EntityId] that will be associated with the entity once it is inserted.

// Rust source line 261
/// This trait is used for the different visual contexts in GPUI that

// Rust source line 262
/// require a window to be present.

// Rust source line 264
/// The result type for window operations.

// Rust source line 267
/// Returns the handle of the window associated with this context.

// Rust source line 270
/// Update a view with the given callback

// Rust source line 277
/// Create a new entity, with access to `Window`.

// Rust source line 283
/// Replace the root view of a window with a new view.

// Rust source line 291
/// Focus a entity in the window, if it implements the [`Focusable`] trait.

// Rust source line 297
/// A trait for tying together the types of a GPUI entity and the events it can

// Rust source line 298
/// emit.

// Rust source line 301
/// A helper trait for auto-implementing certain methods on contexts that

// Rust source line 302
/// can be used interchangeably.

// Rust source line 304
/// Set a global value on the context.

// Rust source line 306
/// Updates the global state of the given type.

// Rust source line 310
/// Updates the global state of the given type, creating a default if it didn't exist before.

// Rust source line 344
/// Information about the GPU GPUI is running on.

// Rust source line 347
/// Whether the GPU is really a fake (like `llvmpipe`) running on the CPU.

// Rust source line 349
/// The name of the device, as reported by Vulkan.

// Rust source line 351
/// The name of the driver, as reported by Vulkan.

// Rust source line 353
/// Further information about the driver, as reported by Vulkan.
