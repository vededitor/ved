#!/usr/bin/env python3
"""Record the complete pinned rank-100 production translation and adapted comments."""
from repository_layout import repo_path
from pathlib import Path
import hashlib
import json
import re
import sys
from source_inventory import inventory, mask_rust
from check_translation import declarations, check
from audit_ranks_94_96_98 import closure_sites

ROOT = Path(__file__).resolve().parents[1]
SOURCE = 'crates/agent_ui/src/buffer_codegen.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
SHA = '7e0ce8feb696243b7a0047c4e3f4ec92a2ae2407e5f74db1d97cdb8398ddb308'
FUNCTIONS = {
    84: ['new_codegen'], 118: ['BufferCodegen.subscribe_to_alternative', 'BufferCodegen.forward_events'],
    127: ['BufferCodegen.active_completion'], 131: ['BufferCodegen.active_alternative'],
    135: ['BufferCodegen.language_name'], 139: ['BufferCodegen.status'],
    143: ['BufferCodegen.alternative_count'], 150: ['BufferCodegen.cycle_prev'],
    159: ['BufferCodegen.cycle_next'], 164: ['BufferCodegen.activate'],
    175: ['BufferCodegen.start'], 216: ['BufferCodegen.stop'], 222: ['BufferCodegen.undo'],
    234: ['BufferCodegen.buffer'], 238: ['BufferCodegen.old_buffer'],
    242: ['BufferCodegen.snapshot'], 246: ['BufferCodegen.edit_position'],
    250: ['BufferCodegen.diff'], 254: ['BufferCodegen.last_equal_ranges'],
    258: ['BufferCodegen.selected_text'], 262: ['BufferCodegen.session_id'],
    297: ['new_alternative'], 356: ['CodegenAlternative.language_name'],
    363: ['CodegenAlternative.set_active'], 385: ['CodegenAlternative.handle_buffer_event'],
    400: ['CodegenAlternative.last_equal_ranges'], 404: ['use_streaming_tools'],
    409: ['CodegenAlternative.start', 'resolve_context'],
    459: ['build_request_tools', 'transformation_prompt', 'resolve_context'],
    570: ['build_request', 'transformation_prompt', 'resolve_context'],
    654: ['CodegenAlternative.handle_stream', 'initialize_text', 'step_generation',
          'accept_chunk', 'push_diff', 'finish_diff', 'apply_diff_batch', 'finish_text',
          'mark_latency', 'drain_filter', 'CodegenAlternative.poll'],
    950: ['CodegenAlternative.current_completion'], 964: ['CodegenAlternative.selected_text'],
    968: ['CodegenAlternative.stop'], 980: ['CodegenAlternative.undo'],
    989: ['apply_edits'], 1016: ['reapply_line_based_diff'], 1075: ['reapply_batch_diff'],
    1140: ['CodegenAlternative.handle_completion', 'preamble_event', 'remaining_event',
           'process_tool_use', 'finish_status', 'step_generation', 'CodegenAlternative.poll'],
    1510: ['new_strip_invalid_spans'], 1528: ['StripInvalidSpans.poll_next'],
    1625: ['prefixes'], 1636: ['Diff.is_empty'],
}

COMMENT_GROUPS = [
    (47, 52, 'types.v', 'pub struct FailureMessageInput', ['process_tool_use'],
     'Use failure_message when the request is unclear, ambiguous, nonsensical,\n'
     'or impossible to satisfy by editing only the marked rewrite section. Its\n'
     'message explains the limitation or asks the user for clarification.'),
    (57, 62, 'types.v', 'pub struct RewriteSectionInput', ['process_tool_use'],
     'rewrite_section replaces the text inside <rewrite_this> tags. Call it only\n'
     'when the request is understood and can be fulfilled within that section;\n'
     'replacement_text owns the new section text and defaults to an empty string.'),
    (416, 416, 'alternative.v', 'core.data.description = Text{}', ['CodegenAlternative.start'],
     'Starting a new generation clears the prior explanation and failure.'),
    (453, 453, 'alternative.v', 'strip_spans: !tools', ['CodegenAlternative.start'],
     'Ordinary text streams strip invalid spans; tool replacement text does not.'),
    (667, 669, 'generation.v', 'state.snapshot = snapshot(host, &state.buffer)!', ['initialize_text'],
     'Refresh the snapshot and resolve both anchors again before reading selected\n'
     'text. Losing editor focus can save and reformat the document in the meantime,\n'
     'as described in https://github.com/zed-industries/zed/issues/39088.'),
    (683, 683, 'generation.v', 'generation.suggested_indent =', ['initialize_text'],
     'Begin with the indentation suggested for the first selected line, falling\n'
     'back to that line\'s actual indentation when no suggestion is available.'),
    (690, 694, 'generation.v', 'if generation.suggested_indent.len == 0', ['initialize_text'],
     'If the first line has no space indentation, inspect the following selected\n'
     'lines. Prefer tab indentation when any selected line uses tabs.'),
    (817, 818, 'generation.v', 'if generation.line_indent < 0 {\n\t\t\t\t// An empty line', ['accept_chunk'],
     'An empty line may leave its leading whitespace buffered. Clear that buffer\n'
     'at the newline so it cannot become indentation for the following line.'),
    (907, 909, 'generation.v', 'reapply_batch_diff(host, mut state) or {', ['finish_text'],
     'After the streaming edit queue ends, replace the provisional line diff with\n'
     'a regular diff of the complete buffers. Wait for that diff even if the stream\n'
     'failed; there are no further streaming hunks that could race with it.'),
    (995, 995, 'diff.v', 'core.api.finalize_transaction(core.id, buffer)!', ['apply_edits'],
     'Finalize the last transaction before starting an agent edit so user changes\n'
     'are never grouped with generated changes.'),
    (1004, 1004, 'diff.v', 'core.api.merge_transactions(', ['apply_edits'],
     'Merge every later agent-edit transaction into the first transformation\n'
     'transaction, preserving one undo step for the generated replacement.'),
    (1152, 1153, 'alternative.v', 'pub fn (alternative &CodegenAlternative) handle_completion', ['CodegenAlternative.handle_completion', 'CodegenAlternative.stop'],
     'Keep completion-event preprocessing in the owned generation. Stop or a\n'
     'matching undo cancels it even while the stream has not produced rewrite text.'),
    (1476, 1476, 'generation.v', 'generation.phase = .text\n\t\t\t\t\tgeneration.has_usage', ['preamble_event'],
     'Tool replacement text bypasses StripInvalidSpans; it is already the exact\n'
     'replacement payload rather than a Markdown-wrapped text completion.'),
]


def write(suffix, value):
    (repo_path(ROOT, Path("docs") / (f'buffer_codegen_{suffix}.json'))).write_text(
        json.dumps(value, indent=2, ensure_ascii=False)+'\n')


def record(path):
    raw = path.read_bytes()
    assert hashlib.sha256(raw).hexdigest() == SHA, 'source differs from the pinned revision'
    inv = inventory(path, True, True, True, True)
    inv['file'] = SOURCE
    assert len(inv['functions']) == 45 and len(inv['comments']) == 26
    assert sum(not f['test_only'] for f in inv['functions']) == 43
    assert inv['production_sections'] == [{'start_line': 1, 'end_line': 1640}]
    write('source_inventory', inv)
    found = declarations('buffercodegen')
    for filename in {group[2] for group in COMMENT_GROUPS}:
        target = ROOT / 'modules/agent/buffercodegen' / filename
        value = re.sub(r'^[ \t]*// BEGIN adapted buffer_codegen L\d+-L\d+\n.*?^[ \t]*// END adapted buffer_codegen\n', '', target.read_text(), flags=re.M | re.S)
        target.write_text(value)
    translated = {}
    for first, last, filename, anchor, symbols, explanation in COMMENT_GROUPS:
        target = ROOT / 'modules/agent/buffercodegen' / filename
        value = target.read_text()
        position = value.find(anchor)
        assert position >= 0, (filename, anchor)
        position = value.rfind('\n', 0, position) + 1
        indent = re.match(r'[ \t]*', value[position:])[0]
        marker = f'BEGIN adapted buffer_codegen L{first}-L{last}'
        block = indent+'// '+marker+'\n'+'\n'.join(indent+'// '+line for line in explanation.splitlines())+'\n'+indent+'// END adapted buffer_codegen\n'
        target.write_text(value[:position]+block+value[position:])
        for line in range(first, last+1):
            translated[line] = {'translated_v_file': 'buffercodegen/'+filename,
                                'translated_marker': marker, 'translated_comment': explanation,
                                'implementation_symbols': symbols}

    def targets(symbols):
        assert all(symbol in found for symbol in symbols), [s for s in symbols if s not in found]
        return {'v_symbols': symbols, 'v_files': sorted({found[s] for s in symbols})}

    def enclosing(line):
        return next(f for f in inv['functions'] if f['source_line'] <= line <= f['end_line'])

    functions = []
    for function in inv['functions']:
        item = {key: function[key] for key in ('source_line', 'end_line', 'rust_owner', 'rust_name')}
        if function['test_only']:
            item.update(status='excluded_test', v_symbols=[], v_files=[], reason='test/test-support helper excluded by top 200.txt scope policy')
        else:
            item.update(status='translated', **targets(FUNCTIONS[function['source_line']]))
        functions.append(item)
    production = ''.join(raw.decode().splitlines(keepends=True)[:1640])
    masked, _ = mask_rust(production)
    macros = []
    for match in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]', masked):
        line = masked[:match.start()].count('\n')+1
        fn = enclosing(line)
        if fn['test_only']: continue
        macros.append({'source_line': line, 'rust_name': match[1]+'!', 'status': 'translated', **targets(FUNCTIONS[fn['source_line']])})
    ownership = ('Owned captures live in Generation until the explicit poll continuation finishes or is cancelled. '
                 'Arc clones retain native/entity identity, WeakAlternative never retains the entity, '
                 'read inputs borrow and independent returned snapshots clone. Local stream/branch/loop logic executes in V.')
    closures = []
    for line, start, end in closure_sites(masked):
        fn = enclosing(line)
        if fn['test_only']: continue
        closures.append({'source_line': line, 'source_parameters': production[start:end],
                         'status': 'translated', 'ownership': ownership, **targets(FUNCTIONS[fn['source_line']])})
    async_blocks = []
    for match in re.finditer(r'\basync\s+(?:move\s+)?\{', masked):
        line = masked[:match.start()].count('\n')+1
        fn = enclosing(line)
        if fn['test_only']: continue
        async_blocks.append({'source_line': line, 'status': 'translated', 'ownership': ownership, **targets(FUNCTIONS[fn['source_line']])})
    derives = []
    for match in re.finditer(r'#\[derive\([^]]*\)\]', masked):
        line = masked[:match.start()].count('\n')+1
        derives.append({'source_line': line, 'status': 'translated', 'v_files': ['buffercodegen/types.v', 'buffercodegen/native.v'],
                        'adaptation': 'Copy/Clone become scalar enums or IClone records; empty Diff supplies Default. Tool-field string defaults are empty. Serde partial-input parsing and normalized JsonSchema are explicit LanguageModelToolUseInput/tool_schema dependency adapters.'})
    write('translation_map', {'source': SOURCE, 'commit': COMMIT, 'module': 'buffercodegen',
          'functions': functions, 'macros': macros, 'closures': closures, 'derives': derives,
          'async_blocks': async_blocks, 'ownership_adaptations': {
              'mode': 'Unmodified V -ownership; owned aggregate moves, scoped & inputs, mut state transitions.',
              'shared': 'Host, Resource and CodegenAlternative use real sync.arc.Arc; WeakAlternative uses sync.arc.Weak and cannot resurrect the last owner.',
              'lifetime': 'BufferCodegen.active_alternative returns a retained Arc lease instead of an unenforced raw reference into an owning array. Other Rust App-scoped views return independent snapshots or retained Arc leases because a lock guard cannot escape; explicit &Resource borrows are statically checked.',
              'cancellation': 'Generation owns context, stream, diff engine, snapshots, model and request. Stop/undo/drop release its owners. Private entity state is serialized under its shared lock.',
              'destruction': 'Actual owned fields are reset or explicitly dropped. The sole native shim releases the private shared lock wrapper after the last Arc owner destroys its payload; it changes no borrow/move checks.',
              'scheduler': 'poll is the foreground continuation; native callbacks supply context/stream readiness. Buffer mutations and batch line_diff callbacks complete their dependency operations before returning, preserving event order.',
          }})
    ledger = 'buffercodegen/source_comments.v'
    lines = ['// SPDX-License-Identifier: GPL-3.0-or-later',
             '// Copyright Zed Industries, Inc. Original production comments retained verbatim.',
             'module buffercodegen', '']
    comments = []
    for index, comment in enumerate(inv['comments'], 1):
        marker = f"buffer_codegen.rs:L{comment['line']}:C{index:03d}"
        lines += ['// '+marker]+['// '+line for line in comment['text'].splitlines()]+['']
        adapted = translated[comment['line']]
        comments.append({'source_line': comment['line'], 'text': comment['text'], 'marker': marker,
                         'v_file': ledger, 'v_files': [ledger, adapted['translated_v_file']], **adapted})
    (repo_path(ROOT, ledger)).write_text('\n'.join(lines).rstrip()+'\n')
    write('comment_preservation', {'source': SOURCE, 'comments': comments})
    write('upstream', {'rank': 100, 'repository': 'https://github.com/zed-industries/zed',
          'commit': COMMIT, 'path': SOURCE, 'url': f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}',
          'git_blob': hashlib.sha1(b'blob '+str(len(raw)).encode()+b'\0'+raw).hexdigest(),
          'sha256': SHA, 'bytes': len(raw), 'lines': raw.count(b'\n'),
          'production_sections': inv['production_sections'], 'production_functions': 43,
          'interface_declarations': 0, 'production_comments': 26,
          'production_macros': len(macros), 'closures': len(closures), 'derives': len(derives),
          'separate_async_blocks': len(async_blocks), 'excluded_test_helpers': 2,
          'excluded_inline_test_modules': inv['excluded_inline_test_modules'],
          'license': 'GPL-3.0-or-later', 'license_source': 'crates/agent_ui/Cargo.toml'})
    assert check('buffercodegen', 'buffer_codegen_translation_map.json', 'buffer_codegen_source_inventory.json', 43)
    print(f'Recorded rank 100: 43 bodies, 2 excluded helpers, 26 comments, {len(macros)} macros, {len(closures)} closures, {len(derives)} derives, {len(async_blocks)} async blocks.')


if __name__ == '__main__':
    record(Path(sys.argv[1]))
