#!/usr/bin/env python3
"""Record rank 63 against pinned Rust and regenerate comments/schema descriptions."""
from repository_layout import repo_path
from pathlib import Path
import hashlib
import json
import re
import sys

from source_inventory import inventory, mask_rust
from check_translation import declarations, check, check_ranked_comments_and_macros

ROOT = Path(__file__).resolve().parents[1]
SOURCE = 'crates/agent/src/tools/terminal_tool.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
SHA = '049669c949269d6f300f3764285702867813c5e7ffcca96cb67c0692e0f14e94'
FUNCTIONS = {
    213: ['input_to_request'], 228: ['sandboxed_input_to_request'],
    255: ['new_terminal_tool'], 269: ['new_sandboxed_terminal_tool'],
    283: ['terminal_kind'], 287: ['terminal_allow_in_restricted_mode'],
    291: ['terminal_tool_initial_title'], 299: ['run', 'poll_run'],
    325: ['sandboxed_terminal_kind'], 329: ['sandboxed_terminal_allow_in_restricted_mode'],
    333: ['sandboxed_terminal_tool_initial_title'], 341: ['run_sandboxed', 'poll_run'],
    361: ['terminal_initial_title'],
    369: ['run_terminal_tool', 'poll_run', 'await_call', 'validate_floor', 'prepare_request', 'sandbox_note_text', 'call_for'],
    813: ['resolve_write_paths'], 839: ['join_write_paths'],
    861: ['network_request_to_sandbox_network_access'], 885: ['build_network_request'],
    918: ['OutputSelection.is_enabled'], 923: ['select_terminal_output_lines', 'rust_lines'],
    951: ['process_content'], 1029: ['working_dir'], 1065: ['resolve_cd_in_worktrees', 'normalize_styled'],
}


def write(stem, value):
    (repo_path(ROOT, Path("docs") / (f'terminal_tool_{stem}.json'))).write_text(json.dumps(value, indent=2, ensure_ascii=False) + '\n')


def quoted(value):
    return json.dumps(value, ensure_ascii=False).replace('$', r'\$')


def doc_tokens(segment):
    result = []
    for match in re.finditer(r'///([^\n]*)|doc\s*=\s*("(?:\\.|[^"\\])*")', segment, re.S):
        if match[1] is not None:
            result.append((None, match[1].removeprefix(' ')))
        else:
            prefix = segment[:match.start()]
            attr = prefix[prefix.rfind('#[cfg_attr'):]
            platforms = re.findall(r'target_os\s*=\s*"(\w+)"', attr)
            literal = re.sub(r'\\\n\s*', '', match[2])
            result.append((platforms, json.loads(literal)))
    return result


def emit_schema(text):
    masked, _ = mask_rust(text)
    lines = ['// SPDX-License-Identifier: GPL-3.0-or-later', '// Generated from the pinned JsonSchema doc attributes by record_terminal_tool_translation.py.', 'module terminaltool', '',
             'pub struct FieldSchema implements Owned, IClone {', 'pub:', '\tname string', '\ttype_name string', '\titem_type string', '\tnullable bool', '\trequired bool', '\tdefault_json string', '\tdescription string', '}',
             'pub struct Schema implements Owned, IClone {', 'pub:', '\tname string', '\tdescription string', '\tfields []FieldSchema', '}', '']
    for name, function in [('TerminalToolInput', 'input_schema'), ('SandboxedTerminalToolInput', 'sandboxed_input_schema')]:
        match = re.search(r'pub struct ' + name + r'\s*\{', masked)
        start = match.end()
        end = masked.index('}', start)
        prior = text[:match.start()]
        docs_start = prior.rfind('\n\n') + 2
        # The derive follows the struct's contiguous Rust doc block.
        description = '\n'.join(value for _, value in doc_tokens(prior[docs_start:]))
        lines += [f'pub fn {function}(platform Platform) Schema {{', '\tmut fields := []FieldSchema{}']
        cursor = start
        for field in re.finditer(r'pub\s+(\w+):\s*([^,]+),', masked[start:end]):
            field_start, field_end = start + field.start(), start + field.end()
            field_name, rust_type = field[1], text[start + field.start(2):start + field.end(2)].strip()
            segment = text[cursor:field_start]
            tokens = doc_tokens(segment)
            lines += ['\t{', '\t\tmut description := []string{}']
            for condition, value in tokens:
                statement = f'description << {quoted(value)}'
                if condition:
                    enum_values = ', '.join('.' + platform for platform in condition)
                    lines.append(f'\t\tif platform in [{enum_values}] {{ {statement} }}')
                else:
                    lines.append('\t\t' + statement)
            nullable = rust_type.startswith('Option<')
            element = rust_type.removeprefix('Option<').removesuffix('>') if nullable else rust_type
            type_name = {'String': 'string', 'u64': 'integer', 'usize': 'integer', 'bool': 'boolean', 'Vec<String>': 'array'}[element]
            default = '[]' if element == 'Vec<String>' else ('null' if '#[serde(default' in segment else '')
            lines += [f'\t\tfields << FieldSchema{{ name: {quoted(field_name)}, type_name: {quoted(type_name)}, item_type: {quoted("string" if element == "Vec<String>" else "")}, nullable: {str(nullable).lower()}, required: {str(field_name in ["command", "cd"]).lower()}, default_json: {quoted(default)}, description: description.join("\\n") }}', '\t}']
            cursor = field_end
        lines += [f'\treturn Schema{{ name: {quoted(name)}, description: {quoted(description)}, fields: fields.clone() }}', '}', '']
    (ROOT / 'modules/agent/terminaltool/schema.v').write_text('\n'.join(lines))


def record(path):
    raw = path.read_bytes()
    assert hashlib.sha256(raw).hexdigest() == SHA
    text = raw.decode()
    inv = inventory(path, include_production_suffix=True, include_const_fns=True, classify_nested_test_cfg=True, include_qualified_fns=True)
    inv['file'] = SOURCE
    assert len(inv['functions']) == 23 and len(inv['comments']) == 206
    assert inv['production_sections'] == [{'start_line': 1, 'end_line': 1108}]
    write('source_inventory', inv)
    ledger = 'terminaltool/source_comments.v'
    lines = ['// SPDX-License-Identifier: GPL-3.0-or-later', '// Copyright Zed Industries, Inc. Exact production comments retained below.', 'module terminaltool', '']
    comments = []
    for index, comment in enumerate(inv['comments'], 1):
        marker = f"terminal_tool.rs:L{comment['line']}:C{index:03d}"
        lines += ['// ' + marker] + ['// ' + line for line in comment['text'].splitlines()] + ['']
        comments.append({'source_line': comment['line'], 'text': comment['text'], 'marker': marker, 'v_files': [ledger]})
    (repo_path(ROOT, ledger)).write_text('\n'.join(lines))
    write('comment_preservation', {'source': SOURCE, 'comments': comments})
    emit_schema(text)
    found = declarations('terminaltool')

    def target(symbols):
        assert all(symbol in found for symbol in symbols), symbols
        return {'v_symbols': symbols, 'v_files': sorted({found[symbol] for symbol in symbols})}

    def source_target(line):
        owner = next(function for function in inv['functions'] if function['source_line'] <= line <= function['end_line'])
        if owner['source_line'] == 369:
            if 403 <= line <= 467: return target(['validate_floor', 'poll_run'])
            if 469 <= line <= 579: return target(['prepare_request', 'build_network_request', 'poll_run'])
            if 716 <= line <= 731: return target(['sandbox_note_text', 'poll_run'])
        return target(FUNCTIONS[owner['source_line']])

    functions = []
    for function in inv['functions']:
        item = {key: function[key] for key in ['rust_owner', 'rust_name', 'source_line', 'end_line']}
        item.update(status='translated', **target(FUNCTIONS[function['source_line']]))
        functions.append(item)
    production = ''.join(text.splitlines(keepends=True)[:1108])
    masked, _ = mask_rust(production)
    macros = []
    for match in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]', masked):
        line = masked[:match.start()].count('\n') + 1
        macros.append({'source_line': line, 'rust_name': match[1] + '!', 'status': 'translated', **source_target(line)})
    assert len(macros) == 32
    closures = []
    closing = set()
    for match in re.finditer(r'\|', masked):
        start = match.start()
        if start in closing or (start > 0 and masked[start - 1] == '|'): continue
        before = masked[max(0, start - 120):start]
        if not re.search(r'(?:\b(?:async\s+)?move\s*|\basync\s*|[(,=:]\s*(?:&\s*(?:mut\s*)?)?|\breturn\s*|=>\s*)$', before): continue
        end = masked.find('|', start + 1)
        if end < 0 or re.search(r'[;{}]', masked[start + 1:end]): continue
        closing.add(end)
        line = masked[:start].count('\n') + 1
        closures.append({'source_line': line, 'source_parameters': production[start:end + 1], 'status': 'translated', 'ownership': 'Synchronous selectors borrow inputs. Async captures are retained in the owning Task and receiver/native Arc parents until their awaited phase completes or drops.', **source_target(line)})
    assert len(closures) == 32
    derives = []
    derive_symbols = [
        ['input_clone', 'input_default', 'input_debug', 'input_serialize', 'input_deserialize', 'input_deserialize_value', 'input_schema'],
        ['sandboxed_input_clone', 'sandboxed_input_default', 'sandboxed_input_debug', 'sandboxed_input_serialize', 'sandboxed_input_deserialize', 'sandboxed_input_deserialize_value', 'sandboxed_input_schema'],
        ['sandbox_input_clone', 'sandbox_input_default', 'sandbox_input_debug'],
        ['selection_copy', 'selection_default', 'selection_debug'],
    ]
    for index, match in enumerate(re.finditer(r'#\[\s*derive\s*\(([^)]*)\)', masked)):
        line = masked[:match.start()].count('\n') + 1
        derives.append({'source_line': line, 'traits': [word.strip() for word in match[1].split(',')], 'status': 'translated', **target(derive_symbols[index])})
    assert len(derives) == 4
    async_blocks = []
    for match in re.finditer(r'\basync\s+(?:move\s*)?\{', masked):
        line = masked[:match.start()].count('\n') + 1
        async_blocks.append({'source_line': line, 'status': 'translated', 'ownership': 'SandboxWrap is cloned into the probe Call, retained across a native background future and destroyed after completion. Retry creates a fresh probe.', **target(['poll_run', 'await_call', 'call_for'])})
    assert len(async_blocks) == 2
    write('translation_map', {
        'source': SOURCE, 'commit': COMMIT, 'module': 'terminaltool', 'functions': functions,
        'macros': macros, 'closures': closures, 'derives': derives, 'async_blocks': async_blocks,
        'ownership_adaptations': {
            'compiler': 'Actual V -ownership; owning aggregates consume by-value parameters, borrows use &, mutations use mut; cloned snapshots carry independent storage.',
            'handles': 'GPUI Entity, Rc environment, Arc<Self>, futures, terminal handles and callback services retain sync.arc owners. NativeResource Drop releases once; pending calls and native child owners retain callback service parents.',
            'continuations': 'run/poll_run retain and resume every await. Synchronous source leaves reject pending replies. Select winner remains a native unbiased futures::select leaf; only selected timeout/cancellation kills and awaits exit.',
            'options': 'Scalar Options retain None versus Some(false/0). Text represents Option<String> with explicit presence and an owned value.',
            'permission_floor': 'Floor rejection, malformed host rejection, Linux directory validation, canonical grant pairs, reason validation, fallback retry/deny and unsandboxed output notes all execute in V.',
            'wire': 'Serde defaults, exact field names and alias, optional/null distinctions, duplicate known fields, sequences, strict unsigned integer lexemes and source doc/schema metadata are local.',
        },
    })
    write('upstream', {
        'rank': 63, 'repository': 'https://github.com/zed-industries/zed', 'commit': COMMIT,
        'path': SOURCE, 'url': f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}',
        'git_blob': '0f0fc8279825feac317e5db28819077303a2669b', 'sha256': SHA,
        'bytes': len(raw), 'lines': raw.count(b'\n'), 'production_sections': inv['production_sections'],
        'production_functions': 23, 'production_comments': 206, 'production_macros': 32,
        'closures': 32, 'derives': 4, 'async_blocks': 2, 'excluded_cfg_test_helpers': 0,
        'excluded_inline_test_modules': inv['excluded_inline_test_modules'],
        'license': 'GPL-3.0-or-later', 'license_source': 'crates/agent/Cargo.toml',
        'cargo_git_blob': '89b61be668c3d757124c147003104a53bb361ece',
        'dependency_contracts': [{'path': 'crates/path/src/path.rs', 'git_blob': '721952ef92ec9397475d3136f5c17f7ff3d16dd9', 'scope': 'PathStyle::normalize_lexically lines137-163; component/join/strip behavior reuses existing utilpaths port.'}],
    })
    assert check('terminaltool', 'terminal_tool_translation_map.json', 'terminal_tool_source_inventory.json', 23)
    assert check_ranked_comments_and_macros('terminaltool', 'terminal_tool', 'terminal_tool.rs', 206, 1108, minimum_macros=32)
    print('Recorded 23 functions, 206 comments, 32 macros, 32 closures, 4 derives and 2 async blocks.')


if __name__ == '__main__':
    record(Path(sys.argv[1]))
