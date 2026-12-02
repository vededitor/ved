#!/usr/bin/env python3
"""Check intended ownership failures and a successful shared-ownership control."""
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
         'live_borrow': r'cannot move .*borrowed', 'escape_borrow': r'cannot return.*local storage'}
results = []
for name, diagnostic in cases.items():
    source = root / 'gpuidiv/ownership_fixtures' / (name + '.v.txt')
    target = build / (name + '.v')
    target.write_bytes(source.read_bytes())
    line = next(i for i, text in enumerate(target.read_text().splitlines(), 1)
                if 'expected ownership error' in text)
    run = subprocess.run([compiler, *flags, '-check', str(target)], text=True, capture_output=True)
    output = run.stdout + run.stderr
    (build / (name + '.log')).write_text(output)
    errors = re.findall(r'^.*?:\d+:\d+: error:.*$', output, re.M)
    assert run.returncode != 0 and errors, (name, output)
    assert all(re.search(':' + str(line) + r':\d+: error: ' + diagnostic, error)
               for error in errors), (name, output)
    results.append({'fixture': str(source.relative_to(root)), 'line': line,
                    'diagnostic': diagnostic, 'verified': True,
                    'sha256': hashlib.sha256(source.read_bytes()).hexdigest()})
    print(name + ': rejected at intended source line', flush=True)
source = root / 'gpuidiv/ownership_fixtures/positive.v.txt'
target = build / 'positive.v'
target.write_bytes(source.read_bytes())
binary = build / 'positive'
subprocess.run([compiler, *flags, '-o', str(binary), str(target)], check=True)
run = subprocess.run([str(binary)], text=True, capture_output=True)
assert run.returncode == 0, run.stdout + run.stderr
print(run.stdout, end='')
(root / 'docs/div_ownership_validation.json').write_text(json.dumps({
    'negative_fixtures': results, 'positive_control': {'compiled': True, 'executed': True,
    'exit_code': run.returncode, 'output': run.stdout.strip()}, 'flags': flags}, indent=2) + '\n')
