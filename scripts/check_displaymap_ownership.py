#!/usr/bin/env python3
"""Check rank45 public owner moves and borrowed converter lifetimes."""
from repository_layout import validation_output
from pathlib import Path
import json, os, re, subprocess
ROOT=Path(__file__).resolve().parents[1]
BUILD=ROOT/'build/displaymap/ownership'
BUILD.mkdir(parents=True,exist_ok=True)
COMPILER=os.environ.get('V_COMPILER','v')
FLAGS=['-ownership','-enable-globals','-nocache','-no-parallel','-check','-path',str(ROOT)+'|@vlib|@vmodules']
FACTORY='''
fn snapshot_value() displaymap.DisplaySnapshot {
 return displaymap.DisplaySnapshot{text_highlights:displaymap.empty_highlights(),semantic_token_highlights:displaymap.empty_semantic()}
}
fn release(_ displaymap.NativeKind,_ u64) {}
fn map_value() displaymap.DisplayMap {
 return displaymap.DisplayMap{entity:displaymap.new_native_handle(1,.display_map,release),buffer:displaymap.new_native_handle(2,.buffer,release),subscription:displaymap.new_native_handle(3,.subscription,release),text_highlights:displaymap.empty_highlights(),semantic_token_highlights:displaymap.empty_semantic()}
}
'''
CASES={
'moved_snapshot':('''module main
import modules.editor.displaymap
fn consume(value displaymap.DisplaySnapshot) {println(value.display_map_id)}
fn main() {
 value:=snapshot_value()
 consume(value)
 println(value.display_map_id)
}
''','use of moved value',7),
'moved_native_handle':('''module main
import modules.editor.displaymap
fn consume(value displaymap.NativeHandle) {println(value.id)}
fn main() {
 value:=displaymap.new_native_handle(1,.buffer,release)
 consume(value)
 println(value.strong_count())
}
''','use of moved value',7),
'move_borrowed_snapshot':('''module main
import modules.editor.displaymap
fn consume(value displaymap.DisplaySnapshot) {println(value.display_map_id)}
fn main() {
 value:=snapshot_value()
 borrowed:=&value
 consume(value)
 println(borrowed.display_map_id)
}
''','borrowed',7),

}
CASES['moved_display_map']=('''module main
import modules.editor.displaymap
fn consume(value displaymap.DisplayMap) {println(value.entity.id)}
fn main() {
 value:=displaymap.DisplayMap{entity:displaymap.new_native_handle(1,.display_map,release),buffer:displaymap.new_native_handle(2,.buffer,release),subscription:displaymap.new_native_handle(3,.subscription,release),text_highlights:displaymap.empty_highlights(),semantic_token_highlights:displaymap.empty_semantic()}
 consume(value)
 println(value.entity.id)
}
''','use of moved value',7)
CASES['moved_snapshot_reused_by_converter']=('''module main
import modules.editor.displaymap
fn consume(value displaymap.DisplaySnapshot) {println(value.display_map_id)}
fn main() {
 value:=snapshot_value()
 mut converter:=displaymap.display_point_converter(&value)
 consume(value)
 _=displaymap.converter_map(mut converter,&value,displaymap.OffsetRange{})
}
''','use of moved value',8)
CASES['moved_inserted_blocks']=('''module main
import modules.editor.displaymap
fn main() {
 mut dm:=map_value()
 values:=displaymap.BlockBatch{values:[displaymap.BlockProperties{style:'owned'.clone(),renderer:[displaymap.new_native_handle(4,.renderer,release)]}]}
 _=displaymap.insert_blocks(mut dm,values) or {[]u64{}}
 println(values.values[0].renderer[0].strong_count())
}
''','use of moved value',7)
results=[]
for name,(source,wanted,line) in CASES.items():
 path=BUILD/(name+'.v');path.write_text(source+FACTORY)
 proc=subprocess.run([COMPILER,*FLAGS,str(path)],cwd=ROOT,text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
 (BUILD/(name+'.log')).write_text(proc.stdout)
 diagnostics=re.findall(r'^(.+?\.v):(\d+):\d+: error: (.*)$',proc.stdout,re.M)
 expected=[d for d in diagnostics if Path(d[0]).name==path.name and int(d[1])==line and wanted in d[2]]
 passed=proc.returncode!=0 and bool(expected) and all(d in expected for d in diagnostics)
 results.append({'case':name,'passed':passed,'exit_code':proc.returncode,'expected_line':line,'expected_diagnostic':wanted,'diagnostics':[{'file':Path(p).name,'line':int(n),'message':m}for p,n,m in diagnostics]})
 print(name+': '+('rejected as required'if passed else 'FAILED\n'+proc.stdout))
positive='''module main
import modules.editor.displaymap
fn read(value &displaymap.DisplaySnapshot) {println(value.display_map_id)}
fn consume(value displaymap.NativeHandle) {println(value.id)}
fn main() {
 value:=snapshot_value()
 read(&value)
 copied:=value.clone()
 read(&copied)
 owner:=displaymap.new_native_handle(1,.buffer,release)
 consume(owner.clone())
 println(owner.strong_count())
 mut dm:=map_value()
 blocks:=displaymap.BlockBatch{values:[displaymap.BlockProperties{style:'owned'.clone(),renderer:[displaymap.new_native_handle(4,.renderer,release)]}]}
 _=displaymap.insert_blocks(mut dm,blocks) or {[]u64{}}
}
'''
path=BUILD/'positive.v';path.write_text(positive+FACTORY)
proc=subprocess.run([COMPILER,*FLAGS,str(path)],cwd=ROOT,text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
(BUILD/'positive.log').write_text(proc.stdout)
results.append({'case':'borrow_clone_positive','passed':proc.returncode==0,'exit_code':proc.returncode})
print('borrow_clone_positive: '+('passed'if proc.returncode==0 else 'FAILED\n'+proc.stdout))
(validation_output(ROOT, 'display_map_ownership_validation.json')).write_text(json.dumps({'module':'displaymap','flags':FLAGS[:5],'cases':results,'all_passed':all(r['passed']for r in results)},indent=2)+'\n')
raise SystemExit(0 if all(r['passed']for r in results) else 1)
