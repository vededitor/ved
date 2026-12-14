#!/usr/bin/env python3
"""Compose the twenty checked public ownership controls into one executable."""
from repository_layout import repo_path
import hashlib
import json
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / 'examples/after600_batch2_all'


def render():
    manifests = [json.loads((repo_path(ROOT, path)).read_text()) for path in (
        'docs/after600_batch2_selection.json', 'docs/after800_batch1_selection.json')]
    modules = [row for manifest in manifests for row in manifest['modules']]
    assert len(modules) == len({row['module'] for row in modules}) == 20
    assert all(row['status'] == 'completed' for row in modules)
    entries = []
    output = {}
    imports, calls = [], []
    for row in modules:
        module = row['module']
        candidates = sorted((repo_path(ROOT, module) / 'ownership_fixtures').glob('*positive*.v.txt'))
        assert len(candidates) == 1, (module, candidates)
        source = candidates[0]
        raw = source.read_text()
        assert len(re.findall(r'^module main\s*$', raw, re.M)) == 1
        assert len(re.findall(r'^fn main\(\)', raw, re.M)) == 1
        namespace = 'check_' + module
        code = re.sub(r'^module main\s*$', 'module ' + namespace, raw, count=1, flags=re.M)
        code = re.sub(r'^fn main\(\)', 'pub fn run()', code, count=1, flags=re.M)
        # Separate V modules retain every helper's namespace and every native
        # counter header. Only the module and entry-point declarations change.
        relative_source = str(source.relative_to(ROOT))
        code = '// Public ownership integration control from ' + relative_source + '.\n' + code
        destination = OUTPUT / namespace / 'check.v'
        output[str(destination.relative_to(ROOT))] = code
        imports.append('import examples.after600_batch2_all.' + namespace)
        calls.append('\t' + namespace + '.run()')
        entries.append(dict(module=module, rank=row['rank'],
                            source=relative_source,
                            source_sha256=hashlib.sha256(source.read_bytes()).hexdigest(),
                            file=str(destination.relative_to(ROOT)),
                            sha256=hashlib.sha256(code.encode()).hexdigest()))
    main = 'module main\n\n' + '\n'.join(imports) + '\n\nfn main() {\n'
    main += '\n'.join(calls) + "\n\tprintln('All 20 public ownership integration controls passed')\n}\n"
    output[str((OUTPUT / 'main.v').relative_to(ROOT))] = main
    extension = ROOT / 'examples/after800_batch1'
    extension_main = 'module main\n\n' + '\n'.join(imports[3:]) + '\n\nfn main() {\n'
    extension_main += '\n'.join(calls[3:]) + "\n\tprintln('All 17 extension ownership controls passed')\n}\n"
    output[str((extension / 'main.v').relative_to(ROOT))] = extension_main
    output[str((OUTPUT / 'controls.json').relative_to(ROOT))] = json.dumps(dict(
        source_count=20, transformation='Separate module namespaces; main renamed to public run.',
        controls=entries), indent=2) + '\n'
    return output, entries


def generate():
    output, entries = render()
    for filename, contents in output.items():
        destination = repo_path(ROOT, filename)
        destination.parent.mkdir(parents=True, exist_ok=True)
        destination.write_text(contents)
    return entries


if __name__ == '__main__':
    if not __debug__:
        raise RuntimeError('Example generation requires Python assertions.')
    print(json.dumps(dict(source_count=len(generate()), example='examples/after600_batch2_all/main.v')))
