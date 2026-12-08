# Settings input field translation

`settingsinput` translates the complete rank-555 production source, including
keyed editor state, focused unsaved-edit reconciliation, deferred text replacement,
confirmation and clear actions, focus-out rules, and accessibility text runs.

Editors retain real Arc tokens and callbacks retain shared Arc owners. Actions
hold Weak tokens; removal cannot revive an editor. Consuming builders move their
fields and callback captures. Repeated reads use explicit copies of optional
payloads. The render result owns its accessibility text and all byte-length,
word-start, chunk-link and selection data.

Unicode word classification uses the current V `unicode` alphabetic/number
properties. Text runs split at 255 Unicode scalars; offsets inside a multibyte
scalar and beyond the text follow the Rust character-index algorithm. Focused
accessibility values remain frozen while live text and selection keep updating.

`FieldHost`, `ConfirmSink`, `A11yBuilder`, and `RenderedField` are typed integration
boundaries for GPUI's keyed state, native editor, event scheduler and AccessKit.
The host must call `flush_deferred` at the deferred phase, deliver focus events,
render the indicated input/buttons/action slot, and map text-run IDs to native
nodes. Tests exercise repeated frames, weak expiration and callback retention.
