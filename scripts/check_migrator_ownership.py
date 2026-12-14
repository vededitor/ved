#!/usr/bin/env python3
"""Verify public migrator ownership APIs and exact expected error locations."""
from repository_layout import repo_path, validation_output
from pathlib import Path
import json
import os
import re
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / 'build' / 'migrator'
COMPILER = os.environ.get('V_COMPILER', 'v')
PRELUDE = '''module main
import modules.settings.migrator as m
fn release(_ m.NativeKind, _ u64) {}
fn take_handle(owner m.NativeHandle) { println(owner.id) }
fn take_result(result m.MigrationResult) { println(result.changed) }
fn take_text(text string) { println(text) }
fn take_plan(plan m.PreparedPlan) { println(plan.values.len) }
fn take_engine(engine m.Migrator) { println(m.cached_query_count(&engine)) }
'''
CASES = {
    'positive': ('''fn main() {
    text := 'abc'.to_owned()
    batch := m.EditBatch{values: [m.Edit{range: m.ByteRange{0, 1}, replacement: 'A'}]}
    host := m.Host{}
    result := m.apply_tree_edits(&text, batch.clone(), &host) or { panic(err) }
    println(batch.values[0].replacement)
    println(text)
    println(result.text)
    owner := m.new_native_handle(1, .query, release)
    other := owner.clone()
    take_handle(other)
    println(m.strong_count(&owner))
    empty := ''.to_owned()
    plan := m.PreparedPlan{}
    _ = m.run_migrations(&empty, &plan, &host) or { panic(err) }
    take_plan(plan)
}
''', None),
    'moved_edit_batch': ('''fn main() {
    text := 'abc'.to_owned()
    batch := m.EditBatch{values: [m.Edit{range: m.ByteRange{0, 1}, replacement: 'A'}]}
    host := m.Host{}
    _ = m.apply_tree_edits(&text, batch, &host) or { panic(err) }
    println(batch.values[0].replacement) // INVALID_OWNER_USE
}
''', r'use of moved value'),
    'moved_native_query_owner': ('''fn main() {
    owner := m.new_native_handle(1, .query, release)
    take_handle(owner)
    println(m.strong_count(&owner)) // INVALID_OWNER_USE
}
''', r'use of moved value'),
    'moved_migration_result': ('''fn main() {
    text := 'abc'.to_owned()
    batch := m.EditBatch{values: [m.Edit{range: m.ByteRange{0, 1}, replacement: 'A'}]}
    host := m.Host{}
    result := m.apply_tree_edits(&text, batch, &host) or { panic(err) }
    take_result(result)
    println(result.text) // INVALID_OWNER_USE
}
''', r'use of moved value'),
    'move_borrowed_migration_input': ('''fn main() {
    text := 'abc'.to_owned()
    read := &text
    take_text(text) // INVALID_OWNER_USE
    host := m.Host{}
    _ = m.apply_tree_edits(read, m.EditBatch{}, &host) or { panic(err) }
}
''', r'borrowed|borrow'),
    'move_borrowed_prepared_plan': ('''fn main() {
    plan := m.PreparedPlan{}
    read := &plan
    take_plan(plan) // INVALID_OWNER_USE
    text := ''.to_owned()
    host := m.Host{}
    _ = m.run_migrations(&text, read, &host) or { panic(err) }
}
''', r'borrowed|borrow'),
    'moved_migrator_cache': ('''fn main() {
    engine := m.new_migrator(m.Host{})
    take_engine(engine)
    println(m.cached_query_count(&engine)) // INVALID_OWNER_USE
}
''', r'use of moved value'),
}

def run():
    BUILD.mkdir(parents=True, exist_ok=True)
    results = []
    with tempfile.TemporaryDirectory(prefix='ownership_', dir=BUILD) as temporary:
        for name, (body, diagnostic) in CASES.items():
            source = Path(temporary) / (name + '.v')
            text = PRELUDE + body
            source.write_text(text)
            expected = [i for i, line in enumerate(text.splitlines(), 1) if '// INVALID_OWNER_USE' in line]
            command = [COMPILER, '-ownership', '-enable-globals', '-nocache', '-no-parallel', '-no-skip-unused', '-check', '-path', f'{ROOT}|@vlib|@vmodules', str(source)]
            completed = subprocess.run(command, cwd=ROOT, capture_output=True, text=True)
            output = completed.stdout + completed.stderr
            errors = []
            for line in output.splitlines():
                match = re.match(r'(.+\.v):(\d+):(\d+): error: (.+)$', line)
                if match:
                    path = Path(match[1])
                    path = path.resolve() if path.is_absolute() else (repo_path(ROOT, path)).resolve()
                    errors.append({'file': str(path), 'line': int(match[2]), 'column': int(match[3]), 'message': match[4]})
            passed = completed.returncode == 0 if diagnostic is None else completed.returncode != 0 and bool(errors) and all(e['file'] == str(source.resolve()) and e['line'] in expected and re.search(diagnostic, e['message']) for e in errors)
            results.append({'case': name, 'passed': bool(passed), 'exit_code': completed.returncode, 'expected_lines': expected, 'expected_diagnostic': diagnostic, 'diagnostics': errors, 'diagnostic': output.strip()})
            if not passed:
                print(output)
                raise SystemExit(f'migrator ownership gate failed: {name}')
    (validation_output(ROOT, 'migrator_ownership_validation.json')).write_text(json.dumps({'compiler': COMPILER, 'flags': ['-ownership', '-enable-globals', '-nocache', '-no-parallel', '-no-skip-unused', '-check'], 'all_passed': True, 'cases': results}, indent=2) + '\n')
    print('migrator: positive control and six public ownership rejection cases passed')

if __name__ == '__main__':
    run()
