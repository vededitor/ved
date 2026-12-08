# Toggle button group adapters

Source: `crates/ui/src/components/button/toggle_button.rs` at
`1ee5d079e0c70319134f3579db345be210b808bb`, top800 rank 477.

The V implementation preserves every production method, the three horizontal
position constants, the configuration builders, rendering decisions, and all
fourteen component preview examples. Rust-only test configurations are excluded
by the source inventory. Production comments are retained in `source_comments.v`.

## Existing dependencies

`buttonlike` supplies the already translated button styling, sizing, accessible
nodes, IDs, native callback handles and event dispatch. A Rust `Box` click handler
becomes an owned `buttonlike.Callback`; a shared Rust `Rc` tooltip becomes an
`arc.Arc[buttonlike.Callback]`. Builders and rendered trees implement `Owned` and
consume their configuration. `RenderedGroup.name()` returns an explicit `'a`
borrow. No unsafe casts or ownership-checker bypasses are introduced.

## Native seams

Rust's compile-time rectangular array dimensions become a stored column count
and owned row arrays. `two_rows` enforces equal row widths; heterogeneous builder
conversion is explicit through `into_configuration`. Every position, index,
fractional width and tab-index calculation still uses the actual dimensions.

`RenderedGroup`, `RenderedRow` and `RenderedButton` retain GPUI properties not yet
expressible by the shared `buttonlike.NodeStyle`: medium outer rounding,
overflow clipping, individual right/bottom borders and vertical content padding.
A native layout consumer must apply these fields and render the enclosed
`buttonlike.Node`; no production layout branch is discarded. Tooltip text in
previews uses the existing node's typed `tooltip_text` bridge.

Component inventory registration is represented by the typed
`ComponentRegistry.register` interface. `register_toggle_button_group` invokes
that bridge; the missing native component-inventory startup hook must call it.

## Validation scope

Behavior tests cover corner geometry, icon-only accessible labels, callback
retention, multirow selection, borders, tab progression, auto/custom sizing,
content spacing, explicit widths and every preview variant. Negative fixtures
exercise consumed builders and escaping rendered-name borrows, with a positive
borrowed-name control. Compilation and sanitizer status are recorded separately
by the batch validation gate; this document does not claim a completed run.
