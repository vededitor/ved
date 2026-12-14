#!/usr/bin/env python3
"""Verify borrowing and moves through the public languagebuffer API."""
from pathlib import Path
import hashlib
import json
import os
import re
import subprocess

ROOT = Path(__file__).resolve().parent.parent
BUILD = ROOT / 'build/languagebuffer_ownership_checks'
BUILD.mkdir(parents=True, exist_ok=True)
COMPILER = os.environ.get('V_COMPILER', 'v')
ENV = dict(os.environ, TMPDIR=str(ROOT / 'build/tmp'))
FLAGS = ['-ownership', '-enable-globals', '-nocache', '-no-parallel']
PRELUDE = '''module main
import modules.language.languagebuffer as lb
import sync.arc
fn anchor_offset(_ &lb.TextSnapshot, anchor lb.Anchor) int { return anchor.offset }
fn make_text() lb.TextSnapshot {
 return lb.TextSnapshot{content:lb.shared_text('hello'.to_owned()),base_text:lb.shared_text('hello'.to_owned()),anchor_offset:anchor_offset}
}
fn make_snapshot() lb.BufferSnapshot {
 shared cache := lb.HighlightCache{}
 entry:=lb.DiagnosticEntry{range:lb.AnchorRange{start:lb.Anchor{offset:0},end:lb.Anchor{offset:5}},diagnostic:lb.Diagnostic{message:'retained',primary:true}}
 syntax:=lb.SyntaxSnapshot{layers:[lb.SyntaxLayer{language:lb.language(lb.LanguageData{name:'test'}),nodes:[lb.SyntaxNode{range:lb.OffsetRange{0,5},named:true}]}]}
 selection:=lb.Selection{id:7,start:lb.Anchor{offset:1},end:lb.Anchor{offset:3}}
 return lb.BufferSnapshot{text:make_text(),tree_sitter_data:arc.new(lb.TreeSitterData{cache:cache}),syntax:syntax,diagnostics:{u64(1):lb.DiagnosticSet{entries:[entry]}},remote_selections:{u32(2):lb.SelectionSet{selections:arc.new([selection])}}}
}
fn consume_text(value lb.TextSnapshot) { _ = value.len() }
fn consume_snapshot(value lb.BufferSnapshot) { _ = value.text.len() }
fn consume_language(value lb.Language) { _ = value.get().name.len }
fn consume_chunk(value lb.Chunk) { _ = value.text.len() }
fn consume_diagnostic(value lb.DiagnosticRef) lb.DiagnosticRef { return value }
fn consume_layer(value lb.SyntaxLayerView) lb.SyntaxLayerView { return value }
fn consume_selection(value lb.SelectionView) { _ = value.len() }
fn retained_chunk() lb.Chunk {
 snapshot:=make_snapshot()
 mut cursor:=snapshot.chunks(lb.OffsetRange{0,5},lb.LanguageAwareStyling{})
 return cursor.next() or{panic('missing chunk')}
}
fn retained_diagnostic() lb.DiagnosticRef {
 snapshot:=make_snapshot()
 mut cursor:=snapshot.diagnostics_in_range(lb.OffsetRange{0,5},false)
 return cursor.next() or{panic('missing diagnostic')}
}
fn retained_layer() lb.SyntaxLayerView {
 snapshot:=make_snapshot()
 mut cursor:=snapshot.syntax_layers()
 return cursor.next() or{panic('missing layer')}
}
fn retained_selection() lb.SelectionView {
 snapshot:=make_snapshot()
 mut cursor:=snapshot.selections_in_range(lb.AnchorRange{start:lb.Anchor{offset:0},end:lb.Anchor{offset:5}},false)
 return cursor.next() or{panic('missing selection')}
}
'''
CASES = {
    'moved_chunk_result': ('''fn main() {
 chunk := retained_chunk()
 consume_chunk(chunk)
 println(chunk.text.copy_value()) // EXPECT
}
''', 'use of moved value'),
    'moved_diagnostic_result': ('''fn main() {
 entry := retained_diagnostic()
 moved := consume_diagnostic(entry)
 println(moved.copy_value().diagnostic.message)
 again := entry.copy_value() // EXPECT
 println(again.diagnostic.message)
}
''', 'use of moved value'),
    'moved_syntax_result': ('''fn main() {
 layer := retained_layer()
 moved := consume_layer(layer)
 println(moved.copy_value().nodes.len)
 again := layer.copy_value() // EXPECT
 println(again.nodes.len)
}
''', 'use of moved value'),
    'moved_selection_result': ('''fn main() {
 selection := retained_selection()
 consume_selection(selection)
 println(selection.copy_value().len) // EXPECT
}
''', 'use of moved value'),
    'moved_text_snapshot': ('''fn main() {
 text := make_text()
 consume_text(text)
 println(text.len()) // EXPECT
}
''', 'use of moved value'),
    'escaped_text_bytes': ('''fn leak() lb.TextView {
 text := make_text()
 return text.borrow_bytes() // EXPECT
}
fn main() { _ = leak() }
''', 'local storage'),
    'escaped_chunk_cursor': ('''fn leak() lb.BufferChunks {
 snapshot := make_snapshot()
 return snapshot.chunks(lb.OffsetRange{0,5},lb.LanguageAwareStyling{}) // EXPECT
}
fn main() { _ = leak() }
''', 'local storage'),
    'move_while_chunks_borrow': ('''fn main() {
 snapshot := make_snapshot()
 mut chunks := snapshot.chunks(lb.OffsetRange{0,5},lb.LanguageAwareStyling{})
 consume_snapshot(snapshot) // EXPECT
 chunk := chunks.next() or{panic('missing chunk')}
 println(chunk.text.copy_value())
}
''', 'borrowed'),
    'assign_while_text_is_borrowed': ('''fn main() {
 mut text := make_text()
 bytes := text.borrow_bytes()
 text = make_text() // EXPECT
 println(bytes.to_owned())
}
''', 'borrowed'),
    'moved_shared_language_owner': ('''fn main() {
 language := lb.language(lb.LanguageData{name:'owned'})
 consume_language(language)
 println(language.get().name) // EXPECT
}
''', 'use of moved value'),
    'escaped_scope_characters': ('''fn leak() &[]rune {
 scope := lb.LanguageScope{language:lb.language(lb.LanguageData{word_characters:[rune(45)]})}
 return scope.word_characters() // EXPECT
}
fn main() { _ = leak() }
''', 'local storage'),
    'escaped_diagnostic_cursor': ('''fn leak() lb.Diagnostics {
 snapshot := make_snapshot()
 return snapshot.diagnostics_in_range(lb.OffsetRange{0,5},false) // EXPECT
}
fn main() { _ = leak() }
''', 'local storage'),
}

results = []
for name, (body, expected) in CASES.items():
    source = PRELUDE + body
    path = BUILD / f'{name}.v'
    path.write_text(source)
    expected_line = next(i for i, line in enumerate(source.splitlines(), 1) if '// EXPECT' in line)
    proc = subprocess.run([COMPILER, *FLAGS, '-check', str(path)], cwd=ROOT, env=ENV,
                          text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    (BUILD / f'{name}.log').write_text(proc.stdout)
    diagnostics = re.findall(r'^(.+?\.v):(\d+):\d+: error: (.*)$', proc.stdout, re.M)
    matched = bool(diagnostics) and all(Path(file).name == path.name and int(line) == expected_line and expected in message
                  for file, line, message in diagnostics)
    passed = proc.returncode != 0 and matched
    results.append(dict(case=name, expected_line=expected_line, expected_diagnostic=expected,
                        exit_code=proc.returncode, passed=passed, actual_diagnostics=[dict(file=file,line=int(line),message=message) for file,line,message in diagnostics]))
    print(f'{name}: ' + ('rejected at the intended API use' if passed else 'FAILED\n' + proc.stdout))

positive = PRELUDE + '''fn forward_bytes['a](text &'a lb.TextSnapshot) lb.TextView['a] { return text.borrow_bytes() }
fn forward_cursor['a](snapshot &'a lb.BufferSnapshot) lb.BufferChunks['a] {
 return snapshot.chunks(lb.OffsetRange{0,5},lb.LanguageAwareStyling{})
}
fn main() {
 text := make_text()
 assert forward_bytes(&text).to_owned() == 'hello'
 cursor_owner := make_snapshot()
 mut cursor := forward_cursor(&cursor_owner)
 chunk := cursor.next() or{panic('missing chunk')}
 assert chunk.text.copy_value() == 'hello'
 language := lb.language(lb.LanguageData{name:'retained'})
 another := language.clone()
 consume_language(language)
 assert another.get().name == 'retained'
 snapshot := make_snapshot()
 clone := snapshot.clone()
 assert clone.text.borrow_bytes().to_owned() == 'hello'
 // Each helper has already dropped both its cursor and its original snapshot.
 retained_text := retained_chunk()
 assert retained_text.text.copy_value() == 'hello'
 retained_entry := retained_diagnostic()
 assert retained_entry.copy_value().diagnostic.message == 'retained'
 retained_syntax := retained_layer()
 assert retained_syntax.copy_value().nodes[0].range == lb.OffsetRange{0,5}
 retained_selections := retained_selection()
 assert retained_selections.at(0).id == 7
 println(lb.example_summary())
}
'''
path = BUILD / 'valid_scoped_ownership.v'
path.write_text(positive)
binary = BUILD / 'valid_scoped_ownership'
proc = subprocess.run([COMPILER, *FLAGS, '-o', str(binary), str(path)], cwd=ROOT, env=ENV,
                      text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
(BUILD / 'valid_scoped_ownership_compile.log').write_text(proc.stdout)
run = None
if proc.returncode == 0:
    run = subprocess.run([str(binary)], cwd=ROOT, env=ENV, text=True,
                         stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    (BUILD / 'valid_scoped_ownership.log').write_text(run.stdout)
passed = proc.returncode == 0 and run is not None and run.returncode == 0
results.append(dict(case='valid_scoped_ownership', exit_code=proc.returncode,
                    run_exit_code=run.returncode if run else None, passed=passed))
print('valid_scoped_ownership: ' + ('compiled and ran' if passed else 'FAILED\n' + proc.stdout + (run.stdout if run else '')))
record = dict(compiler=Path(COMPILER).name, compiler_sha256=hashlib.sha256(Path(COMPILER).read_bytes()).hexdigest(), flags=FLAGS, cases=results,
              source_sha256={str(p.relative_to(ROOT)):hashlib.sha256(p.read_bytes()).hexdigest()
                             for p in sorted((ROOT / 'modules/language/languagebuffer').glob('*.v'))},
              fixture_sha256={p.name:hashlib.sha256(p.read_bytes()).hexdigest()
                              for p in sorted([BUILD / f'{name}.v' for name in CASES] + [path])})
(BUILD / 'results.json').write_text(json.dumps(record, indent=2) + '\n')
raise SystemExit(0 if all(item['passed'] for item in results) else 1)
