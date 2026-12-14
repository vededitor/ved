#!/usr/bin/env python3
"""Require public ownership violations at their exact fixture file and line."""
from repository_layout import validation_output
from pathlib import Path
import hashlib
import json
import os
import re
import shutil
import subprocess

ROOT = Path(__file__).resolve().parent.parent
BUILD = ROOT / 'build' / 'lspcommand_ownership_checks'
BUILD.mkdir(parents=True, exist_ok=True)
TMP = ROOT / 'build' / 'tmp'
TMP.mkdir(parents=True, exist_ok=True)
COMPILER = os.environ.get('V_COMPILER', 'v')
FLAGS = ['-ownership', '-enable-globals', '-nocache', '-no-parallel', '-check']
ENV = dict(os.environ, TMPDIR=str(TMP))
HEADER = '''module main
import modules.project.lspcommand
fn release(_ u64) {}
fn buffer() lspcommand.BufferHandle { return lspcommand.new_buffer(lspcommand.Snapshot{id: 40, text: 'owned'.to_owned()}, 0, release) or { panic(err) } }
fn consume(value lspcommand.BufferHandle) { println(value.id()) }
'''
CASES = {
    'moved_buffer': (HEADER + '''fn main() {
 value := buffer()
 consume(value)
 println(value.id()) // EXPECT
}
''', 'use of moved value'),
    'escaped_buffer_view': (HEADER + '''fn escape() lspcommand.BufferView {
 value := buffer()
 return value.view() // EXPECT
}
fn main() { _ = escape() }
''', 'local storage'),
    'move_buffer_while_view_borrows': (HEADER + '''fn main() {
 value := buffer()
 view := value.view()
 consume(value) // EXPECT
 println(view.snapshot.text)
}
''', 'borrowed'),
    'escaped_capability_view': (HEADER + '''fn escape() lspcommand.SupportedActionKinds {
 capabilities := lspcommand.Capabilities{providers: {lspcommand.CommandKind.code_actions: lspcommand.Provider{kind: .options, action_kinds: ['refactor']}}}
 return lspcommand.supported_code_action_kinds(&capabilities) // EXPECT
}
fn main() { _ = escape() }
''', 'local storage'),
    'moved_execution': (HEADER + '''fn main() {
 server := lspcommand.new_server(lspcommand.ServerData{id: 7}) or { panic(err) }
 host := lspcommand.new_host(lspcommand.HostAdapters{})
 execution := lspcommand.new_execution(lspcommand.Command{kind: .document_highlights}, buffer(), server, host)
 _ := execution.finish(lspcommand.LspResponse{}) or { panic(err) }
 _ = execution.buffer_view() // EXPECT
}
''', 'use of moved value'),
    'move_capabilities_while_view_borrows': (HEADER + '''fn consume_capabilities(value lspcommand.Capabilities) { println(value.providers.len) }
fn main() {
 capabilities := lspcommand.Capabilities{dynamic_code_action_kinds: ['refactor']}
 view := lspcommand.supported_code_action_kinds(&capabilities)
 consume_capabilities(capabilities) // EXPECT
 println(view.len())
}
''', 'borrow'),
    'replace_capabilities_while_view_borrows': (HEADER + '''fn main() {
 mut capabilities := lspcommand.Capabilities{dynamic_code_action_kinds: ['refactor']}
 view := lspcommand.supported_code_action_kinds(&capabilities)
 capabilities = lspcommand.Capabilities{} // EXPECT
 println(view.len())
}
''', 'borrow'),
    'escaped_completion_default_view': (HEADER + '''fn escape() lspcommand.CompletionDefaultsView {
 defaults := lspcommand.shared_completion_defaults(lspcommand.CompletionDefaults{data: lspcommand.JsonData{encoded: '{}'.to_owned()}})
 return defaults.view() // EXPECT
}
fn main() { _ = escape() }
''', 'local storage'),
    'moved_language_owner': (HEADER + '''fn consume_language(value lspcommand.LanguageHandle) { println(value.name()) }
fn main() {
 language := lspcommand.new_language(lspcommand.LanguageResource{name: 'V'.to_owned()})
 consume_language(language)
 println(language.name()) // EXPECT
}
''', 'use of moved value'),
    'move_defaults_while_view_borrows': (HEADER + '''fn consume_defaults(value lspcommand.SharedCompletionDefaults) { println(value.view().to_owned().other_fields.encoded) }
fn main() {
 defaults := lspcommand.shared_completion_defaults(lspcommand.CompletionDefaults{})
 view := defaults.view()
 consume_defaults(defaults) // EXPECT
 println(view.to_owned().other_fields.encoded)
}
''', 'borrow'),
    'release_defaults_while_view_borrows': (HEADER + '''fn main() {
 mut defaults := lspcommand.shared_completion_defaults(lspcommand.CompletionDefaults{})
 view := defaults.view()
 defaults.drop() // EXPECT
 println(view.to_owned().other_fields.encoded)
}
''', 'borrow'),
}
POSITIVES = {
    'scoped_borrows_and_explicit_arc_clones': HEADER + '''fn main() {
 value := buffer()
 view := value.view()
 assert view.snapshot.text == 'owned'
 consume(value.clone())
 assert value.id() == 40
 capabilities := lspcommand.Capabilities{providers: {lspcommand.CommandKind.code_actions: lspcommand.Provider{kind: .options, action_kinds: ['refactor.extract']}}}
 kinds := lspcommand.supported_code_action_kinds(&capabilities)
 assert kinds.is_some()
 requested := 'refactor'
 assert kinds.matches(&requested)
 defaults := lspcommand.shared_completion_defaults(lspcommand.CompletionDefaults{})
 default_view := defaults.view()
 assert default_view.to_owned().edit_range == none
 language := lspcommand.new_language(lspcommand.LanguageResource{name: 'V'.to_owned()})
 language_clone := language.clone()
 assert language_clone.name() == 'V'
}
''',
    'consuming_execution_after_scoped_borrow': HEADER + '''fn observe(execution &lspcommand.Execution) { view := execution.buffer_view(); assert view.snapshot.text == 'owned' }
fn main() {
 server := lspcommand.new_server(lspcommand.ServerData{id: 7}) or { panic(err) }
 host := lspcommand.new_host(lspcommand.HostAdapters{})
 execution := lspcommand.new_execution(lspcommand.Command{kind: .document_highlights}, buffer(), server, host)
 observe(&execution)
 response := execution.finish(lspcommand.LspResponse{}) or { panic(err) }
 assert response.highlights.len == 0
}
''',
}
records = []
for name, (source, expected) in CASES.items():
    path = BUILD / (name + '.v')
    path.write_text(source)
    line = next(i for i, value in enumerate(source.splitlines(), 1) if '// EXPECT' in value)
    command = [COMPILER, *FLAGS, str(path)]
    result = subprocess.run(command, cwd=ROOT, env=ENV, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    (BUILD / (name + '.log')).write_text(result.stdout)
    diagnostics = re.findall(r'^(.+?\.v):([0-9]+):[0-9]+: error: (.*)$', result.stdout, re.M)
    matching = [text for location, number, text in diagnostics if Path(location).name == path.name and int(number) == line and expected in text]
    unrelated = [item for item in diagnostics if not (Path(item[0]).name == path.name and int(item[1]) == line and expected in item[2])]
    passed = result.returncode != 0 and bool(matching) and not unrelated
    records.append({'case': name, 'exit_code': result.returncode, 'expected_file': path.name, 'expected_line': line, 'expected_diagnostic': expected, 'matching_diagnostics': matching, 'diagnostics': [{'file': Path(location).name, 'line': int(number), 'message': message} for location, number, message in diagnostics], 'unrelated_diagnostics': unrelated, 'passed': passed})
    print(f'{name}: ' + ('rejected at expected file and line' if passed else 'FAILED\n' + result.stdout))
for name, source in POSITIVES.items():
    path = BUILD / (name + '.v')
    path.write_text(source)
    result = subprocess.run([COMPILER, *FLAGS, str(path)], cwd=ROOT, env=ENV, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    (BUILD / (name + '.log')).write_text(result.stdout)
    passed = result.returncode == 0
    records.append({'case': name, 'exit_code': result.returncode, 'passed': passed})
    print(f'{name}: ' + ('accepted' if passed else 'FAILED\n' + result.stdout))
compiler_path = Path(shutil.which(COMPILER) or COMPILER).resolve()
record = {'compiler': compiler_path.name, 'compiler_sha256': hashlib.sha256(compiler_path.read_bytes()).hexdigest() if compiler_path.is_file() else None, 'flags': FLAGS, 'temporary_directory': 'build/tmp', 'cases': records}
(BUILD / 'results.json').write_text(json.dumps(record, indent=2) + '\n')
if not all(record['passed'] for record in records):
    raise SystemExit(1)
(validation_output(ROOT, 'lsp_command_ownership_validation.json')).write_text(json.dumps(record, indent=2) + '\n')
