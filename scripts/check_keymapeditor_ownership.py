#!/usr/bin/env python3
"""Check the real public keymapeditor ownership API with exact diagnostic locations."""
from repository_layout import repo_path, validation_output
from pathlib import Path
import json
import os
import re
import subprocess
import tempfile
ROOT=Path(__file__).resolve().parents[1]
BUILD=ROOT/'build'/'keymapeditor'
COMPILER=os.environ.get('V_COMPILER','v')
PREFIX='''module main
import modules.settings.keymapeditor as ke
fn release(_ ke.NativeKind, _ u64) {}
fn consume(owner ke.NativeHandle) { println(owner.id) }
'''
CASES={
'positive':('''fn snapshot(editor &ke.KeymapEditor) ke.BindingSelection { return ke.selected_binding(editor) }
fn clones(binding ke.ProcessedBinding, context &ke.MutationContext, host &ke.Host) {
    mapping := ke.ActionMapping{}
    ke.save_keybinding_update(false, binding.clone(), &mapping, none, context, host) or {}
    println(binding.mapped)
}
fn main() {
    owner := ke.new_native_handle(1, .editor, release)
    other := owner.clone()
    read := &owner
    println(read.id)
    consume(other)
    println(ke.strong_count(&owner))
}
''',None),
'moved_native_owner':('''fn main() {
    owner := ke.new_native_handle(1, .editor, release)
    consume(owner)
    println(owner.id) // ERROR
}
''',r'use of moved value'),
'borrowed_native_owner':('''fn main() {
    owner := ke.new_native_handle(1, .editor, release)
    read := &owner
    consume(owner) // ERROR
    println(read.id)
}
''',r'borrowed|borrow'),
'escaping_owner_borrow':('''fn borrow_owner['a](owner &'a ke.NativeHandle) &'a ke.NativeHandle { return owner }
fn escape() &ke.NativeHandle {
    owner := ke.new_native_handle(1, .editor, release)
    return borrow_owner(&owner) // ERROR
}
fn main() {}
''',r'cannot return a reference to local storage'),
'moved_catalog_completion':('''fn invalid(mut editor ke.KeymapEditor, catalog ke.Catalog) {
    ke.complete_catalog(mut editor, 1, catalog) or {}
    println(catalog.no_action_name) // ERROR
}
fn main() {}
''',r'use of moved value'),
'moved_save_binding':('''fn invalid(binding ke.ProcessedBinding, context &ke.MutationContext, host &ke.Host) {
    mapping := ke.ActionMapping{}
    ke.save_keybinding_update(false, binding, &mapping, none, context, host) or {}
    println(binding.mapped) // ERROR
}
fn main() {}
''',r'use of moved value'),
'moved_remove_binding':('''fn invalid(binding ke.ProcessedBinding, context &ke.MutationContext, host &ke.Host) {
    ke.remove_keybinding(binding, context, host) or {}
    println(binding.mapped) // ERROR
}
fn main() {}
''',r'use of moved value'),
'moved_temp_project':('''fn invalid(project ke.WeakHandle, filesystem ke.NativeHandle, host &ke.Host) {
    ke.create_temp_buffer(none, 'args.json', project, filesystem, host) or {}
    println(project.id) // ERROR
}
fn main() {}
''',r'use of moved value'),
'moved_language_workspace':('''fn invalid(workspace ke.WeakHandle, host &ke.Host) {
    ke.load_json_language(workspace, host) or {}
    println(workspace.id) // ERROR
}
fn main() {}
''',r'use of moved value'),
'moved_detached_request':('''fn invalid(request ke.Request, host &ke.Host) {
    completed := ke.execute_mutation_request(request, host)
    println(request.kind) // ERROR
    println(completed.succeeded)
}
fn main() {}
''',r'use of moved value'),
'moved_editor':('''fn take(editor ke.KeymapEditor) { println(editor.show_hover_menus) }
fn invalid(editor ke.KeymapEditor) {
    take(editor)
    println(editor.show_hover_menus) // ERROR
}
fn main() {}
''',r'use of moved value'),
}
def run():
    BUILD.mkdir(parents=True,exist_ok=True)
    results=[]
    with tempfile.TemporaryDirectory(prefix='ownership_',dir=BUILD) as temporary:
        for name,(body,diagnostic) in CASES.items():
            source=Path(temporary)/(name+'.v')
            text=PREFIX+body
            source.write_text(text)
            expected=[i for i,line in enumerate(text.splitlines(),1) if '// ERROR' in line]
            command=[COMPILER,'-ownership','-enable-globals','-nocache','-no-parallel','-no-skip-unused','-check','-path',f'{ROOT}|@vlib|@vmodules',str(source)]
            completed=subprocess.run(command,cwd=ROOT,capture_output=True,text=True)
            output=completed.stdout+completed.stderr
            errors=[]
            for line in output.splitlines():
                match=re.match(r'(.+\.v):(\d+):(\d+): error: (.+)$',line)
                if match:
                    path=Path(match[1]); path=path.resolve() if path.is_absolute() else (repo_path(ROOT, path)).resolve()
                    errors.append({'file':str(path),'line':int(match[2]),'column':int(match[3]),'message':match[4]})
            passed=completed.returncode==0 if diagnostic is None else completed.returncode!=0 and bool(errors) and all(e['file']==str(source.resolve()) and e['line'] in expected and re.search(diagnostic,e['message']) for e in errors)
            results.append({'case':name,'passed':bool(passed),'exit_code':completed.returncode,'expected_lines':expected,'expected_diagnostic':diagnostic,'diagnostics':errors,'diagnostic':output.strip()})
            if not passed:
                print(output)
                raise SystemExit(f'keymapeditor ownership gate failed: {name}')
    (validation_output(ROOT, 'keymap_editor_ownership_validation.json')).write_text(json.dumps({'compiler':COMPILER,'flags':['-ownership','-enable-globals','-nocache','-no-parallel','-no-skip-unused','-check'],'cases':results},indent=2)+'\n')
    print('keymapeditor: positive control and ten public ownership rejection cases passed')
if __name__=='__main__':run()
