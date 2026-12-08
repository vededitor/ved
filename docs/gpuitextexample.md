# GPUI typography example translation

This module translates rank 814, `crates/gpui/examples/text.rs`, at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. Its map covers all 21 source declarations, including the `ActiveTextContext` trait declaration and both platform entry points. The original file contains no comment tokens.

The portable rendering model includes the exact 149 character samples, all three Unicode sample lines, eight twenty-column grid rows, eleven final-row spacers, and eighteen alternating normal/inverted specimens. Every render advances specimen identifiers by eighteen. The five-family button cycles and wraps in the original order, falls back to the first family for unknown values, and requests a notification on every click.

The source's less obvious behavior is preserved. `CharacterGrid.render` ignores its scale and text-style fields. Specimen rendering converts absolute line-height overrides to numbers and then uses those numbers as relative line heights, exactly as the Rust example does. Multiplication order for the nine font scales, all padding, colors, dimensions, scroll directions, and child order are retained.

## Ownership and adapters

Shared text and the global text context use `sync.arc.Arc`. `get_global`, `App.text_context`, and `GlobalTextContext.deref` return caller-backed references with apostrophe lifetimes. `deref_mut` requires exclusive access to the global holder. `Specimen` and `CharacterGrid` value receivers consume their builders; explicit clones retain independent owners. `button` owns its callback, while invocation borrows the element and requires mutable access to the example and event context. The source's callback captures no borrowed stack data.

`Element` records the complete native rendering request. `Renderer` is the GPUI layout/drawing boundary and its missing implementation returns an explicit error. `EventContext.notifications` records `cx.notify()` requests for the native host to deliver.

`Platform` is the event-loop, font, menu, global-state and window boundary. `run_example` supplies the complete initialization callback to that event loop. The callback checks the font-loader result, sets the exact menu, supplies the borrowed static Lilex asset identity, ignores only `add_fonts` failure, initializes colors and shared context, opens the 920×720 window at (0, 0), and activates the application. Window/activation failure retains the original unwrap/panic behavior. Native entry runs this sequence; the web entry initializes the web platform first. Missing implementations fail explicitly rather than claiming a window or font was installed.

The font asset is identified as `assets/fonts/lilex/Lilex-Regular.ttf`, the repository-relative resolution of the original `include_bytes!` path. A connected text-system adapter must provide those pinned asset bytes. The translation does not embed a fabricated font or implement native GPUI shaping/rasterization.

## Validation

Seven behavior groups cover shared context ownership, exclusive-holder replacement, every length unit, inversion, exact sample/grid contents, identifier progression, font callbacks, startup ordering, ignored font-add failure, the early return and missing-adapter errors. Public-API rejection fixtures verify use after a consuming specimen builder and an escaping borrowed global reference. The positive fixture exercises cloning, rendering, global borrows and callback invocation.

Use the latest managed compiler with `scripts/validate_after800_batch1.py build/upstream --module gpuitextexample --sanitizers`. The recorded receipt supplies actual production, behavior, ownership and sanitizer results and the compiler revision; native visual output still requires the explicit adapters above.
