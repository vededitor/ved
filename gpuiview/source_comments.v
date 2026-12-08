// SPDX-License-Identifier: Apache-2.0
module gpuiview
// Original API documentation and source comments, retained beside the translated API.
/// A dynamically-typed view handle that can be downcast to a specific `Entity<V>`.
///
/// This is the type-erased counterpart to [`ViewElement`]: it holds an entity plus
/// a function pointer to its render, and is itself a [`View`], so embedding it as an
/// element goes through the same [`ViewElement`] machinery as any other view.
/// Embed this view as a cached [`ViewElement`] laid out at `style`.
///
/// The rendered subtree is recycled from the previous frame unless
/// [Context::notify] was called on the backing entity since it was rendered
/// (or [Window::refresh] is called, which ignores caching).
/// Convert this to a weak handle.
/// Convert this to a [Entity] of a specific type.
/// If this handle does not contain a view of the specified type, returns itself in an `Err` variant.
/// Gets the [TypeId] of the underlying view.
/// The [`EntityId`] of this view.
/// `AnyView` is the type-erased [`View`]: its `render` is a function pointer rather
/// than a concrete type, but it participates in the reactive graph exactly like any
/// other view via [`ViewElement`].
// The stored function pointer was captured from the original binary, so it must be looked up
// in the jump table to reach the patched render.
/// A weak, dynamically-typed view handle.
/// Upgrade to a strong `AnyView` handle, if the view is still alive.
// Record the view's Render type name so the accessibility debug dump can
// attribute nodes to the view that produced them.
/// A renderable that participates in GPUI's reactive graph — the unifying model
/// behind [`Render`] and [`RenderOnce`].
///
/// When `entity_id()` returns `Some`, that id becomes the view's identity: it gets
/// a unique element-id space (so internal `use_state` / `.id(..)` never collide
/// across siblings) and `cx.notify()` on that entity re-renders only this view's
/// subtree. `None` behaves like a stateless component.
///
/// You rarely implement `View` directly. `Entity<T: Render>` and any `T: RenderOnce`
/// get a blanket impl below; implement it by hand only when a component needs both
/// parent-supplied props *and* a backing entity for identity.
/// This view's identity, if it has one. A view typically holds the backing
/// entity as a field and returns its [`EntityId`] here.
///
/// The id becomes this view's [`ElementId`], so two views keyed on the same
/// entity must not be rendered at the same position in the element tree
/// (e.g. as siblings under the same parent): their internal element state
/// (`use_state`, scroll offsets, etc.) would silently collide. Nesting is
/// fine — the id is scoped by the parent path.
/// Render this view into an element tree, consuming `self`.
/// A stateless component (`RenderOnce`) is a `View` with no identity.
/// An entity that renders itself (`Render`) is a `View` keyed on its own id.
/// Embed this entity as a cached [`ViewElement`] laid out at `style`.
///
/// The rendered subtree is reused until the entity is notified (or the
/// cached bounds / text style change). Caching requires a definite size:
/// a cached view is laid out from `style` and is *not* measured from its
/// contents. Use [`ViewElement::new`] (or `.child(entity)`) for the
/// uncached case.
/// The element type for [`View`] implementations. Wraps a `View` and hooks it
/// into layout, prepaint, and paint. Constructed via [`ViewElement::new`].
/// Wrap a [`View`] as an element.
/// Wraps a view whose draw time profiling attributes to `view_type_name`,
/// such as an entity's type rather than [`Entity`]'s.
/// Enable caching of this view's rendered subtree, laid out at `style`.
/// The composer supplies the layout style because caching skips rendering
/// the contents to measure them.
///
/// Crate-private on purpose: caching is only sound for entity-backed views,
/// where [`Context::notify`] is the contract that busts the cache. A stateless
/// view has no such contract, so a frozen subtree could never be invalidated.
/// Reach this through [`Entity::cached`] or [`AnyView::cached`], which are
/// entity-backed by construction.
/// The entities the view accessed while it was last drawn, in any phase,
/// restored when its prepaint is reused so the window stays subscribed.
/// Every view and component render passes through this hot-patchable boundary, so the
/// patched code for that render and everything it calls runs on the next frame.
// Stateful path: create a reactive boundary.
// Stateless path: isolate subtree via type name (no entity identity).
// Stateful path.
// Stateless path: just prepaint the element.
// Stateful path.
// Stateless path: just paint the element.
/// A view that renders nothing
// Opacity is compared by bits so that a NaN opacity still matches itself
// and the view keeps using its cache.
// Prepaint can only predict the opacity paint applies: an ancestor's
// hover or drag-over style depends on this frame's hit test, which
// isn't known until prepaint finishes. The key records what was
// actually painted, and output replayed under a different opacity is
// redrawn on the next frame.
