#!/usr/bin/env python3
"""Compile rank 37, run its behavioral probe, and reject ownership violations."""
from repository_layout import validation_output
from pathlib import Path
import hashlib
import json
import os
import re
import shutil
import subprocess

ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / 'build/gpui_div/ownership'
BUILD.mkdir(parents=True, exist_ok=True)
TMP = BUILD / 'tmp'
TMP.mkdir(exist_ok=True)
ENV = {**os.environ, 'TMPDIR': str(TMP)}
COMPILER = os.environ.get('V_COMPILER', 'v')
FLAGS = ['-ownership', '-W', '-gc', 'none', '-cc', 'gcc', '-cflags', '-pipe', '-keepc',
         '-enable-globals', '-nocache', '-no-parallel', '-path',
         str(ROOT) + '|@vlib|@vmodules']


def run(name, args, strict=True):
    flags = FLAGS if strict else [flag for flag in FLAGS if flag != '-W']
    result = subprocess.run([COMPILER, *flags, *args], cwd=ROOT, env=ENV,
                            text=True, capture_output=True, timeout=600)
    output = result.stdout + result.stderr
    (BUILD / (name + '.log')).write_text(output)
    return result, output


result, output = run('whole_module', ['-no-skip-unused', '-shared', '-o',
                                    str(BUILD / 'gpuidiv.so'), str(ROOT / 'modules/gpui/gpuidiv')])
assert result.returncode == 0, output
print('gpuidiv: all declarations compiled with -ownership', flush=True)
binary = BUILD / 'behavior'
result, output = run('behavior_build', ['-no-skip-unused', '-o', str(binary), str(ROOT / 'examples/gpui_div')])
assert result.returncode == 0, output
executed = subprocess.run([str(binary)], cwd=ROOT, env=ENV, text=True,
                          capture_output=True, timeout=30)
behavior = executed.stdout + executed.stderr
(BUILD / 'behavior.log').write_text(behavior)
assert executed.returncode == 0, behavior
assert 'gpuidiv: all behavioral and ownership checks passed' in behavior, behavior
assert not re.search(r'double[ -]free|double string\.free|AddressSanitizer|runtime error:', behavior, re.I), behavior
print(behavior, end='', flush=True)

# The native lifetime probes cannot observe leaked string/array capacity. Check
# those generated destructor paths as well; the compiler omits shared wrappers.
generated = max(TMP.rglob('behavior*.c'), key=lambda path: path.stat().st_mtime)
generated_c = generated.read_text()


def function_body(name):
    match = re.search(r'\nvoid ' + re.escape(name) + r'\([^;{}]*\)\s*\{', generated_c)
    assert match, name
    start = match.end() - 1
    depth = 0
    tokens = r'//[^\n]*|/\*[\s\S]*?\*/|"(?:\\.|[^"\\])*"|\'(?:\\.|[^\'\\])*\'|[{}]'
    for token in re.finditer(tokens, generated_c[start:]):
        if token.group() == '{':
            depth += 1
        elif token.group() == '}':
            depth -= 1
            if depth == 0:
                return generated_c[start:start + token.end()]
    raise AssertionError('Unclosed generated function: ' + name)


resource_drop = function_body('arc__Arc_gpuidiv__ResourceCore__drop')
assert all(call in resource_drop for call in
           ['gpuidiv__ResourceRelease__drop', 'string__free', 'array__free'])
state_drop = function_body('gpuidiv__StateCore__drop')
tooltip_drop = function_body('gpuidiv__TooltipCore__drop')
scroll_drop = function_body('gpuidiv__ScrollCore__drop')
assert state_drop.count('array__free') >= 3
assert tooltip_drop.count('array__free') >= 3 and 'WeakElementState__drop' in tooltip_drop
assert 'array__free' in scroll_drop
instantiated = set(re.findall(r'gpuidiv__Stateful_gpuidiv__Div__(\w+)\(', generated_c))
builder_names = set(re.findall(r'pub fn \(element Stateful\[E\]\) (\w+)\(',
                              (ROOT / 'modules/gpui/gpuidiv/builders.v').read_text()))
assert len(builder_names) == 88 and builder_names <= instantiated
generated_cleanup = {
    'native_resource_release_text_and_bytes': True,
    'state_array_storage_frees': state_drop.count('array__free'),
    'tooltip_array_storage_frees': tooltip_drop.count('array__free'),
    'tooltip_weak_elements_destroyed': True,
    'scroll_array_storage_destroyed': True,
    'instantiated_stateful_builders': len(builder_names),
    'generated_c_sha256': hashlib.sha256(generated.read_bytes()).hexdigest(),
}
print('gpuidiv: generated cleanup and all 88 Stateful[Div] builder instantiations verified', flush=True)

negative = []
for name, expected in [('builder_move', 'use of moved value'),
                       ('scroll_move', 'use of moved value'),
                       ('resource_move', 'use of moved value'),
                       ('live_borrow', 'cannot move')]:
    source = ROOT / 'modules/gpui/gpuidiv/ownership_fixtures' / (name + '.v.txt')
    target = BUILD / (name + '.v')
    target.write_bytes(source.read_bytes())
    line = next(number for number, text in enumerate(target.read_text().splitlines(), 1)
                if 'expected ownership error' in text)
    result, output = run(name, ['-check', '-no-skip-unused', str(target)])
    errors = re.findall(r'^.*?:\d+:\d+: error:.*$', output, re.M)
    assert result.returncode != 0 and errors, (name, output)
    assert all(re.search(':' + str(line) + r':\d+: error: ' + re.escape(expected), error)
               for error in errors), (name, output)
    negative.append({'fixture': str(source.relative_to(ROOT)), 'line': line,
                     'expected_diagnostic': expected, 'status': 'rejected_at_expected_line',
                     'exit_code': result.returncode,
                     'source_sha256': hashlib.sha256(source.read_bytes()).hexdigest()})
    print(name + ': rejected at expected line', flush=True)

boundary_source = ROOT / 'modules/gpui/gpuidiv/ownership_fixtures/unsafe_release.v.txt'
boundary_target = BUILD / 'unsafe_release.v'
boundary_target.write_bytes(boundary_source.read_bytes())
boundary_line = next(number for number, text in enumerate(boundary_target.read_text().splitlines(), 1)
                     if 'expected unsafe-boundary diagnostic' in text)
boundary_pattern = '(?:' + re.escape(str(boundary_target)) + '|' + re.escape(str(boundary_target.relative_to(ROOT))) + '):' + str(boundary_line) + r':\d+: '
result, output = run('unsafe_release_default', ['-check', str(boundary_target)], strict=False)
assert result.returncode == 0 and re.search(boundary_pattern + r'warning: .*must be called from an `unsafe` block', output), output
default_boundary = {'exit_code': result.returncode, 'status': 'warning_only_without_W'}
result, output = run('unsafe_release_strict', ['-check', str(boundary_target)])
assert result.returncode != 0 and re.search(boundary_pattern + r'error: .*must be called from an `unsafe` block', output), output
strict_boundary = {'exit_code': result.returncode, 'status': 'rejected_with_W'}
print('unsafe_release: default warning and supported -W rejection verified', flush=True)

compiler = Path(shutil.which(COMPILER) or COMPILER).absolute()
revision = subprocess.run(['git', '-C', str(compiler.parent), 'rev-parse', 'HEAD'],
                          capture_output=True, text=True)
report = {
    'compiler_source_commit': revision.stdout.strip(),
    'compiler_binary_sha256': hashlib.sha256(compiler.read_bytes()).hexdigest(),
    'flags': FLAGS,
    'whole_module': {'compiled': True, 'all_declarations': True,
                     'flags': ['-no-skip-unused', '-shared']},
    'verified_ownership_rejections': negative,
    'generated_cleanup_validation': generated_cleanup,
    'unsafe_static_boundary': {'fixture': str(boundary_source.relative_to(ROOT)),
                               'line': boundary_line, 'default': default_boundary,
                               'supported_flags': strict_boundary,
                               'source_sha256': hashlib.sha256(boundary_source.read_bytes()).hexdigest()},
    'positive_control': {'compiled': True, 'executed': True,
                         'exit_code': executed.returncode, 'output': behavior.strip(),
                         'binary_sha256': hashlib.sha256(binary.read_bytes()).hexdigest()},
    'coverage': [
        'Owning resources release once; explicit clones share storage and scroll state',
        'Owned style/interactivity snapshots survive destruction of their source builder',
        'First-frame scroll requests, oversized children, active-item retention, bottom/top scrolling',
        'Non-square percentage padding, snapped fractional rem padding, two-decimal maximum',
        'All 88 Stateful[Div] builders instantiated for native compilation; consuming builders, prepaint order and invalid-index skipping',
        'ARIA properties/actions and tab-group placement of the container focus handle',
        'Capture clearing of pending clicks, primary/auxiliary clicks, outside-prompt gating',
        'Action capture/bubble listener ordering and default bubble stop-propagation',
        'Keyboard enter/space clicks, focus-generation ABA rejection, interrupted-key cancellation',
        'Hover transitions and MouseExit; file-drag exits ignore keyboard modality',
        'Strict drag threshold, captured value lifetime, external payload at most once and drop transfer',
        'Precise scroll gesture axis locking',
        'Delayed tooltip show, hoverable hide delay, reentry cancellation and long-press pinning',
        'Destroyed weak timer owners do not run retained callbacks',
    ],
    'compiler_limitations': [
        'Explicit drop_owned guards cover observed missing implicit cleanup of nested owning locals.',
        'Public style/interactivity reads return owned snapshots because returned-reference loans are not reliably checked.',
        'The pinned V runtime does not reclaim internal shared-field wrapper allocations; payload owners and array storage are explicitly destroyed.',
        'Unsafe static-trampoline registration is warning-only without -W; supported commands enforce -W.',
    ],
    'limitations': 'This validates the selected-file control flow and ownership boundaries. Native GPUI/Taffy layout, rendering, AccessKit conversion, arbitrary view/drag payloads, and image caches use injected typed adapters. The element arena uses an owning heap fallback. It is not a running Zed GUI.',
}
(validation_output(ROOT, 'gpui_div_ownership_validation.json')).write_text(json.dumps(report, indent=2) + '\n')
