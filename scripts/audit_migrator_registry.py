#!/usr/bin/env python3
"""Independently compare V migration registries and query definitions with Rust."""
from pathlib import Path
import hashlib
import re
import sys

from source_inventory import inventory

ROOT = Path(__file__).resolve().parents[1]
SOURCE = 'crates/migrator/src/migrator.rs'
SHA256 = '39ae79bca2fadc6120ce552447743721d3975e7d529106e1f3aa9f94c1aa3613'


def v_function(source, name):
    match = re.search(r'^pub fn ' + re.escape(name) + r'\([^)]*\)[^{]*\{(.*?)^\}',
                      source, re.M | re.S)
    assert match, f'missing V registry function {name}'
    return match[1]


def v_field(literal, name):
    match = re.search(r'\b' + re.escape(name) + r"\s*:\s*'([^']*)'", literal)
    assert match, f'missing literal field {name}'
    return match[1]


def rust_stages(body):
    pattern = re.compile(
        r'MigrationType::(TreeSitter|Json)\s*\(\s*migrations::(\w+)::(\w+)'
        r'(?:\s*,\s*&(\w+))?\s*,?\s*\)', re.S)
    matches = list(pattern.finditer(body))
    assert len(matches) == body.count('MigrationType::'), 'unparsed Rust migration constructor'
    result = []
    for match in matches:
        kind, module, member, query = match.groups()
        assert bool(query) == (kind == 'TreeSitter')
        result.append(('tree_sitter' if kind == 'TreeSitter' else 'json',
                       module, member, query or ''))
    return result


def v_stages(body):
    result = []
    literals = re.findall(r'MigrationType\s*\{([^{}]*)\}', body, re.S)
    assert len(literals) == len(re.findall(r'\bMigrationType\s*\{', body))
    for literal in literals:
        kind = re.search(r'\bkind\s*:\s*\.(\w+)', literal)
        assert kind, 'migration descriptor lacks explicit kind'
        result.append((kind[1], v_field(literal, 'module_name'),
                       v_field(literal, 'member_name'), v_field(literal, 'query_name')))
    return result


def audit_registry(source_root):
    path = source_root / SOURCE
    raw = path.read_bytes()
    assert hashlib.sha256(raw).hexdigest() == SHA256, 'expected pinned migrator source'
    source = raw.decode()
    lines = source.splitlines(keepends=True)
    functions = inventory(path, include_production_suffix=True, include_const_fns=True,
                          classify_nested_test_cfg=True)['functions']
    catalog = (ROOT / 'modules/settings/migrator/catalog.v').read_text()
    registries = {}
    for name, count in [('keymap', 7), ('settings', 39)]:
        function = next(f for f in functions if f['rust_name'] == 'migrate_' + name)
        body = ''.join(lines[function['source_line'] - 1:function['end_line']])
        expected = rust_stages(body)
        actual = v_stages(v_function(catalog, name + '_migrations'))
        assert len(expected) == count
        assert expected == actual, f'{name}: V migration order or callback/query identity differs from Rust'
        registries[name] = expected

    production = ''.join(lines[:390])
    expected_queries = re.findall(
        r'define_query!\s*\(\s*([A-Z0-9_]+)\s*,\s*migrations::(\w+)::(\w+)\s*,?\s*\)',
        production, re.S)
    actual_queries = [
        (v_field(literal, 'name'), v_field(literal, 'module_name'),
         v_field(literal, 'member_name'))
        for literal in re.findall(r'QueryDefinition\s*\{([^{}]*)\}',
                                  v_function(catalog, 'query_definitions'), re.S)
    ]
    assert len(expected_queries) == 26 and len(set(expected_queries)) == 26
    assert expected_queries == actual_queries, 'lazy-query definitions differ from Rust'
    referenced = {(query, module, member) for stages in registries.values()
                  for kind, module, member, query in stages if kind == 'tree_sitter'}
    assert referenced == set(actual_queries), 'query references and definitions disagree'
    print('migrator registry: exact 7 keymap stages, 39 settings stages and 26 lazy-query definitions passed')


if __name__ == '__main__':
    if len(sys.argv) != 2:
        raise SystemExit('usage: audit_migrator_registry.py /path/to/pinned/zed')
    audit_registry(Path(sys.argv[1]).resolve())
