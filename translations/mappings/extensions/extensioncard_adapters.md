# Extension card translation adapters

Source: `crates/extensions_ui/src/components/extension_card.rs`, pinned revision
`1ee5d079e0c70319134f3579db345be210b808bb`; top800 rank 457.

The module translates every production function, all six source comment tokens,
all five preview cases, and the complete action/render decision logic. The three
optional Rust action slots become an ordered array of present buttons, matching
render's `flatten` behavior. Button operation IDs remain a typed pair so the
native renderer can map the upstream operation discriminant without guessing it.

## External services

`Store` is the explicit boundary for the missing extension store, telemetry,
release-channel compatibility helper, extension event global, and native URL
opening. Its methods represent those existing external operations, including
uninstall/upgrade task detachment and logging. The local module decides exactly
which operation runs, captures IDs/versions/manifests, emits the original telemetry
fields, and gates configuration on manifest/event availability. The compatibility
adapter must use the current release channel. `Feature.deprecated` is supplied by
the upstream `ExtensionProvides::is_deprecated` predicate; feature order must match
the original iterator (the remote metadata uses a BTreeSet).

`Node` is a declarative native UI description. The GPUI adapter must interpret its
layout/theme/size values and use the corresponding `RenderedCard.card.actions`
entry for each button, including its typed ID, icon, tooltip, disabled state and
callback. Repository and context-menu commands dispatch through
`activate_rendered`. The overridden overlay blocks mouse interaction except
scroll and also prevents direct translated activation. Native theme rendering,
window/app plumbing and actual popover entities remain external.

`MenuFactory` holds an explicit owning `Arc[MenuOwner]` context and a function
pointer, replacing the boxed `'static` closure without permitting borrowed
captures to escape. `RenderedCard` consumes and retains the whole card, so all
button/menu/repository data stays live with the rendered element. Strings and
collections are owned, read APIs borrow, and `Arc` clones are explicit. No manual
allocator or unsafe lifetime escape is introduced. The tests check live reference
counts and final weak expiration after the rendered owner leaves scope.

## Validation

Behavior tests cover the local and remote action matrices, incompatible upgrades,
telemetry field differences, captured versus looked-up configuration manifests,
rendered text/chips/icons, callback lifetime release and preview examples. Imported
positive and use-after-move negative fixtures exercise the consuming render API
with the upstream ownership checker. The batch gate also runs these tests with
AddressSanitizer/UndefinedBehaviorSanitizer (`detect_leaks=0`); explicit Arc release
tests cover the retained callback owners.
