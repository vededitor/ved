#!/usr/bin/env python3
"""Compile invalid public API uses and require ownership diagnostics."""
from repository_layout import validation_output
import json, os, pathlib, re, subprocess
ROOT = pathlib.Path(__file__).resolve().parent.parent
BUILD = ROOT / 'build' / 'blockmap_ownership_checks'
BUILD.mkdir(parents=True, exist_ok=True)
COMPILER = os.environ.get('V_COMPILER', 'v')
CASES = {
    'moved_snapshot': ('''module main
import modules.editor.blockmap
fn consume(snapshot blockmap.BlockSnapshot) { _ = snapshot.max_point() }
fn main() {
 snapshot := blockmap.BlockSnapshot{}
 consume(snapshot)
 println(snapshot.max_point())
}
''', 'use of moved value', 7),
    'escaped_cursor': ('''module main
import modules.editor.blockmap
fn leak() blockmap.BlockPointCursor {
 snapshot := blockmap.BlockSnapshot{}
 return snapshot.block_point_cursor()
}
fn main() { _ = leak() }
''', 'local storage', 5),
    'escaped_writer': ('''module main
import modules.editor.blockmap
import modules.text.multibuffer
fn leak() blockmap.BlockMapWriter {
 wrap := blockmap.unwrapped_snapshot(multibuffer.MultiBufferSnapshot{})
 mut blocks := blockmap.new_block_map(wrap.clone(), 2, 1)
 return blocks.write(wrap, []blockmap.RowEdit{}, none)
}
fn main() { _ = leak() }
''', 'local storage', 7),
    'snapshot_move_while_cursor_borrows': ('''module main
import modules.editor.blockmap
fn consume(snapshot blockmap.BlockSnapshot) { _ = snapshot.max_point() }
fn main() {
 snapshot := blockmap.BlockSnapshot{}
 mut cursor := snapshot.block_point_cursor()
 consume(snapshot)
 println(cursor.map(blockmap.WrapPoint{}))
}
''', 'borrowed', 7),
    'moved_renderer': ('''module main
import modules.editor.blockmap
fn consume(renderer blockmap.RenderBlock) { _ = renderer.strong_count() }
fn main() {
 renderer := blockmap.new_renderer(blockmap.RenderResource{})
 consume(renderer)
 println(renderer.strong_count())
}
''', 'use of moved value', 7),
}
results = []
for name, (source, expected, expected_line) in CASES.items():
    path = BUILD / (name + '.v')
    path.write_text(source)
    proc = subprocess.run([COMPILER, '-ownership', '-enable-globals', '-nocache', '-no-parallel', '-check', str(path)], cwd=ROOT, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    (BUILD / (name + '.log')).write_text(proc.stdout)
    diagnostics = re.findall(r'^(.+?\.v):([0-9]+):[0-9]+: error: (.*)$', proc.stdout, re.M)
    okay = proc.returncode != 0 and any(pathlib.Path(location).name == path.name and int(line) == expected_line and expected in message for location, line, message in diagnostics)
    results.append({'case': name, 'exit_code': proc.returncode, 'expected_diagnostic': expected, 'expected_line': expected_line, 'passed': okay})
    print(name + ': ' + ('rejected as required' if okay else 'FAILED\n' + proc.stdout))
positive_source = """module main
import modules.editor.blockmap
import modules.text.multibuffer
fn edit(mut blocks blockmap.BlockMap, wrap &blockmap.WrapSnapshot) {
 mut writer := blocks.write(wrap.clone(), []blockmap.RowEdit{}, none)
 _ = writer.insert([]blockmap.BlockProperties{})
}
fn main() {
 wrap := blockmap.unwrapped_snapshot(multibuffer.MultiBufferSnapshot{singleton: true})
 mut blocks := blockmap.new_block_map(wrap.clone(), 2, 1)
 edit(mut blocks, &wrap)
 snapshot := blocks.snapshot()
 mut cursor := snapshot.block_point_cursor()
 println(cursor.map(blockmap.WrapPoint{}))
}
"""
positive_path = BUILD / 'valid_scoped_borrows.v'
positive_path.write_text(positive_source)
positive = subprocess.run([COMPILER, '-ownership', '-enable-globals', '-nocache', '-no-parallel', '-check', str(positive_path)], cwd=ROOT, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
(BUILD / 'valid_scoped_borrows.log').write_text(positive.stdout)
results.append({'case':'valid_scoped_borrows','exit_code':positive.returncode,'passed':positive.returncode == 0})
print('valid_scoped_borrows: ' + ('accepted as required' if positive.returncode == 0 else 'FAILED\n' + positive.stdout))
record = {'compiler': pathlib.Path(COMPILER).name, 'cases': results}
(BUILD / 'results.json').write_text(json.dumps(record, indent=2) + '\n')
if not all(item['passed'] for item in results):
    raise SystemExit(1)
(validation_output(ROOT, 'block_map_ownership_validation.json')).write_text(json.dumps(record, indent=2) + '\n')
