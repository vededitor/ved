#!/usr/bin/env python3
"""Run the real private path dependency helpers against pinned Rust cases."""
from repository_layout import validation_output
from pathlib import Path
import hashlib
import json
import os
import re
import subprocess

ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / 'build/ranks_29_31_33/project_paths'
SOURCE = ROOT / 'modules/project/projectcore/path_primitives.v'
FIXTURE = ROOT / 'modules/project/projectcore/ownership_fixtures/path_primitives_positive.v.txt'
BUILD.mkdir(parents=True, exist_ok=True)
TMP = ROOT / 'build/tmp'
TMP.mkdir(parents=True, exist_ok=True)
env = dict(os.environ, TMPDIR=str(TMP))
compiler = os.environ.get('V_COMPILER', 'v')

# No production helper is replaced. Only its module name changes so the
# private functions can be exercised without exporting a test-only API.
(BUILD / 'path_primitives.v').write_text(
    SOURCE.read_text().replace('module projectcore', 'module main', 1)
)
fixture = FIXTURE.read_text()
enum_pattern = r'(?:pub\s+)?enum PathStyle\s*\{[^}]*\}'
declared = re.search(enum_pattern, (ROOT / 'modules/project/projectcore/types.v').read_text())
assert declared, 'Missing production PathStyle enum'
fixture, count = re.subn(enum_pattern, declared.group(0), fixture)
assert count == 1, 'The fixture must have exactly one PathStyle declaration'
(BUILD / 'main.v').write_text(fixture)
binary = BUILD / 'paths'
flags = ['-ownership', '-gc', 'none', '-cc', 'gcc', '-cflags', '-pipe',
         '-enable-globals', '-nocache', '-no-parallel', '-no-skip-unused']
compiled = subprocess.run(
    [compiler, *flags, '-o', str(binary), str(BUILD)], cwd=ROOT, env=env,
    text=True, capture_output=True,
)
(BUILD / 'compile.log').write_text(compiled.stdout + compiled.stderr)
assert compiled.returncode == 0, compiled.stdout + compiled.stderr
executed = subprocess.run([str(binary)], cwd=ROOT, env=env, text=True, capture_output=True)
output = executed.stdout + executed.stderr
(BUILD / 'behavior.log').write_text(output)
assert executed.returncode == 0, output
assert 'project path primitives: upstream join/strip/parent/file_name and RelPath/root cases passed' in output, output
assert not re.search(r'double[ -]free|double string\.free|AddressSanitizer|runtime error:', output, re.I), output
report = {
    'upstream_commit': '1ee5d079e0c70319134f3579db345be210b808bb',
    'dependency_sources': ['crates/path/src/path.rs', 'crates/path/src/path_component.rs',
                           'crates/path/src/windows_prefix.rs', 'crates/path/src/rel_path.rs'],
    'source_sha256': hashlib.sha256(SOURCE.read_bytes()).hexdigest(),
    'fixture_sha256': hashlib.sha256(FIXTURE.read_bytes()).hexdigest(),
    'case_count': len(re.findall(r'^\s*check_\w+\(', fixture, re.M)),
    'flags': flags,
    'compiled': True,
    'executed': True,
    'exit_code': executed.returncode,
    'output': output.strip(),
    'scope': 'Actual private helper implementation in isolation, using the production PathStyle enum; full projectcore builds are checked separately.',
}
(validation_output(ROOT, 'project_core_paths_validation.json')).write_text(json.dumps(report, indent=2) + '\n')
print(output, end='')
