# Tree view item adapters

Rank 915 preserves all constructors, consuming builders, focus cloning,
rendering decisions and four component previews. `RenderedItem` is an owned
GPUI render description with the outer identity/group, inner tree-item role,
accessibility state, layout, selection/focus/hover styles, labels, disclosure,
indent line and callback registrations. `Renderer` is the native attachment
boundary; `MissingRenderer` returns an explicit error.

Builders consume `TreeViewItem`, as Rust's `mut self` does. The rendered item
retains owned callback payloads. Toggle handlers share an `arc.Arc` allocation,
matching the upstream Arc; native focus and callback capture owners use Arc
clones with final-owner destruction. Event methods borrow these registrations.
Callbacks must capture native data through `NativeOwner` or own their values;
untracked borrowed stack pointers are not a supported adapter contract.

Only primary click is filtered by `disabled`, as in the source. Hover,
secondary mouse-down, toggle and tooltip remain attached. Accessibility role,
label, level and selected/expanded state belong to the actionable inner element.
The `focused` builder is retained, but its field does not influence the upstream
render body; native focus-visible styling uses the supplied focus handle.

Tests cover root/child ARIA structure, color opacity, dimensions, disabled event
semantics, tooltip and secondary-button filtering, component previews, and final
release of shared callback/focus owners. Native widget drawing remains external.
