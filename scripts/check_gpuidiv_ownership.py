#!/usr/bin/env python3
"""Reject ownership errors at their intended fixture paths, then run a positive control."""
from pathlib import Path
import hashlib
import json
import os
import re
import subprocess

root = Path(__file__).resolve().parents[1]
build = root / 'build/gpuidiv/ownership'
build.mkdir(parents=True, exist_ok=True)
compiler = os.environ.get('V_COMPILER', 'v')
flags = ['-ownership', '-gc', 'none', '-cc', 'gcc', '-enable-globals',
         '-nocache', '-no-parallel', '-path', str(root) + '|@vlib|@vmodules']
cases = {'handle_move': r'use of moved value', 'div_move': r'use of moved value',
         'live_borrow': r'cannot move .*borrowed',
         'escape_borrow': r'cannot return.*local storage',
         'cell_escape': r'cannot return.*local storage'}
results = []
for name, diagnostic in cases.items():
    source = root / 'gpuidiv/ownership_fixtures' / (name + '.v.txt')
    private_cell = name == 'cell_escape'
    if private_cell:
        module_dir = build / name
        module_dir.mkdir(parents=True, exist_ok=True)
        for module_source in (root / 'gpuidiv').glob('*.v'):
            if not module_source.name.endswith('_test.v'):
                (module_dir / module_source.name).write_bytes(module_source.read_bytes())
        target = module_dir / (name + '.v')
    else:
        target = build / (name + '.v')
    target.write_bytes(source.read_bytes())
    line = next(i for i, text in enumerate(target.read_text().splitlines(), 1)
                if 'expected ownership error' in text)
    command = [compiler, *flags, '-check']
    command += ['-shared', str(module_dir)] if private_cell else [str(target)]
    run = subprocess.run(command,
                         text=True, capture_output=True, cwd=root)
    output = run.stdout + run.stderr
    (build / (name + '.log')).write_text(output)
    errors = re.findall(r'^.*?:\d+:\d+: error:.*$', output, re.M)
    assert run.returncode != 0 and errors, (name, output)
    assert len(errors) == sum('error:' in entry for entry in output.splitlines()), (name, output)
    for error in errors:
        match = re.match(r'^(.*?):(\d+):(\d+): error: (.*)$', error)
        assert match, (name, output)
        error_path = Path(match.group(1))
        if not error_path.is_absolute():
            error_path = root / error_path
        assert error_path.resolve() == target.resolve(), (name, 'unrelated source error', output)
        assert int(match.group(2)) == line and re.match(diagnostic, match.group(4)), (name, output)
    results.append({'fixture': str(source.relative_to(root)), 'line': line,
                    'diagnostic': diagnostic, 'verified': True,
                    'sha256': hashlib.sha256(source.read_bytes()).hexdigest()})
    print(name + ': rejected at intended source line', flush=True)
source = root / 'gpuidiv/ownership_fixtures/positive.v.txt'
target = build / 'positive.v'
target.write_bytes(source.read_bytes())
binary = build / 'positive'
subprocess.run([compiler, *flags, '-o', str(binary), str(target)], check=True, cwd=root)
run = subprocess.run([str(binary)], text=True, capture_output=True, cwd=root)
runtime_output = run.stdout + run.stderr
assert run.returncode == 0 and not re.search(
    r'double.*free|AddressSanitizer|runtime error:|invalid pointer|corrupt',
    runtime_output, re.I), runtime_output
assert run.stdout.strip() == 'gpuidiv ownership positive control passed', runtime_output
assert not run.stderr.strip(), runtime_output
print(run.stdout, end='')
(root / 'docs/div_ownership_validation.json').write_text(json.dumps({
    'negative_fixtures': results,
    'positive_control': {'compiled': True, 'executed': True,
                         'exit_code': run.returncode, 'output': run.stdout.strip()},
    'flags': flags,
}, indent=2) + '\n')
