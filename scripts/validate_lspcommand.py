#!/usr/bin/env python3
"""Run rank-40 final gates and record the exact compiler and tested source bytes."""
from repository_layout import validation_output
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import time
from v_toolchain import compiler_identity

ROOT = Path(__file__).resolve().parent.parent
BUILD = ROOT / 'build'
TMP = BUILD / 'tmp'
TMP.mkdir(parents=True, exist_ok=True)
IDENTITY = compiler_identity(os.environ.get('V_COMPILER', 'v'))
COMPILER = Path(IDENTITY['compiler'])
FLAGS = ['-ownership', '-enable-globals', '-nocache', '-no-parallel']
ENV = dict(os.environ, V_COMPILER=str(COMPILER), TMPDIR=str(TMP))


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def sources():
    paths = sorted((ROOT / 'modules/project/lspcommand').glob('*.v'))
    paths += [ROOT / 'scripts' / name for name in (
        'audit_lspcommand.py', 'test_lspcommand.sh', 'test_lspcommand_asan.sh',
        'check_lspcommand_ownership.py', 'validate_lspcommand.py', 'v_toolchain.py')]
    return {str(path.relative_to(ROOT)): digest(path) for path in paths}


compiler_hash = digest(COMPILER)
before = sources()
version = subprocess.run([str(COMPILER), 'version'], cwd=ROOT, env=ENV,
                         text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
if version.returncode != 0:
    raise SystemExit('Unable to read the compiler version')

gates = [
    ('source_inventory', [sys.executable, 'scripts/audit_lspcommand.py',
                          '../upstream/lsp_command.rs']),
    ('whole_module_check', [str(COMPILER), *FLAGS, '-check', '-shared', 'modules/project/lspcommand']),
    ('native_shared_module', [str(COMPILER), *FLAGS, '-shared', '-o',
                              'build/lspcommand.so', 'modules/project/lspcommand']),
    ('native_behavior', ['bash', 'scripts/test_lspcommand.sh']),
    ('public_ownership', [sys.executable, 'scripts/check_lspcommand_ownership.py']),
    ('address_sanitizer', ['bash', 'scripts/test_lspcommand_asan.sh']),
]
records = []
for name, command in gates:
    log = BUILD / f'lspcommand_final_{name}.log'
    print(f'{name}: running', flush=True)
    started = time.monotonic()
    with log.open('w') as stream:
        process = subprocess.run(command, cwd=ROOT, env=ENV, stdout=stream,
                                 stderr=subprocess.STDOUT)
    records.append({
        'gate': name,
        'command': command,
        'exit_code': process.returncode,
        'elapsed_seconds': round(time.monotonic() - started, 3),
        'log': str(log.relative_to(ROOT)),
        'log_sha256': digest(log),
        'passed': process.returncode == 0,
    })
    print(f'{name}: exit {process.returncode}', flush=True)
    if process.returncode != 0:
        print(log.read_text()[-12000:], flush=True)
        break

after = sources()
unchanged = before == after
record = {
    'recorded_at_utc': datetime.now(timezone.utc).isoformat(),
    'module': 'lspcommand',
    'upstream_commit': '1ee5d079e0c70319134f3579db345be210b808bb',
    'upstream_source': 'crates/project/src/lsp_command.rs',
    'upstream_sha256': '2bae1786ee4feb5bc8535f755fb44e2aa3babccd8928fa307c0303095224a9b9',
    'compiler': str(COMPILER),
    'compiler_version': version.stdout.strip(),
    'compiler_commit': IDENTITY['compiler_commit'],
    'compiler_sha256': compiler_hash,
    'required_flags': FLAGS,
    'temporary_directory': 'build/tmp',
    'asan_options': 'detect_leaks=0:halt_on_error=1',
    'asan_compile_flags': ['-gc', 'none', '-cc', 'gcc', '-cflags',
                           '-fsanitize=address -fno-omit-frame-pointer -g',
                           '-ldflags', '-fsanitize=address'],
    # Historical preparation evidence is tracked; a fresh checkout does not
    # need the ignored build log produced by the original formatter attempt.
    'formatter_attempt': json.loads((ROOT / 'translations/reports/lsp_command_formatter_attempt.json').read_text()),
    'gates': records,
    'source_and_test_sha256': before,
    'source_unchanged_during_validation': unchanged,
    'source_after_validation_sha256': after if not unchanged else None,
    'behavior_test_functions': sum(path.read_text().count('\nfn test_')
                                   for path in (ROOT / 'modules/project/lspcommand').glob('*_test.v')),
    'all_passed': len(records) == len(gates) and all(item['passed'] for item in records) and unchanged,
    'scope': 'Module compilation, source inventory, behavioral tests, native-resource release counters, public ownership diagnostics, and AddressSanitizer. No native Zed application integration or leak-detector result is claimed.',
}
destination = validation_output(ROOT, 'lsp_command_validation.json')
destination.write_text(json.dumps(record, indent=2) + '\n')
print('source bytes unchanged: ' + str(unchanged), flush=True)
if not record['all_passed']:
    raise SystemExit(1)
print('lspcommand: every final gate passed', flush=True)
