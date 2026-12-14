#!/usr/bin/env python3
"""Emit the declarative tail of page_data.rs, never a general Rust translator.

Usage: python scripts/emit_settings_language.py ../zed-upstream/crates/settings_ui/src/page_data.rs
Special behavior remains handwritten in settingspage/language_behavior.v.
Source closures are recorded for review; direct lenses are derived from the
assignment on the Rust write side, not inferred from the user-facing JSON path.
"""
from pathlib import Path
import json
import re
import sys
from source_inventory import inventory, mask_rust

ROOT = Path(__file__).resolve().parent.parent
FIRST, LAST = 9868, 11801


def vstr(value):
    return "'" + value.replace('\\', '\\\\').replace("'", "\\'").replace('$', '\\$').replace('\n', '\\n').replace('\r', '\\r').replace('\t', '\\t') + "'"


def literal(body, label):
    match = re.search(r'\b' + label + r'\s*:\s*(?:Some\(\s*)?("(?:\\.|[^"\\])*")', body)
    return json.loads(match[1]) if match else None


def emit(source):
    original = source.read_text()
    masked, _ = mask_rust(original)
    offsets = [0]
    for line in original.splitlines(keepends=True):
        offsets.append(offsets[-1] + len(line))
    pairs, stack = {}, []
    for pos, token in enumerate(masked):
        if token in '([{':
            stack.append((token, pos))
        elif token in ')]}':
            opening, begin = stack.pop()
            assert '([{'.index(opening) == ')]}'.index(token)
            pairs[begin] = pos
    assert not stack
    first, last = offsets[FIRST - 1], offsets[LAST]
    fields = {}
    for match in re.finditer(r'\bSettingItem\s*\{', masked[first:last]):
        start = first + match.start()
        brace = masked.index('{', start)
        end = pairs[brace] + 1
        body = original[start:end]
        line = original.count('\n', 0, start) + 1
        write = re.search(r'\bwrite:\s*\|[^|]*\|', body)
        assert write, line
        write_open = masked.index('{', start + write.end())
        write_end = pairs[write_open] + 1
        write_body = original[write_open:write_end]
        assignment = re.search(r'\b(language|settings_content)((?:\s*\.\s*\w+(?:\(\))?)+)\s*=\s*value\s*;', write_body)
        assert assignment, (line, write_body)
        path = re.sub(r'\s|\.get_or_insert_default\(\)', '', assignment[2]).lstrip('.')
        language = assignment[1] == 'language'
        assert language == ('language_settings_field(' in body)
        files = re.search(r'\bfiles:\s*((?:USER|PROJECT|SERVER)(?:\s*\|\s*(?:USER|PROJECT|SERVER))*)', body)[1].lower()
        pick_begin = re.search(r'\bpick:\s*\|[^|]*\|', body)
        assert pick_begin
        pick_body = body[pick_begin.start():write.start()].strip().rstrip(',')
        field = {
            'source_line': line,
            'end_line': original.count('\n', 0, end) + 1,
            'v_symbol': f'language_setting_{line}',
            'title': literal(body, 'title'),
            'description': literal(body, 'description'),
            'json_path': literal(body, 'json_path'),
            'path': path,
            'language': language,
            'unimplemented': '.unimplemented()' in body,
            'files': files,
            'rust_pick': pick_body,
            'rust_write': write_body,
            'metadata': {},
        }
        assert field['title'] and field['json_path']
        if field['description'] is None:
            assert field['title'] == 'Semantic Tokens'
            field['description_builder'] = 'semantic_tokens_description'
        if 'metadata: Some' in body:
            for key in ['placeholder', 'should_do_titlecase', 'display_confirm_button', 'display_clear_button', 'confirm_on_focus_out', 'treat_missing_text_as_empty']:
                if key == 'placeholder':
                    value = literal(body, key)
                else:
                    result = re.search(r'\b' + key + r':\s*(?:Some\(\s*)?(true|false)', body)
                    value = (result[1] == 'true') if result else None
                if value is not None:
                    field['metadata'][key] = value
        field['organization_override'] = 'edit_prediction_data_collection_organization_override' if 'organization_override: Some' in body else None
        fields[start] = (field, end)

    def item_at(start, kind):
        opening = masked.index('(', start)
        end = pairs[opening] + 1
        body = original[opening:end]
        line = original.count('\n', 0, start) + 1
        if kind == 'SectionHeader':
            value = json.loads(re.search(r'\(\s*("(?:\\.|[^"\\])*")', body)[1])
            return f'section({vstr(value)})', end
        if kind == 'SettingItem':
            children = [item for pos, (item, _) in fields.items() if opening < pos < end]
            assert len(children) == 1
            return f"setting({children[0]['v_symbol']}())", end
        if kind == 'DynamicItem':
            children = [item for pos, (item, _) in fields.items() if opening < pos < end]
            assert len(children) == 2 and children[0]['title'] == 'Limit Markdown Preview Width'
            return '\n'.join(['dynamic(DynamicItem{', f'\tsource_line: {line}', f"\tdiscriminant: {children[0]['v_symbol']}()", '\tpick_discriminant: language_markdown_width_discriminant', f"\tfields: [ []SettingItem{{}}, [{children[1]['v_symbol']}()] ]", '})']), end
        if kind == 'SubPageLink':
            assert literal(body, 'title') == 'Configure Providers'
            return '\n'.join(['subpage(SubPageLink{', f'\tsource_line: {line}', f"\ttitle: {vstr(literal(body, 'title'))}", '\tpage_type: .other', f"\tdescription: {vstr(literal(body, 'description'))}", f"\tjson_path: {vstr(literal(body, 'json_path'))}", '\tin_json: false', '\tfiles: user', "\trenderer: 'render_edit_prediction_setup_page'", '})']), end
        raise ValueError(kind)

    inv = inventory(source)
    sections = [fn for fn in inv['functions'] if (9869 <= fn['source_line'] <= 11231 or 11301 <= fn['source_line'] <= 11699 or fn['source_line'] == 11709)]
    output = ['// SPDX-License-Identifier: GPL-3.0-or-later', 'module settingspage', '', '// Declarative catalogue emitted by scripts/emit_settings_language.py.', '// Field lenses implement the source closures; specialized behavior is separate.', '']
    functions = []
    for section in sections:
        name = section['rust_name'] if section['source_line'] == 11709 else ('language_' if section['source_line'] < 11300 else 'non_editor_') + section['rust_name']
        begin, end = offsets[section['source_line'] - 1], offsets[section['end_line']]
        found, after = [], begin
        for match in re.finditer(r'SettingsPageItem::(SectionHeader|SettingItem|DynamicItem|SubPageLink|ActionLink)\s*\(', masked[begin:end]):
            start = begin + match.start()
            if start < after:
                continue
            expression, after = item_at(start, match[1])
            found.append(expression)
        declared_count = int(re.search(r'->\s*\[SettingsPageItem;\s*(\d+)\]', original[begin:end])[1])
        assert len(found) == declared_count, (name, len(found), declared_count)
        output.extend([f"// page_data.rs:{section['source_line']}", f'pub fn {name}(_ &PageContext) []SettingsPageItem {{', '\treturn ['])
        for expression in found:
            output.extend('\t\t' + line for line in expression.splitlines())
            output[-1] += ','
        output.extend(['\t]', '}', ''])
        functions.append({**{key: section[key] for key in ['source_line', 'end_line', 'rust_owner', 'rust_name']}, 'status': 'translated', 'v_symbols': [name]})

    for item, _ in fields.values():
        output.extend([f"// page_data.rs:{item['source_line']}", f"fn {item['v_symbol']}() SettingItem {{", '\treturn SettingItem{', f"\t\tsource_line: {item['source_line']}", f"\t\ttitle: {vstr(item['title'])}", '\t\tdescription: ' + (vstr(item['description']) if item['description'] is not None else 'semantic_tokens_description()'), '\t\tfield: SettingField{', f"\t\t\tsource_line: {item['source_line']}", f"\t\t\tjson_path: {vstr(item['json_path'])}", f"\t\t\tpath: {vstr(item['path'])}"])
        if item['language']:
            output.append('\t\t\tlanguage: true')
        if item['unimplemented']:
            output.append('\t\t\tunimplemented: true')
        if item['organization_override']:
            output.append('\t\t\torganization_override: ' + item['organization_override'])
        output.append('\t\t}')
        if item['metadata']:
            output.append('\t\tmetadata: SettingsFieldMetadata{')
            for key, value in item['metadata'].items():
                output.append(f'\t\t\t{key}: ' + (str(value).lower() if isinstance(value, bool) else vstr(value)))
            output.append('\t\t}')
        output.extend([f"\t\tfiles: {item['files']}", '\t}', '}', ''])
    (ROOT/'modules/settings/settingspage/language_data.v').write_text('\n'.join(output))
    (ROOT/'translations/reports/page_data_language_fields.json').write_text(json.dumps({'source': 'crates/settings_ui/src/page_data.rs', 'source_range': [FIRST, LAST], 'fields': [field for field, _ in fields.values()]}, indent=2, ensure_ascii=False) + '\n')
    (ROOT/'translations/mappings/shared/page_data_language_map.json').write_text(json.dumps({'functions': functions}, indent=2) + '\n')
    print(f'Emitted {len(fields)} settings and {len(sections)} section builders; all source array lengths preserved.')


if __name__ == '__main__':
    emit(Path(sys.argv[1]))
