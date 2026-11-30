"""Record each production Rust macro invocation against its enclosing V body."""
import json
import re
from source_inventory import mask_rust


def record_macros(root, prefix, raw, last_line, entries, found, expected_count):
    production = ''.join(raw.decode().splitlines(keepends=True)[:last_line])
    masked, _ = mask_rust(production)
    macros = []
    for match in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]', masked):
        line = masked[:match.start()].count('\n') + 1
        enclosing = next((entry for entry in entries
                          if entry['source_line'] <= line <= entry['end_line']), None)
        assert enclosing is not None and enclosing['status'] != 'excluded_test', (line, match[1])
        symbols = enclosing['v_symbols']
        macros.append({'source_line': line, 'rust_name': match[1] + '!', 'status': 'translated',
                       'v_symbols': symbols, 'v_files': sorted({found[symbol] for symbol in symbols})})
    assert len(macros) == expected_count
    path = root / 'docs' / f'{prefix}_translation_map.json'
    mapping = json.loads(path.read_text())
    if mapping.get('macros') and any('source_line' not in item for item in mapping['macros']):
        mapping['macro_lowering_notes'] = mapping['macros']
    mapping['macros'] = macros
    path.write_text(json.dumps(mapping, indent=2, ensure_ascii=False) + '\n')
    path = root / 'docs' / f'{prefix}_upstream.json'
    provenance = json.loads(path.read_text())
    provenance['production_macros'] = expected_count
    path.write_text(json.dumps(provenance, indent=2, ensure_ascii=False) + '\n')
