#!/usr/bin/env python3
"""Check the actual public API: positive control and precise ownership rejections."""
from repository_layout import repo_path, validation_output
from pathlib import Path
import json,os,re,subprocess
ROOT=Path(__file__).resolve().parents[1]
BUILD=ROOT/'build'/'gpuiplatform'/'ownership';BUILD.mkdir(parents=True,exist_ok=True)
COMPILER=os.environ.get('V_COMPILER','v')
FLAGS=['-ownership','-enable-globals','-nocache','-no-parallel','-check','-path',str(ROOT)+'|@vlib|@vmodules']
EXPECTED={
 'guard_move':'use of moved value',
 'native_lease_move':'use of moved value',
 'clipboard_move':'use of moved value',
 'clipboard_borrow_move':'borrowed',
 'image_move':'use of moved value',
 'image_borrow_move':'borrowed',
 'shared_image_borrow_move':'borrowed',
 'metadata_owner_borrow_move':'borrowed',
 'once_callback_move':'use of moved value',
 'owned_callback_move':'use of moved value',
 'callback_capture_move':'use of moved value',
 'callback_capture_borrow':'borrowed',
 'callback_owner_borrow_move':'borrowed',
}
POSITIVE='''module main
import modules.gpui.gpuiplatform
fn release_native(_ u64){}
fn dispatch(mut capture gpuiplatform.CallbackCapture,_ gpuiplatform.Unit) gpuiplatform.Unit {assert capture.leases[0].id==9;return gpuiplatform.Unit{}}
fn main() {
 item:=gpuiplatform.clipboard_string_with_metadata('text'.to_owned(),'meta'.to_owned())
 metadata:=gpuiplatform.copy_clipboard_metadata(&item) or {panic('metadata')}
 assert metadata=='meta'
 copy:=gpuiplatform.clone_clipboard_item(&item)
 assert gpuiplatform.clipboard_text(&copy) or {''}=='text'
 lease:=gpuiplatform.native_lease(9,unsafe {gpuiplatform.static_native_release(release_native)})
 callback:=gpuiplatform.once_callback(gpuiplatform.capture_native(lease),unsafe {gpuiplatform.static_dispatch[gpuiplatform.Unit,gpuiplatform.Unit](dispatch)})
 gpuiplatform.run_once(callback)
 image:=gpuiplatform.share_image(gpuiplatform.image_from_bytes(.png,[u8(1),2]))
 other:=image.clone()
 assert gpuiplatform.copy_shared_image(&image).bytes.len==2
 assert gpuiplatform.copy_shared_image(&other).bytes.len==2
}
'''
def diagnostics(text):
 text=re.sub(r'\x1b\[[0-9;]*m','',text)
 result=[]
 for path,line,message in re.findall(r'^(.+?\.v):(\d+):\d+: error: (.*)$',text,re.M):
  p=Path(path)
  result.append(((p if p.is_absolute() else repo_path(ROOT, p)).resolve(),int(line),message))
 return result

def run(name,source):
 path=BUILD/(name+'.v');path.write_text(source)
 result=subprocess.run([COMPILER,*FLAGS,str(path)],cwd=ROOT,text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
 (BUILD/(name+'.log')).write_text(result.stdout)
 return path,result

records=[]
path,result=run('positive',POSITIVE)
assert result.returncode==0 and not diagnostics(result.stdout),result.stdout
records.append(dict(case='positive',status='accepted',exit_code=0))
print('positive imported control: accepted',flush=True)
for name,phrase in EXPECTED.items():
 fixture=ROOT/'tests'/'ownership'/f'gpuiplatform_{name}.v.txt'
 source=fixture.read_text();line=next(n for n,text in enumerate(source.splitlines(),1) if '// rejected here' in text)
 path,result=run(name,source)
 errors=diagnostics(result.stdout)
 valid=result.returncode!=0 and errors and all(p==path.resolve() and n==line and phrase in message for p,n,message in errors)
 assert valid,f'{name}: expected only {phrase!r} at {path}:{line}\n{result.stdout}'
 records.append(dict(case=name,fixture=str(fixture.relative_to(ROOT)),status='rejected',source_line=line,expected_diagnostic=phrase,exit_code=result.returncode,diagnostics=[dict(line=n,message=m) for _,n,m in errors]))
 print(f'{name}: rejected at expected ownership boundary',flush=True)
# Type-safety gates are separate from the ownership-negative count. They prove
# raw captured fn values and arbitrary borrowed payloads cannot enter the API.
type_gates=[]
for name in ['raw_dispatch_type_gate','borrowed_capture_type_gate']:
 fixture=ROOT/'tests'/'ownership'/f'gpuiplatform_{name}.v.txt'
 source=fixture.read_text();line=next(n for n,text in enumerate(source.splitlines(),1) if '// rejected here' in text)
 path,result=run(name,source);errors=diagnostics(result.stdout)
 assert result.returncode!=0 and errors and all(p==path.resolve() and n==line and ('cannot use' in message or 'expected' in message) for p,n,message in errors),name+' did not reject at its typed boundary:\n'+result.stdout
 type_gates.append(dict(case=name,status='rejected',source_line=line,diagnostics=[dict(line=n,message=m) for _,n,m in errors]))
 print(f'{name}: rejected by typed callback boundary',flush=True)
(validation_output(ROOT, 'gpui_platform_ownership_validation.json')).write_text(json.dumps(dict(module='gpuiplatform',compiler=COMPILER,flags=FLAGS,cases=records,api_type_gates=type_gates,all_passed=True),indent=2)+'\n')
print(f'gpuiplatform: positive control and {len(EXPECTED)} ownership-negative probes passed')
