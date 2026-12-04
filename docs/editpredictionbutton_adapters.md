# Edit prediction status button

This GPL-3.0-or-later module is a modified V translation of all **24 production functions and four production comments** in `crates/edit_prediction_ui/src/edit_prediction_button.rs` at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb` (rank 127). The inline Rust tests are excluded. The [function map](editpredictionbutton_translation_map.json) includes the render closures, menu actions and settings-editor continuation.

## Local behavior

The V module constructs owned render and menu descriptions for Copilot, Codestral, Ollama, OpenAI-compatible services, Zed and Mercury. It preserves disabled-AI/button checks; authentication and organization restrictions; per-buffer/file/language settings; provider ordering and selection; data-collection privacy explanations; usage, billing and account-age messages; experiment selection; tooltip and indicator precedence; refresh animation; and the Zeta tab animation's offsets, pulses and easing.

Menu actions retain their selected provider, language, focus target, mode, data-collection state and experiment name. `Menu.activate` implements their telemetry and dispatch/write policy. Switching away from an editor clears exactly the source's language, subscription and enabled fields; the last focus, file, delegate and prediction-display state remain available as they do in Rust. Provider-menu construction rechecks the current Copilot status rather than trusting the status captured by an earlier render.

Settings transformations initialize the disabled-glob splice marker only when missing, preserve an explicitly empty array, update the appropriate setting, and avoid a write when the requested display mode already matches. The existing `settingsjson` module supplies the translated syntax-range search. The range trimming helper uses the Rust White_Space set and byte offsets; it does not confuse brackets inside strings or comments with the array boundary. Enterprise Copilot URLs remove every trailing slash before appending the settings path.

## Ownership and external services

`EditPredictionButton` owns subscriptions and an actual `sync.arc.Arc[Backend]`, and holds a real `Weak[Project]`. Menus retain their own backend owner and weak project handle. Their labels, descriptions, action captures and nested entries own their string/array storage. Rust builder-return methods use mutable V menu borrows; returned menu projections are explicit owned clones. Menu construction uses a lexical deferred, idempotent `Drop` to release the original backend/weak owners and recursively destroy its entries even when the current compiler suppresses automatic cleanup after a mutable builder call. Native owner-count checks cover this path. Optional selection fields are cloned through an owning `SelectionContext` snapshot before projection to avoid treating an optional owning field as an escaping borrow.

Native subscriptions and settings-editor jobs are `Lease` owners. Their `Drop` releases the external handle through its required release callback and frees the owned token. An unconnected adapter cannot manufacture a successful lease. `service_name['a]` borrows the actual Arc payload for the lifetime of its button owner; the API escape fixture exercises this relationship. The negative move fixture uses an owning menu item; the positive fixture also executes natively.

`Runtime`, `EditorSnapshot`, `User`, `Store` and `Settings` are supplied snapshots of missing GPUI/editor/settings/client state. They are data inputs, not implementations of those native services. The backend's typed callbacks represent observation, starting Copilot, action dispatch, sign-in/out, credential loading, telemetry, URLs, toasts, settings persistence, experiment refresh/selection and data-collection operations. Each unconnected operational callback returns an explicit unavailable error; void source operations record that error in `Runtime.errors`. Successful settings writes update the supplied settings snapshot only after the backend accepts the write. The native settings adapter must merge the specified setting path into the full document, preserving fields outside this projection.

`open_disabled_globs_setting_in_editor` starts a typed native settings-file job. `OpenSettingsTask.poll` distinguishes pending from completion, retains its backend/job owners, obtains the external SettingsStore edit list, applies edits through the editor adapter, and selects the current array contents with newest-selection autoscroll. An edit-generation error is logged and completes the task without selection, matching the source's `log_err` branch. The caller's scheduler owns and polls returned tasks; pending jobs are not represented as completed editor work. Native widget construction, theme realization, focus dispatch, account lookup, credential gates/caching, filesystem access and settings-editor scheduling remain external integrations.

## Validation

The shared driver compiles all declarations with the latest unmodified V compiler using `-ownership -W -gc none -no-parallel -cc gcc -no-skip-unused -shared`. The behavior groups cover provider and account precedence, menu captures/privacy, settings transformations, JSON range selection, URL normalization, animation symmetry, weak-project expiry, real subscription/job release counts and retained backend owners. `fixture.h` is included only by the behavior test and supplies independent counters for native lease cleanup and async polling.

Run the source audit and native/sanitizer/ownership gates with:

```sh
python3 scripts/audit_top200_batch_115_149.py /workspace/scratch/b4ce3ed7f57a/zed-upstream --module editpredictionbutton
python3 scripts/validate_top200_batch_115_149.py --module editpredictionbutton --sanitizers
```

The generated validation record reports the exact compiler revision and module fingerprint. These focused checks verify the translated source behavior and ownership contracts; connecting the adapters is still required for a functioning native status-bar widget.
