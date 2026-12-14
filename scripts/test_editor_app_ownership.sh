#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
v_compiler="${V_COMPILER:-$PWD/build/toolchain/v/v}"
if [[ ! -x "$v_compiler" ]]; then
    printf 'Run bash scripts/update_v.sh, or set V_COMPILER to the latest unmodified V executable.\n' >&2
    exit 1
fi
mkdir -p build/editor-app-ownership build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
if [[ ! -d "$TMPDIR" || ! -w "$TMPDIR" || ! -x "$TMPDIR" ]]; then
    export TMPDIR="$PWD/build/tmp"
fi
V_COMPILER="$v_compiler" python3 - <<'PY'
from pathlib import Path
import hashlib
import json
import os
import re
import subprocess
import sys

root = Path.cwd()
build = root / 'build/editor-app-ownership'
compiler = Path(os.environ['V_COMPILER']).resolve()
flags = ['-ownership', '-enable-globals', '-nocache', '-no-parallel',
         '-path', str(root) + '|@vlib|@vmodules', '-check']
version = subprocess.run([str(compiler), '-version'], cwd=root, check=True,
                         capture_output=True, text=True, timeout=30)
revision = subprocess.run(['git', '-C', str(compiler.parent), 'rev-parse', 'HEAD'],
                          cwd=root, capture_output=True, text=True, timeout=30)
report = {
    'compiler_version': version.stdout.strip(),
    'compiler_source_commit': revision.stdout.strip() if revision.returncode == 0 else None,
    'compiler_binary_sha256': hashlib.sha256(compiler.read_bytes()).hexdigest(),
    'flags': flags,
    'check_only': True,
    'fixtures_executed': False,
    'passed': False,
    'fixtures': [],
}
print(report['compiler_version'], flush=True)
if report['compiler_source_commit']:
    print('Compiler source: ' + report['compiler_source_commit'], flush=True)

ansi = re.compile(r'\x1b\[[0-?]*[ -/]*[@-~]')
error_header = re.compile(r'^(.*?):(\d+):(\d+): error: (.*)$', re.M)


def check(name, rejection):
    source = root / 'tests/ownership/editor_app_ownership' / (name + '.v.txt')
    target = build / name / (name + '.v')
    target.parent.mkdir(exist_ok=True)
    target.write_bytes(source.read_bytes())
    markers = [(number, line.split('// expect-error:', 1)[1].strip())
               for number, line in enumerate(source.read_text().splitlines(), 1)
               if '// expect-error:' in line]
    if rejection and len(markers) != 1:
        raise RuntimeError(name + ': exactly one expected diagnostic marker is required')
    if not rejection and markers:
        raise RuntimeError(name + ': positive control cannot contain a rejection marker')
    record = {
        'fixture': str(source.relative_to(root)),
        'source_sha256': hashlib.sha256(source.read_bytes()).hexdigest(),
        'check_only': True,
        'executed': False,
    }
    report['fixtures'].append(record)
    try:
        result = subprocess.run([str(compiler), *flags, str(target)], cwd=root,
                                stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                text=True, errors='replace', timeout=180)
        output = ansi.sub('', result.stdout)
    except subprocess.TimeoutExpired as error:
        output = error.stdout or b''
        if isinstance(output, bytes):
            output = output.decode('utf-8', errors='replace')
        (build / (name + '.log')).write_text(output)
        record['status'] = 'compiler_timeout'
        raise RuntimeError(name + ': compiler timed out; no ownership rejection was verified')
    (build / (name + '.log')).write_text(output)
    record['exit_code'] = result.returncode
    errors = error_header.findall(output)
    if not rejection:
        if result.returncode != 0 or errors:
            record['status'] = 'positive_control_failed'
            raise RuntimeError(name + ': positive ownership control failed\n' + output)
        record['status'] = 'positive_control_checked'
        print(name + ': positive control checked (not executed)', flush=True)
        return
    expected_line, diagnostic = markers[0]
    record['expected_line'] = expected_line
    record['expected_diagnostic'] = diagnostic
    if result.returncode == 0:
        record['status'] = 'unexpectedly_accepted'
        raise RuntimeError(name + ': invalid move was accepted; fixture was not executed')
    matched = bool(errors) and all(
        Path(filename).resolve() == target.resolve()
        and int(line) == expected_line
        and message.split(';', 1)[0] == diagnostic
        for filename, line, column, message in errors
    )
    crashed = re.search(r'\b(?:internal compiler error|compiler panic|V panic|segmentation fault)\b',
                        output, re.I)
    if result.returncode != 1 or not matched or crashed:
        record['status'] = 'unrelated_or_unexpected_failure'
        raise RuntimeError(name + ': rejection did not match the exact fixture, line, and moved-value diagnostic\n' + output)
    record['status'] = 'rejected_at_expected_line'
    record['diagnostics'] = [message for filename, line, column, message in errors]
    print(f'{name}: rejected at line {expected_line}: {diagnostic}', flush=True)


failure = None
try:
    check('positive', False)
    check('document_move', True)
    check('window_move', True)
    report['passed'] = True
except (OSError, RuntimeError, subprocess.SubprocessError) as error:
    failure = str(error)
    report['failure'] = failure
finally:
    (build / 'results.json').write_text(json.dumps(report, indent=2) + '\n')

if failure is not None:
    print(failure, file=sys.stderr)
    sys.exit(1)
print('Editor ownership: positive control and two strict move rejections passed; no fixture executed.', flush=True)
PY
