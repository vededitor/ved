#!/usr/bin/env python3
"""Check the debug/release policy for the source's integer-unit arithmetic."""
from repository_layout import validation_output
from pathlib import Path
import hashlib
import json
import os
import re
import shutil
import subprocess

ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / 'build/geometry/numeric'
BUILD.mkdir(parents=True, exist_ok=True)
(ROOT / 'build/tmp').mkdir(parents=True, exist_ok=True)
os.environ.setdefault('TMPDIR', str(ROOT / 'build/tmp'))
compiler = os.environ.get('V_COMPILER', 'v_ownership')
compiler_path = Path(shutil.which(compiler) or compiler).absolute()
flags = ['-ownership', '-W', '-gc', 'none', '-cc', 'gcc', '-enable-globals',
         '-nocache', '-no-parallel', '-path', str(ROOT) + '|@vlib|@vmodules']
source = ROOT / 'modules/gpui/geometry/numeric_fixtures/arithmetic.v.txt'
target = BUILD / 'arithmetic.v'
target.write_bytes(source.read_bytes())
cases = {'add': 'attempt to add with overflow',
         'subtract': 'attempt to subtract with overflow',
         'bytes': 'attempt to multiply with overflow',
         'divide_zero': 'attempt to divide by zero',
         'divide_overflow': 'attempt to divide with overflow'}
records = []
for mode in ('debug', 'prod'):
    binary = BUILD / mode
    mode_flags = flags + (['-prod'] if mode == 'prod' else [])
    build = subprocess.run([compiler, *mode_flags, '-o', str(binary), str(target)],
                           cwd=ROOT, capture_output=True, text=True)
    (BUILD / (mode + '.build.log')).write_text(build.stdout + build.stderr)
    assert build.returncode == 0, build.stdout + build.stderr
    run = subprocess.run([str(binary)], capture_output=True, text=True)
    output = run.stdout + run.stderr
    (BUILD / (mode + '.log')).write_text(output)
    assert run.returncode == 0 and not re.search(r'double .*free|AddressSanitizer|runtime error:', output), output
    rejected = []
    for name, message in cases.items():
        if mode == 'prod' and name in ('add', 'subtract', 'bytes'):
            continue  # The positive control asserted the wrapped value.
        run = subprocess.run([str(binary), name], capture_output=True, text=True)
        output = run.stdout + run.stderr
        (BUILD / (mode + '_' + name + '.log')).write_text(output)
        assert run.returncode != 0 and message in output, (mode, name, output)
        assert not re.search(r'double .*free|AddressSanitizer|runtime error:', output), output
        rejected.append({'operation': name, 'diagnostic': message,
                         'exit_code': run.returncode, 'verified': True})
    records.append({'mode': mode, 'flags': mode_flags,
                    'positive_boundary_values_passed': True,
                    'wrapping_add_sub_byte_count_passed': mode == 'prod',
                    'rejected_operations': rejected,
                    'binary_sha256': hashlib.sha256(binary.read_bytes()).hexdigest()})
    print(f'geometry {mode}: boundary values and {len(rejected)} arithmetic rejections passed', flush=True)
(validation_output(ROOT, 'geometry_numeric_validation.json')).write_text(json.dumps({
    'compiler_binary_sha256': hashlib.sha256(compiler_path.read_bytes()).hexdigest(),
    'fixture': str(source.relative_to(ROOT)),
    'source_sha256': hashlib.sha256(source.read_bytes()).hexdigest(),
    'modes': records,
}, indent=2) + '\n')
