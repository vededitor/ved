# Dropdown menu

All source-local constructors, consuming builder methods, text and custom-element trigger
branches, styling, accessibility metadata, Expand/Collapse callbacks, opening selection,
tooltip branches, attachment/anchor calculations, component metadata, and preview menus are
translated. Builder calls consume their previous V value under `-ownership`, just as Rust
methods taking `mut self` do. Rendering consumes the configured dropdown.

`MenuEntity` and `PopoverMenuHandle` are typed adapters backed by shared `sync.arc` storage.
Callback clones retain the same menu/handle rather than copying mutable state. Opening a
popover selects the toggled item or first actionable row. Text triggers use their visible
label as the default accessible value; element triggers have no implicit value and keep the
source's fixed ChevronUpDown icon even when a different trigger icon was requested.

`Popover` and `TriggerButton` preserve the native GPUI render boundary. A renderer must draw
the descriptor, honor the accessibility role and disabled state, forward native open events
to `on_open`, and resolve typed icon/button styles. `TooltipCallback` retains callable
content. Native positioning uses the supplied attach corner, vertically opposite anchor,
and optional pixel offset. Preview entries intentionally have no-op actions as upstream.

Tests cover all styles, both trigger kinds and tooltip branches, explicit ARIA metadata,
shared handles, selected-item announcement, disabled clicking, anchor flips, and the complete
component preview. Imported controls verify shared menu ownership and consumed builders.
