#!/usr/bin/env python3
"""Verify the published twenty-module tree against the final executed receipt."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess

from audit_top400_coverage import Snapshot

ROOT = Path(__file__).resolve().parents[1]


def digest(data):
    return hashlib.sha256(data).hexdigest()


def dependency_paths(snapshot, module):
    """Recompute production dependency files from the immutable published tree."""
    directories = set()
    production = {}
    for path in snapshot.entries:
        parent = Path(path).parent
        directories.update(str(p) for p in [parent, *parent.parents] if str(p) != '.')
        if path.endswith('.v') and not path.endswith('_test.v'):
            production.setdefault(str(parent), []).append(path)
    pending = [module]
    seen = set()
    while pending:
        name = pending.pop()
        if name in seen:
            continue
        seen.add(name)
        for path in production.get(name, []):
            text = snapshot.read(path).decode()
            for imported in re.findall(r'^import ([\w.]+)', text, re.M):
                candidate = imported.replace('.', '/')
                if candidate in directories:
                    pending.append(candidate)
    return {path for name in seen - {module} for path in production.get(name, [])}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('published_commit')
    args = parser.parse_args()
    snapshot = Snapshot(args.published_commit)
    try:
        report = snapshot.json('docs/after800_batch7_validation.json')
        selection = snapshot.json('docs/after800_batch7_selection.json')
        assert report['status'] == 'passed' and len(report['modules']) == 20
        assert [m['rank'] for m in report['modules']] == [927, 928, 929, *range(931, 948)]
        assert all(r['status'] == 'completed' for r in selection['modules'])
        assert report['combined']['status'] == 'passed'
        assert all(check['exit_code'] == 0 for check in report['combined']['checks'])
        subprocess.run(['git', '-C', str(ROOT), 'merge-base', '--is-ancestor', snapshot.revision, 'origin/main'], check=True)
        fingerprints = {}
        module_file_count = 0
        for module in report['modules']:
            assert module['status'] == 'passed'
            assert module['ownership_positive_controls'] > 0
            assert module['ownership_rejections'] > 0
            prefix = module['module'] + '/'
            actual = {p for p in snapshot.entries if p.startswith(prefix)}
            assert actual == set(module['file_sha256']), (module['module'], 'published file set differs')
            assert dependency_paths(snapshot, module['module']) == set(module['local_dependency_sha256']), (module['module'], 'published dependency file set differs')
            module_file_count += len(actual)
            for path, expected in {**module['file_sha256'], **module['local_dependency_sha256']}.items():
                assert digest(snapshot.read(path)) == expected, (path, 'tested bytes differ')
                fingerprints[path] = dict(git_blob=snapshot.entries[path]['blob'], sha256=expected)
        for path, expected in report['validation_inputs'].items():
            assert digest(snapshot.read(path)) == expected, (path, 'validation input differs')
            fingerprints[path] = dict(git_blob=snapshot.entries[path]['blob'], sha256=expected)
        example = 'examples/after800_batch7/main.v'
        assert digest(snapshot.read(example)) == report['combined']['source_sha256']
        fingerprints[example] = dict(git_blob=snapshot.entries[example]['blob'], sha256=digest(snapshot.read(example)))
        output = dict(status='passed', repository='vededitor/ved', requested_repository='vlang/zed.v',
            branch='main', published_source_commit=snapshot.revision, published_tree=snapshot.tree,
            source_revision=report['source_revision'], compiler=report['compiler'],
            module_count=20, module_file_count=module_file_count,
            production_functions=sum(m['production_functions'] for m in report['modules']),
            production_comments=sum(m['production_comments'] for m in report['modules']),
            production_lines=sum(m['production_lines'] for m in report['modules']),
            behavior_groups=sum(m['behavior_groups'] for m in report['modules']),
            ownership_positive_controls=sum(m['ownership_positive_controls'] for m in report['modules']),
            expected_ownership_rejections=sum(m['ownership_rejections'] for m in report['modules']),
            final_validation_sha256=digest(snapshot.read('docs/after800_batch7_validation.json')),
            verified_files=fingerprints,
            selection_baseline=selection['selection_baseline'],
            module_validation_mode=report.get('module_validation_mode', 'fresh aggregate execution'),
            scope='Committed module file sets, complete local production dependency closure, validator inputs and combined example match the final successful module and combined receipt. The published source commit is reachable from the fetched origin/main. This publication proof itself is committed subsequently.')
        (ROOT / 'translations/validation/after800_batch7_publication.json').write_text(json.dumps(output, indent=2) + '\n')
        print(json.dumps({key: output[key] for key in ['status', 'published_source_commit', 'module_count',
            'module_file_count', 'behavior_groups', 'ownership_positive_controls', 'expected_ownership_rejections']}, indent=2))
    finally:
        snapshot.close()


if __name__ == '__main__':
    main()
