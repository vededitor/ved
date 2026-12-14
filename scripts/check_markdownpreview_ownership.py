#!/usr/bin/env python3
"""Exercise public move/borrow/escape gates on the actual markdownpreview types."""
from repository_layout import repo_path, validation_output
from pathlib import Path
import json
import os
import re
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / 'build' / 'markdownpreview'
COMPILER = os.environ.get('V_COMPILER', 'v')
PREFIX = '''module main
import modules.ui.markdownpreview as mp
fn release(_ mp.NativeKind, _ u64) {}
fn consume(owner mp.NativeHandle) { println(owner.id) }
'''
CASES = {
    'positive': ('''fn main() {
    owner := mp.new_native_handle(1, .editor, release)
    other := owner.clone()
    read := &owner
    println(read.id)
    consume(other)
    println(owner.strong_count())
}
''', None),
    'moved_native_owner': ('''fn main() {
    owner := mp.new_native_handle(1, .editor, release)
    consume(owner)
    println(owner.id)
}
''', r'use of moved value'),
    'borrowed_native_owner': ('''fn main() {
    owner := mp.new_native_handle(1, .editor, release)
    borrowed := &owner
    consume(owner)
    println(borrowed.id)
}
''', r'borrowed|borrow'),
    'escaping_owner_borrow': ('''fn borrow_owner['a](owner &'a mp.NativeHandle) &'a mp.NativeHandle { return owner }
fn escape() &mp.NativeHandle {
    owner := mp.new_native_handle(1, .editor, release)
    return borrow_owner(&owner)
}
fn main() { println(escape().id) }
''', r'cannot return a reference to local storage'),
    'moved_following_editor_input': ('''fn invalid_follow(mut view mp.MarkdownPreviewView, input mp.EditorInput) {
    mp.workspace_updated(mut view, 1, input)
    // The public API consumed the optional editor and its native payload.
    println(input.items[0].handle.id)
}
fn main() {}
''', r'use of moved value'),
    'moved_preview': ('''fn take_view(view mp.MarkdownPreviewView) { println(view.mode) }
fn invalid(view mp.MarkdownPreviewView) {
    take_view(view)
    println(view.mode)
}
fn main() {}
''', r'use of moved value'),
}

def run():
    BUILD.mkdir(parents=True, exist_ok=True)
    results = []
    with tempfile.TemporaryDirectory(prefix='ownership_', dir=BUILD) as temporary:
        for name, (body, diagnostic) in CASES.items():
            source = Path(temporary) / (name + '.v')
            source.write_text(PREFIX + body)
            command = [COMPILER, '-ownership', '-enable-globals', '-nocache', '-no-parallel',
                       '-no-skip-unused', '-check', '-path', f'{ROOT}|@vlib|@vmodules', str(source)]
            completed = subprocess.run(command, cwd=ROOT, capture_output=True, text=True)
            output = completed.stdout + completed.stderr
            diagnostics = []
            for line in output.splitlines():
                match = re.match(r'(.+\.v):(\d+):(\d+): error: (.+)$', line)
                if match:
                    path = Path(match[1])
                    actual_path = path.resolve() if path.is_absolute() else (repo_path(ROOT, path)).resolve()
                    diagnostics.append({'file': str(actual_path), 'line': int(match[2]),
                                        'column': int(match[3]), 'message': match[4]})
            passed = completed.returncode == 0 if diagnostic is None else (
                completed.returncode != 0 and bool(diagnostics) and all(
                    item['file'] == str(source.resolve()) and item['line'] == 8
                    and re.search(diagnostic, item['message']) is not None
                    for item in diagnostics))
            results.append({'case': name, 'passed': bool(passed), 'exit_code': completed.returncode,
                            'expected_line': None if diagnostic is None else 8,
                            'expected_diagnostic': diagnostic, 'diagnostics': diagnostics,
                            'diagnostic': output.strip()})
            if not passed:
                print(output)
                raise SystemExit(f'markdownpreview ownership gate failed: {name}')
    record = {'compiler': COMPILER, 'flags': ['-ownership', '-enable-globals', '-nocache', '-no-parallel', '-no-skip-unused', '-check'], 'cases': results}
    (validation_output(ROOT, 'markdown_preview_ownership_validation.json')).write_text(json.dumps(record, indent=2) + '\n')
    print('markdownpreview: positive control and five ownership rejection cases passed')

if __name__ == '__main__': run()
