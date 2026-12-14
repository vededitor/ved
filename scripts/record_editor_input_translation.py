#!/usr/bin/env python3
"""Reproduce rank 79 source provenance, function/capture maps and comment ledger."""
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
SOURCE = 'crates/editor/src/input.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
SHA = '75c4dd580475b0580665d8d36bd90b4b9a4b0f1e5ff96c38ab2223813ba50d5d'
FREE = {'comment_prefix_range', 'comment_suffix_range', 'is_list_prefix_row',
        'insert_extra_newline_brackets', 'insert_extra_newline_tree_sitter',
        'comment_delimiter_for_newline', 'documentation_delimiter_for_newline',
        'logical_indent_for_newline', 'list_delimiter_for_newline'}
SUPPORT = {
    'handle_input': ['Editor.closing_quote', 'Editor.apply', 'Editor.select', 'Editor.format'],
    'newline': ['Editor.apply', 'Editor.select'],
    'newline_above': ['Editor.newline_neighbor'],
    'newline_below': ['Editor.newline_neighbor'],
    'delete_to_previous_word_start': ['Editor.delete_by_movement'],
    'delete_to_previous_subword_start': ['Editor.delete_by_movement'],
    'delete_to_next_word_end': ['Editor.delete_by_movement'],
    'delete_to_next_subword_end': ['Editor.delete_by_movement'],
    'observe_pending_input': ['Editor.pending_input_transaction', 'Editor.copy_highlights'],
    'replace_text_in_range': ['Editor.replace_text_transaction', 'Editor.relative_replacement', 'Editor.select_utf16'],
    'replace_and_mark_text_in_range': ['Editor.replace_and_mark_transaction', 'Editor.relative_replacement', 'Editor.select_utf16'],
}


def write(suffix, value):
    (repo_path(ROOT, Path("docs") / (f'editor_input_{suffix}.json'))).write_text(json.dumps(value, indent=2, ensure_ascii=False)+'\n')


def symbols(function):
    name = function['rust_name']
    first = name if name in FREE else 'NewlineConfig.has_extra_line' if name == 'has_extra_line' else 'Editor.'+name
    return [first, *SUPPORT.get(name, [])]


def record(path):
    raw = path.read_bytes()
    assert hashlib.sha256(raw).hexdigest() == SHA
    inv = inventory(path, True, True, True, True)
    inv['file'] = SOURCE
    assert len(inv['functions']) == 54
    assert sum(not f['test_only'] for f in inv['functions']) == 52
    assert len(inv['comments']) == 116
    write('source_inventory', inv)
    declared = declarations('editorinput')
    def target(names):
        assert names and all(n in declared for n in names), names
        return {'v_symbols': names, 'v_files': sorted({declared[n] for n in names})}

    functions = []
    for f in inv['functions']:
        mapped = {k: f[k] for k in ('source_line', 'end_line', 'rust_owner', 'rust_name')}
        if f['test_only']:
            mapped.update(status='excluded_test', v_symbols=[], v_files=[], reason='existing top50 test/test-support exclusion policy')
        else:
            mapped.update(status='translated', **target(symbols(f)))
        functions.append(mapped)

    def owner(line):
        containing = [f for f in inv['functions'] if f['source_line'] <= line <= f['end_line']]
        if containing:
            return min(containing, key=lambda f: f['end_line']-f['source_line'])
        # Item documentation attaches to the immediately following declaration.
        return next((f for f in inv['functions'] if f['source_line'] >= line and not f['test_only']), inv['functions'][-1])

    def mapped(line):
        f = owner(line)
        if f['test_only']: return {'status':'excluded_test','v_symbols':[],'v_files':[]}
        return {'status':'translated', **target(symbols(f))}

    # Source comments remain exact in a separate ledger. Adapted comments are
    # kept with their translated declarations, and never count as implementation.
    ledger = 'editorinput/source_comments.v'
    lines = ['// SPDX-License-Identifier: GPL-3.0-or-later',
             '// Copyright Zed Industries, Inc. Original production comments.',
             'module editorinput', '']
    comment_records = []
    grouped = {}
    for i, c in enumerate(inv['comments'], 1):
        marker = f"input.rs:L{c['line']}:C{i:03d}"
        lines += ['// '+marker] + ['// '+line for line in c['text'].splitlines()] + ['']
        f = owner(c['line'])
        names = symbols(f)
        translated_file = declared[names[0]]
        prose = re.sub(r'^\s*/{2,3}\s?', '', c['text'], flags=re.M)
        prose = prose.replace('language::BufferSnapshot::block_comment_closing_indent', 'Snapshot.closing_indents')
        prose = prose.replace('`map` above', '`snapshot` above')
        translated = '// input.rs:L'+str(c['line'])+' — translated comment\n'+'\n'.join('// '+line for line in prose.splitlines())
        comment_records.append({'source_line':c['line'],'text':c['text'],'marker':marker,
            'v_file':ledger,'translated_v_file':translated_file,'translated_comment':translated,
            'implementation_symbols':names})
        grouped.setdefault((translated_file,names[0]), []).append(translated)
    (repo_path(ROOT, ledger)).write_text('\n'.join(lines).rstrip()+'\n')
    for (file, symbol), comments in grouped.items():
        content = (repo_path(ROOT, file)).read_text()
        marker = '// BEGIN TRANSLATED INPUT COMMENTS '+symbol
        ending = '// END TRANSLATED INPUT COMMENTS '+symbol
        content = re.sub(re.escape(marker)+r'.*?'+re.escape(ending)+r'\n', '', content, flags=re.S)
        method = symbol.split('.')[-1]
        pattern = re.compile(r'^(?:pub\s+)?fn\s+(?:\([^\n]*\)\s+)?'+re.escape(method)+r'\(', re.M)
        match = pattern.search(content)
        assert match, symbol
        block = marker+'\n'+'\n'.join(comments)+'\n'+ending+'\n'
        content = content[:match.start()]+block+content[match.start():]
        (repo_path(ROOT, file)).write_text(content)
    write('comment_preservation', {'source':SOURCE,'comments':comment_records})
    source = raw.decode()
    masked, _ = mask_rust(source)
    line_at = lambda pos: masked[:pos].count('\n')+1
    macros = [{'source_line':line_at(m.start()),'rust_name':m[1]+'!',**mapped(line_at(m.start()))}
              for m in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]',masked)]
    ownership = ('All source-local iterator and transaction closures execute as scoped V loops/method calls borrowing Editor/Snapshot. '
        'Edit plans, range arrays, new selections and version snapshots are concrete owned payloads moved into edit APIs or retained until completion. '
        'Text clones retain real sync.arc allocations; shared Host owns the native context. '
        'Optional highlight arrays are inspected through an immutable receiver and explicitly cloned, preserving the original fields. '
        'The external on-type-formatting task owns its native captures, and FormatTask transfers a real Host clone on successful detach or cancels/releases on drop. '
        'No callback retains a borrowed V parameter and no function-pointer capture is used as an ownership substitute.')
    closures = [{'source_line':line,'source_parameters':source[start:end],'ownership':ownership,**mapped(line)}
                for line,start,end in closure_sites(masked)]
    async_blocks = [{'source_line':line_at(m.start()),'ownership':ownership,**mapped(line_at(m.start()))}
                    for m in re.finditer(r'\basync\s+(?:move\s+)?\{',masked)]
    derives = [{'source_line':line_at(m.start()),'status':'translated','v_files':['editorinput/types.v'],
                'adaptation':'Rust Debug on NewlineConfig maps to V struct and enum formatting; the active tag and its owned continuation, optional indentation and flags are retained.'}
               for m in re.finditer(r'#\[derive\([^]]*\)\]',masked)]
    write('translation_map', {'source':SOURCE,'commit':COMMIT,'module':'editorinput','functions':functions,
        'macros':macros,'closures':closures,'async_blocks':async_blocks,'derives':derives,
        'ownership_adaptations':{'mode':'Unmodified V -ownership; all translated declarations compiled; no unsafe blocks or checker bypasses.',
            'owners':'Editor, edit requests/results and formatting tasks are unique owning values. Snapshots/arrays/strings are owned values with explicit clones at retention boundaries.',
            'shared':'Rust Arc<str> is Text wrapping sync.arc.Arc[string]. Host clones retain one real native context allocation.',
            'borrows':'Immutable source methods use & receivers and & parameters; mutations use mut Editor. Snapshot accessor results are scalar copies or independent owned snapshots. Text.copy_string returns an independent owned snapshot; no borrowed Arc payload is exposed because the pinned compiler accepts moving a wrapper while its returned payload borrow is live.',
            'callbacks':ownership,
            'adapters':'NativeApi supplies only sibling/native buffer, GPUI, syntax, language classifier, regex, emoji, movement, snippet, formatting, JSX and executor primitives. Missing implementations fail explicitly. Versioned linked-buffer ranges must retain their original source revision.'}})
    blob = lambda b: hashlib.sha1(b'blob '+str(len(b)).encode()+b'\0'+b).hexdigest()
    cargo = path.parents[1]/'Cargo.toml'
    cargo_raw = cargo.read_bytes()
    assert b'license = "GPL-3.0-or-later"' in cargo_raw
    write('upstream', {'rank':79,'repository':'https://github.com/zed-industries/zed','commit':COMMIT,'path':SOURCE,
        'url':f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}', 'sha256':SHA,'git_blob':blob(raw),
        'bytes':len(raw),'lines':raw.count(b'\n'),'production_sections':inv['production_sections'],
        'production_functions':52,'interface_declarations':0,'production_comments':116,
        'production_macros':sum(m['status']!='excluded_test' for m in macros),
        'closures':sum(c['status']!='excluded_test' for c in closures),'derives':len(derives),
        'separate_async_blocks':sum(a['status']!='excluded_test' for a in async_blocks),
        'excluded_test_helpers':2,'excluded_inline_test_modules':inv['excluded_inline_test_modules'],
        'license':'GPL-3.0-or-later','license_source':'crates/editor/Cargo.toml','cargo_git_blob':blob(cargo_raw)})
    assert check('editorinput','editor_input_translation_map.json','editor_input_source_inventory.json',52)
    print('editorinput: source provenance, 52 production bodies, 116 comments and capture maps recorded')


if __name__ == '__main__':
    supplied = Path(sys.argv[1])
    record(supplied/SOURCE if supplied.is_dir() else supplied)
