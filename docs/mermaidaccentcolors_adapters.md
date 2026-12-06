# Mermaid accent colors

Translates rank 796, `crates/mermaid_render/src/postprocess/accent_colors.rs`, at
Rust revision `1ee5d079e0c70319134f3579db345be210b808bb`. The source map covers
all 21 production functions and all 22 original production comment tokens.

The port implements node geometry tracking, path/transform parsing, coordinate
lookup, accent stack inheritance, XML class augmentation, diagram detection,
handler selection, iterator error propagation and chart color processing.
Legend colors cap at eight, pie colors wrap at eight, quadrant colors use the
theme accent count, and plot nesting counts opening groups while excluding
self-closing groups. Only the first stroked path per plot receives chart color
one. Events retain their original kind and passthrough behavior.

## Ownership and compiler compatibility

`NodeRect` is explicitly `Owned`, matching Rust's absence of `Copy` and `Clone`.
The optional building node is an owned zero/one-element slot: `pop()` transfers
it into completed rectangles. Geometry lookup and height updates borrow that
storage. `AccentStackEntry` remains `Copy`, matching its Rust derive.
`array_source` consumes its event array and transfers events through `pop()`;
XML additions return owned elements and leave borrowed source elements intact.

The original iterator borrows an immutable theme. A direct V implementation
with an explicit lifetime rejected returning a local theme reference, but the
current compiler accepted moving the owner while the iterator still used it.
The port therefore snapshots the immutable `MermaidTheme` into the iterator.
The theme's content and accent count remain fixed for the iterator's lifetime;
source movement or scope exit cannot invalidate it. The iterator itself remains
move-only. Behavior tests exercise both surviving-owner cases.

## Missing sibling and XML integrations

`HandlerAdapters` supplies typed callbacks for the separate class diagram,
mindmap and sequence diagram implementations. Flowcharts and state diagrams
route through the class diagram callback, as in Rust. Handler state belongs to
the iterator and is passed as an exclusive `mut` borrow. Unconnected callbacks
return a specific error naming the missing sibling adapter. They do not
silently pass through a diagram that needs processing. Journey diagrams and
pre-SVG events use the source's passthrough behavior. Native sibling rendering
requires these callbacks to be connected.

`EventSource`, `Event`, `Element` and `Attribute` are the quick-xml boundary.
Callers supply parsed events; parser errors are represented by `EventItem` or
an attribute's `parse_error`. Raw attribute values are kept separate from
normalized values, preserving the fallback-marker raw comparison. The local
normalizer supports XML whitespace, predefined and numeric entities, UTF-8
validation and invalid character rejection. `add_class` detects duplicate
attributes, preserves unrelated raw attributes and escapes new class values.
A full SVG reader/writer is an external adapter, not part of this source.

Float parsing matches Rust's relevant grammar: underscore separators fail,
signed case-insensitive NaN succeeds, overflow yields infinity, and Unicode
trimming applies only where Rust calls `trim` or `trim_start`.

## Validation

Unmodified V 0.5.3 `d2e47e4`, source revision
`d2e47e499b4ebf28bb09d06db79230c9e8dd38ac`, builds the module with
`-ownership -nocache -b c -cc gcc -gc none -no-parallel -W -no-skip-unused`.
Fourteen behavior groups cover local algorithms, adapter routing/failures,
stream errors, ownership retention and numeric/XML edge cases. The imported
positive control compiles and runs. Three negative fixtures reject moved
events, the iterator and an explicitly owning rectangle on their marked lines.
The collective batch validation records final build and sanitizer results.
