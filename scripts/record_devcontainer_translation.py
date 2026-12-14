#!/usr/bin/env python3
"""Record rank-16 provenance and production declaration/comment coverage.

This only reads source text. It does not create or execute behavioral tests.
The inline Rust test module is singular `mod test`, so use the inventory's
balanced-module scanner rather than its legacy `mod tests` prefix boundary.
"""
from repository_layout import repo_path
from pathlib import Path
import hashlib
import json
import sys
from source_inventory import inventory
from check_translation import declarations

ROOT = Path(__file__).resolve().parents[1]
SOURCE = 'crates/dev_container/src/devcontainer_manifest.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
SHA256 = 'b6b0d5b56a6ae807e3dc09e5b38b1d57b3f7ae95fb320648fed513c128596a5a'

ROOT_SYMBOLS = {
    67: ['DevContainerManifest.new_manifest'],
    113: ['DevContainerManifest.devcontainer_id', 'rust_hash_strings'],
    126: ['DevContainerManifest.identifying_labels'],
    140: ['DevContainerManifest.parse_nonremote_vars_for_content'],
    149: ['DevContainerManifest.substitute_nonremote_vars_in_value', 'DevContainerManifest.substituted_json_value'],
    199: ['DevContainerManifest.parse_nonremote_vars'],
    208: ['DevContainerManifest.runtime_remote_env'],
    226: ['DevContainerManifest.replace_environment_variables'],
    271: ['DevContainerManifest.config_file'],
    275: ['DevContainerManifest.dev_container'],
    282: ['DevContainerManifest.dockerfile_location'],
    310: ['DevContainerManifest.generate_features_image_tag'],
    325: ['DevContainerManifest.get_base_image_from_config'],
    996: ['DevContainerManifest.run_dev_container'],
    2093: ['DevContainerManifest.local_workspace_folder'],
    2096: ['DevContainerManifest.local_workspace_base_name'],
    2103: ['DevContainerManifest.remote_workspace_folder'],
    2120: ['DevContainerManifest.remote_workspace_base_name'],
    2128: ['DevContainerManifest.remote_workspace_mount'],
    2289: ['DevContainerManifest.extension_ids'],
    2682: ['read_devcontainer_configuration'],
    2705: ['spawn_dev_container'],
    2763: ['expand_dockerfile_var'],
    2988: ['extract_feature_id'],
    3012: ['is_local_feature_ref'],
    3016: ['get_ent_passwd_shell_command'],
    3286: ['push_unique_string'],
    3292: ['append_mount_with_target_override'],
    3297: ['mount_definition_from_metadata'],
    3329: ['escape_compose_interpolation'],
    3333: ['shell_single_quote'],
    3337: ['command_to_shell_string'],
    3343: ['post_start_marker_script'],
    3380: ['build_devcontainer_metadata_entry'],
    3421: ['normalize_label_path'],
}


def write(name, value):
    (repo_path(ROOT, Path("docs") / (name))).write_text(json.dumps(value, indent=2, ensure_ascii=False) + '\n')


def record(path):
    data = path.read_bytes()
    assert hashlib.sha256(data).hexdigest() == SHA256, 'Expected the pinned rank-16 source'
    inv = inventory(path, include_production_suffix=True)
    inv['file'] = SOURCE
    inv['production_last_line'] = max(section['end_line'] for section in inv['production_sections'])
    assert len(inv['functions']) == 80 and len(inv['comments']) == 158
    assert not any(f.get('declaration_only') or f.get('test_only') for f in inv['functions'])
    assert inv['production_sections'] == [{'start_line': 1, 'end_line': 3438}]
    write('devcontainer_source_inventory.json', inv)
    comments = ['// SPDX-License-Identifier: GPL-3.0-or-later', 'module devcontainer', '',
                '// Complete indexed production-source comment ledger for devcontainer_manifest.rs.',
                '// Adapted ownership and host-adapter comments also accompany the translated logic.', '']
    ledger = []
    for comment in inv['comments']:
        line = comment['line']
        comments.extend([f'// devcontainer_manifest.rs:{line}',
                         *['// ' + text for text in comment['text'].splitlines()], ''])
        ledger.append({'source_line': line, 'text': comment['text'],
                       'v_files': ['devcontainer/source_comments.v']})
    (ROOT / 'modules/project/devcontainer/source_comments.v').write_text('\n'.join(comments))
    write('devcontainer_comment_preservation.json', {'source': SOURCE, 'comments': ledger})
    write('devcontainer_upstream.json', {
        'repository': 'https://github.com/zed-industries/zed', 'commit': COMMIT,
        'clone_depth': 1, 'rank': 16, 'file': SOURCE,
        'bytes': len(data), 'lines': len(data.splitlines()), 'sha256': SHA256,
        'production_sections': inv['production_sections'],
        'production_section_lines': inv['production_lines'],
        'production_section_bytes': inv['production_bytes'],
        'production_function_count': 80, 'distinct_production_function_names': 78,
        'platform_specific_duplicate_entries': ['should_update_remote_user_uid', 'update_remote_user_uid'],
        'source_comment_count': 158, 'excluded_test_modules': [[3439, 9865]],
        'ranking_file': 'top 200.txt',
    })
    found = declarations('devcontainer')
    by_line = {}
    for part in ['features', 'compose', 'lifecycle']:
        document = json.loads((repo_path(ROOT, f'docs/devcontainer_{part}_map.json')).read_text())
        for item in document['functions']:
            line = item['source_line']
            assert line not in by_line and line not in ROOT_SYMBOLS, f'Duplicate ownership at {line}'
            by_line[line] = item
    mapping = []
    for item in inv['functions']:
        line = item['source_line']
        symbols = ROOT_SYMBOLS[line] if line in ROOT_SYMBOLS else by_line[line]['v_symbols']
        entry = {key: item[key] for key in ['source_line', 'end_line', 'rust_owner', 'rust_name']}
        entry.update(status='translated', v_symbols=symbols,
                     v_files=sorted({found[symbol] for symbol in symbols if symbol in found}))
        mapping.append(entry)
    write('devcontainer_translation_map.json', {
        'source': SOURCE, 'commit': COMMIT, 'module': 'devcontainer', 'functions': mapping,
        'ownership_adaptations': {
            'Arc_and_trait_objects': 'Stable service IDs and a typed Host callback replace unported Fs, DockerClient, HttpClient, and CommandRunner objects.',
            'borrows_and_owned_values': 'Borrowed receivers inspect retained values; explicit clones retain strings, arrays, maps, configuration, and request payloads.',
            'mutable_json_tree': 'Recursive reconstruction owns the substituted tree and preserves source replacement order.',
            'async_await': 'Blocking Host adapter calls preserve operation ordering and error propagation; the integration must wait for the actual external result.',
            'optional_configuration': 'Options preserve absent versus empty/false values; enums retain build and command variants.',
            'platform_cfg': 'An explicit host platform selects both source Windows and non-Windows UID branches.',
            'external_dependencies': 'Missing native services fail explicitly by default; source-local orchestration and transformations remain V function bodies.',
        },
    })
    missing = [(entry['source_line'], symbol) for entry in mapping
               for symbol in entry['v_symbols'] if symbol not in found]
    if missing:
        print('Missing V symbols:', missing)
        return False
    print('Recorded all 80 production entries and 158 comments; inline tests excluded.')
    return True


if __name__ == '__main__':
    sys.exit(0 if record(Path(sys.argv[1])) else 1)
