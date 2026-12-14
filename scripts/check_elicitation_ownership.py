#!/usr/bin/env python3
"""Require ownership misuse to fail at its intended source line."""
from repository_layout import validation_output
from pathlib import Path
import hashlib
import json
import os
import re
import subprocess
ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / 'build/elicitation/ownership'
BUILD.mkdir(parents=True, exist_ok=True)
compiler = os.environ.get('V_COMPILER', 'v')
flags = ['-ownership', '-W', '-gc', 'none', '-cc', 'gcc', '-no-parallel', '-nocache',
         '-path', str(ROOT) + '|@vlib|@vmodules']
expected = {'moved_request': 'use of moved value', 'moved_card': 'use of moved value',
            'moved_submission': 'use of moved value', 'borrowed_request': 'cannot move .*borrowed',
            'moved_preview_status': 'use of moved value'}
results = []
for name, diagnostic in expected.items():
    source = ROOT / 'modules/agent/elicitation/ownership_fixtures' / (name + '.v.txt')
    target = BUILD / (name + '.v')
    target.write_bytes(source.read_bytes())
    line = next(i for i, text in enumerate(target.read_text().splitlines(), 1) if 'expected ownership error' in text)
    run = subprocess.run([compiler, *flags, '-check', str(target)], cwd=ROOT, capture_output=True, text=True)
    output = run.stdout + run.stderr
    (BUILD / (name + '.log')).write_text(output)
    errors = re.findall(r'^.*?:\d+:\d+: error:.*$', output, re.M)
    assert run.returncode != 0 and errors, (name, 'misuse accepted', output)
    assert all(re.search(':' + str(line) + r':\d+: error: ' + diagnostic, error) for error in errors), (name, output)
    results.append({'fixture': str(source.relative_to(ROOT)), 'expected_line': line,
                    'expected_diagnostic': diagnostic, 'rejected': True,
                    'source_sha256': hashlib.sha256(source.read_bytes()).hexdigest()})
    print(name + ': correctly rejected', flush=True)
source = ROOT / 'modules/agent/elicitation/ownership_fixtures/positive.v.txt'
target = BUILD / 'positive.v'; target.write_bytes(source.read_bytes()); binary = BUILD / 'positive'
run = subprocess.run([compiler, *flags, '-o', str(binary), str(target)], cwd=ROOT, capture_output=True, text=True)
(BUILD / 'positive_build.log').write_text(run.stdout + run.stderr)
assert run.returncode == 0, run.stdout + run.stderr
run = subprocess.run([str(binary)], cwd=ROOT, capture_output=True, text=True)
(BUILD / 'positive.log').write_text(run.stdout + run.stderr)
assert run.returncode == 0, run.stdout + run.stderr
(validation_output(ROOT, 'elicitation_ownership_validation.json')).write_text(json.dumps({'flags': flags, 'negative_fixtures': results,
    'positive_control': {'compiled': True, 'executed': True, 'output': run.stdout.strip()}}, indent=2) + '\n')
print(run.stdout, end='')
