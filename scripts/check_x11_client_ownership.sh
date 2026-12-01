#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
export V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/x11_client/ownership build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
python3 - <<'PYCODE'
from pathlib import Path
import hashlib,json,os,re,shutil,subprocess
root=Path.cwd();build=root/'build/x11_client/ownership';compiler=os.environ['V_COMPILER']
flags=['-ownership','-enable-globals','-nocache','-no-parallel','-path',f'{root}|@vlib|@vmodules']
common='module main\nimport x11client as x\nfn release(_ x.NativeKind,_ u64) {}\n'
new='x.new_native(1,.window,release,x.NativeList{})'
cases={
'native_use_after_move':(common+f"fn consume(value x.Native) {{assert value.id==1}}\nfn main() {{\n value:={new}\n consume(value)\n println(value.id) // expected\n}}\n",'use of moved value'),
'borrow_prevents_move':(common+f"fn consume(value x.Native) {{assert value.id==1}}\nfn main() {{\n value:={new}\n borrowed:=&value\n consume(value) // expected\n println(borrowed.id)\n}}\n",'borrowed'),
'client_use_after_move':(common+"fn consume(value x.Client) {assert !x.has_windows(&value)}\nfn main() {\n value:=x.new_client(x.State{},x.Host{})\n consume(value)\n println(x.has_windows(&value)) // expected\n}\n",'use of moved value'),
'connection_is_linear':(common+"fn consume(value x.Connection) {assert value.clients.len==1}\nfn main() {\n value:=x.Connection{clients:[x.new_client(x.State{},x.Host{})]}\n consume(value)\n println(value.clients.len) // expected\n}\n",'use of moved value'),
'weak_capture_use_after_move':(common+"fn consume(value x.WeakClient) {owners:=x.get_client(&value);assert owners.values.len==1}\nfn main() {\n client:=x.new_client(x.State{},x.Host{})\n value:=x.downgrade_client(&client)\n consume(value)\n owners:=x.get_client(&value) // expected\n println(owners.values.len)\n}\n",'use of moved value'),
'callback_recursive_ownership':(common+f"fn consume(value x.Callback) {{assert value.rate_us==10}}\nfn main() {{\n client:=x.new_client(x.State{{}},x.Host{{}})\n owner:={new}\n value:=x.Callback{{client:x.downgrade_client(&client),connection:x.clone_native(&owner),loop_handle:x.clone_native(&owner),rate_us:10}}\n consume(value)\n println(value.rate_us) // expected\n}}\n",'use of moved value'),
'clipboard_payload_move':(common+f"fn consume(value x.ClipboardItem) {{assert value.opaque.len==1}}\nfn main() {{\n value:=x.ClipboardItem{{opaque:[{new}]}}\n consume(value)\n println(value.opaque.len) // expected\n}}\n",'use of moved value'),
'window_params_move':(common+f"fn consume(value x.WindowParams) {{assert value.opaque.len==1}}\nfn main() {{\n value:=x.WindowParams{{opaque:[{new}]}}\n consume(value)\n println(value.opaque.len) // expected\n}}\n",'use of moved value')}
results=[]
for name,(source,expected) in cases.items():
 path=build/(name+'.v');path.write_text(source);line=next(i for i,s in enumerate(source.splitlines(),1) if '// expected' in s)
 run=subprocess.run([compiler,*flags,'-check',str(path)],cwd=root,text=True,capture_output=True);out=run.stdout+run.stderr
 (build/(name+'.log')).write_text(out)
 diagnostics=re.findall(r'^(.+?\.v):(\d+):(\d+): error: (.*)$',out,re.M)
 matching=[d for d in diagnostics if Path(d[0]).name==path.name and int(d[1])==line and expected in d[3]]
 passed=run.returncode!=0 and bool(matching) and len(matching)==len(diagnostics)
 results.append({'case':name,'exit_code':run.returncode,'expected_line':line,'expected_diagnostic':expected,'passed':passed,'diagnostics':[{'file':Path(a).name,'line':int(b),'column':int(c),'message':d} for a,b,c,d in diagnostics]})
 print(name+': '+('passed' if passed else 'FAILED\n'+out),flush=True)
positive="""module main
import x11client as x
__global service_live bool
__global releases [3]int
fn release(kind x.NativeKind,id u64) {
 if kind==.service {assert service_live;service_live=false} else {assert service_live}
 releases[id]++
}
fn consume(value x.Native) {assert value.id==2}
fn escape() x.Native {
 service_live=true
 service:=x.new_native(1,.service,release,x.NativeList{})
 child:=x.new_native(2,.window,release,x.NativeList{values:[x.clone_native(&service)]})
 return x.clone_native(&child)
}
fn live_scope() {
 owner:=escape()
 borrowed:=&owner
 retained:=x.clone_native(borrowed)
 assert x.native_strong_count(borrowed)==2
 consume(retained)
 assert x.native_strong_count(borrowed)==1
 assert service_live
 client_scope(borrowed)
 assert x.native_strong_count(borrowed)==1
}
fn client_scope(owner &x.Native) {
 client:=x.new_client(x.State{connection:[x.clone_native(owner)]},x.Host{})
 weak:=x.downgrade_client(&client)
 owners:=x.get_client(&weak)
 assert owners.values.len==1
 assert x.client_strong_count(&client)==2
}
fn expired() x.WeakClient {
 client:=x.new_client(x.State{},x.Host{})
 return x.downgrade_client(&client)
}
fn main() {
 live_scope()
 assert releases[1]==1&&releases[2]==1&&!service_live
 weak:=expired()
 owners:=x.get_client(&weak)
 assert owners.values.len==0
 println('positive ownership: two native acquisitions, two final releases; parent retained; expired weak rejected')
}
"""
path=build/'borrow_clone_positive.v';path.write_text(positive);binary=path.with_suffix('')
compiled=subprocess.run([compiler,*flags,'-o',str(binary),str(path)],cwd=root,text=True,capture_output=True)
(build/'borrow_clone_positive_compile.log').write_text(compiled.stdout+compiled.stderr)
executed=subprocess.run([str(binary)],cwd=root,text=True,capture_output=True) if compiled.returncode==0 else None
runtime='' if executed is None else executed.stdout+executed.stderr
(build/'borrow_clone_positive_run.log').write_text(runtime)
passed=compiled.returncode==0 and executed is not None and executed.returncode==0 and not re.search(r'double .*free|AddressSanitizer|runtime error:',runtime)
results.append({'case':'borrow_clone_positive','compiled':compiled.returncode==0,'executed':executed is not None and executed.returncode==0,'passed':passed,'native_acquisitions':2,'native_final_releases':2,'assertions':['whole-owner borrow','explicit clone and consume','source owner retained','client shared state final release','returned child outlives parent scope','native release context retained','expired weak upgrade rejected']})
print('borrow_clone_positive: '+('passed' if passed else 'FAILED\n'+compiled.stdout+compiled.stderr+runtime),flush=True)
compiler_path=Path(shutil.which(compiler) or compiler).resolve();digest=hashlib.sha256(compiler_path.read_bytes()).hexdigest()
assert digest=='9c87c8061888a43757fcd8d3632dcc1c207e960c6b8b27628f1fe2031f788736'
record={'compiler_commit':'bcc7f9b287e07a8f2dbaaeed4b01c659445840a4','compiler_sha256':digest,'flags':flags[:4],'negative_checks':len(cases),'positive_checks':1,'cases':results}
(build/'results.json').write_text(json.dumps(record,indent=2)+'\n')
if not all(x['passed'] for x in results):raise SystemExit(1)
(root/'docs/x11_client_ownership_validation.json').write_text(json.dumps(record,indent=2)+'\n')
PYCODE
