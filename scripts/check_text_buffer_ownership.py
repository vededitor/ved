#!/usr/bin/env python3
"""Build rank 73 and verify its CRDT behavior and ownership boundaries.

V_COMPILER selects the unmodified V compiler (an ownership-enabled binary avoids
rebuilding the compiler for each probe). Builds, logs and executables stay under
build/text_buffer. No source inventory is accepted as a substitute for execution.
"""
from repository_layout import validation_output
from pathlib import Path
import hashlib
import json
import os
import re
import shutil
import subprocess

ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / 'build/text_buffer/ownership'
BUILD.mkdir(parents=True, exist_ok=True)
TMP = BUILD / 'tmp'
TMP.mkdir(exist_ok=True)
ENV = {**os.environ, 'TMPDIR': str(TMP)}
COMPILER = os.environ.get('V_COMPILER', 'v')
FLAGS = ['-ownership', '-W', '-gc', 'none', '-cc', 'gcc', '-cflags', '-pipe',
         '-enable-globals', '-nocache', '-no-parallel',
         '-path', str(ROOT) + '|@vlib|@vmodules']


def run(name, arguments):
    result = subprocess.run([COMPILER, *FLAGS, *arguments], cwd=ROOT, env=ENV,
                            capture_output=True, text=True, timeout=360)
    output = result.stdout + result.stderr
    (BUILD / (name + '.log')).write_text(output)
    return result, output


negative = []
for name, diagnostic in [
    ('shared_move', 'use of moved value'),
    ('buffer_move', 'use of moved value'),
    ('operation_move', 'use of moved value'),
    ('snapshot_move', 'use of moved value'),
    ('live_snapshot_borrow', 'cannot move'),
    ('iterator_move', 'use of moved value'),
    ('wait_task_move', 'use of moved value'),
]:
    source = ROOT / 'modules/text/textbuffer/ownership_fixtures' / (name + '.v.txt')
    target = BUILD / (name + '.v')
    target.write_bytes(source.read_bytes())
    expected_line = next(i for i, line in enumerate(target.read_text().splitlines(), 1)
                         if 'expected ownership error' in line)
    result, output = run(name, ['-check', '-no-skip-unused', str(target)])
    errors = re.findall(r'^.*?:\d+:\d+: error:.*$', output, re.M)
    assert result.returncode != 0 and errors, (name, output)
    assert all(re.search(':' + str(expected_line) + r':\d+: error: ' + diagnostic, error)
               for error in errors), (name, output)
    negative.append({'fixture': str(source.relative_to(ROOT)),
                     'expected_diagnostic': diagnostic,
                     'line': expected_line, 'status': 'rejected_at_expected_line',
                     'source_sha256': hashlib.sha256(source.read_bytes()).hexdigest()})
    print(name + ': rejected at expected line', flush=True)

# These probes are deliberately recorded as gaps when accepted. Production
# getters and iterators return independent owners, never these references.
reference_probes = []
for name in ['escape_shared_text', 'escape_snapshot']:
    source = ROOT / 'modules/text/textbuffer/ownership_fixtures' / (name + '.v.txt')
    target = BUILD / (name + '.v')
    target.write_bytes(source.read_bytes())
    result, output = run(name, ['-check', '-no-skip-unused', str(target)])
    if result.returncode != 0:
        assert 'cannot return a reference to local storage' in output, output
    reference_probes.append({'fixture': str(source.relative_to(ROOT)),
                             'status': 'accepted_compiler_gap' if result.returncode == 0 else 'rejected_by_newer_compiler',
                             'exit_code': result.returncode,
                             'mitigation': 'Returned getters and Edits use independent owning values; production does not expose this reference escape.'})
    print(name + ': ' + reference_probes[-1]['status'], flush=True)

result, output = run('whole_module', ['-no-skip-unused', '-shared',
                                     '-o', str(BUILD / 'textbuffer.so'),
                                     str(ROOT / 'modules/text/textbuffer')])
assert result.returncode == 0, output

# Custom Drop replaces recursive field cleanup. Inspect the emitted destructor
# bodies as well as exercising Arc/Weak release counts, so ordinary payloads
# (including arrays inside shared subscription state) are covered too.
generated_c = BUILD / 'cleanup_behavior.c'
result, output = run('cleanup_codegen', ['-o', str(generated_c),
                                       str(ROOT / 'examples/text_buffer')])
assert result.returncode == 0, output
generated_lines = generated_c.read_text().splitlines()


def destructor_body(name):
    start = next(i for i, line in enumerate(generated_lines)
                 if line.startswith('void ' + name + '(') and line.endswith(' {'))
    end = next(i for i in range(start + 1, len(generated_lines))
               if generated_lines[i] == '}')
    return re.sub(r'\s+', '', '\n'.join(generated_lines[start:end + 1]))


buffer_drop = destructor_body('textbuffer__Buffer__drop')
for field in ['visible_text', 'deleted_text_value']:
    assert 'string__free(&((b->snapshot_value).' + field + '));' in buffer_drop
for field in ['fragments', 'insertions', 'insertion_slices']:
    assert 'array__free(&((b->snapshot_value).' + field + '));' in buffer_drop
assert '__v3_ownership_drop_textbuffer__UndoMap(&((b->snapshot_value).undo_map));' in buffer_drop
assert '__v3_ownership_drop_textbuffer__Global(&((b->snapshot_value).version_value));' in buffer_drop
assert 'string__free(&((b->history).base_text));' in buffer_drop
for field in ['operations', 'undo_stack', 'redo_stack']:
    assert 'array__free(&((b->history).' + field + '));' in buffer_drop
for field in ['deferred_ops', 'deferred_replicas', 'edit_resolvers',
              'version_resolvers', 'subscriptions']:
    assert 'array__free(&(b->' + field + '));' in buffer_drop
assert 'arc__Weak_textbuffer__SubscriptionCore__drop' in buffer_drop
subscription_drop = destructor_body('textbuffer__SubscriptionCore__drop')
assert '__v3_ownership_drop_textbuffer__PatchBatch' in subscription_drop
assert 'array__free(&(core->state->val.batches));' in subscription_drop
assert 'sync__RwMutex__lock' in subscription_drop and 'sync__RwMutex__unlock' in subscription_drop
sender_drop = destructor_body('textbuffer__WaitSender__drop')
assert 'arc__Atomic_int__drop(&sender->state);' in sender_drop
destructor_checks = {
    'buffer_snapshot_history_deferred_resolvers_and_weak_registry': 'explicit cleanup verified in generated C',
    'subscription_pending_batches': 'element and array cleanup verified inside shared lock',
    'wait_sender_atomic_owner': 'explicit Atomic drop verified',
    'shared_wrapper_allocation': 'V runtime limitation; no safe public destructor API',
    'empty_replacement_map_header': 'Previous version-map payload is destroyed; a fresh empty VMapData header remains after the custom destructor returns',
    'generated_c_sha256': hashlib.sha256(generated_c.read_bytes()).hexdigest(),
}
print('custom Drop payload cleanup: verified in generated C', flush=True)

binary = BUILD / 'behavior'
result, output = run('behavior_build', ['-o', str(binary), str(ROOT / 'examples/text_buffer')])
assert result.returncode == 0, output
executed = subprocess.run([str(binary)], cwd=ROOT, env=ENV,
                          capture_output=True, text=True, timeout=60)
output = executed.stdout + executed.stderr
(BUILD / 'behavior.log').write_text(output)
assert executed.returncode == 0, output
assert 'textbuffer: CRDT convergence, deferred operations, undo, anchors, history, Unicode and ownership checks passed' in output
assert not re.search(r'double[ -]free|double string\.free|AddressSanitizer|runtime error:', output, re.I), output
print(output, end='', flush=True)

compiler = Path(shutil.which(COMPILER) or COMPILER).absolute()
revision = subprocess.run(['git', '-C', str(compiler.parent), 'rev-parse', 'HEAD'],
                          capture_output=True, text=True, check=True).stdout.strip()
report = {
    'compiler_source_commit': revision,
    'compiler_binary_sha256': hashlib.sha256(compiler.read_bytes()).hexdigest(),
    'flags': FLAGS,
    'whole_module': {'compiled': True, 'all_declarations': True,
                     'flags': ['-no-skip-unused', '-shared']},
    'verified_ownership_rejections': negative,
    'compiler_reference_probes': reference_probes,
    'destructor_codegen_checks': destructor_checks,
    'positive_control': {'compiled': True, 'executed': True,
                         'exit_code': executed.returncode, 'output': output.strip(),
                         'binary_sha256': hashlib.sha256(binary.read_bytes()).hexdigest()},
    'coverage': [
        'Concurrent same-position insertion ordered by Lamport and replica, and concurrent insertion surviving deletion',
        'Multi-range replacement convergence, delayed dependencies, duplicate delivery and ordered deferred flushing',
        'Replicated undo/redo parity and historical text reconstruction',
        'Stable biased anchors across insertions/deletions, independent snapshots, branches and fast-forward snapshots',
        'Nested transactions, empty completion preserving redo, empty parent transaction, strict grouping threshold and finalization',
        'UTF-8 clipping, UTF-16 surrogate boundaries, row/character input, indentation, mutable chunk cursors and CRLF/lone-CR normalization',
        'Rust Unicode18 context-free lowercase expansion and Point/PointUtf16/OffsetUtf16 edit dimensions',
        'Oneshot edit/version/anchor readiness, explicit cancellation, repeated cancellation and Buffer destructor cancellation',
        'SharedText Arc clone counts, scope release, weak expiry and immutable snapshot isolation',
        'Buffer custom Drop releases history and deferred SharedText owners; repeated Drop, scope destruction, consuming snapshot extraction and resolved deferral have exact Arc counts',
        'Subscription publication/consumption and stable debug-key occurrence indices',
    ],
    'limitations': 'Returned-field and iterator loans are not enforced by this compiler, so public getters and iterators return independent owning copies. Subscription batch payloads are explicitly destroyed, but the compiler-created shared wrapper and the empty replacement version-map header remain runtime allocations under -gc none. Complete allocator-level reclamation is not claimed. Rope and SumTree are ordered-array/UTF-8 dependency adapters; complexity and allocation sharing differ. Native executor scheduling is a typed WaitTask.poll boundary. These checks validate the selected text source and dependencies, not a running Zed application.',
}
(validation_output(ROOT, 'text_buffer_ownership_validation.json')).write_text(json.dumps(report, indent=2) + '\n')
