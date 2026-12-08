# Callout component translation

This module translates rank 801, `crates/ui/src/components/callout.rs`, at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. The source map records all 15 production functions and 30 comment tokens, including the component preview suffix.

`Callout` is an owning builder. Every Rust method taking `self` becomes a V value receiver; builder methods and `render` consume it. Strings shared with an element tree use `sync.arc.Arc[string]`. The description, action and dismissal slots transfer owned trees into the builder. Rendering constructs independent presentation-tree nodes and explicitly clones each shared text handle; this avoids depending on optional-field partial-move cleanup in the current compiler. No tree borrows temporary builder storage.

The rendered tree retains every local style operation, child order, theme color name and numeric opacity. It preserves the source's icon behavior: supplying an icon enables the icon position, but severity chooses the displayed icon. A description slot takes precedence over plain text, scrolling is optional, dismissal is the last action, and the configured border and line height are retained. All nine component previews, including the fifteen-line error description, are translated.

Native GPUI layout, theme resolution and drawing are a typed `Renderer` boundary. `MissingRenderer` returns an explicit error; generating the owned tree does not claim to draw a window. The boundary consumes its tree just as GPUI consumes `IntoElement` values.

```v
import uicallout

view := uicallout.new_callout()
    .severity(.warning)
    .icon('warning')
    .title('Be aware of your subscription!')
    .description('Your subscription is about to expire. Renew now!')
    .actions_slot(uicallout.label('Renew Now'))
    .render(20)
```

Behavior checks exercise defaults, all severities, slot precedence, disabled scrolling, action order, border/height selection and all previews. An imported public-API ownership rejection reuses a consumed builder, and the positive control renders an owned builder chain. Run `scripts/validate_after800_batch1.py --module uicallout --sanitizers` with the current managed compiler; validation receipts record the actual compiler revision and results.
