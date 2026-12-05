# GPUI element core translation

Pinned source: `crates/gpui/src/element.rs`, Zed `1ee5d079e0c70319134f3579db345be210b808bb`, rank 391. All 63 production functions and 128 source comment tokens are preserved. The inline test module is excluded from the production inventory.

## Drawing and type erasure

`Drawable` implements the original Start → RequestLayout → LayoutComputed → Prepaint → Painted state machine. A request is performed once. Root measurement recomputes only when available space changes. Prepaint accepts either requested or computed layout; paint accepts only prepainted state. Invalid transitions retain the original panic messages. The element-ID stack is restored after each successful phase, and both layout and prepaint state are moved intact through the lifecycle. Direct paint returns those states to its caller; the object paint shim destroys them.

V interfaces erase the concrete element and its two associated state types. State values remain owners; implementations recover their own types using `downcast_mut(type_key[T]())`. The downcast returns an owner-bound view, whose `value()` is a borrowed interface that supports V smartcasting. Type keys contain actual type-test functions, preserving concrete type identity across modules, including types with identical short names. A native or translated element implements the required Element interface; default accessibility helpers retain Rust's no-op defaults. The Element-prefixed methods distinguish Rust trait methods from AnyElement's inherent methods without overloads.

`AnyElement` owns a stable boxed Drawable allocation. Conversion of an existing AnyElement transfers the original box; the explicitly named boxing constructor always adds a new box. Arena allocation is represented by individual owning allocations, preserving deterministic destruction at the end of the element tree's lifetime. Render borrows a view mutably; the render-once and child/children conversion helpers consume their values. Parent insertion preserves source child order.

## Ownership

Global element paths use real `sync.arc.Arc` storage; cloning shares one immutable path. Hash equality is checked before pointer identity or element-by-element equality, and HashWriter receives only the cached u64. Imported element IDs are real owned interface values retained in Arc storage. Focus handles retain a native lease and invoke its required release function when the final owner is destroyed.

StateBorrow, ElementBorrow, and AnyElementBorrow retain an explicitly lifetime-bound reference to their exact owner plus an owned table of borrowed interface slots. The views release that table through Drop. Concrete nongeneric return types are intentional: current upstream V's generic optional-reference return inference can lose the owner loan. A direct reference to the exact containing owner and a nongeneric view preserves both whole-view and value-escape rejection. No compiler source or ownership checks are altered. The generated type key is generic only in its boolean type-test function and never returns a borrow.

## Imported primitives

WindowHost is a required typed adapter for layout computation, layout bounds, dispatch-tree operations, inspector IDs, accessibility-tree primitives, current focus and absolute element offsets. Source-local traversal, phase changes, stack balancing, pixel-to-accessibility scaling, accessibility push/pop decisions, synthetic-child callback ordering, focus-change detection and offset restoration are implemented here.

IdValue supplies the imported window.rs ElementId equality, Display, Debug, and exact Rust Hash encoding through FxHasher seeded with the previous PathHash. This includes the source's target-usize seed conversion. It has no fallback hash implementation. HashWriter is the imported Hasher boundary. FocusRegistry resolves the native FocusHandle for an ID. Every native resource constructor requires its release callback; adapters have no silent-success production defaults.

BuildFeatures selects the source inspector/debug conditional branches. Debug path-hash verification also follows V's production-build switch. Accessibility still works when inspector/debug features are disabled. SourceLocation stores an owned copy of the static Rust location data, so its contents remain valid independently of the caller.

## Verification

The behavior suite checks shared path identity, deliberate hash collisions, cached hash output, ID stack prefixes, all successful lifecycle paths, unchanged/changed root constraints, native state/element release at each phase, accessibility gates and callback order, coordinate scaling, debug metadata, fresh/existing/missing focus, absolute-offset restoration, double-box avoidance and explicit nesting, parent conversion and Empty/default behavior. The focused batch 6 validator compiles every production declaration under `-ownership -no-skip-unused -shared`, runs behavior tests normally and with AddressSanitizer/UndefinedBehaviorSanitizer, checks ownership rejection diagnostics, and runs an imported positive control. Native GUI bridges remain explicit dependencies; this module is not a running editor application.
