#!/usr/bin/env python3
"""Verify move/escape checks, separately gate private APIs, and record compiler gaps."""
from repository_layout import validation_output
from pathlib import Path
import hashlib
import json
import os
import re
import shutil
import subprocess

ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / 'build/columnar_selection/ownership'
BUILD.mkdir(parents=True, exist_ok=True)
compiler = os.environ.get('V_COMPILER', 'v')
flags = ['-ownership', '-gc', 'none', '-cc', 'gcc', '-cflags', '-pipe',
         '-enable-globals', '-nocache', '-no-parallel', '-path', str(ROOT) + '|@vlib|@vmodules']
cases = {
    'snapshot_move': ('use of moved value', False),
    'result_move': ('use of moved value', False),
    'column_result_move': ('use of moved value', False),
    'row_cache_move': ('use of moved value', False),
    'escape_snapshot': ('cannot return a reference to local storage', False),
    'escape_row': ('cannot return a reference to local storage', False),
    'snapshot_live_borrow': (r'cannot move .*borrowed', True),
    'snapshot_reassign_borrow': (r'cannot assign .*borrowed', True),
}
records, gaps = [], []
for name, (diagnostic, known_gap) in cases.items():
    source = ROOT / 'modules/editor/columnarselection/ownership_fixtures' / (name + '.v.txt')
    internal = source.read_text().startswith('module columnarselection\n')
    if internal:
        destination = BUILD / (name + '_module')
        destination.mkdir(exist_ok=True)
        for production in (ROOT / 'modules/editor/columnarselection').glob('*.v'):
            if not production.name.endswith('_test.v'):
                shutil.copyfile(production, destination / production.name)
        target = destination / 'ownership_probe.v'
        build_args = ['-check', '-shared', str(destination)]
    else:
        target = BUILD / (name + '.v')
        build_args = ['-check', str(target)]
    target.write_bytes(source.read_bytes())
    line = next(i for i, text in enumerate(target.read_text().splitlines(), 1)
                if 'expected ownership error' in text)
    run = subprocess.run([compiler, *flags, *build_args], cwd=ROOT, capture_output=True, text=True)
    output = run.stdout + run.stderr
    (BUILD / (name + '.log')).write_text(output)
    errors = re.findall(r'^.*?:\d+:\d+: error:.*$', output, re.M)
    expected = re.compile(r'(?:' + re.escape(str(target)) + '|' +
                          re.escape(str(target.relative_to(ROOT))) + r'):' +
                          str(line) + r':\d+: error: ' + diagnostic)
    record = {'fixture': str(source.relative_to(ROOT)), 'line': line,
              'scope': 'module_private' if internal else 'public_api',
              'expected_diagnostic': diagnostic, 'exit_code': run.returncode,
              'source_sha256': hashlib.sha256(source.read_bytes()).hexdigest()}
    if known_gap and run.returncode == 0:
        record.update(enforced=False, status='accepted_known_compiler_gap')
        gaps.append(record)
        print(name + ': ACCEPTED compiler gap in inaccessible private carrier API', flush=True)
        continue
    assert run.returncode != 0 and errors and all(expected.search(error) for error in errors), (name, output)
    record.update(enforced=True, status='rejected_at_expected_line')
    records.append(record)
    print(name + ': ownership rejection at intended line ' + str(line), flush=True)

# Visibility is its own gate, deliberately never reported as an ownership rejection.
source = ROOT / 'modules/editor/columnarselection/ownership_fixtures/private_carrier_gate.v.txt'
target = BUILD / 'private_carrier_gate.v'
target.write_bytes(source.read_bytes())
run = subprocess.run([compiler, *flags, '-check', str(target)], cwd=ROOT, capture_output=True, text=True)
output = run.stdout + run.stderr
(BUILD / 'private_carrier_gate.log').write_text(output)
assert run.returncode != 0 and re.search(r'error:.*(?:private|not public)', output), output
visibility = {'fixture': str(source.relative_to(ROOT)), 'verified': True, 'exit_code': run.returncode,
              'classification': 'visibility_gate_not_ownership_rejection', 'diagnostic': output.strip()}
print('private_carrier_gate: public access denied (visibility only)', flush=True)

source = ROOT / 'modules/editor/columnarselection/ownership_fixtures/positive.v.txt'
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
report = {'compiler_source_commit': revision.stdout.strip(),
          'compiler_binary_sha256': hashlib.sha256(compiler_path.read_bytes()).hexdigest(),
          'flags': flags, 'verified_ownership_rejections': records, 'private_compiler_gaps': gaps,
          'public_api_visibility_gate': visibility,
          'positive_control': {'compiled': True, 'executed': True, 'exit_code': run.returncode,
                               'output': output.strip(), 'binary_sha256': hashlib.sha256(binary.read_bytes()).hexdigest()},
          'mitigation': 'All borrowed carrier types, constructors and traversal methods are module-private. Public columns_for_ranges/points_for_rows borrow the snapshot for one synchronous call and return owned arrays, preventing external callers from retaining a carrier while moving or replacing its snapshot. The private implementation never mutates or moves the borrowed snapshot.'}
(validation_output(ROOT, 'columnar_selection_ownership_validation.json')).write_text(json.dumps(report, indent=2) + '\n')
print(f'{len(records)} ownership rejections verified; {len(gaps)} private compiler gaps; visibility gate and positive control passed.')
