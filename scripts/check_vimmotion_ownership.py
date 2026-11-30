#!/usr/bin/env python3
"""Require ownership diagnostics at the public motion/snapshot API boundary."""
from pathlib import Path
import hashlib
import json
import os
import re
import shutil
import subprocess

ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / 'build' / 'vimmotion_ownership'
BUILD.mkdir(parents=True, exist_ok=True)
COMPILER = os.environ.get('V_COMPILER', 'v')
FLAGS = ['-ownership', '-enable-globals', '-nocache', '-no-parallel', '-check', '-path', f'{ROOT}|@vlib|@vmodules']
CASES = {
    'moved_motion': ('''module main
import vimmotion
fn consume(value vimmotion.Motion) { _ = value.kind }
fn main() {
 value := vimmotion.Motion{kind: .next_word_start}
 consume(value)
 println(value.infallible())
}
''', 'use of moved value', 7),
    'moved_snapshot': ('''module main
import vimmotion
fn consume(value vimmotion.DisplaySnapshot) { _ = value.text.len }
fn main() {
 value := vimmotion.new_snapshot('owned'.to_owned(), vimmotion.SnapshotOptions{})
 consume(value)
 println(value.text)
}
''', 'use of moved value', 7),
    'move_borrowed_snapshot': ('''module main
import vimmotion
fn consume(value vimmotion.DisplaySnapshot) { _ = value.text.len }
fn main() {
 value := vimmotion.new_snapshot('owned'.to_owned(), vimmotion.SnapshotOptions{})
 view := &value.text
 consume(value)
 println(view)
}
''', 'borrowed', 7),
    'motion_consumed_by_vim_api': ('''module main
import vimmotion
fn command(_ u64, value vimmotion.VimCommand) ! { _ = value.kind }
fn main() {
 mut vim := vimmotion.Vim{host: vimmotion.VimHost{command: command}}
 value := vimmotion.Motion{kind: .next_word_start}
 vim.motion(value) or { panic(err) }
 println(value.kind)
}
''', 'use of moved value', 8),
    'search_motion_consumed_by_vim_api': ('''module main
import vimmotion
fn main() {
 mut vim := vimmotion.Vim{}
 value := vimmotion.Motion{kind: .zed_search_result, prior_selections: [vimmotion.AnchorRange{}]}
 vim.search_motion(value) or { panic(err) }
 println(value.kind)
}
''', 'use of moved value', 7),
    'scoped_borrows_and_independent_clone': ('''module main
import vimmotion
fn consume(value vimmotion.Motion) { _ = value.kind }
fn main() {
 snapshot := vimmotion.new_snapshot('one two'.to_owned(), vimmotion.SnapshotOptions{})
 motion := vimmotion.Motion{kind: .next_word_start}
 consume(motion.clone())
 _ = motion.move_point(&snapshot, vimmotion.Point{}, vimmotion.SelectionGoal{}, none, &vimmotion.TextLayoutDetails{})
 println(snapshot.text)
 consume(motion)
}
''', '', 0),
}

results = []
for name, (source, expected, line) in CASES.items():
    path = BUILD / (name + '.v')
    path.write_text(source)
    result = subprocess.run([COMPILER, *FLAGS, str(path)], cwd=ROOT, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    (BUILD / (name + '.log')).write_text(result.stdout)
    diagnostics = re.findall(r'^(.+?\.v):([0-9]+):[0-9]+: error: (.*)$', result.stdout, re.M)
    matches = [d for d in diagnostics if Path(d[0]).name == path.name and int(d[1]) == line and expected in d[2]]
    passed = (result.returncode == 0 and not diagnostics) if not expected else (result.returncode != 0 and bool(matches) and len(matches) == len(diagnostics))
    results.append({'case': name, 'exit_code': result.returncode, 'expected_diagnostic': expected,
                    'expected_line': line, 'passed': passed,
                    'diagnostics': [{'file': Path(a).name, 'line': int(b), 'message': c} for a, b, c in diagnostics]})
    print(name + ': ' + ('passed' if passed else 'FAILED\n' + result.stdout), flush=True)

compiler = Path(shutil.which(COMPILER) or COMPILER).resolve()
record = {'compiler_commit': 'bcc7f9b287e07a8f2dbaaeed4b01c659445840a4',
          'compiler_sha256': hashlib.sha256(compiler.read_bytes()).hexdigest(),
          'flags': FLAGS[:5], 'cases': results}
(BUILD / 'results.json').write_text(json.dumps(record, indent=2) + '\n')
if not all(result['passed'] for result in results): raise SystemExit(1)
(ROOT / 'docs/vim_motion_ownership_validation.json').write_text(json.dumps(record, indent=2) + '\n')
