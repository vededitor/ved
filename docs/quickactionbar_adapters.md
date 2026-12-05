# Quick action bar

Rank 355 translates every production function in
`crates/zed/src/zed/quick_action_bar.rs` at Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`. This file has no source comment
tokens. Its eight methods are mapped in `quickactionbar_translation.json`;
the long render method is split into the code-action, selection and settings
menu builders without removing its branches.

The port retains both global settings observers, conditional toolbar location
events, the editor-capability observer, singleton-buffer search, inline assist,
code-action origin/availability and the 16-line limit, deferred local menu
positioning, all selection actions and disabled states, every editor setting,
diagnostic/edit-prediction documentation, diff-base writes, and mutually
exclusive Vim/Helix overrides followed by a window refresh. Menu handlers use
separate native override calls in the source order: Vim then Helix for the Vim
action, and Helix then Vim for the Helix action, preserving observer ordering.
Handlers use
the captured render-time settings, as the Rust closures do. Selecting no active
item retains the previous editor subscription because the original `take()` is
inside its `Some` branch.

## Missing dependencies

`Host` is the required typed boundary for imported GPUI, Editor, SettingsStore,
filesystem and sibling preview/REPL functions. The bridge supplies the resolved
settings and editor queries, native focus/popover owners, and actual imported
actions. It must route the two observation kinds independently to
`settings_changed` and observed-editor events to `editor_changed`. A detached
toolbar-settings observation remains registered until its target native view
is destroyed; the required view release callback must remove that registration.
No default adapter claims a native action succeeded.

`Node` and `MenuEntry` are executable, owning render plans. The native renderer
materializes their GPUI elements, action-aware tooltips and popovers, preserving
child order, small icons, styles, toggle states, disabled states, focus context,
top-right anchors, 20-pixel local offsets, and dynamic spacing. It instantiates
the captured menu entries when the popover opens. Disabled entries never invoke
their handler. Imported drawing and editor operations remain host contracts;
source-local branching, capture construction and action selection execute here.

## Ownership

Native resources carry a required release function in `NativeLease implements
Drop`. A real `sync.arc.Arc` models cloned entities, focus handles, popovers and
filesystem owners. Subscriptions and the enclosing view are uniquely owned.
The bar retains a Weak workspace; settings callbacks retain Weak editors and
ignore expired owners. Search and code-action callbacks retain strong entities,
matching the Rust closures. Every selection callback retains its focus owner.
Buttons consume their fields into the rendered node. `ItemRef['a]` preserves
the borrowed item parameter, and an Arc's resource borrow cannot escape its owner.

Indexed borrowed iteration avoids an upstream compiler path that clones owning
loop elements without releasing the temporary clone. Short-lived Arc/Weak
upgrades are explicitly dropped after the native operation. No compiler source,
ownership option or version is patched to obtain a passing build. These paths
have native count/expiry checks in addition to compile-time ownership fixtures.

Behavior tests cover observer transitions, subscription replacement, empty
selection semantics, exact toolbar/menu order, action payloads, code-action
origin and anchoring, capability gates, documentation, captured toggles, weak
expiry, consumed callback owners and final native resource release. Negative
fixtures reject reuse of a consumed button and a native-resource borrow escaping its owner;
the imported positive fixture proves a rendered focus owner lives until node
destruction. The batch receipt records the unmodified compiler and command flags.
