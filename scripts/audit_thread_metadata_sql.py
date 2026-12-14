#!/usr/bin/env python3
"""Compare rank 54 SQL with the pinned Rust source, independently of its recorder.

Usage: python3 scripts/audit_thread_metadata_sql.py /path/to/pinned/zed
The module's test runner separately executes its migrations with SQLite.
"""
import ast
from collections import Counter
import hashlib
import json
from pathlib import Path
import re
import sys

from source_inventory import mask_rust


ROOT = Path(__file__).resolve().parents[1]
SOURCE = 'crates/agent_ui/src/thread_metadata_store.rs'
SOURCE_SHA256 = '19ea4e998d67d81c4f56ed5655146207ce61d366aa27817b294bca98300bd86b'
V_STRING = r"'(?:\\.|[^'\\])*'"


def source_migrations(production):
    # SQL macros contain nested parentheses, including REFERENCES ... (id).
    # Balance the original token delimiters instead of matching the first `),`.
    masked, _ = mask_rust(production)
    result = []
    for match in re.finditer(r'\bsql!\s*\(', masked):
        start = match.end()
        depth = 1
        end = start
        while depth and end < len(masked):
            depth += (masked[end] == '(') - (masked[end] == ')')
            end += 1
        assert depth == 0, 'unterminated sql! invocation'
        result.append(production[start:end - 1].strip())
    return result


def source_queries(production):
    result = []
    for match in re.finditer(r'"(?:\\.|[^"\\])*"', production, re.S):
        # Rust's escaped newline consumes the following indentation.
        literal = re.sub(r'\\\r?\n\s*', '', match[0])
        if not re.match(r'"(?:SELECT|INSERT|DELETE|UPDATE|CREATE|ALTER)\b', literal):
            continue
        result.append(json.loads(literal))
    return result


def audit_sql(source_root):
    source = source_root / SOURCE
    assert hashlib.sha256(source.read_bytes()).hexdigest() == SOURCE_SHA256
    production = ''.join(source.read_text().splitlines(keepends=True)[:1865])
    expected_migrations = source_migrations(production)
    schema = (ROOT / 'modules/agent/threadmetadatastore/schema.v').read_text()
    migration_block = schema.split('pub fn schema_migrations()', 1)[1].split('\n}', 1)[0]
    actual_migrations = [ast.literal_eval(item[0])
                         for item in re.finditer(V_STRING, migration_block, re.S)]
    assert len(expected_migrations) == len(actual_migrations) == 12
    for index, (expected, actual) in enumerate(zip(expected_migrations, actual_migrations), 1):
        assert actual == expected, f'rank 54 SQL migration {index} differs from the complete source body'

    expected_queries = source_queries(production)
    query_constants = re.findall(r'^pub const (\w+_query)\s*=\s*(' + V_STRING + ')', schema, re.M)
    actual_queries = [ast.literal_eval(literal) for _, literal in query_constants]
    normalize = lambda query: ' '.join(query.split())
    expected = Counter(map(normalize, expected_queries))
    actual = Counter(map(normalize, actual_queries))
    assert len(expected_queries) == len(actual_queries) == 13
    assert actual == expected, (
        f'rank 54 runtime SQL differs: missing={list((expected - actual).elements())}, '
        f'extra={list((actual - expected).elements())}')
    print('threadmetadatastore: all 12 complete SQL migration bodies and 13 runtime queries match the pinned source')
    return {'schema_migrations': 12, 'runtime_queries': 13}


if __name__ == '__main__':
    if len(sys.argv) != 2:
        raise SystemExit(__doc__)
    audit_sql(Path(sys.argv[1]).resolve())
