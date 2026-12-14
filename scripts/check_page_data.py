#!/usr/bin/env python3
"""Statically inventory and compare the page_data.rs translation.

This is a source-coverage audit, not a behavioral test. It never runs Zed, V
code, or test suites. Balanced source parsing compares every production item
with its V declaration and records the implementation of each Rust closure.

Usage: python scripts/check_page_data.py SOURCE_PAGE_DATA_RS [REPO_ROOT]
The complete result is written to docs/page_data_items.json.
"""

from repository_layout import repo_path
from pathlib import Path
from collections import Counter
import ast
import hashlib
import json
import re
import sys

from source_inventory import inventory, mask_rust


ITEM_FIELDS = {
    'SettingItem': {'source_line', 'title', 'description', 'field', 'metadata', 'files'},
    'SettingField': {'source_line', 'json_path', 'path', 'fallback_paths', 'default_value',
        'language', 'unimplemented', 'pick_fn', 'write_fn', 'value_type',
        'organization_override', 'pick', 'write'},
    'DynamicItem': {'source_line', 'discriminant', 'pick_discriminant', 'fields'},
    'SubPageLink': {'source_line', 'title', 'type', 'page_type', 'description',
        'search_aliases', 'json_path', 'in_json', 'files', 'render', 'renderer', 'items_fn'},
    'ActionLink': {'source_line', 'title', 'description', 'button_text', 'files', 'on_click', 'handler'},
    'SettingsFieldMetadata': {'placeholder', 'should_do_titlecase', 'display_confirm_button',
        'display_clear_button', 'confirm_on_focus_out', 'treat_missing_text_as_empty'},
}
METADATA_DEFAULTS = {
    'placeholder': None, 'should_do_titlecase': None, 'display_confirm_button': False,
    'display_clear_button': False, 'confirm_on_focus_out': False,
    'treat_missing_text_as_empty': False,
}
SCOPE_BITS = {'user': 1, 'project': 4, 'server': 8}
PATH_CONSTANTS = {
    'zed_actions::AGENT_SKILLS_SETTINGS_PATH': 'agent.skills',
    'zed_actions::AGENT_SANDBOX_SETTINGS_PATH': 'agent.sandbox_permissions',
}


def mask_v(text):
    chars = list(text)
    i = 0
    while i < len(text):
        start = i
        if text.startswith('//', i):
            i = text.find('\n', i)
            if i < 0: i = len(text)
        elif text.startswith('/*', i):
            i += 2
            depth = 1
            while i < len(text) and depth:
                if text.startswith('/*', i): depth += 1; i += 2
                elif text.startswith('*/', i): depth -= 1; i += 2
                else: i += 1
        elif text[i] in "'\"`":
            quote = text[i]
            i += 1
            while i < len(text):
                if text[i] == '\\': i += 2
                elif text[i] == quote: i += 1; break
                else: i += 1
        else:
            i += 1
            continue
        for p in range(start, min(i, len(chars))):
            if chars[p] != '\n': chars[p] = ' '
    return ''.join(chars)


class Parsed:
    def __init__(self, text, language, path):
        self.text = text
        self.language = language
        self.path = str(path)
        self.masked = mask_rust(text)[0] if language == 'rust' else mask_v(text)
        self.pairs = {}
        stack = []
        for pos, ch in enumerate(self.masked):
            if ch in '{[(': stack.append((ch, pos))
            elif ch in '}])':
                opener, begin = stack.pop()
                assert (opener, ch) in [('{', '}'), ('[', ']'), ('(', ')')], (path, self.line(pos))
                self.pairs[begin] = pos
        assert not stack, path

    def line(self, pos):
        return self.text.count('\n', 0, pos) + 1

    def fields(self, begin, end, names):
        starts = []
        pos = begin + 1
        while pos < end:
            if self.masked[pos] in '{[(':
                pos = self.pairs[pos] + 1
                continue
            match = re.match(r'\b(?:r#)?(\w+)\s*:(?!:)', self.masked[pos:end])
            if match and match[1] in names:
                starts.append((match[1], pos, pos + match.end()))
                pos += match.end()
            else: pos += 1
        result = {}
        for idx, (name, key_start, start) in enumerate(starts):
            stop = starts[idx + 1][1] if idx + 1 < len(starts) else end
            raw = self.text[start:stop].strip().removesuffix(',').strip()
            result[name] = {'text': raw, 'start': start, 'end': stop}
        return result

    def structs(self, kind):
        # SettingField may explicitly carry generic parameters in Rust.
        pattern = r'\b' + kind + r'(?:\s*::\s*<[^>{}]+>)?\s*\{'
        for match in re.finditer(pattern, self.masked):
            begin = self.masked.index('{', match.start())
            end = self.pairs[begin]
            yield {'kind': kind, 'start': match.start(), 'begin': begin, 'end': end,
                'source_line': self.line(match.start()), 'file': self.path,
                'properties': self.fields(begin, end, ITEM_FIELDS[kind])}


def raw(record, name, default=''):
    return record['properties'].get(name, {'text': default})['text']


def strings(expression, language):
    pattern = r'"(?:[^"\\]|\\.)*"' if language == 'rust' else r"'(?:[^'\\]|\\.)*'|\"(?:[^\"\\]|\\.)*\""
    return [json.loads(m[0]) if language == 'rust' else ast.literal_eval(m[0].replace('\\$', '$'))
        for m in re.finditer(pattern, expression, re.S)]


def literal(expression, language):
    value = expression.strip()
    if value in ['', 'None', 'none']: return None
    found = strings(value, language)
    if len(found) == 1:
        return found[0]
    return {'expression': value}


def bool_value(expression):
    # A final Rust struct member may be followed by ..Default::default().
    return re.match(r'^\s*true\b', expression) is not None


def scope_value(expression):
    value = 0
    for token in expression.lower().replace(' ', '').split('|'):
        value |= SCOPE_BITS[token]
    return value


def metadata(expression, language):
    if expression in ['', 'None', 'none']: return None
    doc = Parsed(expression, language, '<metadata>')
    matches = list(doc.structs('SettingsFieldMetadata'))
    assert len(matches) == 1, expression
    result = METADATA_DEFAULTS.copy()
    for name, prop in matches[0]['properties'].items():
        value = prop['text']
        if name == 'placeholder': result[name] = literal(value, language)
        elif name == 'should_do_titlecase':
            result[name] = None if value in ['None', 'none'] else ('true' in value)
        else: result[name] = bool_value(value)
    return result


def function_declarations(doc):
    result = []
    pattern = r'(?m)^\s*(?:pub\s+)?fn\s+(?:\(([^\n]*)\)\s+)?(\w+)\s*(?:\[[^\n]*\])?\s*\('
    for match in re.finditer(pattern, doc.masked):
        begin = doc.masked.index('(', match.end() - 1)
        signature_end = doc.pairs[begin]
        body = doc.masked.find('{', signature_end)
        if body < 0: continue
        name = match[2]
        if match[1]:
            receiver_type = match[1].split()[-1].lstrip('&')
            name = receiver_type + '.' + name
        result.append({'name': name, 'start': match.start(), 'begin': body,
            'end': doc.pairs[body], 'doc': doc})
    return result


def containing(records, start, end=None):
    stop = start if end is None else end
    candidates = [x for x in records if x['start'] <= start and stop <= x['end']]
    return min(candidates, key=lambda x: x['end'] - x['start']) if candidates else None


def source_properties(record, fields):
    nested = containing(fields, record['start'])
    if nested: return nested
    candidates = [x for x in fields if record['begin'] < x['start'] < record['end']]
    assert len(candidates) == 1, record['source_line']
    return candidates[0]


def load_partition_fields(repo):
    result = {}
    for part in ['general', 'layout', 'services', 'language']:
        path = repo_path(repo, Path("docs") / ('page_data_' + part + '_fields.json'))
        data = json.loads(path.read_text())
        for record in data.get('fields', data.get('settings', [])):
            line = record['source_line']
            assert line not in result, ('duplicate partition record', line)
            result[line] = record | {'partition': part}
    return result


def canonical_callback(text):
    text = text.strip()
    text = re.sub(r'^(?:pick|write)\s*:\s*', '', text)
    if text.startswith('|'):
        second = text.find('|', 1)
        text = text[second + 1:]
    return re.sub(r'\s+', '', text)


def array_groups(doc, start, end):
    outer = doc.masked.index('[', start, end)
    stop = doc.pairs[outer]
    groups = []
    pos = outer + 1
    while pos < stop:
        token = doc.masked[pos]
        if token == '[':
            groups.append((pos + 1, doc.pairs[pos]))
            pos = doc.pairs[pos] + 1
        elif token in '{(':
            pos = doc.pairs[pos] + 1
        else: pos += 1
    return groups


def enum_variants(source_root, name):
    for path in sorted((source_root / 'crates/settings_content/src').glob('*.rs')):
        text = path.read_text()
        masked, _ = mask_rust(text)
        match = re.search(r'\benum\s+' + re.escape(name) + r'\s*\{', masked)
        if not match: continue
        doc = Parsed(text, 'rust', str(path))
        begin = doc.masked.index('{', match.start())
        end = doc.pairs[begin]
        pos = begin + 1
        result = []
        while pos < end:
            if doc.masked[pos] in ' \t\n\r,': pos += 1; continue
            if doc.masked[pos] == '#':
                attr = doc.masked.index('[', pos)
                pos = doc.pairs[attr] + 1
                continue
            variant = re.match(r'\w+', doc.masked[pos:end])
            assert variant, (name, doc.line(pos))
            result.append(variant[0])
            pos += len(variant[0])
            while pos < end and doc.masked[pos] != ',':
                if doc.masked[pos] in '{[(': pos = doc.pairs[pos] + 1
                else: pos += 1
        return result
    raise ValueError('Cannot resolve dynamic enum declaration: ' + name)


def source_dynamic_groups(rust, record, setting_records, source_root):
    prop = record['properties']['fields']
    expression = prop['text']
    selection = re.search(r'dynamic_variants::<settings::(\w+)>', expression)
    if not selection:
        groups = array_groups(rust, prop['start'], prop['end'])
        return None, [[r['source_line'] for r in setting_records if begin <= r['start'] < end]
            for begin, end in groups]
    name = selection[1]
    order = enum_variants(source_root, name)
    match = re.search(r'match\s+variant\s*\{', rust.masked[prop['start']:prop['end']])
    assert match, record['source_line']
    begin = rust.masked.index('{', prop['start'] + match.start())
    end = rust.pairs[begin]
    arms = []
    pos = begin + 1
    while pos < end:
        if rust.masked[pos] in '{[(':
            pos = rust.pairs[pos] + 1
            continue
        arm = re.match(r'(?:settings::)?\w+Discriminants::(\w+)\s*=>', rust.masked[pos:end])
        if arm:
            arms.append((arm[1], pos))
            pos += arm.end()
        else: pos += 1
    groups = {}
    for index, (tag, start) in enumerate(arms):
        stop = arms[index + 1][1] if index + 1 < len(arms) else end
        groups[tag] = [r['source_line'] for r in setting_records if start <= r['start'] < stop]
    assert set(groups) == set(order), (name, order, groups)
    return order, [groups[tag] for tag in order]


def v_setting_references(doc, start, end, v_setting_records, factory_symbols):
    refs = [(r['start'], r['source_line']) for r in v_setting_records
        if r['doc'] is doc and start <= r['start'] < end]
    for match in re.finditer(r'\b(\w+)\s*\(', doc.masked[start:end]):
        if match[1] in factory_symbols:
            refs.append((start + match.start(), factory_symbols[match[1]]))
    return [line for _, line in sorted(refs)]


def main():
    source = Path(sys.argv[1]).resolve()
    repo = Path(sys.argv[2]).resolve() if len(sys.argv) > 2 else Path(__file__).resolve().parents[1]
    text = source.read_text()
    test_marker = re.search(r'(?m)^#\[cfg\(test\)\]\s*\nmod tests\b', text)
    assert test_marker, 'Expected trailing test module marker'
    rust = Parsed(text[:test_marker.start()], 'rust', 'crates/settings_ui/src/page_data.rs')
    vdocs = [Parsed(path.read_text(), 'v', str(path.relative_to(repo)))
        for path in sorted((repo / 'modules/settings/settingspage').glob('*.v'))]
    vfunctions = [f for doc in vdocs for f in function_declarations(doc)]
    symbols = {f['name'] for f in vfunctions}
    rust_functions = [f for f in inventory(source)['functions'] if not f['test_only']]
    function_map = {}
    for path in sorted((repo / "translations").rglob('page_data*_map.json')):
        data = json.loads(path.read_text())
        entries = data if isinstance(data, list) else data.get('functions', [])
        for entry in entries: function_map[entry['source_line']] = entry.get('v_symbols', [])
    partitions = load_partition_fields(repo)
    errors = []
    notes = []

    def check(condition, detail):
        if not condition: errors.append(detail)

    def mapped_owner(pos):
        line = rust.line(pos)
        owners = [f for f in rust_functions if f['source_line'] <= line <= f['end_line']]
        if not owners: return []
        owner = min(owners, key=lambda f: f['end_line'] - f['source_line'])
        return function_map.get(owner['source_line'], [owner['rust_name']])

    rust_records = {kind: list(rust.structs(kind)) for kind in ['SettingItem', 'SettingField', 'DynamicItem', 'SubPageLink', 'ActionLink']}
    v_records = {kind: [] for kind in rust_records}
    for doc in vdocs:
        for kind in v_records:
            for record in doc.structs(kind):
                value = raw(record, 'source_line')
                if not value.isdigit(): continue
                record['v_line'] = record['source_line']
                record['source_line'] = int(value)
                record['doc'] = doc
                owner = containing([f for f in vfunctions if f['doc'] is doc], record['start'])
                record['v_symbol'] = owner['name'] if owner else ''
                v_records[kind].append(record)
    indexed = {}
    for kind in v_records:
        indexed[kind] = {}
        for record in v_records[kind]:
            line = record['source_line']
            check(line not in indexed[kind], f'Duplicate V {kind} source_line {line}')
            indexed[kind][line] = record
    expected_lines = {r['source_line'] for r in rust_records['SettingItem']}
    check(set(partitions) == expected_lines,
        f'Partition field coverage differs: missing={sorted(expected_lines-set(partitions))}, extra={sorted(set(partitions)-expected_lines)}')
    factory_candidates = {}
    for record in v_records['SettingItem']:
        factory_candidates.setdefault(record['v_symbol'], []).append(record['source_line'])
    factory_symbols = {name: lines[0] for name, lines in factory_candidates.items() if len(lines) == 1}

    items = []
    field_links = {}
    for record in rust_records['SettingItem']:
        line = record['source_line']
        field = source_properties(record, rust_records['SettingField'])
        translated = indexed['SettingItem'].get(line)
        check(translated is not None, f'Missing V SettingItem at Rust line {line}')
        source_item = {'kind': 'setting', 'source_line': line, 'end_line': rust.line(record['end']),
            'title': literal(raw(record, 'title'), 'rust'),
            'description': literal(raw(record, 'description'), 'rust'),
            'json_path': literal(raw(field, 'json_path'), 'rust'),
            'files': scope_value(raw(record, 'files')),
            'metadata': metadata(raw(record, 'metadata'), 'rust'),
            'unimplemented': '.unimplemented()' in raw(record, 'field'),
            'organization_override': raw(field, 'organization_override') != 'None'}
        audit = partitions.get(line, {})
        source_item['partition'] = audit.get('partition')
        source_item['lens_path'] = audit.get('path', audit.get('storage_path'))
        if translated:
            vfield = source_properties(translated, [x for x in v_records['SettingField'] if x['doc'] is translated['doc']])
            source_item['v_file'] = translated['file']
            source_item['v_symbol'] = translated['v_symbol']
            for key in ['title', 'description']:
                actual = literal(raw(translated, key), 'v')
                expected = source_item[key]
                if isinstance(expected, dict):
                    builder = audit.get('description_builder')
                    check(builder in symbols and builder + '(' in raw(translated, key),
                        f'Unmapped dynamic {key} at Rust line {line}: {expected}')
                    source_item[key + '_builder'] = builder
                else: check(actual == expected, f'{key} mismatch at Rust line {line}: {actual!r} != {expected!r}')
            check(literal(raw(vfield, 'json_path'), 'v') == source_item['json_path'], f'JSON path mismatch at Rust line {line}')
            check(scope_value(raw(translated, 'files')) == source_item['files'], f'Files mask mismatch at Rust line {line}')
            check(metadata(raw(translated, 'metadata'), 'v') == source_item['metadata'], f'Metadata mismatch at Rust line {line}')
            check(bool_value(raw(vfield, 'unimplemented')) == source_item['unimplemented'], f'Unimplemented flag mismatch at Rust line {line}')
            check(bool(raw(vfield, 'organization_override')) == source_item['organization_override'], f'Organization override mismatch at Rust line {line}')
            expected_path = source_item['lens_path']
            if expected_path:
                check(literal(raw(vfield, 'path'), 'v') == expected_path, f'Audit/V lens path mismatch at Rust line {line}')
            for kind in ['pick', 'write']:
                recorded = audit.get('rust_' + kind)
                if recorded is None and audit.get('partition') == 'general': recorded = audit.get(kind)
                if recorded is not None:
                    check(canonical_callback(recorded) == canonical_callback(raw(field, kind)),
                        f'Original {kind} callback differs from descriptor audit at Rust line {line}')
            field_links[line] = (record, field, translated, vfield)
        items.append(source_item)

    for kind, label in [('DynamicItem', 'dynamic'), ('SubPageLink', 'subpage'), ('ActionLink', 'action')]:
        for record in rust_records[kind]:
            line = record['source_line']
            translated = indexed[kind].get(line)
            check(translated is not None, f'Missing V {kind} at Rust line {line}')
            item = {'kind': label, 'source_line': line, 'end_line': rust.line(record['end'])}
            if translated:
                item['v_symbol'] = translated['v_symbol']
                item['v_file'] = translated['file']
            if kind != 'DynamicItem':
                for key in ['title', 'description', 'button_text']:
                    if key not in record['properties']: continue
                    item[key] = literal(raw(record, key), 'rust')
                    if translated and not isinstance(item[key], dict):
                        check(literal(raw(translated, key), 'v') == item[key], f'{kind}.{key} mismatch at Rust line {line}')
                item['files'] = scope_value(raw(record, 'files'))
                if translated: check(scope_value(raw(translated, 'files')) == item['files'], f'{kind}.files mismatch at Rust line {line}')
            if kind == 'SubPageLink':
                item['search_aliases'] = strings(raw(record, 'search_aliases'), 'rust')
                item['in_json'] = bool_value(raw(record, 'in_json'))
                source_path = raw(record, 'json_path')
                for constant, value in PATH_CONSTANTS.items(): source_path = source_path.replace(constant, json.dumps(value))
                item['json_path'] = literal(source_path, 'rust')
                item['renderer'] = raw(record, 'render')
                if translated:
                    expected_page_type = '.language' if 'Language' in raw(record, 'type') else '.other'
                    check(raw(translated, 'page_type', '.other') == expected_page_type,
                        f'Subpage page_type mismatch at Rust line {line}')
                    check(strings(raw(translated, 'search_aliases'), 'v') == item['search_aliases'], f'Subpage aliases mismatch at Rust line {line}')
                    check(bool_value(raw(translated, 'in_json')) == item['in_json'], f'Subpage in_json mismatch at Rust line {line}')
                    if not isinstance(item['json_path'], dict):
                        check(literal(raw(translated, 'json_path'), 'v') == item['json_path'], f'Subpage json_path mismatch at Rust line {line}')
                    renderer = item['renderer']
                    if re.fullmatch(r'[\w:]+', renderer):
                        check(literal(raw(translated, 'renderer'), 'v') == renderer,
                            f'Subpage renderer mismatch at Rust line {line}')
            elif kind == 'DynamicItem':
                children = [r['source_line'] for r in rust_records['SettingItem'] if record['begin'] < r['start'] < record['end']]
                item['discriminant'] = children[0]
                item['fields'] = children[1:]
                variant_order, groups = source_dynamic_groups(rust, record, rust_records['SettingItem'], source.parents[3])
                item['variant_order'] = variant_order
                item['field_groups'] = groups
                if translated:
                    picker = raw(translated, 'pick_discriminant')
                    check(picker in symbols, f'Dynamic picker missing at Rust line {line}: {picker}')
                    item['pick_discriminant'] = picker
                    doc = translated['doc']
                    prop = translated['properties']['fields']
                    actual_groups = [v_setting_references(doc, begin, end, v_records['SettingItem'], factory_symbols)
                        for begin, end in array_groups(doc, prop['start'], prop['end'])]
                    check(actual_groups == groups, f'Dynamic field group/order mismatch at Rust line {line}: {actual_groups} != {groups}')
                    disc_prop = translated['properties']['discriminant']
                    disc_refs = v_setting_references(doc, disc_prop['start'], disc_prop['end'], v_records['SettingItem'], factory_symbols)
                    check(disc_refs == [children[0]], f'Dynamic discriminant reference mismatch at Rust line {line}')
            elif translated:
                handler = raw(translated, 'handler')
                check(handler in symbols, f'Action handler missing at Rust line {line}: {handler}')
                item['handler'] = handler
            items.append(item)

    source_headers = []
    for match in re.finditer(r'SettingsPageItem::SectionHeader\s*\(', rust.masked):
        begin = rust.masked.index('(', match.start())
        title = literal(rust.text[begin + 1:rust.pairs[begin]], 'rust')
        source_headers.append({'kind': 'section_header', 'source_line': rust.line(match.start()),
            'title': title, 'v_symbols': mapped_owner(match.start())})
    v_headers = []
    for doc in vdocs:
        for match in re.finditer(r'\bsection\s*\(', doc.masked):
            begin = doc.masked.index('(', match.start())
            value = literal(doc.text[begin + 1:doc.pairs[begin]], 'v')
            if isinstance(value, str):
                owner = containing([f for f in vfunctions if f['doc'] is doc], match.start())
                v_headers.append({'title': value, 'v_symbol': owner['name'] if owner else ''})
    check(Counter(h['title'] for h in source_headers) == Counter(h['title'] for h in v_headers),
        'Section header literal counts differ between Rust and V')
    owners = {tuple(h['v_symbols']) for h in source_headers}
    for owner in sorted(owners):
        expected = [h['title'] for h in source_headers if tuple(h['v_symbols']) == owner]
        actual = [h['title'] for h in v_headers if h['v_symbol'] in owner]
        check(actual == expected, f'Section header order differs for {owner}: {actual} != {expected}')
    items.extend(source_headers)

    closures = []
    for match in re.finditer(r'\|[^|\n]*\|', rust.masked):
        pos = match.start()
        owner_item = containing(rust_records['SettingItem'], pos)
        implementation = []
        role = ''
        if owner_item:
            link = field_links.get(owner_item['source_line'])
            if link:
                _, field, _, vfield = link
                for kind in ['pick', 'write', 'organization_override']:
                    prop = field['properties'].get(kind)
                    if prop and prop['start'] <= pos < prop['end']:
                        role = kind
                        vkey = {'pick': 'pick_fn', 'write': 'write_fn', 'organization_override': 'organization_override'}[kind]
                        implementation = [raw(vfield, vkey) or ('SettingField.' + kind)]
                        break
        if not implementation:
            for kind in ['DynamicItem', 'ActionLink', 'SubPageLink']:
                owner = containing(rust_records[kind], pos)
                if not owner: continue
                translated = indexed[kind].get(owner['source_line'])
                if not translated: break
                if kind == 'DynamicItem':
                    prop = owner['properties']['pick_discriminant']
                    role = 'pick_discriminant' if prop['start'] <= pos < prop['end'] else 'variant_fields'
                    implementation = [raw(translated, 'pick_discriminant') if role == 'pick_discriminant' else translated['v_symbol']]
                elif kind == 'ActionLink': role = 'action'; implementation = [raw(translated, 'handler')]
                else: role = 'subpage'; implementation = [raw(translated, 'items_fn') or 'SubPageLink.render']
                break
        if not implementation:
            role = 'builder_or_helper'
            implementation = mapped_owner(pos)
        check(bool(implementation) and all(name in symbols for name in implementation),
            f'Closure at Rust line {rust.line(pos)} maps to missing V symbols: {implementation}')
        closures.append({'source_line': rust.line(pos), 'parameters': rust.text[match.start():match.end()],
            'role': role, 'v_symbols': implementation})

    for kind in ['SettingItem', 'DynamicItem', 'SubPageLink', 'ActionLink']:
        expected = {r['source_line'] for r in rust_records[kind]}
        extra = set(indexed[kind]) - expected
        check(not extra, f'Extra V {kind} declarations with source IDs {sorted(extra)}')
    output = {
        'source': rust.path,
        'source_commit': '1ee5d079e0c70319134f3579db345be210b808bb',
        'source_sha256': hashlib.sha256(text.encode()).hexdigest(),
        'production_last_line': rust.text.count('\n'),
        'scope': 'Static source inventory and translation wiring; no behavior tests are run.',
        'counts': {'settings': len(rust_records['SettingItem']), 'dynamic_items': len(rust_records['DynamicItem']),
            'subpages': len(rust_records['SubPageLink']), 'actions': len(rust_records['ActionLink']),
            'section_headers': len(source_headers), 'closures': len(closures)},
        'partition_settings': dict(Counter(f.get('partition') for f in partitions.values())),
        'verified': not errors, 'errors': errors, 'notes': notes,
        'items': sorted(items, key=lambda x: x['source_line']), 'closures': closures,
    }
    (repo / 'translations/reports/page_data_items.json').write_text(json.dumps(output, indent=2, ensure_ascii=False) + '\n')
    print(json.dumps({'counts': output['counts'], 'partition_settings': output['partition_settings'],
        'verified': output['verified'], 'error_count': len(errors)}, indent=2))
    for detail in errors: print('ERROR:', detail)
    return 1 if errors else 0


if __name__ == '__main__':
    raise SystemExit(main())
