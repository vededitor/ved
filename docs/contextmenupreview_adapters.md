# Context-menu component previews

Source: `crates/ui/src/components/context_menu/preview.rs`, rank 531, pinned at
`1ee5d079e0c70319134f3579db345be210b808bb`. Its twelve production methods and all
eight examples are translated. The source has no production comment tokens.

The implementation retains standard/persistent/submenu/removal/parent-refresh/
nested/content/placement branches, exact labels, confirmation updates, filter
removal, moved/disabled/removed trigger state, stable submenu ID, menu spacing
and width, anchor/attachment rules, documentation sides, custom rows, colored
icons, end slots, focus/action ownership and keyed preview reuse.

`MenuPreview` uses real `sync.arc.Arc` ownership over locked mutable preview
state. Each handler and deferred submenu builder explicitly retains that owner;
invocation updates current state and notifies the native host. They contain typed
operation data rather than unowned closure environments. Returning a menu or
render tree transfers all nested nodes, callbacks and focus owners. `WeakPreview`
does not keep the entity alive; the lifetime tests retain a callback after the
initial owner moves away, then verify weak expiry after the callback is consumed.
Focus handles retain a native release callback and release exactly when their
shared native owner is destroyed.

Partial cache initialization uses an ordinary owning helper and explicitly drops
already created previews if a later native focus allocation fails. A release
counter regression verifies that both successful allocations are destroyed when
the third one fails, and that the keyed cache remains uninitialized.

The renderer and menu builders expose typed GPUI adapter data. A native host
supplies focus allocation and notification and binds these trees to ContextMenu,
PopoverMenu, right-click input, layout and drawing. Persistent rebuilding and
submenu lifecycle flags are retained for that host. Builders read current preview
state each time, so removed filters and changed triggers rebuild correctly.
`PreviewCache` represents the window's keyed-state store and must be retained by
the host for that window. The existing full `contextmenu` translation has a
different native handle/closure interface; this focused adapter preserves the
selected source's callbacks without changing that earlier-ranked module.

Tests execute every source branch, nested rebuilds, all mutation operations,
disabled guards, custom and end-slot handlers, rendering geometry, state reuse,
and reference-count lifetimes. They do not open native windows.
