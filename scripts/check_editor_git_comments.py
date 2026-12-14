#!/usr/bin/env python3
"""Check that rank 90's production comments accompany their V implementations."""
from pathlib import Path
import json

ROOT = Path(__file__).resolve().parents[1]


def check():
    inventory = json.loads((ROOT / 'translations/inventories/editor_git_source_inventory.json').read_text())
    ledger = json.loads((ROOT / 'translations/mappings/editor/editor_git_comment_preservation.json').read_text())
    inline = json.loads((ROOT / 'translations/mappings/editor/editor_git_inline_comments.json').read_text())
    source_comments = {item['marker']: item for item in ledger['comments']}
    excluded = {
        item['marker'] for item in ledger['comments']
        if any(function['test_only']
               and function['source_line'] <= item['source_line'] <= function['end_line']
               for function in inventory['functions'])
    }
    assert len(source_comments) == 146 and len(excluded) == 6
    assert set(inline['excluded_test_comments']) == excluded
    files = {
        str(path.relative_to(ROOT)): path.read_text()
        for path in (ROOT / 'modules/editor/editorgit').glob('*.v')
        if path.name != 'source_comments.v' and not path.name.endswith('_test.v')
    }
    covered = set()
    for item in inline['comments']:
        marker = item['marker']
        assert marker.endswith(' translated')
        original = marker.removesuffix(' translated')
        assert original in source_comments and original not in excluded
        assert original not in covered
        assert source_comments[original]['source_line'] == item['source_line']
        lines = [line.strip() for line in files[item['v_file']].splitlines()]
        expected = ['// ' + marker, '//' + (' ' + item['text'] if item['text'] else '')]
        positions = [i for i, line in enumerate(lines) if line == expected[0]]
        assert len(positions) == 1, (original, 'missing or repeated translation marker')
        assert lines[positions[0]:positions[0] + 2] == expected, (original, 'comment differs')
        assert sum(text.count('// ' + marker + '\n') for text in files.values()) == 1
        covered.add(original)
    assert covered == set(source_comments) - excluded
    assert len(covered) == inline['production_comments'] == 140
    print('editorgit: all 140 production comments colocated; six test-helper comments retained in ledger')
    return {item['source_line']: item for item in inline['comments']}


if __name__ == '__main__':
    check()
