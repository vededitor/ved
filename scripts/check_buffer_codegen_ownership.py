#!/usr/bin/env python3
"""Compile real rank-100 ownership/borrow misuse and a positive runtime control."""
from repository_layout import validation_output
from pathlib import Path
import hashlib
import json
import os
import re
import subprocess

ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / 'build/buffer_codegen/ownership'
BUILD.mkdir(parents=True, exist_ok=True)
compiler = os.environ.get('V_COMPILER', 'v')
flags = ['-ownership', '-gc', 'none', '-cc', 'gcc', '-enable-globals', '-nocache', '-no-parallel',
         '-no-skip-unused', '-path', str(ROOT)+'|@vlib|@vmodules']
expected = {
    'host_move': 'use of moved value', 'resource_move': 'use of moved value',
    'alternative_move': 'use of moved value', 'request_move': 'use of moved value',
    'snapshot_move': 'use of moved value', 'live_borrow': 'cannot move .*borrowed',
    'reassign_borrow': 'cannot assign to .*borrowed',
}
results = []
for name, diagnostic in expected.items():
    source = ROOT / 'modules/agent/buffercodegen/ownership_fixtures' / (name+'.v.txt')
    target = BUILD / (name+'.v')
    target.write_bytes(source.read_bytes())
    line = next(i for i, value in enumerate(target.read_text().splitlines(), 1) if 'expected ownership error' in value)
    run = subprocess.run([compiler, *flags, '-check', str(target)], cwd=ROOT, capture_output=True, text=True)
    output = run.stdout + run.stderr
    (BUILD / (name+'.log')).write_text(output)
    errors = re.findall(r'^.*?:\d+:\d+: error:.*$', output, re.M)
    assert run.returncode != 0 and errors, (name, 'misuse was accepted', output)
    assert all(re.search(':'+str(line)+r':\d+: error: '+diagnostic, item) for item in errors), (name, output)
    results.append({'fixture': str(source.relative_to(ROOT)), 'expected_line': line,
                    'expected_diagnostic': diagnostic, 'rejected': True,
                    'source_sha256': hashlib.sha256(source.read_bytes()).hexdigest()})
    print(name+': correctly rejected')
source = ROOT / 'modules/agent/buffercodegen/ownership_fixtures/positive.v.txt'
target = BUILD / 'positive.v'
target.write_bytes(source.read_bytes())
binary = BUILD / 'positive'
run = subprocess.run([compiler, *flags, '-o', str(binary), str(target)], cwd=ROOT, capture_output=True, text=True)
(BUILD / 'positive_build.log').write_text(run.stdout + run.stderr)
assert run.returncode == 0, run.stdout + run.stderr
run = subprocess.run([str(binary)], cwd=ROOT, capture_output=True, text=True)
output = run.stdout + run.stderr
(BUILD / 'positive.log').write_text(output)
assert run.returncode == 0 and not re.search(r'double .*free|AddressSanitizer|runtime error:', output), output
(validation_output(ROOT, 'buffer_codegen_ownership_validation.json')).write_text(json.dumps({
    'flags': flags, 'negative_fixtures': results,
    'positive_control': {'compiled': True, 'executed': True, 'exit_code': run.returncode, 'output': output.strip()},
}, indent=2)+'\n')
print(output, end='')
