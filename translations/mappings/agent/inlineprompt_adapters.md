# Inline prompt editor translation

Source: rank 169, `crates/agent_ui/src/inline_prompt_editor.rs`, revision
`1ee5d079e0c70319134f3579db345be210b808bb`. The production range is 1–1647,
containing 57 functions and 10 real comment tokens. The trailing Rust inline
test module is excluded. `inlineprompt_translation.json` maps every function
and local callback body; `source_comments.v` preserves comments verbatim,
including the inline minimum-height comment.

## Local behavior

The translation implements buffer and terminal constructors, model-picker
callbacks and settings edits, explicit editor configuration, completion
provider delegation, subscriptions, prompt history, edit/blur events,
completion-menu triggering, image-paste propagation, confirm/cancel/cycle
state transitions, telemetry and rating state, copyable rating toasts,
terminal line clamping, and source-specific codegen completion behavior.
In particular, a buffer codegen error preserves the existing completion/rating
state, while a terminal codegen error records the partial generated completion.
Keyboard confirm emits started telemetry; the source's direct Start button
callback emits only the start event. These distinct paths remain distinct.

Unlinking constructs a new independent editor, preserves prompt/focus,
extracts the mentioned creases with metadata, recreates their biased anchors,
inserts and folds them, remaps the drained mention values to new crease IDs,
replaces the completion provider, and replaces the editor subscription.
Filtering, range conversion inputs, insertion/folding order, and optional
metadata branches are implemented locally. The native snapshot adapter resolves
original anchor ranges against the same buffer snapshot used by Rust.

All render functions produce owning typed element trees: the buffer/terminal
spacing, gutter and error indicator, model/context buttons, codegen status
buttons, feedback controls, alternative-model navigation and tooltips,
editor style, optional explanation Markdown, and capture/bubble action routing.
Markdown style preserves the window text style except for the source's UI
font-family/text-color refinements; inline code uses buffer-font settings and
8% editor-foreground background opacity. Markdown image resolution calls the
imported agent resolver with the source's empty context.

## Ownership and lifetime model

`PromptEditor` uses a discriminated `PromptEditorMode` for the source's
`PromptEditor<T>` plus mode enum. The Rust `T` is a phantom tag and does not
store data; V constructors and the separate buffer/terminal accessors retain
its mode checks. IDs remain distinct Copy types with native-word unsigned
values and post-increment behavior. Owned arguments move into the view,
configuration objects, native jobs, and callback data.

Native entities, focus handles, language models, and `Arc<dyn Fs>` are real
`sync.arc.Arc[inlineprompt.Resource]`; weak entity captures use
`sync.arc.Weak[inlineprompt.Resource]`. All generic arguments are module-qualified.
`Resource` owns a native token and releases it through `Drop`. A host must keep
consumed configuration/callback values for the lifetime of the corresponding
native widget and release them on completion, cancellation, or widget teardown.
Borrowed host arguments cannot escape calls. Successful temporary Weak upgrades
are released explicitly.

Model-picker callbacks clone the selected model owner out of the imported
registry snapshot and then release the complete snapshot. Rendered explanation
elements transfer their Markdown and syntax owners into the returned tree;
when there is no explanation, the unused element is explicitly consumed.
Focused assertions check both paths and the drained/remapped mention owners.

The entity/status getters return real apostrophe lifetime borrows. In
`codegen_status`, the native `CodegenSnapshot` is the borrowed Entity/App read
scope; the returned `&'a CodegenStatus` cannot outlive that scope. The codegen,
mention-set, and margins getters are tied to the borrowed prompt editor.
Native snapshots hold owned copies of imported strings and native Arc handles
so no native read guard escapes its update call. Source comments, native UUIDs,
model IDs, and error display strings retain their original contents.

`Arc<Mutex<EditorMargins>>` becomes an actual Arc-owned `MarginCell` with an
inline native mutex initialized at its final address. Its private
`MarginGuard['a]` is Owned, non-clonable, and lifetime-bound to the payload.
The guard unlocks through idempotent Drop and is explicitly consumed at the
end of each critical section. Only the small mutex-protected payload mutation
uses a private unsafe pointer operation; public callers cannot obtain mutable
aliases. No native callback runs while this mutex is held. No owning `shared`
fields are used.

## Imported service adapters

`Host` provides typed boundaries for Editor/GPUI operations, native snapshots,
model registry and picker services, settings file scheduling, codegen reads,
MentionSet/crease utilities, workspace telemetry/notifications, clipboard,
image paste, native theme/font data, Markdown state, and event emission.
Missing adapters panic with the named imported operation instead of inventing
success. Adapter defaults are the only missing-function placeholders.

Native codegen observers call the corresponding local buffer/terminal
`handle_*_codegen_changed` method. Editor subscriptions call
`handle_prompt_editor_events`. The completion provider routes to local
`supported_modes`, `supports_images`, `available_commands`, and `confirm_command`.
`ModelCallbacks` retains the filesystem owner for current/select/favorite
callbacks; `ModelSettingsEdit.apply` implements insertion of the optional
agent settings and replacement of the inline-assistant model selection.
The native settings adapter preserves unrelated real settings fields.

A native renderer materializes the element hierarchy, roles, dimensions,
tooltips, retained focus resources, and action lists. Capture handlers run
before bubbling; paste calls stop-propagation only when an image task exists.
Native disabled controls suppress clicks. Imported methods such as
`crease_for_mention`, `paste_images_as_context`, `toggle_in_settings`, and
`resolve_agent_image` are defined in other files, so their typed services remain
explicit boundaries. Every source-local closure around those calls is here.

The validation manifest records actual compiler revision and results.
Focused fixtures cover behavior and resource lifetime through the typed
boundaries; they do not claim that all imported native UI modules are available.
