# Editor header bridge contracts

Pinned source: `crates/editor/src/element/header.rs` at `1ee5d079e0c70319134f3579db345be210b808bb` (rank 311). All 11 production functions and four comment tokens are mapped in `editorheader_translation.json`.

## Translated behavior

`sticky.v` implements nested sticky scope selection, fractional push-out, header collision adjustment, layout/prepaint order, relative line-number choice, diagnostic injection, clipping and paint layers, mouse hover invalidation, selection changes, and multi-buffer jump anchor fallback. `render.v` builds the complete buffer header tree and context menu, including transparent-window rules, dirty/conflict and diff states, addon short-circuiting, all click/hover callbacks, path and focus behavior, and current-addon menu extensions.

## Required imported services

`Host` is an explicit required implementation boundary for unavailable editor/display-map, text shaping, GPUI, theme/settings, file-icon, worktree/path and addon APIs. It has no successful default implementation. Geometry, snapshots and input data are typed. The native bridge must return coherent `HeaderSnapshot` values and native line/layout handles, and interpret node properties as the named GPUI builder properties. Color array slots are explicitly named in properties (`border_color`, `background`, `hover_background`, `outline_color`). Node order, tooltip values, action types and owning native handles are retained. Constant geometry and typography values come from `Configuration` so the port does not guess imported Rust constants.

Anchor conversion and display row conversion use the source's left bias. `relative_line_delta` receives the source's wrapped-number mode. `nearest_valid_point` performs the imported position-map calculation. `change_selection` applies the supplied single anchor range, top-relative autoscroll, disjoint clear and character selection mode atomically. `prepaint_root` preserves definite width and min-content height. `paint_line_number` propagates a native error to local logging. Addon render methods are invoked in order only until the first control; menu extensions run for all current addons in order, with mutable menu access. A missing project/worktree produces `none` from `menu_source`; a subsequently missing project makes the imported reveal event a no-op, as in Rust.

## Ownership and callback lifetime

Native entities own `Arc<NativeLease>` and release exactly once when the final owner drops. Native release counters also drop their own atomic storage. Clone/downgrade/upgrade operations use actual Arc/Weak operations. `lease` has an explicit receiver lifetime. Sticky line layouts own shared native line data. Render nodes retain focus, font, addon, breadcrumb and hover state handles. Source-explicit editor clones in fold actions, context-menu factories and sticky mouse handlers are strong owners; listener/handler actions use weak owners. Menu actions remain valid data after the originating editor closes and become no-ops on failed weak upgrade. The host consumes registered mouse handlers and releases them when the corresponding window event registration ends. It must not replace an owned native handle with an integer identity.

The context menu is built in an owning slot and cloned on return because the current ownership checker conservatively treats nested builder mutation as a move. Cloning explicitly increments each retained Arc/Weak; it does not weaken lifetime guarantees or suppress ownership checking.

## Verification

Behavior groups exercise nested/deduplicated scopes, source columns, inclusive jump-excerpt lookup and saturating offsets, gradient collision, reverse prepaint/paint order, relative numbers, hover and input phases, transparency/read-only/path/diff branches, status precedence, addon ordering, menu canonical fallback and visibility, native owner retention and weak expiry. Rejection fixtures cover an actual moved `Entity` and a reference escaping `Entity.lease`; the imported positive control exercises valid clone/borrow/weak usage.
