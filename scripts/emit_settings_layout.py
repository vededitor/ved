#!/usr/bin/env python3
"""Transparent declaration emitter for the independently translated layout pages.

Only literal declarations and proven direct lenses are emitted mechanically.
Every conditional Rust callback has an explicit, handwritten V implementation.
This file is a build-time translation aid, never part of the V runtime.
"""
from pathlib import Path
import importlib.util
import json
import re
import sys

REPO = Path(__file__).resolve().parents[1]
SOURCE = Path(sys.argv[1]) if len(sys.argv) > 1 else REPO.parent / 'zed-upstream/crates/settings_ui/src/page_data.rs'
spec = importlib.util.spec_from_file_location('source_inventory', REPO / 'scripts/source_inventory.py')
inventory_module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(inventory_module)
source = SOURCE.read_text()
masked, _ = inventory_module.mask_rust(source)
inventory = inventory_module.inventory(SOURCE)
stack = []
pairs = {}
for index, character in enumerate(masked):
    if character == '{':
        stack.append(index)
    elif character == '}':
        pairs[stack.pop()] = index


def quote(text):
    return "'" + text.replace('\\', '\\\\').replace("'", "\\'").replace('$', '\\$').replace('\n', '\\n').replace('\r', '\\r').replace('\t', '\\t') + "'"


def string_property(body, name):
    found = re.search(r'\b' + name + r':\s*("(?:[^"\\]|\\.)*")', body)
    assert found, (name, body)
    return json.loads(found[1])


def line_at(position):
    return source.count('\n', 0, position) + 1


def brace_block(position):
    opening = masked.index('{', position)
    return source[opening:pairs[opening] + 1], opening, pairs[opening] + 1


def properties(position):
    """Locate the exact expression range of each top-level struct property."""
    _, opening, end = brace_block(position)
    begin = opening + 1
    nesting = []
    closure_parameters = False
    result = {}
    for at in range(begin, end):
        token = masked[at]
        if token == '|' and not nesting:
            # A top-level bitwise OR, such as USER | PROJECT, is not a closure.
            if closure_parameters or re.search(r':\s*(?:move\s*)?$', masked[begin:at]):
                closure_parameters = not closure_parameters
        if token in '([{':
            nesting.append(token)
        elif token in ')]}' and nesting:
            nesting.pop()
        if (token == ',' or at == end - 1) and not nesting and not closure_parameters:
            hit = re.match(r'\s*(\w+)\s*:', masked[begin:at])
            if hit:
                expr_begin = begin + hit.end()
                while source[expr_begin].isspace():
                    expr_begin += 1
                expr_end = at
                while source[expr_end - 1].isspace():
                    expr_end -= 1
                result[hit[1]] = (expr_begin, expr_end)
            begin = at + 1
    return result


def callback_record(region, kind, symbol, translation):
    return dict(kind=kind, source_line=line_at(region[0]), end_line=line_at(region[1] - 1), v_symbol=symbol, translation=translation)


def source_function(record):
    start = sum(len(line) for line in source.splitlines(keepends=True)[:record['source_line'] - 1])
    body, opening, end = brace_block(start)
    return start, opening, end, body


SPECIAL_FIELDS = {
    'title_bar.button_layout$': ('title_bar.button_layout', 'layout_pick_button_variant', 'layout_write_button_variant'),
    'title_bar.button_layout': ('title_bar.button_layout', 'layout_pick_custom_buttons', 'layout_write_custom_buttons'),
    'project_panel.title_tooltip_delay$': ('project_panel.title_tooltip_delay', 'panels_pick_tooltip_variant', 'panels_write_tooltip_variant'),
    'project_panel.title_tooltip_delay': ('project_panel.title_tooltip_delay', 'panels_pick_tooltip_delay', 'panels_write_tooltip_delay'),
    'window_title_format': ('workspace.window_title_format', None, 'layout_write_title_format'),
    'project_panel.scrollbar.show': ('project_panel.scrollbar.show', 'panels_pick_project_scrollbar', None),
    'git_panel.scrollbar.show': ('git_panel.scrollbar.show', 'panels_pick_git_scrollbar', None),
}

manifest = []


def emit_setting(start, indent='\t\t'):
    body, opening, end = brace_block(start)
    assert masked[start:opening].strip() == 'SettingItem', masked[start:opening]
    title = string_property(body, 'title')
    description = string_property(body, 'description')
    json_match = re.search(r'json_path:\s*Some\(("(?:[^"\\]|\\.)*")\)', body)
    assert json_match, title
    json_path = json.loads(json_match[1])
    write_match = re.search(r'write:\s*\|[^|]+\|\s*\{([\s\S]*?)\n\s*\},', body)
    assert write_match, (title, 'write')
    if json_path in SPECIAL_FIELDS:
        path, picker, writer = SPECIAL_FIELDS[json_path]
    else:
        write_body = write_match[1].strip()
        write_lhs = re.match(r'(?:settings_content|content)\s*((?:\.[\s\S]*?))\s*=\s*value;?$', write_body)
        assert write_lhs, (title, write_body)
        chain = re.sub(r'\s+', '', write_lhs[1])
        chain = chain.replace('.get_or_insert_default()', '')
        assert re.fullmatch(r'(?:\.[a-z_][a-z_0-9]*)+', chain), (title, chain)
        path = chain[1:]
        picker = writer = None
        pick_match = re.search(r'pick:\s*\|[^|]+\|\s*([\s\S]*?),\s*write:', body)
        assert pick_match, title
        pick_body = re.sub(r'\s+', '', pick_match[1]).strip('{}')
        simple_pick = pick_body.replace('.as_ref()', '').replace('?', '')
        # Option::and_then followed by a direct member borrow is the same lens.
        simple_pick = re.sub(r'\.and_then\(\|(\w+)\|\1\.([a-z_][a-z_0-9.]*)\)', r'.\2', simple_pick)
        assert simple_pick in ('settings_content.' + path, 'content.' + path), (title, path, pick_body)
    files_match = re.search(r'\bfiles:\s*([A-Z_ |]+),', body)
    assert files_match, title
    files = files_match[1].strip().lower()
    unimplemented = '.unimplemented()' in body
    placeholder_match = re.search(r'placeholder:\s*Some\(("(?:[^"\\]|\\.)*")\)', body)
    placeholder = json.loads(placeholder_match[1]) if placeholder_match else None
    metadata_none = bool(re.search(r'metadata:\s*None\b', body))
    assert metadata_none or placeholder is not None, title
    source_line = line_at(start)
    field_start = start + re.search(r'\bSettingField(?:\s*::<[^>]+>)?\s*\{', masked[start:end]).start()
    field_regions = properties(field_start)
    assert all(name in field_regions for name in ('pick', 'write')), (title, field_regions)
    callbacks = [callback_record(field_regions['pick'], 'pick', picker or 'SettingField.pick', 'handwritten_callback' if picker else 'direct_lens'), callback_record(field_regions['write'], 'write', writer or 'SettingField.write', 'handwritten_callback' if writer else 'direct_lens')]
    lines = [indent + 'SettingItem{', indent + '\ttitle: ' + quote(title), indent + '\tdescription: ' + quote(description), indent + '\tfield: SettingField{', indent + '\t\tjson_path: ' + quote(json_path), indent + '\t\tpath: ' + quote(path), indent + '\t\tsource_line: ' + str(line_at(field_start))]
    if picker:
        lines.append(indent + '\t\tpick_fn: ' + picker)
    if writer:
        lines.append(indent + '\t\twrite_fn: ' + writer)
    if unimplemented:
        lines.append(indent + '\t\tunimplemented: true')
    lines.append(indent + '\t}')
    if placeholder is not None:
        lines.append(indent + '\tmetadata: SettingsFieldMetadata{placeholder: ' + quote(placeholder) + '}')
    lines += [indent + '\tfiles: ' + files, indent + '\tsource_line: ' + str(source_line), indent + '}']
    manifest.append(dict(source_line=source_line, title=title, json_path=json_path, path=path, pick=picker or 'direct_lens', write=writer or 'direct_lens', files=files, unimplemented=unimplemented, metadata=None if metadata_none else {'placeholder': placeholder}, callbacks=callbacks))
    return '\n'.join(lines)


DYNAMICS = {
    'title_bar.button_layout$': ('layout_pick_button_discriminant', 3, 2),
    'project_panel.title_tooltip_delay$': ('panels_pick_tooltip_discriminant', 3, 1),
    'agent.limit_content_width': ('panels_pick_limit_width_discriminant', 2, 1),
}


def emit_dynamic(start):
    body, opening, end = brace_block(start)
    items = [start + hit.start() for hit in re.finditer(r'\bSettingItem\s*\{', masked[start:end])]
    assert len(items) == 2, (line_at(start), len(items))
    first_body, _, _ = brace_block(items[0])
    key = json.loads(re.search(r'json_path:\s*Some\(("(?:[^"\\]|\\.)*")\)', first_body)[1])
    picker, count, custom_index = DYNAMICS[key]
    first_index = len(manifest)
    first = emit_setting(items[0], '\t\t\t')
    second = emit_setting(items[1], '\t\t\t\t\t')
    dynamic_regions = properties(start)
    manifest[first_index]['callbacks'].append(callback_record(dynamic_regions['pick_discriminant'], 'pick_discriminant', picker, 'handwritten_callback'))
    if key != 'agent.limit_content_width':
        manifest[first_index]['callbacks'].append(callback_record(dynamic_regions['fields'], 'map_enum_variants', 'layout_title_bar_section' if key == 'title_bar.button_layout$' else 'panels_project_panel_section', 'finite_variant_array'))
    lines = ['\t\tdynamic(DynamicItem{', '\t\t\tsource_line: ' + str(line_at(start)), '\t\t\tdiscriminant: ' + first.lstrip(), '\t\t\tpick_discriminant: ' + picker, '\t\t\tfields: [']
    for field_index in range(count):
        if field_index == custom_index:
            lines += ['\t\t\t\t[', second + ',', '\t\t\t\t],']
        else:
            lines += ['\t\t\t\t[]SettingItem{},']
    lines += ['\t\t\t]', '\t\t}),']
    return '\n'.join(lines)


def emit_section(record, symbol):
    start, opening, end, body = source_function(record)
    events = list(re.finditer(r'SettingsPageItem::(SectionHeader|SettingItem|DynamicItem)\s*\(', masked[opening:end]))
    lines = ['// Translated from page_data.rs:' + str(record['source_line']) + '.', 'fn ' + symbol + '(_ &PageContext) []SettingsPageItem {', '\treturn [']
    covered_until = 0
    emitted = 0
    for event in events:
        at = opening + event.start()
        if at < covered_until:
            continue
        kind = event[1]
        value_at = opening + event.end()
        if kind == 'SectionHeader':
            literal = re.match(r'\s*("(?:[^"\\]|\\.)*")', source[value_at:])[1]
            lines.append('\t\tsection(' + quote(json.loads(literal)) + '),')
        elif kind == 'SettingItem':
            at = re.search(r'\bSettingItem\s*\{', masked[value_at:]).start() + value_at
            item = emit_setting(at)
            lines.append('\t\tsetting(' + item.lstrip() + '),')
            _, _, covered_until = brace_block(at)
        else:
            at = re.search(r'\bDynamicItem\s*\{', masked[value_at:]).start() + value_at
            lines.append(emit_dynamic(at))
            _, _, covered_until = brace_block(at)
        emitted += 1
    declared_count = int(re.search(r'\[SettingsPageItem;\s*(\d+)\]', source[start:opening])[1])
    assert emitted == declared_count, (symbol, emitted, declared_count)
    lines += ['\t]', '}', '']
    return '\n'.join(lines)


PAGES = [
    ('languages', 3417, 3732, 'Languages & Tools', 'languages_and_tools_page', [
        'non_editor_language_settings_data', 'languages_file_types_section', 'languages_diagnostics_section', 'languages_inline_diagnostics_section', 'languages_lsp_pull_diagnostics_section', 'languages_lsp_highlights_section', 'languages_languages_list_section']),
    ('search', 3734, 4171, 'Search & Files', 'search_and_files_page', [
        'search_search_section', 'search_command_palette_section', 'search_file_finder_section', 'search_file_scan_section']),
    ('layout', 4173, 5508, 'Window & Layout', 'window_and_layout_page', [
        'layout_status_bar_section', 'layout_title_bar_section', 'layout_tab_bar_section', 'layout_tab_settings_section', 'layout_preview_tabs_section', 'layout_layout_section', 'layout_window_section', 'layout_pane_modifiers_section', 'layout_pane_split_direction_section']),
    ('panels', 5510, 7223, 'Panels', 'panels_page', [
        'panels_project_panel_section', 'panels_terminal_panel_section', 'panels_outline_panel_section', 'panels_git_panel_section', 'panels_debugger_panel_section', 'panels_collaboration_panel_section', 'panels_agent_panel_section']),
    ('debugger', 7225, 7342, 'Debugger', 'debugger_page', ['debugger_general_section']),
]

for domain, first, last, title, builder, sections in PAGES:
    output = ['module settingspage', '', '// Source: zed/crates/settings_ui/src/page_data.rs at 1ee5d079e0c70319134f3579db345be210b808bb.', '// Data declarations retain source order, labels, descriptions, paths, scopes and metadata.', '']
    for record in inventory['functions']:
        if first < record['source_line'] <= last and record['rust_name'] != 'languages_list_section':
            output.append(emit_section(record, domain + '_' + record['rust_name']))
    output += ['// Translated from page_data.rs:' + str(first) + '.', 'pub fn ' + builder + '(cx &PageContext) SettingsPage {', '\tmut items := []SettingsPageItem{}']
    output += ['\titems << ' + section + '(cx)' for section in sections]
    output += ['\treturn SettingsPage{', '\t\ttitle: ' + quote(title), '\t\titems: items', '\t}', '}', '']
    (REPO / 'modules/settings/settingspage' / (domain + '_pages.v')).write_text('\n'.join(output))

expected = [line_at(hit.start()) for hit in re.finditer(r'\bSettingItem\s*\{', masked) if 3417 <= line_at(hit.start()) <= 7343]
assert sorted(record['source_line'] for record in manifest) == sorted(expected)
language_record = next(record for record in inventory['functions'] if record['source_line'] == 3685)
language_start, language_opening, language_end, _ = source_function(language_record)
subpage_start = language_start + re.search(r'\bSubPageLink\s*\{', masked[language_start:language_end]).start()
language_regions = properties(subpage_start)
additional_callbacks = [callback_record(language_regions['render'], 'render', 'languages_language_subpage_items', 'handwritten_callback')]
language_map_start = source.index('|language_name|', language_start, language_end)
_, _, language_map_end = brace_block(language_map_start)
additional_callbacks.append(callback_record((language_map_start, language_map_end), 'map_language_names', 'languages_languages_list_section', 'handwritten_loop'))
report = dict(source={'path': 'crates/settings_ui/src/page_data.rs', 'commit': '1ee5d079e0c70319134f3579db345be210b808bb', 'start_line': 3417, 'end_line': 7343}, fields=manifest, additional_callbacks=additional_callbacks)
(REPO / 'translations/reports/page_data_layout_fields.json').write_text(json.dumps(report, indent=2, ensure_ascii=False) + '\n')
print(json.dumps({'fields': len(manifest), 'pages': len(PAGES), 'special_field_callbacks': sum(bool(record['pick'] != 'direct_lens' or record['write'] != 'direct_lens') for record in manifest)}))
