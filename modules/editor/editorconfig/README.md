# Editor configuration translation

Rank 823 translates every production method and comment from `crates/editor/src/config.rs` at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`.

`Editor` owns cached styles, refinements, callbacks, minimap handles and pending refresh tasks. Borrowed reads and mutable updates preserve the Rust receiver ownership. Replacing callbacks or cancelling pending work drops its last `sync.arc` resource owner. `style` returns a reference tied to the mutable editor receiver.

`Ui2Host` contains only sibling/native operations: global settings, style construction, display maps, minimap creation, notifications and settings-file persistence. `MissingUi2Host` reports an unavailable dependency explicitly. The module preserves source branching and notification rules; it does not import Rust UI. These contracts require a ui2 host to connect them to a window.

Run production and behavior checks with current unmodified V built with `-prod -d ownership`; every target uses `-ownership -gc none -no-skip-unused -W`. The tests cover wrap-guide order, override toggling, placeholder routing, minimap isolation, settings precedence, callback ownership and cancellation cleanup.
