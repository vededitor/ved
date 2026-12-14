#!/usr/bin/env python3
"""Prove move/borrow rejection at its intended line, then build/run a positive control."""
from repository_layout import validation_output
from pathlib import Path
import hashlib
import json
import os
import re
import shutil
import subprocess

ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / 'build/hyperlinks/ownership'
BUILD.mkdir(parents=True, exist_ok=True)
compiler = os.environ.get('V_COMPILER', 'v')
flags = ['-ownership', '-gc', 'none', '-cc', 'gcc', '-cflags', '-pipe', '-enable-globals', '-nocache', '-no-parallel', '-path', str(ROOT) + '|@vlib|@vmodules']
cases = {'match_move': 'use of moved value', 'term_move': 'use of moved value',
         'searches_move': 'use of moved value', 'live_borrow': r'cannot move .*borrowed',
         'reassign_borrow': r'cannot assign .*borrowed'}
records = []
for name, diagnostic in cases.items():
    source = ROOT / 'modules/terminal/hyperlinks/ownership_fixtures' / (name + '.v.txt')
    target = BUILD / (name + '.v')
    target.write_bytes(source.read_bytes())
    line = next(i for i, text in enumerate(target.read_text().splitlines(), 1) if 'expected ownership error' in text)
    run = subprocess.run([compiler, *flags, '-check', str(target)], cwd=ROOT, capture_output=True, text=True)
    output = run.stdout + run.stderr
    (BUILD / (name + '.log')).write_text(output)
    errors = re.findall(r'^.*?:\d+:\d+: error:.*$', output, re.M)
    expected = re.compile(r'(?:' + re.escape(str(target)) + '|' + re.escape(str(target.relative_to(ROOT))) + r'):' + str(line) + r':\d+: error: ' + diagnostic)
    assert run.returncode != 0 and errors and all(expected.search(error) for error in errors), (name, output)
    records.append({'fixture': str(source.relative_to(ROOT)), 'line': line, 'expected': diagnostic,
                    'verified': True, 'exit_code': run.returncode, 'source_sha256': hashlib.sha256(source.read_bytes()).hexdigest()})
    print(name + ': rejected at intended line ' + str(line), flush=True)
source = ROOT / 'modules/terminal/hyperlinks/ownership_fixtures/positive.v.txt'
target = BUILD / 'positive.v'
target.write_bytes(source.read_bytes())
binary = BUILD / 'positive'
run = subprocess.run([compiler, *flags, '-o', str(binary), str(target)], cwd=ROOT, capture_output=True, text=True)
(BUILD / 'positive_build.log').write_text(run.stdout + run.stderr)
assert run.returncode == 0, run.stdout + run.stderr
run = subprocess.run([str(binary)], capture_output=True, text=True)
output = run.stdout + run.stderr
(BUILD / 'positive.log').write_text(output)
assert run.returncode == 0 and not re.search(r'double .*free|AddressSanitizer|runtime error:', output), output
compiler_path = Path(shutil.which(compiler) or compiler).absolute()
revision = subprocess.run(['git', '-C', str(compiler_path.parent), 'rev-parse', 'HEAD'], capture_output=True, text=True)
report = {'compiler_source_commit': revision.stdout.strip() if revision.returncode == 0 else None,
          'compiler_binary_sha256': hashlib.sha256(compiler_path.read_bytes()).hexdigest(),
          'flags': flags, 'negative_fixtures': records,
          'positive_control': {'compiled': True, 'executed': True, 'exit_code': run.returncode, 'output': output.strip(),
                               'binary_sha256': hashlib.sha256(binary.read_bytes()).hexdigest(),
                               'log_sha256': hashlib.sha256(output.encode()).hexdigest()}}
(validation_output(ROOT, 'hyperlinks_ownership_validation.json')).write_text(json.dumps(report, indent=2) + '\n')
print(output, end='')
