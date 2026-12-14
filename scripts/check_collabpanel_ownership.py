#!/usr/bin/env python3
"""Require ownership diagnostics through rank-55 public production APIs."""
from repository_layout import repo_path, validation_output
from pathlib import Path
import json
import os
import re
import subprocess

ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / 'build' / 'collabpanel' / 'ownership'
BUILD.mkdir(parents=True, exist_ok=True)
COMPILER = os.environ.get('V_COMPILER', 'v')
FLAGS = ['-ownership', '-enable-globals', '-nocache', '-no-parallel', '-no-skip-unused', '-check',
         '-path', str(ROOT) + '|@vlib|@vmodules']
PREFIX = '''module main
import modules.collaboration.collabpanel
fn release(_ collabpanel.NativeKind, _ u64) {}
fn owner() collabpanel.NativeHandle { return collabpanel.new_native_handle(1, .client, release) }
'''
RESOURCES = '''fn resources() collabpanel.PanelResources {
 return collabpanel.PanelResources{panel:owner(),filesystem:owner(),focus:owner(),filter_editor:owner(),filter_focus:owner(),name_editor:owner(),name_focus:owner(),channel_store:owner(),user_store:owner(),client:owner(),project:owner(),notification_store:owner(),active_call:owner()}
}
'''
CASES = {
    'moved_work': (PREFIX + '''fn main() {
 request := collabpanel.Work{kind:.connect,strong:[owner()]}
 collabpanel.dispatch_work(request,&collabpanel.Host{}) or {}
 println(collabpanel.work_is_cancelled(&request))
}
''', 'use of moved value', 8),
    'borrowed_work_move': (PREFIX + '''fn main() {
 request := collabpanel.Work{kind:.connect,strong:[owner()]}
 borrowed := &request
 collabpanel.dispatch_work(request,&collabpanel.Host{}) or {}
 println(collabpanel.work_is_cancelled(borrowed))
}
''', 'borrowed', 8),
    'moved_capture_sources': (PREFIX + '''fn main() {
 request := collabpanel.Work{kind:.capture_sources}
 sources := collabpanel.ScreenSources{items:[collabpanel.ScreenCaptureSource{id:3,name:'screen',owner:owner()}]}
 collabpanel.complete_capture_sources(&request,sources,&collabpanel.Host{}) or {}
 println(sources.items[0].id)
}
''', 'use of moved value', 9),
    'moved_snapshot': (PREFIX + RESOURCES + '''fn main() {
 workspace := owner()
 snapshot := collabpanel.Snapshot{users:[collabpanel.User{id:7,owners:[owner()]}]}
 panel := collabpanel.new_panel(resources(),snapshot,collabpanel.downgrade_handle(&workspace),collabpanel.Settings{},collabpanel.Host{}) or {panic(err)}
 println(panel.entries.len)
 println(snapshot.users[0].id)
}
''', 'use of moved value', 13),
    'moved_resources': (PREFIX + RESOURCES + '''fn main() {
 workspace := owner()
 value := resources()
 panel := collabpanel.new_panel(value,collabpanel.Snapshot{},collabpanel.downgrade_handle(&workspace),collabpanel.Settings{},collabpanel.Host{}) or {panic(err)}
 println(panel.entries.len)
 println(collabpanel.strong_count(&value.client))
}
''', 'use of moved value', 13),
    'moved_native_owner': (PREFIX + '''fn main() {
 value := owner()
 request := collabpanel.Work{strong:[value]}
 collabpanel.dispatch_work(request,&collabpanel.Host{}) or {}
 println(collabpanel.strong_count(&value))
}
''', 'use of moved value', 9),
    'borrowed_native_move': (PREFIX + '''fn main() {
 value := owner()
 borrowed := &value
 request := collabpanel.Work{strong:[value]}
 collabpanel.dispatch_work(request,&collabpanel.Host{}) or {}
 println(collabpanel.strong_count(borrowed))
}
''', 'borrowed', 8),
}
POSITIVE = PREFIX + '''fn main() {
 value := owner()
 request := collabpanel.Work{kind:.connect,strong:[collabpanel.clone_handle(&value)]}
 collabpanel.dispatch_work(request.clone(),&collabpanel.Host{}) or {}
 println(collabpanel.work_is_cancelled(&request))
 println(collabpanel.strong_count(&value))
 capture := collabpanel.Work{kind:.capture_sources,strong:[value.clone()]}
 sources := collabpanel.ScreenSources{items:[collabpanel.ScreenCaptureSource{id:3,name:'screen',owner:value.clone()}]}
 collabpanel.complete_capture_sources(&capture,sources,&collabpanel.Host{}) or {}
 println(collabpanel.strong_count(&value))
 weak := collabpanel.downgrade_handle(&value)
 println(collabpanel.weak_alive(&weak))
}
'''


def compile_source(name, source):
    path = BUILD / (name + '.v')
    path.write_text(source)
    env = dict(os.environ, TMPDIR=str(ROOT / 'build' / 'tmp'))
    result = subprocess.run([COMPILER, *FLAGS, str(path)], cwd=ROOT, env=env,
                            text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    (BUILD / (name + '.log')).write_text(result.stdout)
    return path, result


def diagnostics(output):
    clean = re.sub(r'\x1b\[[0-9;]*m', '', output)
    errors = []
    for match in re.finditer(r'^(.+):(\d+):(\d+): error: ([^\n]*)$', clean, re.M):
        source = Path(match[1])
        source = source if source.is_absolute() else repo_path(ROOT, source)
        errors.append({'file': str(source.resolve()), 'line': int(match[2]),
                       'column': int(match[3]), 'message': match[4]})
    return errors


def main():
    records = []
    path, result = compile_source('positive', POSITIVE)
    actual = diagnostics(result.stdout)
    assert result.returncode == 0 and not actual, 'valid public ownership calls rejected:\n' + result.stdout
    records.append({'case': 'positive', 'status': 'accepted', 'exit_code': result.returncode,
                    'diagnostics': actual})
    for name, (source, phrase, line) in CASES.items():
        path, result = compile_source(name, source)
        actual = diagnostics(result.stdout)
        assert result.returncode != 0, name + ' unexpectedly accepted'
        assert actual, name + ' produced no parsed compiler diagnostics:\n' + result.stdout
        for entry in actual:
            assert entry['file'] == str(path.resolve()) and entry['line'] == line and phrase in entry['message'], name + ' failed for an unexpected reason/location:\n' + result.stdout
        clean = re.sub(r'\x1b\[[0-9;]*m', '', result.stdout)
        assert len(re.findall(r'(?m)^.*\berror:', clean)) == len(actual), result.stdout
        records.append({'case': name, 'status': 'rejected', 'expected_line': line,
                        'expected_diagnostic': phrase, 'exit_code': result.returncode, 'diagnostics': actual})
    payload = {'module': 'collabpanel', 'compiler': COMPILER, 'flags': FLAGS, 'cases': records}
    (BUILD / 'results.json').write_text(json.dumps(payload, indent=2) + '\n')
    (validation_output(ROOT, 'collab_panel_ownership_validation.json')).write_text(json.dumps(payload, indent=2) + '\n')
    print('collabpanel: positive ownership fixture and 7 exact-location rejection fixtures passed')


if __name__ == '__main__':
    main()
