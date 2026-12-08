# Settings input field translation

`settingsinput` translates the complete rank-555 production source, including
keyed editor state, focused unsaved-edit reconciliation, deferred text replacement,
confirmation and clear actions, focus-out rules, and accessibility text runs.

Editors retain real Arc tokens and callbacks retain shared Arc owners. Actions
hold Weak tokens; removal cannot revive an editor. Consuming builders move their
fields and callback captures. Repeated reads use explicit copies of optional
payloads. The render result owns its accessibility text and all byte-length,
word-start, chunk-link and selection data.

Upgraded editor references and temporary confirmation-handler clones transfer
into owning callback helpers. Their parameters release the temporary references
on every return path with the current upstream compiler. Rendering borrows the
host's editor owner until it creates the returned owner and weak actions; it
does not retain an extra temporary Arc. Reference-count and weak-expiry tests
cover dispatch, invalid set-value input, deferred replacement and focus-out.

Unicode word classification uses the current V `unicode` alphabetic/number
properties. Text runs split at 255 Unicode scalars; offsets inside a multibyte
scalar and beyond the text follow the Rust character-index algorithm. Focused
accessibility values remain frozen while live text and selection keep updating.

`FieldHost`, `ConfirmSink`, `A11yBuilder`, and `RenderedField` are typed integration
boundaries for GPUI's keyed state, native editor, event scheduler and AccessKit.
The host must call `flush_deferred` at the deferred phase, deliver focus events,
render the indicated input/buttons/action slot, and map text-run IDs to native
nodes. Tests exercise repeated frames, weak expiration and callback retention.

`ConfirmHandler.release` is a native or host-managed callback hook keyed by the
handler ID. Its `Drop` releases that native registration. A host that supplies
a captured V function must keep its explicit closure lifetime alive through the
last hook call and dispose it afterward; the handler does not own arbitrary
captured-function runtime allocations.
