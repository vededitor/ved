#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
export V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/settings_store/ownership build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
python3 - <<'PY'
from pathlib import Path
import hashlib
import json
import os
import re
import shutil
import subprocess

root = Path.cwd()
build = root / 'build/settings_store/ownership'
compiler = os.environ['V_COMPILER']
compiler_path = Path(shutil.which(compiler) or compiler).resolve()
flags = ['-ownership', '-gc', 'none', '-cc', 'gcc', '-enable-globals', '-nocache',
         '-no-parallel', '-path', str(root) + '|@vlib|@vmodules']
cases = {'moved_value': r'use of moved value', 'moved_update': r'use of moved value',
         'escaped_content': r'cannot return .*reference.*local|cannot return .*local storage',
         'escaped_payload': r'cannot return .*reference.*local|cannot return .*local storage',
         'escaped_store_content': r'cannot return .*reference.*local|cannot return .*local storage',
         'escaped_callback': r'cannot return .*reference.*local|cannot return .*local storage|cannot return .*owned',
         'escaped_callback_wrapper': r'cannot return .*reference.*local|cannot return .*local storage|cannot return .*owned',
         'escaped_update': r'cannot return .*reference.*local|cannot return .*local storage|cannot return .*owned',
         'escaped_update_wrapper': r'cannot return .*reference.*local|cannot return .*local storage|cannot return .*owned'}
results = []
for name, expected in cases.items():
    source = root / 'tests/ownership/settings_store_ownership' / (name + '.vv')
    target = build / (name + '.v')
    target.write_bytes(source.read_bytes())
    lines = [index for index, text in enumerate(source.read_text().splitlines(), 1)
             if 'expected ownership error' in text]
    run = subprocess.run([compiler, *flags, '-check', str(target)], capture_output=True, text=True)
    output = run.stdout + run.stderr
    (build / (name + '.log')).write_text(output)
    assert run.returncode != 0, (name, 'ownership violation accepted')
    errors = re.findall(r'^.*?:\d+:\d+: error:.*$', output, re.M)
    assert errors, (name, output)
    reported = {int(re.search(r':(\d+):\d+: error:', message)[1]) for message in errors}
    assert reported == set(lines), (name, 'wrong diagnostic locations', output)
    assert all(re.search(expected, message) for message in errors), (name, output)
    results.append(dict(fixture=str(source.relative_to(root)), lines=lines,
                        expected=expected, exit_code=run.returncode, verified=True,
                        source_sha256=hashlib.sha256(source.read_bytes()).hexdigest(),
                        log_sha256=hashlib.sha256(output.encode()).hexdigest()))
    print(name + ': rejected at intended source lines ' + str(lines), flush=True)

source = root / 'tests/ownership/settings_store_ownership/positive.vv'
target = build / 'positive.v'
target.write_bytes(source.read_bytes())
binary = build / 'positive'
run = subprocess.run([compiler, *flags, '-o', str(binary), str(target)], capture_output=True, text=True)
(build / 'positive_build.log').write_text(run.stdout + run.stderr)
assert run.returncode == 0, run.stdout + run.stderr
run = subprocess.run([str(binary)], capture_output=True, text=True)
output = run.stdout + run.stderr
(build / 'positive.log').write_text(output)
assert run.returncode == 0 and not re.search(r'double[ -]free|double string\.free|AddressSanitizer|runtime error:', output, re.I), output
version = subprocess.check_output([compiler, '-version'], text=True).strip()
revision = subprocess.check_output(['git', '-C', str(compiler_path.parent), 'rev-parse', 'HEAD'], text=True).strip()
report = dict(compiler_version=version, compiler_source_commit=revision,
              compiler_sha256=hashlib.sha256(compiler_path.read_bytes()).hexdigest(), flags=flags,
              negative_fixtures=results,
              positive_control=dict(fixture=str(source.relative_to(root)), compiled=True, executed=True,
                                    exit_code=run.returncode, output=output.strip(),
                                    source_sha256=hashlib.sha256(source.read_bytes()).hexdigest(),
                                    binary_sha256=hashlib.sha256(binary.read_bytes()).hexdigest()))
report_path = root / "build/validation" / 'settings_store_ownership_validation.json'
report_path.parent.mkdir(parents=True, exist_ok=True)
report_path.write_text(json.dumps(report, indent=2) + '\n')
print(output, end='')
PY
