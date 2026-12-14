#!/usr/bin/env python3
"""Compile positive controls and require real V ownership failures for rank104."""
from repository_layout import validation_output
from pathlib import Path
import hashlib,json,os,re,subprocess,sys
ROOT=Path(__file__).resolve().parents[1]
BUILD=ROOT/'build/keymap_file/ownership';BUILD.mkdir(parents=True,exist_ok=True)
V=os.environ.get('V_COMPILER','v')
FLAGS=['-ownership','-W','-gc','none','-cc','gcc','-cflags','-pipe','-nocache','-no-parallel','-no-skip-unused','-path',str(ROOT)+'|@vlib|@vmodules']
CASES={
'use_after_move':("""import modules.settings.keymapfile
fn consume(value keymapfile.KeymapFile) { println(value.section_entries.len) }
fn main() {
 text := '[{"bindings":{"a":"copy"}}]'
 file := keymapfile.parse(&text)!
 consume(file)
 println(file.section_entries.len)
}
""",'use of moved value'),
'move_borrowed_keymap':("""import modules.settings.keymapfile
fn consume(value keymapfile.KeymapFile) { println(value.section_entries.len) }
fn main() {
 text := '[{"bindings":{"a":"copy"}}]'
 file := keymapfile.parse(&text)!
 sections := file.sections()
 consume(file)
 println(sections.section_entries[0].binding_entries[0].action.str())
}
""",r'cannot move .*borrowed'),
'escape_sections':("""import modules.settings.keymapfile
fn escaped() &keymapfile.KeymapFile {
 text := '[{"bindings":{"a":"copy"}}]'
 file := keymapfile.parse(&text) or { panic(err) }
 return file.sections()
}
fn main() { println(escaped().section_entries.len) }
""",'cannot return a reference to local storage'),
'move_update_target_name':("""import modules.settings.keymapfile
fn consume(text string) { println(text) }
fn main() {
 name := 'copy'.to_owned()
 context := ''.to_owned()
 args := ''.to_owned()
 keys := []keymapfile.Keystroke{}
 target := keymapfile.KeybindUpdateTarget{context: &context, keystrokes: &keys, action_name: &name, action_arguments: &args}
 consume(name)
 println(*target.action_name)
}
""",r'cannot move .*borrowed'),
'move_owned_operation':("""import modules.settings.keymapfile
fn consume(operation keymapfile.KeybindUpdateOperation) { assert operation.kind == .add }
fn main() {
 name := 'copy'.to_owned()
 context := 'Editor'.to_owned()
 args := '{"mode":true}'.to_owned()
 keys := [keymapfile.Keystroke{canonical:'ctrl-c'.to_owned(),platform_text:'ctrl-c'.to_owned()}]
 operation := keymapfile.add_operation(keymapfile.KeybindUpdateTarget{context: &context, has_context:true, keystrokes: &keys, action_name: &name, action_arguments: &args, has_action_arguments:true})
 consume(operation)
 println(operation.source.action_name)
}
""",'use of moved value'),
'positive_clone_borrow':("""import modules.settings.keymapfile
fn consume(value keymapfile.KeymapFile) { assert value.section_entries.len == 1 }
fn main() {
 $if ownership ? {} $else { panic('ownership mode required') }
 text := '[{"bindings":{"a":"copy"}}]'
 file := keymapfile.parse(&text)!
 consume(file.clone())
 assert file.sections().section_entries.len == 1
 value := keymapfile.json_string('copy'.to_owned())
 parsed := keymapfile.parse_action_value(&value)!
 assert parsed == .string_value
 assert value.str() == '\"copy\"'
}
""",None),
}
ERROR_LINES={'use_after_move':' println(file.section_entries.len)', 'move_borrowed_keymap':' consume(file)', 'escape_sections':' return file.sections()', 'move_update_target_name':' consume(name)', 'move_owned_operation':' println(operation.source.action_name)'}
results=[]
for name,(source,expected) in CASES.items():
 if expected: source=source.replace(ERROR_LINES[name], ERROR_LINES[name]+' // expected ownership error')
 path=BUILD/(name+'.v');path.write_text(source)
 binary=BUILD/name
 run=subprocess.run([V,*FLAGS,*(['-check'] if expected else ['-o',str(binary)]),str(path)],cwd=ROOT,text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=120)
 (BUILD/(name+'.log')).write_text(run.stdout)
 if expected:
  line=next(i for i,text in enumerate(source.splitlines(),1) if 'expected ownership error' in text)
  errors=re.findall(r'^.*?:\d+:\d+: error:.*$',run.stdout,re.M)
  assert run.returncode!=0 and errors,(name,'unexpected acceptance',run.stdout)
  assert all(re.search(':'+str(line)+r':\d+: error: '+expected,error) for error in errors),(name,run.stdout)
  results.append({'fixture':name,'rejected':True,'expected_line':line,'expected_diagnostic':expected,'source_sha256':hashlib.sha256(source.encode()).hexdigest()})
 else:
  assert run.returncode==0,(name,run.stdout)
  executed=subprocess.run([str(binary)],cwd=ROOT,text=True,capture_output=True,timeout=30)
  assert executed.returncode==0,(name,executed.stdout,executed.stderr)
  assert not re.search(r'double[ -]free|double .*free|AddressSanitizer|runtime error:',executed.stdout+executed.stderr,re.I),(name,executed.stdout,executed.stderr)
  results.append({'fixture':name,'compiled':True,'executed':True})
 print(name+': passed')
(validation_output(ROOT, 'keymap_file_ownership_validation.json')).write_text(json.dumps({'compiler':V,'flags':FLAGS,'fixtures':results},indent=2)+'\n')
