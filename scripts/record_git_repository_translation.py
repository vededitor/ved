#!/usr/bin/env python3
"""Reproduce rank-33 source provenance and complete V translation traceability."""
from repository_layout import repo_path
from pathlib import Path
import hashlib
import json
import re
import sys

from source_inventory import inventory, mask_rust
from check_translation import declarations, check, check_ranked_comments_and_macros
from audit_ranks_94_96_98 import closure_sites

ROOT = Path(__file__).resolve().parents[1]
SOURCE = 'crates/git/src/repository.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
SHA = '80552bf52ae46907fdee89d47b897d3a853b11da84cb1d47402a4b5291e93670'
BLOB = 'be442f7af725053d97afb8d79c1ebdee0f89cb7f'
STEM = 'git_repository'
MODULE = 'gitrepository'


def write(suffix, value):
    (repo_path(ROOT, Path("docs") / (f'{STEM}_{suffix}.json'))).write_text(
        json.dumps(value, indent=2, ensure_ascii=False) + '\n')


def symbols(function):
    owner, name = function['rust_owner'], function['rust_name']
    if function['test_only']:
        return []
    if name == 'fmt':
        return [{'impl std::fmt::Display for FetchOptions': 'FetchOptions.str',
                 'impl std::fmt::Debug for dyn GitRepository': 'repository_debug',
                 'impl std::fmt::Debug for RepoPath': 'RepoPath.str'}[owner]]
    if owner.startswith('pub trait GitRepository'):
        if name == 'check_access': return ['default_check_access']
        if name == 'git_binary_path': return ['default_git_binary_path']
        if not function.get('declaration_only'): return ['default_' + name, 'RealGitRepository.' + name]
        return ['GitRepository.' + name, 'RealGitRepository.' + name]
    if owner == 'impl RealGitRepository' and name == 'new':
        return ['read_worktree_git_dir', 'read_common_git_dir', 'RealGitRepository.new']
    if owner == 'impl GitRepository for RealGitRepository':
        return ['RealGitRepository.' + name]
    if owner == 'free': return [name]
    if 'RepoPathDescendants' in owner: return ['RepoPathDescendants.cmp_cursor']
    if owner.startswith('impl AsRef'): return ['RepoPath.as_ref']
    if name == 'from': return ['UpstreamTracking.from']
    return [owner.split(' for ')[-1].removeprefix('impl ') + '.' + name]


def adaptation(text):
    lines = []
    for line in text.splitlines():
        line = re.sub(r'^\s*//[/!]?[ ]?', '', line)
        line = re.sub(r'^\s*/\*\*?[ ]?|\*/\s*$', '', line)
        line = line.replace('SmallVec', 'V array').replace('Vec<', 'array of ')
        line = line.replace('Some(commit)', 'a present commit').replace('None', 'an absent value')
        line = line.replace('Some(askpass)', 'an owning askpass delegate')
        line = line.replace('BoxFuture', 'an awaited native operation')
        line = line.replace('`self.envs`', '`git.environment`')
        line = line.replace('`build_command`', '`GitBinary.build_command`')
        line = line.replace('select_biased!', 'the askpass-first polling loop')
        lines.append(line)
    return '\n'.join(lines).strip('\n')


def record(source_path):
    raw = source_path.read_bytes()
    assert hashlib.sha256(raw).hexdigest() == SHA, 'wrong pinned repository.rs'
    assert hashlib.sha1(b'blob ' + str(len(raw)).encode() + b'\0' + raw).hexdigest() == BLOB
    inv = inventory(source_path, True, True, True, True)
    inv['file'] = SOURCE
    assert len(inv['functions']) == 216 and len(inv['comments']) == 222
    assert inv['production_sections'] == [{'start_line': 1, 'end_line': 4275}]
    write('source_inventory', inv)
    declared = declarations(MODULE)

    def targets(names):
        assert names and all(name in declared for name in names), names
        return {'v_symbols': names, 'v_files': sorted({declared[name] for name in names})}

    def owner_at(line, allow_test=True):
        eligible = [f for f in inv['functions'] if allow_test or not f['test_only']]
        owners = [f for f in eligible if f['source_line'] <= line <= f['end_line']]
        if owners: return min(owners, key=lambda f: f['end_line'] - f['source_line'])
        return next((f for f in eligible if f['source_line'] >= line), eligible[-1])

    functions = []
    for function in inv['functions']:
        entry = {key: function[key] for key in ('rust_owner', 'rust_name', 'source_line', 'end_line')}
        if function['test_only']:
            entry.update(status='excluded_test', v_symbols=[], v_files=[])
        else:
            entry.update(status='translated', **targets(symbols(function)))
            if function.get('declaration_only'):
                entry['mapping_kind'] = 'typed_repository_interface_implementation'
        functions.append(entry)

    # Keep original source comments and V terminology at implementation sites.
    # Consecutive source comment lines form paragraphs, including blank doc lines.
    groups = []
    for comment in inv['comments']:
        if groups and comment['line'] <= groups[-1][-1]['line'] + len(groups[-1][-1]['text'].splitlines()):
            groups[-1].append(comment)
        else:
            groups.append([comment])
    translated = {}
    insertions = {}
    for group in groups:
        start, end = group[0]['line'], group[-1]['line']
        function = owner_at(start, False)
        symbol = symbols(function)[-1]
        path = declared[symbol]
        marker = f'repository.rs adapted L{start}-L{end}'
        text = adaptation('\n'.join(comment['text'] for comment in group))
        assert text, group
        # Name the V allocation policy accurately for the one SmallVec rationale.
        if 'avoid allocations' in text and 'V array' in text:
            text = 'Most commits have a single parent. The V parents array owns its Oid values;\n' \
                   'SmallVec\'s inline-allocation optimization is a Rust dependency detail.'
        block = '// ' + marker + '\n' + '\n'.join(('// ' + line).rstrip() for line in text.splitlines()) + '\n// end ' + marker + '\n'
        insertions.setdefault((path, symbol), []).append(block)
        for comment in group:
            translated[comment['line']] = {
                'implementation_symbols': [symbol], 'translated_v_file': path,
                'translated_marker': marker, 'translated_comment': text,
            }
    rx = re.compile(r'^(?:pub\s+)?fn\s+(?:\(([^\n]*?)\)\s+)?(?:(\w+)\.)?(\w+)(?:\[[^\n]*?\])?\(', re.M)
    for path in sorted({path for path, _ in insertions}):
        file = repo_path(ROOT, path)
        text = re.sub(r'^// repository\.rs adapted L\d+-L\d+\n.*?^// end repository\.rs adapted L\d+-L\d+\n', '', file.read_text(), flags=re.M | re.S)
        edits = []
        for match in rx.finditer(text):
            receiver = match[1].split('[', 1)[0].split()[-1].lstrip('&') if match[1] else match[2]
            symbol = (receiver + '.' if receiver else '') + match[3]
            if (path, symbol) in insertions:
                edits.append((match.start(), ''.join(insertions[(path, symbol)])))
        for offset, block in reversed(edits): text = text[:offset] + block + text[offset:]
        file.write_text(text)

    ledger = MODULE + '/source_comments.v'
    lines = ['// SPDX-License-Identifier: GPL-3.0-or-later',
             '// Copyright Zed Industries, Inc. Original repository.rs comments retained verbatim.',
             'module ' + MODULE, '']
    comments = []
    for index, comment in enumerate(inv['comments'], 1):
        marker = f"repository.rs:L{comment['line']}:C{index:03d}"
        lines += ['// ' + marker] + ['// ' + line for line in comment['text'].splitlines()] + ['']
        comments.append({'source_line': comment['line'], 'text': comment['text'], 'marker': marker,
                         'v_file': ledger, 'v_files': [ledger], **translated[comment['line']]})
    (repo_path(ROOT, ledger)).write_text('\n'.join(lines))
    write('comment_preservation', {'source': SOURCE, 'comments': comments})

    production = ''.join(raw.decode().splitlines(keepends=True)[:4275])
    masked, _ = mask_rust(production)
    def site(line):
        owner = owner_at(line)
        if owner['test_only']:
            return {'source_line': line, 'status': 'excluded_test', 'v_symbols': [], 'v_files': []}
        return {'source_line': line, 'status': 'translated', **targets(symbols(owner))}

    macros = []
    for match in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]', masked):
        line = masked[:match.start()].count('\n') + 1
        macros.append({**site(line), 'rust_name': match[1] + '!'})
    ownership = (
        'Immediate iteration closures borrow their inputs and copy Oid/scalar values. '
        'Native await boundaries are blocking typed calls: Command owns argv/environment, '
        'Process retains its Arc-backed Host until cleanup, and results move to the caller. '
        'All Git control flow remains in V. Background/main executor selection is explicit. '
        'The commit-reader scheduler takes ownership of GitBinary; bounded request and oneshot '
        'channel primitives carry move-only requests and owned replies. Graph chunks own Arc '
        'leases; sender cancellation and child EOF are handled by the translated loops.')
    closures = []
    for line, start, end in closure_sites(masked):
        entry = {**site(line), 'source_parameters': production[start:end]}
        if entry['status'] != 'excluded_test':
            entry['ownership'] = ownership
            if 3744 <= line <= 3777:
                entry['ownership'] = ('with_temp_index exclusively borrows GitBinary. The callback borrows '
                                      'it for one call, owns its captured staged-parent string, and returns '
                                      'an owned result. A defer resets the option and deletes the temporary '
                                      'index on both success and error.')
        closures.append(entry)
    async_blocks = []
    for match in re.finditer(r'\basync\s+(?:move\s+)?\{', masked):
        line = masked[:match.start()].count('\n') + 1
        entry = site(line)
        if entry['status'] != 'excluded_test': entry['ownership'] = ownership
        async_blocks.append(entry)
    derives = []
    for match in re.finditer(r'#\[derive\([^]]*\)\]', masked):
        line = masked[:match.start()].count('\n') + 1
        owner = owner_at(line, False)
        derives.append({'source_line': line, 'status': 'translated', **targets(symbols(owner)),
            'adaptation': 'Scalar enums/Oid/flags use Copy and value equality. Owning string/array records '
                          'declare IClone. RepoPath.clone retains its Arc allocation, while comparisons '
                          'and sorted history sets use normalized path text. Native opaque resources '
                          'have explicit Drop lifetimes. Display/error methods preserve their source text; '
                          'serialization/schema derives remain typed integration boundaries.'})
    write('translation_map', {'source': SOURCE, 'commit': COMMIT, 'module': MODULE,
        'functions': functions, 'macros': macros, 'closures': closures, 'async_blocks': async_blocks,
        'derives': derives, 'ownership_adaptations': {
            'mode': 'Unmodified V -ownership with -gc none, checked across every declaration.',
            'borrows': 'Read-only operations use & receivers and borrowed arguments; mutations use mut. '
                       'RepoPath.as_ref returns an owning Arc lease and deref an independent immutable snapshot. '
                       'Cursor borrows are checked; text getters return independent owning strings.',
            'shared': 'RepoPath, graph commits, native hosts, askpass delegates and help cache use real '
                      'sync.arc.Arc. Trust uses sync.arc.Atomic[bool]. Help cache uses a locked shared state.',
            'resources': 'Process, askpass session, channel senders and reader task use Drop; all retain '
                         'their native host. Lexical drop_owned guards cover native callback escape paths. CommitDataRequest is explicitly Owned so a reply sender '
                         'cannot be copied. Temporary-index cleanup runs even on callback errors.',
            'async': ownership,
            'dependencies': 'Only filesystem/process/executor/channel operations, askpass primitives '
                            'and sibling status/diff/blame/binary-header functions have native adapters. '
                            'Missing required operations fail explicitly; no Git operation is reported '
                            'successful without its process result.'}})
    cargo = (source_path.parents[1] / 'Cargo.toml').read_bytes()
    write('upstream', {'rank': 33, 'repository': 'https://github.com/zed-industries/zed',
        'commit': COMMIT, 'path': SOURCE, 'url': f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}',
        'git_blob': BLOB, 'sha256': SHA, 'bytes': len(raw), 'lines': raw.count(b'\n'),
        'production_sections': inv['production_sections'], 'production_functions': 152,
        'interface_declarations': 62, 'excluded_helpers': 2, 'production_comments': 222,
        'production_macros': sum(m['status'] == 'translated' for m in macros),
        'closures': sum(m['status'] == 'translated' for m in closures),
        'derives': len(derives), 'separate_async_blocks': sum(m['status'] == 'translated' for m in async_blocks),
        'excluded_inline_test_modules': inv['excluded_inline_test_modules'], 'license': 'GPL-3.0-or-later',
        'license_source': 'crates/git/Cargo.toml',
        'cargo_git_blob': hashlib.sha1(b'blob ' + str(len(cargo)).encode() + b'\0' + cargo).hexdigest(),
        'cargo_sha256': hashlib.sha256(cargo).hexdigest()})
    dependency_paths = ['crates/path/src/path.rs', 'crates/path/src/rel_path.rs',
                        'crates/path/src/path_component.rs', 'crates/path/src/windows_prefix.rs',
                        'crates/util/src/paths.rs']
    dependency_root = source_path.parents[3]
    if all((dependency_root / name).is_file() for name in dependency_paths):
        dependency_records = []
        for name in dependency_paths:
            data = (dependency_root / name).read_bytes()
            dependency_records.append({'path': name, 'bytes': len(data),
                'sha256': hashlib.sha256(data).hexdigest(),
                'git_blob': hashlib.sha1(b'blob ' + str(len(data)).encode() + b'\0' + data).hexdigest(),
                'url': f'https://github.com/zed-industries/zed/blob/{COMMIT}/{name}'})
        write('dependencies', {'commit': COMMIT, 'sources': dependency_records,
            'scope': 'Exact relative-path validation, Windows/Unix component semantics, '
                     'styled joins and metadata lexical normalization used by repository.rs.'})
    assert check(MODULE, STEM + '_translation_map.json', STEM + '_source_inventory.json', 214)
    assert check_ranked_comments_and_macros(MODULE, STEM, 'repository.rs', 222, 4275)
    print(f'Recorded rank 33: 152 bodies, 62 signatures, 2 excluded helpers, 222 comments; '
          f'{len(macros)} macros, {len(closures)} closures, {len(derives)} derives, {len(async_blocks)} async blocks.')


if __name__ == '__main__':
    record(Path(sys.argv[1]))
