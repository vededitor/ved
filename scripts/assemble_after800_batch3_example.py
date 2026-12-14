#!/usr/bin/env python3
"""Combine imported positive controls while retaining their calls/assertions."""
from __future__ import annotations
from repository_layout import module_import, repo_path
import argparse
import json
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[1]
TOKEN = re.compile(r"//[^\n]*|/\*.*?\*/|'(?:\\.|[^'\\])*'|\"(?:\\.|[^\"\\])*\"|"
                   r"`(?:\\.|[^`\\])*`|[A-Za-z_]\w*", re.DOTALL)
IMPORT = re.compile(r'^import ([\w.]+)(?: as (\w+))?\s*$', re.MULTILINE)
FUNCTION = re.compile(r'^(?:pub\s+)?fn ([A-Za-z_]\w*)\s*(?:\[[^\n]*?\])?\s*\(', re.MULTILINE)
DECLARATION = re.compile(r'^(?:pub\s+)?(struct|enum|interface|type|const)\s+([A-Za-z_]\w*)', re.MULTILINE)


def renamed(source, names, aliases):
    def token(match):
        word = match.group()
        before, after = source[:match.start()].rstrip(), source[match.end():].lstrip()
        if word in aliases and after.startswith('.'):
            return aliases[word]
        # A callback may have the same spelling as a struct field. Preserve
        # field keys while renaming the callback value on the other side.
        field_key = after.startswith(':') and not after.startswith(':=')
        if word in names and not before.endswith('.') and not field_key:
            return names[word]
        return word
    return TOKEN.sub(token, source)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--preview', action='store_true')
    parser.add_argument('--only', nargs='+', default=[])
    args = parser.parse_args()
    assert not args.only or args.preview
    selection = json.loads((ROOT / 'translations/reports/after800_batch3_selection.json').read_text())
    imports, blocks, checks, missing = [], [], [], []
    for row in selection['modules']:
        module = row['module']
        if args.only and module not in args.only:
            continue
        fixtures = sorted((repo_path(ROOT, module) / 'ownership_fixtures').glob('*positive*.v.txt'))
        if not fixtures:
            missing.append(module)
            continue
        for index, fixture in enumerate(fixtures):
            source = fixture.read_text()
            assert '// fixture-context: module' not in source
            aliases = {}
            for item in IMPORT.finditer(source):
                name, alias = item.groups()
                if name not in imports:
                    imports.append(name)
                if alias:
                    aliases[alias] = name.rsplit('.', 1)[-1]
            source = IMPORT.sub('', source)
            source, count = re.subn(r'^module main\s*$', '', source, count=1, flags=re.MULTILINE)
            assert count == 1, fixture
            suffix = '' if len(fixtures) == 1 else '_' + str(index + 1)
            check = 'check_' + module + suffix
            names = {name:f'batch3_{module}{suffix}_{name}' for name in FUNCTION.findall(source)}
            for kind, name in DECLARATION.findall(source):
                names[name] = (f'batch3_{module}{suffix}_{name}' if kind == 'const' else
                               f'Batch3{module.title()}{suffix}{name}')
            assert 'main' in names, fixture
            names['main'] = check
            source = renamed(source, names, aliases)
            source, count = re.subn(r'fn ' + re.escape(check) + r'\(\)\s*!?\s*\{',
                                   'fn ' + check + '() ! {', source, count=1)
            assert count == 1, fixture
            checks.append(check)
            blocks.append(f'// #{row["rank"]}: {row["source_path"]}\n'
                f'// Imported ownership control: {fixture.relative_to(ROOT)}\n' + source.strip() + '\n')
    if missing and not args.preview:
        raise SystemExit('Missing imported controls: ' + ', '.join(missing))
    target = repo_path(ROOT, 'build/after800_batch3_preview/main.v' if args.preview else 'examples/after800_batch3/main.v')
    output = ('// SPDX-License-Identifier: Apache-2.0\n'
              '// Combined imported ownership controls for approved ranks842–861.\n'
              f'// Rust source revision: {selection["source_revision"]}.\nmodule main\n\n')
    output += '\n'.join('import ' + module_import(name) for name in imports) + '\n\n'
    output += '\n'.join(blocks) + '\nfn main() {\n'
    output += ''.join(f'\t{check}() or {{ panic(err) }}\n' for check in checks)
    output += f"\tprintln('After-800 batch 3: {len(checks)} imported ownership controls passed.')\n}}\n"
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_text(output)
    print(f'{target.relative_to(ROOT)}: {len(checks)} controls; missing: {", ".join(missing) or "none"}')


if __name__ == '__main__':
    main()
