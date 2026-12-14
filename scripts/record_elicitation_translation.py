#!/usr/bin/env python3
"""Record rank 105, including its production section after the inline tests."""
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
SOURCE = 'crates/agent_ui/src/conversation_view/elicitation.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
BLOB = 'c28f68e8bcf499fc6c93cde3268af012aa823c5b'
MAP = {
    52: ['new_form'], 56: ['with_v1_string_patterns'],
    156: ['ElicitationFormState.snapshot'], 185: ['ElicitationFormState.begin_submission'],
    193: ['ElicitationFormState.validation_matches_current_values', 'ElicitationFormSubmission.equals'],
    214: ['ElicitationFormState.set_errors'], 219: ['ElicitationFormState.set_field_error'],
    227: ['ElicitationFormState.set_boolean'], 234: ['ElicitationFormState.set_single_select'],
    243: ['ElicitationFormState.set_multi_select'], 256: ['ElicitationFormSubmission.validate', 'validate_field', 'validate_numeric_field', 'trim_unicode'],
    1400: ['component_scope'], 1404: ['component_description'], 1408: ['component_preview'],
    1470: ['render_form_preview', 'render_pending_form_preview'], 1496: ['preview_url'],
    1500: ['render_url_preview'], 1518: ['render_preview_card'], 1548: ['pending_status'],
    1553: ['preview_request_scope'], 1557: ['preview_form_schema'],
    1607: ['single_select_options'], 1632: ['single_select_default_value'],
    1647: ['multi_select_default_value'], 1661: ['multi_select_options'],
    1685: ['validate_number_value'], 1710: ['validate_integer_value'],
    1732: ['validate_string_value'], 1755: ['validate_single_select_value'],
    1774: ['validate_string_pattern_and_format'], 1849: ['string_format_json_name'],
    1859: ['string_format_label'], 1869: ['property_title'], 1881: ['property_description'],
    1912: ['new_handlers'], 1934: ['noop_handlers'], 1948: ['should_render_elicitation'],
    1967: ['url_host_presentation'], 1978: ['display_url_segments'],
    2005: ['is_url_display_segment_boundary'], 2018: ['new_card'],
    2034: ['ElicitationCard.render', 'render_card'], 2118: ['render_form'],
    2153: ['render_field'], 2333: ['render_single_select'],
    2380: ['render_url_elicitation'], 2425: ['render_url_summary'], 2448: ['render_actions', 'Binding.invoke'],
}
OWNERSHIP = ('V -ownership: immutable inputs use & borrows, mutation uses mut, returned content and UI trees own storage. '
    'Form snapshots clone text and selections and retain the immutable v1 pattern map through sync.arc.Arc. '
    'Native editor entities and callbacks retain real Arc owners. Explicit Drop owners release native editor handles '
    'and destroy owned interface payloads. ElicitationCard owns independent request/form snapshots because this compiler '
    'does not enforce loans stored inside returned aggregates; editor identities are retained through Arc, so interior text edits remain visible. Rendered elements capture cloned identifiers, editor owners and handler owners, never Window/App references. '
    'Consuming render and handler-event dispatch forward their owners to free functions so the unmodified compiler emits cleanup. '
    'PreviewStatus retains a unique disconnected oneshot sender: the source immediately drops its receiver. '
    'Numeric and preview helpers keep promoted owners in function scope to avoid duplicate branch cleanup. '
    'GPUI, ACP schema/status, jsonschema/fancy-regex and URL/confusable operations have typed adapter contracts.')

def write(suffix, value):
    (repo_path(ROOT, Path("docs") / (f'elicitation_{suffix}.json'))).write_text(json.dumps(value, indent=2, ensure_ascii=False) + '\n')

def record(path):
    raw = path.read_bytes()
    assert hashlib.sha1(b'blob ' + str(len(raw)).encode() + b'\0' + raw).hexdigest() == BLOB
    inv = inventory(path, True, True, True, True)
    inv['file'] = SOURCE
    production = [f for f in inv['functions'] if not f['test_only']]
    assert len(production) == 48 and len(inv['comments']) == 4
    write('source_inventory', inv)
    declared = declarations('elicitation')
    def targets(symbols):
        assert all(symbol in declared for symbol in symbols), symbols
        return {'v_symbols': symbols, 'v_files': sorted({declared[s] for s in symbols})}
    def owner(line):
        return next(f for f in production if f['source_line'] <= line <= f['end_line'])
    functions = []
    for function in inv['functions']:
        entry = {key: function[key] for key in ('source_line', 'end_line', 'rust_owner', 'rust_name')}
        if function['test_only']:
            entry.update(status='excluded_test', v_symbols=[], v_files=[])
        else:
            entry.update(status='translated', **targets(MAP[function['source_line']]))
        functions.append(entry)
    text = raw.decode()
    lines = text.splitlines(keepends=True)
    included = set()
    for section in inv['production_sections']:
        included.update(range(section['start_line'], section['end_line'] + 1))
    for function in inv['functions']:
        if function['test_only']:
            included.difference_update(range(function['source_line'], function['end_line'] + 1))
    production_text = ''.join(line if number in included else '\n' for number, line in enumerate(lines, 1))
    masked, _ = mask_rust(production_text)
    line_at = lambda offset: masked[:offset].count('\n') + 1
    macros = []
    for match in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]', masked):
        line = line_at(match.start())
        macros.append({'source_line': line, 'rust_name': match[1] + '!', 'status': 'translated', **targets(MAP[owner(line)['source_line']])})
    closures = [{'source_line': line, 'source_parameters': production_text[start:end], 'status': 'translated',
                 'ownership': OWNERSHIP, **targets(MAP[owner(line)['source_line']])}
                for line, start, end in closure_sites(masked)]
    derives = []
    for match in re.finditer(r'#\[derive\([^]]*\)\]', masked):
        line = line_at(match.start())
        symbols = ['single_select_options'] if line < 30 else ['ElicitationFormSubmission.equals'] if line < 100 else ['component_preview'] if line < 1500 else ['ElicitationCardHandlers.clone'] if line < 1950 else ['url_host_presentation']
        derives.append({'source_line': line, 'status': 'translated', 'adaptation': 'Owning value clones use IClone/explicit clone; state equality compares all field variants and pattern values; component registration is an explicit catalogue entry and URL presentation is an owned data result.', **targets(symbols)})
    write('translation_map', {'source': SOURCE, 'commit': COMMIT, 'module': 'elicitation', 'functions': functions,
          'macros': macros, 'closures': closures, 'derives': derives, 'async_blocks': [],
          'ownership_adaptations': {'mode': 'Unmodified V -ownership', 'contracts': OWNERSHIP}})
    adapted = {
        66: ('elicitation/form.v', 'with_v1_string_patterns', 'The store rejects required properties that cannot be rendered.'),
        67: ('elicitation/form.v', 'with_v1_string_patterns', 'remaining unsupported properties are optional and omitted from the form.'),
        1647: ('elicitation/validation.v', 'multi_select_default_value', 'A default with an unknown value or the wrong number of selections does not'),
        1648: ('elicitation/validation.v', 'multi_select_default_value', 'match its schema and is ignored.'),
    }
    ledger = ['// SPDX-License-Identifier: GPL-3.0-or-later', '// Original production comments, indexed against the pinned Rust source.', 'module elicitation', '']
    comments = []
    for index, comment in enumerate(inv['comments'], 1):
        line = comment['line']; marker = f'elicitation.rs:L{line}:C{index:03d}'
        ledger += ['// ' + marker] + ['// ' + part for part in comment['text'].splitlines()] + ['']
        filename, symbol, translated = adapted[line]
        assert translated in (repo_path(ROOT, filename)).read_text()
        comments.append({'source_line': line, 'text': comment['text'], 'marker': marker,
                         'v_file': 'elicitation/source_comments.v', 'translated_v_file': filename,
                         'translated_comment': translated, 'implementation_symbols': [symbol]})
    (ROOT / 'modules/agent/elicitation/source_comments.v').write_text('\n'.join(ledger))
    write('comment_preservation', {'source': SOURCE, 'comments': comments})
    write('upstream', {'rank': 105, 'repository': 'https://github.com/zed-industries/zed', 'commit': COMMIT,
          'path': SOURCE, 'url': f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}',
          'git_blob': BLOB, 'sha256': hashlib.sha256(raw).hexdigest(), 'bytes': len(raw), 'lines': raw.count(b'\n'),
          'production_bytes': inv['production_bytes'], 'production_sections': inv['production_sections'],
          'production_functions': 48, 'interface_declarations': 0, 'production_comments': 4,
          'production_macros': len(macros), 'closures': len(closures), 'derives': len(derives), 'separate_async_blocks': 0,
          'excluded_test_helpers': 1, 'excluded_inline_test_modules': inv['excluded_inline_test_modules'],
          'license': 'GPL-3.0-or-later', 'license_source': 'crates/agent_ui/Cargo.toml',
          'license_source_blob': 'e6be8b373d8a3726dc69dcedf5e25be545cc9911'})
    assert check('elicitation', 'elicitation_translation_map.json', 'elicitation_source_inventory.json', 48)
    print(f'Rank 105: 48 bodies, 4 comments, {len(macros)} macros, {len(closures)} closures, {len(derives)} derives')

if __name__ == '__main__':
    record(Path(sys.argv[1]))
