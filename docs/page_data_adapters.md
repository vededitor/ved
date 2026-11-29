# Settings-page translation and host contracts

This module translates `crates/settings_ui/src/page_data.rs` at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. The [provenance](page_data_upstream.json), [named-function map](page_data_translation_map.json), [item and closure inventory](page_data_items.json), and four `page_data_*_fields.json` records make the source correspondence inspectable.

## Executable catalogue

`settingspage.settings_data(&context)` returns all 15 pages in source order: General, Appearance, Keymap, Editor, Languages & Tools, Search & Files, Window & Layout, Panels, Debugger, Terminal, Version Control, Collaboration, AI, Network, and Developer. Each page contains owned `SettingsPageItem` records. Their tags distinguish headers, ordinary settings, dynamic groups, subpages, and action links.

Every setting retains its title, description, JSON path, source line, file scope, metadata, and source `.unimplemented()` status. File masks preserve the upstream values: user = 1, project = 4, server = 8. The field's `pick`, `write`, and `organization_value` methods execute the translated callbacks. Dynamic groups expose `active_fields`; their branch order follows Rust enum declaration order. For example, project title tooltip delay is Default, Custom, Disabled even though the Rust match lists its arms in a different order.

The four source-specific emitters preserve repetitive declarations and their literal text. They do not replace special callbacks with stubs. Theme transitions, enum payload updates, text filtering, global defaults, organization overrides, sidebar migrations, and action sequencing are handwritten V functions. `concat_sections` owns its arrays and preserves the source order, combined capacity, and final length invariant. Rust's unsafe initialization of a boxed slice becomes an initialized V array.

## Settings storage boundary

The full Rust `SettingsContent`, its hundreds of external setting types, and its serde/schema machinery belong to other modules. The adapter represents them as an owned `Value` tree. It distinguishes boolean, signed integer, unsigned integer, floating point, text, list, object, tagged enum, explicit null, and the source's unimplemented marker. `Value`, field descriptors, and page records implement `IClone` for independent owned snapshots.

`SettingsContent.read` returns an optional cloned value. `write` consumes an optional replacement, creates missing parent objects, and removes the leaf for `None`. Empty parents remain present, matching the source's `get_or_insert_default` calls before assignment. A nested write clones the existing child before editing and reinserting it, keeping the old map entry alive until replacement. Reads and callbacks never depend on a pointer into replaced map storage.

These paths are **Rust field paths**, not flattened JSON keys. A font-size field may have JSON path `buffer_font_size` and storage path `theme.buffer_font_size`; the two are intentionally retained separately. Source quirks also survive: Collaboration Panel Default Width advertises JSON path `collaboration_panel.dock` but reads/writes `collaboration_panel.default_width`. The host translates the owned tree to the actual serialized settings schema and supplies schema validation and concrete field widgets.

Use `sv_bool`, `sv_int`, `sv_uint`, `sv_float`, `sv_text`, `sv_list`, `sv_object`, and `sv_variant` to create values. Variant tags keep Rust casing. A tuple variant carries its payload in `fields['value']`; a struct variant uses its Rust field names. For example:

```v
settingspage.sv_variant('AfterDelay', {
    'milliseconds': settingspage.sv_uint(1000)
})
settingspage.sv_variant('Custom', {
    'value': settingspage.sv_text('close:minimize,maximize')
})
```

The callback contract assumes the host supplies the type expected by that setting. The envelope retains exact `u64` values and tagged variants without converting them through JSON floating-point numbers. The port does not provide the complete external Rust settings serializer or dropdown/schema registry.

An absent optional setting differs from a present enum `None`. Audio uses an additional tuple wrapper: an explicit default output device is `AudioOutputDeviceName { value: None }`, and a chosen device is `AudioOutputDeviceName { value: Some { value: text } }`. The input-device wrapper is distinct. The source only supplies these default wrappers after the audio parent exists.

## Language inheritance and subpages

`PageContext.active_language` replaces the external active-language global. With a selected language, ordinary language fields first read that language's entry and then inherit the global default when the field is absent. Global reads use `project.all_languages.defaults`. A selected-language write targets `project.all_languages.languages.<language>`, materializing that entry even when the replacement is `None`.

The implementation uses arrays of path components for language names. A language name containing a dot remains one map key. Semantic Tokens and Middle Click Paste retain their source behavior of targeting global storage even though their JSON paths contain the language placeholder. Global-only Markdown/image controls and LSP Document Colors follow the original `is_global` branch; Code Lens appears in both branches.

Generated language links contain an executable `items_fn` that concatenates editor language settings, non-editor language settings, and edit-prediction settings. `SubPageLink.render` activates a language link before invoking that function. Its `activate` and `deactivate` methods represent the external subpage lifecycle; call `deactivate` when the host closes a page. It clears the selected language only if that page still owns the selection. `all_language_names` retains registry order and filters the special `Zed Keybind Context` entry.

Other subpage renderers belong to unported provider/setup modules. Their exact renderer names and link metadata are retained, and rendering emits a `PageEffect` request plus an external `PageElement`. A host must render these pages. Feature-flag override navigation is conditional on `PageContext.feature_flag_overrides_enabled`.

## Defaults, policy, and source limitations

Theme and icon-theme defaults intentionally differ. Theme child edits can materialize the external default Dynamic selection, whereas icon-theme child edits do not create an absent selection. Conversion to a static theme resolves System using `PageContext.system_appearance`. Other preserved branches include line-height clamping, autosave delay defaults and clearing, custom gutter widths, platform shell defaults, working-directory payload retention, editor scrollbar inheritance, and parent-sensitive Markdown font fallback.

The three sidebar setters clear their deprecated sibling fields before writing the new nested fields, matching the external setters called by the source. `OrganizationConfiguration` supplies the organization feedback flags; the translated callbacks override agent feedback and edit-prediction collection only when policy disables them.

Semantic-token descriptions are built from the external enum's documented variants using the source's filtering, formatting, and newline joining. V returns an owned string in place of Rust's process-wide `OnceLock` and leaked static string; the observable description is unchanged, and no string is intentionally leaked.

Some Rust controls already call `.unimplemented()`. Their original callback bodies and storage lenses remain recorded and translated, but the public field adapter returns an unimplemented marker and rejects UI writes with an explicit error. That follows the source adapter's unreachable write path; it does not mark additional source-local logic as missing.

## Window and action boundary

`PageContext.windows` and `window_update_errors` supply the external window lookup/update results. Open Keymap returns immediately without an original window handle. Otherwise it dispatches the keymap action and activates the original window when the update succeeds, then removes the settings window even if that update fails. Reading the retained handle borrows and clones it before mutable callbacks.

`PageEffect` records native action dispatch, window activation/removal, external subpage rendering, and opening the audio test window. The local model updates its own window state and records the request; a native host performs the actual operation. These adapters do not pretend that a GUI window or audio device was opened.

## Scope and verification

All 124 named production functions, the concatenation macro, six default constants, 481 settings, 14 dynamic groups, nine subpage literals, two actions, 97 headers, and 1,178 anonymous closures are represented. Exact original comments survive in indexed V ledgers. The trailing Rust test module at lines 11,848–11,892 is excluded. No tests were added, translated, or run for this work.

The module builds with V `-ownership`. Source inventory checks and successful compilation establish coverage and buildability; the external GUI, serialization, and host integration still need their adapters. See the [validation record](page_data_validation.md) for the exact compiler configuration and observed results.
