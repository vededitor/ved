#!/usr/bin/env python3
"""Reproduce the pinned rank-87 production inventory and V ownership traceability."""
from repository_layout import repo_path
from pathlib import Path
import hashlib
import json
import re
import sys

from source_inventory import inventory, mask_rust
from check_translation import declarations, check
from audit_ranks_94_96_98 import closure_sites

ROOT = Path(__file__).resolve().parents[1]
SOURCE = 'crates/settings/src/settings_store.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
SHA = 'a7d18df1537a784314c002bbabace5f07052977898fde33318f547ddf25ce523'
FUNCTIONS = {
    79: ['SettingValue.from_settings'], 86: ['register'], 96: ['get'],
    104: ['get_global'], 112: ['try_get_global'], 124: ['try_read_global', 'try_read_global_with_context'],
    132: ['override_global'], 190: ['SettingsFile.partial_compare'],
    197: ['SettingsFile.compare'], 235: ['LocalSettingsPath.is_outside_worktree'],
    239: ['LocalSettingsPath.to_proto'], 246: ['local_settings_path_from_proto'],
    273: ['SettingValue.setting_type_name'], 275: ['SettingValue.from_settings'],
    277: ['SettingValue.value_for_path'], 278: ['SettingValue.all_local_values'],
    279: ['SettingValue.set_global_value'], 280: ['SettingValue.set_local_value'],
    281: ['SettingValue.clear_local_values'], 282: ['SettingValue.has_local_values'],
    299: ['new_store'], 303: ['new_with_semantic_tokens'],
    308: ['from_settings_content', 'SettingsStore.process_updates', 'PendingUpdate.drop'],
    349: ['SettingsStore.observe_active_settings_profile_name', 'SettingsStore.active_profile_changed'],
    357: ['update'], 364: ['SettingsStore.watch_settings_files', 'SettingsStore.poll_settings_files'],
    417: ['SettingsStore.register_setting'], 431: ['SettingsStore.load_settings_types'],
    437: ['SettingsStore.register_setting_internal'], 449: ['SettingsStore.merged_settings'],
    453: ['SettingsStore.get'], 466: ['SettingsStore.try_get'],
    476: ['SettingsStore.get_all_locals'], 494: ['SettingsStore.override_global'],
    504: ['SettingsStore.raw_user_settings'], 512: ['SettingsStore.raw_default_settings'],
    517: ['SettingsStore.configured_settings_profiles'], 556: ['load_settings'],
    570: ['SettingsStore.update_settings_file_inner', 'SettingsStore.run_update',
          'SettingsStore.process_next_update', 'Completion.finish'],
    627: ['SettingsStore.update_settings_file'],
    635: ['SettingsStore.update_settings_file_with_completion', 'Update.apply'],
    653: ['SettingsStore.import_vscode_settings', 'SettingsStore.get_vscode_edits'],
    668: ['SettingsStore.get_all_files'], 694: ['SettingsStore.get_content_for_file'],
    707: ['SettingsStore.get_overrides_for_field'],
    741: ['SettingsStore.get_value_from_file'], 753: ['SettingsStore.get_value_up_to_file'],
    763: ['SettingsStore.get_value_from_file_inner'],
    807: ['SettingsStore.parse_and_migrate_zed_settings', 'SettingsStore.record_error'],
    840: ['SettingsStore.error_for_file'], 849: ['SettingsStore.new_text_for_update'],
    862: ['SettingsStore.new_text_for_update_inner', 'apply_text_edits'],
    875: ['SettingsStore.get_vscode_edits'], 881: ['SettingsStore.edits_for_update'],
    894: ['SettingsStore.edits_for_update_inner', 'SettingsStore.old_content_for_update',
          'SettingsStore.edits_between'],
    930: ['SettingsStore.update_default_settings'], 941: ['SettingsStore.set_default_settings'],
    954: ['parse_default_settings'], 970: ['SettingsStore.set_user_settings'],
    997: ['SettingsStore.set_global_settings'], 1022: ['SettingsStore.set_server_settings'],
    1040: ['SettingsStore.set_language_semantic_token_rules'],
    1054: ['SettingsStore.remove_language_semantic_token_rules'],
    1059: ['SettingsStore.language_semantic_token_rules'],
    1065: ['SettingsStore.set_local_settings'], 1169: ['SettingsStore.set_extension_settings'],
    1185: ['SettingsStore.clear_local_settings'], 1200: ['SettingsStore.has_local_settings'],
    1209: ['SettingsStore.local_settings'], 1224: ['configure_schema_generator'],
    1307: ['json_schema'], 1364: ['project_json_schema'], 1380: ['SettingsStore.recompute_values'],
    1524: ['default_parse_result'], 1533: ['SettingsParseResult.unwrap'],
    1537: ['SettingsParseResult.expect'], 1541: ['SettingsParseResult.result'],
    1565: ['SettingsParseResult.requires_user_action'], 1574: ['SettingsParseResult.ok'],
    1578: ['SettingsParseResult.parse_error'], 1616: ['InvalidSettingsError.msg'],
    1631: ['SettingsStore.debug_string'], 1649: ['SettingValue.from_settings'],
    1653: ['SettingValue.setting_type_name'], 1657: ['SettingValue.all_local_values'],
    1664: ['SettingValue.value_for_path'], 1678: ['SettingValue.set_global_value'],
    1682: ['SettingValue.set_local_value'], 1693: ['SettingValue.clear_local_values'],
    1698: ['SettingValue.has_local_values'],
}

# Each source comment has both its exact provenance ledger entry and an adapted
# explanation next to a real V implementation or declaration.
GROUPS = [
 (48,48,'types.v','pub const virtual_font_names',['json_schema'],
  'GPUI accepts these virtual font aliases although the native platform font list\ndoes not contain them; user schemas add and deduplicate them.'),
 (58,60,'types.v','pub struct RegisteredSetting',['SettingValue.from_settings'],
  'A registration may name a JSON key and fallback key. An empty key list selects\nthe root settings object when the concrete native settings type deserializes.'),
 (66,82,'types.v','pub struct RegisteredSetting',['SettingValue.from_settings'],
  'A concrete setting is loaded from merged JSON files. Its preserved_keys metadata\nidentifies keys such as version tags that must be written even when equal to a\ndefault. The from_settings callback reads documented defaults and must panic if\na required default is absent; defaults should be added to default.json.'),
 (185,185,'types.v','pub struct SettingsFile',['SettingsFile.compare'],
  'Project settings identify a worktree and relative directory for both local and\nSSH projects.'),
 (195,195,'types.v','pub fn (file &SettingsFile) compare',['SettingsFile.compare'],
  'Order files by precedence: project paths first, then server, user, global and\ndefault. Project worktrees ascend while their relative paths descend.'),
 (285,285,'types.v','pub struct SettingsJsonSchemaParams',['configure_schema_generator'],
  'Runtime schema parameters supply installed languages, fonts, themes, adapters\nand action metadata through a scoped borrowed parameter.'),
 (417,417,'store.v','pub fn (mut store SettingsStore) register_setting(',['SettingsStore.register_setting'],
  'Register one concrete settings type; an existing registration is left intact.'),
 (453,456,'store.v','pub fn (store &SettingsStore) get(',['SettingsStore.get'],
  'Read the applicable typed value. An unregistered type or missing default is a\nprogramming error and panics. The returned Value retains its actual payload.'),
 (466,468,'store.v','pub fn (store &SettingsStore) try_get(',['SettingsStore.try_get'],
  'The optional lookup returns none for an unregistered settings type instead of\npanicking at the registration lookup.'),
 (476,476,'store.v','pub fn (store &SettingsStore) get_all_locals(',['SettingsStore.get_all_locals'],
  'Return the project-specific typed values in their worktree/path order.'),
 (494,496,'store.v','pub fn (mut store SettingsStore) override_global(',['SettingsStore.override_global'],
  'Replace this settings type\'s global value temporarily. Recomputing after a\nsettings-file change overwrites the override.'),
 (504,507,'store.v','pub fn (store &SettingsStore) raw_user_settings(',['SettingsStore.raw_user_settings'],
  'Expose owned raw user content for inspection. User-facing code should prefer\nregistered typed values, corresponding to ProjectSettings.get_global in Rust.'),
 (512,512,'store.v','pub fn (store &\'a SettingsStore) raw_default_settings',['SettingsStore.raw_default_settings'],
  'Borrow the default settings content; its lifetime remains tied to the store.'),
 (517,517,'store.v','pub fn (store &SettingsStore) configured_settings_profiles(',['SettingsStore.configured_settings_profiles'],
  'Return the names of configured profiles from the current user settings.'),
 (533,536,'store.v','pub fn (mut store SettingsStore) set_user_settings(',['SettingsStore.set_user_settings'],
  'The source also has a test-only update_user_settings helper, omitted by the\ntranslation scope. Production user settings enter through parsed JSON text.'),
 (672,685,'query.v','pub fn (store &SettingsStore) get_all_files(',['SettingsStore.get_all_files'],
  'Reverse the sorted local paths to list highest precedence first. This UI list\nintentionally ignores profiles, OS overrides, release-channel overrides, global\nsettings and extension settings, matching the source exclusions.'),
 (726,726,'query.v','fn unrelated_project(',['unrelated_project'],
  'A local-file query must skip settings from a different worktree or from a\ndirectory that is not an ancestor of the queried path.'),
 (741,744,'query.v','pub fn (store &SettingsStore) get_value_from_file(',['SettingsStore.get_value_from_file'],
  'Search the requested file and lower-precedence files for the first field value.\nIf every file lacks it, return Default with an empty values array.'),
 (753,754,'query.v','pub fn (store &SettingsStore) get_value_up_to_file(',['SettingsStore.get_value_up_to_file'],
  'Search the value that the target file overrides by excluding that target file.'),
 (769,772,'query.v','fn (store &SettingsStore) get_value_from_file_inner(',['SettingsStore.get_value_from_file_inner'],
  'TODO(settings_ui): Add contextual override metadata for saturating booleans or\nextended arrays whose behavior differs from replacement. TODO: cache the file\nlist when suitable invalidation exists.'),
 (791,791,'query.v','fn unrelated_project(',['unrelated_project'],
  'When walking fallback values for a local file, enforce the same worktree and\ncomponent-aware ancestor restriction as the override query.'),
 (849,850,'update.v','pub fn (store &SettingsStore) new_text_for_update(',['SettingsStore.new_text_for_update'],
  'Apply one consumed settings update to the JSON file and return its edited text.'),
 (881,882,'update.v','pub fn (store &SettingsStore) edits_for_update(',['SettingsStore.edits_for_update'],
  'Apply one consumed settings update and return the ordered JSON text edits.'),
 (930,930,'store.v','pub fn (mut store SettingsStore) update_default_settings(',['SettingsStore.update_default_settings'],
  'Clone shared default content before mutation, then recompute every registered\nsettings value; existing retained default content remains unchanged.'),
 (941,943,'store.v','pub fn (mut store SettingsStore) set_default_settings(',['SettingsStore.set_default_settings'],
  'Replace defaults from a JSON object containing a documented default for every\nsetting, and recompute only after parsing succeeds.'),
 (954,959,'store.v','pub fn parse_default_settings(',['parse_default_settings'],
  'Fold the selected dev/nightly/preview/stable overrides and macOS/Linux/Windows\noverrides into defaults up front. Defaults are the base of all later merges,\nwhereas user overrides are resolved during profile-aware recomputation.'),
 (968,968,'store.v','pub fn (mut store SettingsStore) set_user_settings(',['SettingsStore.set_user_settings'],
  'Set user settings from JSON text, preserving the last valid value on a total\nparse failure and reporting migration and parse results independently.'),
 (995,995,'store.v','pub fn (mut store SettingsStore) set_global_settings(',['SettingsStore.set_global_settings'],
  'Set global settings from JSON text and suppress repeated identical inputs.'),
 (1033,1033,'store.v','pub fn (mut store SettingsStore) set_server_settings(',['SettingsStore.set_server_settings'],
  'Wrap the optional parsed server settings as complete settings content before\nrecomputing all values.'),
 (1040,1045,'store.v','pub fn (mut store SettingsStore) set_language_semantic_token_rules(',['SettingsStore.set_language_semantic_token_rules'],
  'Language modules and extensions register semantic_token_rules.json rules per\nlanguage. Keep them separate from global rules; only that language\'s buffers\napply them through the SemanticTokenStylizer.'),
 (1054,1054,'store.v','pub fn (mut store SettingsStore) remove_language_semantic_token_rules(',['SettingsStore.remove_language_semantic_token_rules'],
  'Remove the semantic token rules registered for this language.'),
 (1059,1060,'store.v','pub fn (store &SettingsStore) language_semantic_token_rules(',['SettingsStore.language_semantic_token_rules'],
  'Return an independent copy of the language-specific rules, or none if absent.'),
 (1065,1065,'store.v','pub fn (mut store SettingsStore) set_local_settings(',['SettingsStore.set_local_settings'],
  'Add, replace or remove one directory\'s local settings from optional JSON text.'),
 (1185,1185,'store.v','pub fn (mut store SettingsStore) clear_local_settings(',['SettingsStore.clear_local_settings'],
  'Remove local JSON, editorconfig and typed-cache values for a whole worktree.'),
 (1224,1228,'schema.v','pub fn configure_schema_generator(',['configure_schema_generator'],
  'Configure the language-specific and LSP adapter schema replacements shared by\nboth user and project settings.'),
 (1364,1365,'schema.v','pub fn project_json_schema(',['project_json_schema'],
  'Generate only project-valid settings schemas; user-only font, theme and command\nalias customizations are intentionally absent.'),
 (1385,1385,'store.v','pub fn (mut store SettingsStore) recompute_values(',['SettingsStore.recompute_values'],
  'Reload global values and the affected local values for every registered type.'),
 (1410,1413,'store.v','// SaturatingBool is an OR',['SettingsStore.recompute_values'],
  'OR disable_ai across all local/project settings. Any true project value makes\nthe global value true so UI without a file context respects project policy.'),
 (1428,1431,'store.v','// Preserve upstream\'s asymmetric incremental path:',['SettingsStore.recompute_values'],
  'Even a local-only change must recompute global disable_ai from fresh base\nsettings and all projects. Preserve the source\'s incremental base selection.'),
 (1466,1466,'store.v','// Pop to the closest ancestor',['SettingsStore.recompute_values'],
  'Maintain the stack of merged local ancestors while traversing sorted paths.'),
 (1488,1489,'store.v','if changed := changed_path {',['SettingsStore.recompute_values'],
  'After constructing the ancestor stack, skip typed recomputation for paths\noutside the changed worktree and directory subtree.'),
 (1504,1509,'types.v','pub struct SettingsParseResult',['SettingsParseResult.result'],
  'Keep the parse result and attempted migration result together; parsing may\ninspect migrated text or fall back to the original text after migration fails.'),
 (1515,1519,'types.v','pub struct MigrationStatus',['SettingsParseResult.result'],
  'Migration can be unnecessary, successful in memory with a disk update still\nneeded, or failed with an error while the original settings are parsed instead.'),
 (1541,1541,'types.v','pub fn (result SettingsParseResult) result(',['SettingsParseResult.result'],
  'Convert the two statuses to a lossy result: successful migration returns true,\nno migration returns false, and a parse error takes precedence over migration.'),
 (1565,1565,'types.v','pub fn (result &SettingsParseResult) requires_user_action(',['SettingsParseResult.requires_user_action'],
  'User action is required for parse or migration errors, and also when an\nin-memory migration succeeded and its file still needs updating.'),
]


def write(suffix, value):
    (repo_path(ROOT, Path("docs") / (f'settings_store_{suffix}.json'))).write_text(
        json.dumps(value, indent=2, ensure_ascii=False) + '\n')


def git_blob(raw):
    return hashlib.sha1(b'blob ' + str(len(raw)).encode() + b'\0' + raw).hexdigest()


def record(path):
    raw = path.read_bytes()
    assert hashlib.sha256(raw).hexdigest() == SHA
    inv = inventory(path, True, True, True, True)
    inv['file'] = SOURCE
    for function in inv['functions']:
        if any(parent['test_only'] and parent['source_line'] < function['source_line'] <= parent['end_line']
               for parent in inv['functions']):
            function['test_only'] = True
    assert sum(not f['test_only'] for f in inv['functions']) == 90
    assert len(inv['comments']) == 114
    write('source_inventory', inv)
    found = declarations('settingsstore')

    def targets(symbols):
        assert symbols and all(s in found for s in symbols), symbols
        return dict(v_symbols=symbols, v_files=sorted({found[s] for s in symbols}))

    functions = []
    for function in inv['functions']:
        item = {k: function[k] for k in ('source_line', 'end_line', 'rust_owner', 'rust_name')}
        if function['test_only']:
            item.update(status='excluded_test', v_symbols=[], v_files=[],
                        reason='Inline/test-support helper, including nested functions, is outside top50 production scope.')
        else:
            item.update(status='translated', **targets(FUNCTIONS[function['source_line']]))
        functions.append(item)

    for name in {g[2] for g in GROUPS}:
        target = ROOT / 'modules/settings/settingsstore' / name
        target.write_text(re.sub(
            r'^[ \t]*// BEGIN settings_store source comments L\d+-L\d+\n.*?^[ \t]*// END settings_store source comments\n',
            '', target.read_text(), flags=re.M | re.S))
    adapted = {}
    for first, last, name, anchor, symbols, comment in GROUPS:
        target = ROOT / 'modules/settings/settingsstore' / name
        text = target.read_text()
        offset = text.find(anchor)
        assert offset >= 0, (name, anchor)
        offset = text.rfind('\n', 0, offset) + 1
        indent = re.match(r'[ \t]*', text[offset:])[0]
        block = '\n'.join(indent + '// ' + line for line in comment.splitlines())
        inserted = (indent + f'// BEGIN settings_store source comments L{first}-L{last}\n'
                    + block + '\n' + indent + '// END settings_store source comments\n')
        target.write_text(text[:offset] + inserted + text[offset:])
        for line in range(first, last + 1):
            adapted[line] = dict(translated_v_file='settingsstore/' + name,
                                 translated_comment=block, implementation_symbols=symbols)

    ledger = 'settingsstore/source_comments.v'
    lines = ['// SPDX-License-Identifier: GPL-3.0-or-later',
             '// Copyright Zed Industries, Inc. Original production-prefix comment ledger.',
             'module settingsstore', '']
    comments = []
    for index, comment in enumerate(inv['comments'], 1):
        marker = f"settings_store.rs:L{comment['line']}:C{index:03d}"
        lines += ['// ' + marker] + ['// ' + value for value in comment['text'].splitlines()] + ['']
        assert comment['line'] in adapted, comment
        comments.append(dict(source_line=comment['line'], text=comment['text'], marker=marker,
                             v_file=ledger, v_files=[ledger, adapted[comment['line']]['translated_v_file']],
                             **adapted[comment['line']]))
    (repo_path(ROOT, ledger)).write_text('\n'.join(lines).rstrip() + '\n')
    write('comment_preservation', dict(source=SOURCE, comments=comments))

    production = ''.join(raw.decode().splitlines(keepends=True)[:1707])
    masked, _ = mask_rust(production)
    at_line = lambda offset: masked[:offset].count('\n') + 1
    def line_targets(line):
        enclosing = [f for f in inv['functions'] if f['source_line'] <= line <= f['end_line']]
        if any(f['test_only'] for f in enclosing):
            return dict(status='excluded_test', v_symbols=[], v_files=[])
        if enclosing:
            function = min(enclosing, key=lambda f: f['end_line'] - f['source_line'])
            return dict(status='translated', **targets(FUNCTIONS[function['source_line']]))
        # inventory::collect! is the sole module-level production macro.
        return dict(status='translated', **targets(['SettingsStore.load_settings_types']))

    macros = [dict(source_line=at_line(match.start()), rust_name=match[1] + '!',
                   **line_targets(at_line(match.start())))
              for match in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]', masked)]
    ownership = ('Stored FnOnce callbacks are move-only Update owners consumed by a FIFO PendingUpdate. '
                 'Callbacks borrow Content only for the call; retained hosts, resources, content and typed '
                 'payloads use real Arc allocations. Native await adapters resolve actual results on the '
                 'serialized executor; completion state stays alive independently of queue ownership.')
    closures = [dict(source_line=line, source_parameters=production[start:end], ownership=ownership,
                     **line_targets(line)) for line, start, end in closure_sites(masked)]
    async_blocks = [dict(source_line=at_line(match.start()), ownership=ownership,
                         **line_targets(at_line(match.start())))
                    for match in re.finditer(r'\basync\s+(?:move\s+)?\{', masked)]
    derives = [dict(source_line=at_line(match.start()), status='translated',
                    v_files=['settingsstore/types.v', 'settingsstore/native.v'],
                    adaptation=('Scalar tags remain copyable. Owning content/status/path records use IClone; '
                                'Value, Host, ContentRef, Resource and Completion clone actual Arc ownership. '
                                'SettingsFile comparison explicitly preserves source precedence; V structural '
                                'equality compares the complete owned projections. SettingsLocation returns '
                                'owning immutable path copies instead of escaping borrowed paths.'))
               for match in re.finditer(r'#\[derive\([^]]*\)\]', masked)]
    write('translation_map', dict(source=SOURCE, commit=COMMIT, module='settingsstore',
          functions=functions, macros=macros, closures=closures, async_blocks=async_blocks, derives=derives,
          ownership_adaptations={
              'mode': 'Unmodified V -ownership; all production declarations compiled with -no-skip-unused.',
              'owned': 'SettingsStore exclusively owns mutable registry, queues, maps and caches. Update is consumed once.',
              'shared': 'Immutable Rc defaults become actual sync.arc.Arc content. Payload interface values, native hosts/resources and completion state have real shared ownership.',
              'borrow': 'Native callbacks borrow arguments. Public Content borrows have verified inferred return provenance on the pinned compiler; named lifetime annotations document intent but are erased by its parser. Value getters retain their allocation. Reader callbacks consume Value owners; generic update callbacks consume and return the unique SettingsStore alongside independent results. Immutable path copies replace Arc<RelPath> without changing value semantics.',
              'async': 'The host drives poll_settings_files and process_next_update on its serialized foreground executor. Resource drop cancels subscriptions; pending update drop closes completion without executing the callback.',
              'external': 'Parsing, migration, concrete MergeFrom/serde, settings_json edits, Fs, editorconfig and schemars primitives are typed fail-explicit contracts. Store algorithms, ordering, subtree selection, schema customization and error propagation execute locally.'}))
    cargo = path.parents[1] / 'Cargo.toml'
    cargo_raw = cargo.read_bytes()
    assert b'license = "GPL-3.0-or-later"' in cargo_raw
    write('upstream', dict(rank=87, repository='https://github.com/zed-industries/zed', commit=COMMIT,
          path=SOURCE, url=f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}',
          sha256=SHA, git_blob=git_blob(raw), bytes=len(raw), lines=raw.count(b'\n'),
          production_sections=inv['production_sections'], production_functions=81,
          interface_declarations=9, production_comments=114,
          production_macros=sum(m['status'] == 'translated' for m in macros),
          closures=sum(c['status'] == 'translated' for c in closures), derives=len(derives),
          separate_async_blocks=sum(a['status'] == 'translated' for a in async_blocks),
          excluded_test_helpers=3, excluded_inline_test_modules=inv['excluded_inline_test_modules'],
          license='GPL-3.0-or-later', license_source='crates/settings/Cargo.toml', cargo_git_blob=git_blob(cargo_raw)))
    assert check('settingsstore', 'settings_store_translation_map.json',
                 'settings_store_source_inventory.json', 90)
    print('Recorded settingsstore: 81 production bodies, 9 declarations, 3 excluded helpers, 114 comments.')


if __name__ == '__main__':
    record(Path(sys.argv[1]))
