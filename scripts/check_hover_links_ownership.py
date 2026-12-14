#!/usr/bin/env python3
"""Compile rank-43 behavior and require intended move/borrow diagnostics."""
from repository_layout import validation_output
from pathlib import Path
import hashlib
import json
import os
import re
import shutil
import subprocess

ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / 'build/hover_links/ownership'
BUILD.mkdir(parents=True, exist_ok=True)
TMP = ROOT / 'build/tmp'
TMP.mkdir(parents=True, exist_ok=True)
ENV = dict(os.environ, TMPDIR=str(TMP))
COMPILER = os.environ.get('V_COMPILER', 'v')
FLAGS = ['-ownership', '-gc', 'none', '-cc', 'gcc', '-cflags', '-pipe', '-enable-globals',
         '-nocache', '-no-parallel', '-path', str(ROOT) + '|@vlib|@vmodules']


def run(name, arguments):
    result = subprocess.run([COMPILER, *FLAGS, *arguments], cwd=ROOT, env=ENV, capture_output=True, text=True)
    output = result.stdout + result.stderr
    (BUILD / (name + '.log')).write_text(output)
    return result, output


records = []
for name in ['host_move', 'entity_move', 'action_move', 'lease_move', 'editor_move', 'executor_move', 'link_move', 'live_borrow', 'reassign_borrow']:
    source = ROOT / 'modules/editor/hoverlinks/ownership_fixtures' / (name + '.v.txt')
    target = BUILD / (name + '.v')
    target.write_bytes(source.read_bytes())
    line = next(i for i, text in enumerate(target.read_text().splitlines(), 1) if 'expected ownership error' in text)
    result, output = run(name, ['-check', str(target)])
    diagnostics = re.findall(r'^.*?:\d+:\d+: error:.*$', output, re.M)
    intended = 'cannot assign' if name == 'reassign_borrow' else ('is borrowed' if name == 'live_borrow' else 'use of moved value')
    assert result.returncode != 0 and diagnostics, (name, output)
    assert all(re.search(r':' + str(line) + r':\d+: error:', d) and intended in d for d in diagnostics), (name, output)
    records.append({'fixture': str(source.relative_to(ROOT)), 'line': line, 'exit_code': result.returncode,
                    'expected_diagnostic': intended, 'status': 'rejected_at_expected_line',
                    'source_sha256': hashlib.sha256(source.read_bytes()).hexdigest()})
    print(name + ': rejected at intended ownership diagnostic', flush=True)

# Keep the removed scalar-field-reference API as a separate, non-production
# compiler probe. The public accessor now returns a Copy value, so accepting
# this old shape cannot create a dangling reference in the translated module.
probe_source = ROOT / 'modules/editor/hoverlinks/ownership_fixtures/scalar_field_reference_gap.v.txt'
probe_dir = BUILD / 'scalar_field_reference_probe'
probe_dir.mkdir(exist_ok=True)
for source in (ROOT / 'modules/editor/hoverlinks').glob('*.v'):
    shutil.copyfile(source, probe_dir / source.name)
(probe_dir / 'probe.v').write_bytes(probe_source.read_bytes())
probe_result, probe_output = run('removed_scalar_field_reference', ['-check', '-no-skip-unused', '-shared', str(probe_dir)])
if probe_result.returncode == 0:
    probe_status = 'accepted_compiler_gap'
else:
    assert 'error: cannot move' in probe_output or 'error: use of moved value' in probe_output, probe_output
    probe_status = 'rejected_by_newer_compiler'
print('removed scalar-field-reference probe: ' + probe_status, flush=True)

module_output = BUILD / 'hoverlinks.so'
module_result, output = run('whole_module', ['-no-skip-unused', '-shared', '-o', str(module_output), str(ROOT / 'modules/editor/hoverlinks')])
assert module_result.returncode == 0, output
print('whole module: every declaration compiled with ownership', flush=True)

binary = BUILD / 'behavior'
result, output = run('behavior_build', ['-o', str(binary), str(ROOT / 'examples/hover_links')])
assert result.returncode == 0, output
executed = subprocess.run([str(binary)], cwd=ROOT, env=ENV, capture_output=True, text=True)
output = executed.stdout + executed.stderr
(BUILD / 'behavior.log').write_text(output)
assert executed.returncode == 0, output
assert 'hoverlinks: all behavior, detachment and resource lifetime checks passed' in output, output
assert not re.search(r'double[ -]free|double string\.free|AddressSanitizer|runtime error:', output, re.I), output
print(output, end='', flush=True)

compiler_path = Path(shutil.which(COMPILER) or COMPILER).absolute()
revision = subprocess.run(['git', '-C', str(compiler_path.parent), 'rev-parse', 'HEAD'], capture_output=True, text=True)
report = {
    'compiler_source_commit': revision.stdout.strip(),
    'compiler_binary_sha256': hashlib.sha256(compiler_path.read_bytes()).hexdigest(),
    'flags': FLAGS,
    'whole_module': {'compiled': True, 'flags': ['-no-skip-unused', '-shared'], 'exit_code': module_result.returncode},
    'verified_ownership_rejections': records,
    'removed_api_probe': {'fixture': str(probe_source.relative_to(ROOT)), 'status': probe_status,
                         'exit_code': probe_result.returncode,
                         'mitigation': 'TriggerPoint.anchor returns a scalar Copy Anchor instead of a reference to a field. The Rust selected-file caller only reads it.'},
    'positive_control': {'compiled': True, 'executed': True, 'exit_code': executed.returncode,
                         'output': output.strip(), 'binary_sha256': hashlib.sha256(binary.read_bytes()).hexdigest()},
    'foreach_resource_regression': {
        'fixture': 'examples/hover_links/resource_lifetimes.v',
        'source_sha256': hashlib.sha256((ROOT / 'examples/hover_links/resource_lifetimes.v').read_bytes()).hexdigest(),
        'status': 'passed_exact_native_release_counts_and_weak_expiry',
        'baseline': 'The native target release count was 0 instead of 1 with the published owning foreach loops.',
        'mitigation': 'Indexed borrows for inspection, ordered consuming definition iteration, checked optional smart-casts, and explicit release of consumed picker links.'},
    'behavioral_coverage': ['inclusive text and half-open inlay range containment', 'Arc action identity and weak expiration',
        'document URI routing', 'candidate punctuation/Markdown ordering', 'UTF-8 and escaped-whitespace byte ranges',
        'URL endpoint, trim and size limits', 'lazy raw-first file resolution and language suffix order',
        'one-based file positions', 'document-link precedence plus definitions', 'word-range and no-result caching',
        'hover task cancellation', 'popover/context-menu scroll precedence', 'detached work survives editor destruction',
        'picker action dispatch/fallback', 'split navigation', 'same-file exclusion and references fallback',
        'exact target-buffer release through direct reveal, hover, click, picker, action and cached-link loops'],
    'limitations': 'Native CRDT/GPUI/linkify/URI/project/executor primitives use deterministic test doubles. These checks verify the translated source algorithms and ownership contracts, not live Zed integration.'
}
(validation_output(ROOT, 'hover_links_ownership_validation.json')).write_text(json.dumps(report, indent=2) + '\n')
print('Nine intended ownership rejections and behavior/lifetime checks passed.')
