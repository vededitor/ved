# Sticky list item adapters

Rank 923 preserves generic anchor selection, clone semantics, saturated
indentation, drift offsets, expanded horizontal width, decoration computation,
layout/prepaint order and reverse paint order. `StickyItems[T]` accepts any
cloneable candidate with `depth() int`. The provided `Candidate` is a concrete
adapter value used by examples. Nonnegative index/depth assertions represent
the Rust `usize` domain.

`Callbacks[T]` owns the compute/render payload and native capture owners in an
Arc. It replaces the source's two Rc closures capturing clones of one view
entity; its two function pointers share the retained environment. The native
adapter enters the entity's update context, invokes the supplied view closure,
and returns owned candidates/elements. Callback captures must be owned values
or `NativeOwner` handles and must not contain untracked stack references.

`ElementApi` supplies layout, prepaint, paint and release for an owned GPUI
element. `DecorationApi` computes decoration elements from borrowed indents and
scalar geometry. Every callback is required. `MissingLayoutHost` fails
explicitly until the default layout allocator is attached. These are sibling
GPUI operations; the selection and coordinate logic stays within the port.

The last drifting decoration replaces the previous one, while every rest
decoration is retained, matching the source. Drifting content prepaints before
the remaining elements; paint runs drifting content, drifting decoration,
remaining elements in reverse, then remaining decorations. An element owner
releases its native allocation exactly once. Tests verify drift coordinates,
indents, prepaint/paint order, last-decoration replacement, empty results and
the complete release set.
