# GPUI inspector, rank 988

The translated inspector keeps selection, picking depth, refresh behavior, per-element state, lazy renderer creation, renderer reuse, and temporary removal/restoration of both registries and the global inspector renderer. Changing the selected identity discards its old state; hovering only changes selection while picking. Factory absence skips only that state.

`InspectorElementId` owns an `arc.Arc[InspectorElementPath]`, preserving Rust Rc clone identity and final-owner release. Paths own their global ID and source-location snapshot. `active_element_id` returns a named borrowed reference tied to the inspector. State and callback objects are owning V interfaces; moving a value into their registries transfers ownership.

The UI2 host supplies window refresh and native elements. `InspectorState.type_key()` is the explicit replacement for Rust TypeId/Any: every concrete state type must have one stable unique key. State updates remove the owning value, call the supplied updater, and reinsert a remaining value. Renderer dispatch checks the registered key. Native adapters implement `InspectorElementFactory`, `InspectorElementRenderer`, and `InspectorRenderer`; no Rust UI implementation is linked.

`FunctionReflection[T]` specializes its consuming `T -> T` function at compile time. The Rust downcast mismatch becomes a type error at the V boundary. Source comments are retained in `source_comments.v`; all production functions are indexed in the translation map. The native inspector UI is a host responsibility.

Removable state, factories, renderers and the optional active element use zero-or-one owning arrays. Taking a value uses pop(), which explicitly transfers ownership before replacement; this avoids overlapping map storage and optional-payload cleanup. These arrays are internal option representations, not multi-selection.
