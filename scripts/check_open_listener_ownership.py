#!/usr/bin/env python3
"""Reject ownership misuse at its intended line, then run a positive control."""
from repository_layout import validation_output
from pathlib import Path
import hashlib
import json
import os
import re
import shutil
import subprocess

root = Path(__file__).resolve().parents[1]
build = root / 'build/open_listener/ownership'
build.mkdir(parents=True, exist_ok=True)
compiler = os.environ.get('V_COMPILER', 'v')
flags = ['-ownership', '-gc', 'none', '-cc', 'gcc', '-cflags', '-pipe', '-enable-globals', '-nocache', '-no-parallel', '-path', str(root) + '|@vlib|@vmodules']
cases = {'request_move': 'use of moved value', 'raw_move': 'use of moved value',
         'receiver_move': 'use of moved value', 'live_borrow': 'cannot move .*borrowed',
         'receiver_alias': '.*borrow'}
results = []
for name, diagnostic in cases.items():
    source = root / 'modules/application/openlistener/ownership_fixtures' / (name + '.v.txt')
    target = build / (name + '.v')
    target.write_bytes(source.read_bytes())
    line = next(i for i, text in enumerate(target.read_text().splitlines(), 1) if 'expected ownership error' in text)
    run = subprocess.run([compiler, *flags, '-check', str(target)], text=True, capture_output=True)
    output = run.stdout + run.stderr
    (build / (name + '.log')).write_text(output)
    errors = re.findall(r'^.*?:\d+:\d+: error:.*$', output, re.M)
    assert run.returncode != 0 and errors, (name, output)
    assert all(re.search(':' + str(line) + r':\d+: error: ' + diagnostic, error) for error in errors), (name, output)
    results.append({'fixture': str(source.relative_to(root)), 'line': line, 'diagnostic': diagnostic, 'verified': True,
                    'source_sha256': hashlib.sha256(source.read_bytes()).hexdigest(),
                    'diagnostic_sha256': hashlib.sha256(output.encode()).hexdigest()})
    print(name + ': rejected at intended source line', flush=True)
source = root / 'modules/application/openlistener/ownership_fixtures/positive.v.txt'
target = build / 'positive.v'
target.write_bytes(source.read_bytes())
binary = build / 'positive'
subprocess.run([compiler, *flags, '-o', str(binary), str(target)], check=True)
run = subprocess.run([str(binary)], text=True, capture_output=True)
output = run.stdout + run.stderr
assert run.returncode == 0 and not re.search(r'double .*free|AddressSanitizer|runtime error:', output), output
print(output, end='')
compiler_path = Path(shutil.which(compiler) or compiler)
compiler_sha = hashlib.sha256(compiler_path.read_bytes()).hexdigest() if compiler_path.is_file() else None
(validation_output(root, 'open_listener_ownership_validation.json')).write_text(json.dumps({'negative_fixtures': results,
    'positive_control': {'compiled': True, 'executed': True, 'exit_code': run.returncode, 'output': output.strip(),
                        'source_sha256': hashlib.sha256(source.read_bytes()).hexdigest(),
                        'binary_sha256': hashlib.sha256(binary.read_bytes()).hexdigest()},
    'compiler_sha256': compiler_sha, 'flags': flags}, indent=2) + '\n')
