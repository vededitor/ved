#!/usr/bin/env python3
"""Compile public API examples and verify invalid Rust-style ownership is rejected."""
from repository_layout import validation_output
from pathlib import Path
import os,subprocess,json,re
root=Path(__file__).resolve().parent.parent
compiler=os.environ.get('V_COMPILER','v')
fixtures={
'request_move':('''import modules.llm.providers.bedrock
fn main() {
 request := bedrock.LanguageModelRequest{messages:[bedrock.RequestMessage{content:[bedrock.Content{text:'owned'.to_owned()}]}]}
 model := bedrock.ConverseModel{id:'m',request_id:'m'}
 bedrock.into_bedrock(request, &model, none, none) or {panic(err)}
 println(request.messages.len)
}
''',False,'moved'),
'handle_move':('''import modules.llm.providers.bedrock
fn consume(handle bedrock.StateHandle) { println(handle.snapshot().auth_generation) }
fn main() {
 provider := bedrock.new_provider_with_cache(bedrock.Settings{}, bedrock.NativeServices{}, map[string]string{}, 'cache')
 handle := provider.observable_entity()
 consume(handle)
 println(handle.snapshot().auth_generation)
}
''',False,'moved'),
'snapshot_escape':('''import modules.llm.providers.bedrock
fn invalid() &bedrock.Settings {
 snapshot := bedrock.StateSnapshot{settings:bedrock.Settings{region:'owned'.to_owned()}}
 return snapshot.settings_view()
}
fn main() { println(invalid().region) }
''',False,'local storage'),
'private_mutation':('''import modules.llm.providers.bedrock
fn main() {
 provider := bedrock.new_provider_with_cache(bedrock.Settings{}, bedrock.NativeServices{}, map[string]string{}, 'cache')
 provider.state.update[int](fn (mut state bedrock.State) int {return 1})
}
''',False,'private'),
'clone_and_borrow':('''import modules.llm.providers.bedrock
fn consume(handle bedrock.StateHandle) { println(handle.snapshot().auth_generation) }
fn main() {
 provider := bedrock.new_provider_with_cache(bedrock.Settings{}, bedrock.NativeServices{}, map[string]string{}, 'cache')
 handle := provider.observable_entity()
 consume(handle.clone())
 snapshot := handle.snapshot()
 view := snapshot.settings_view()
 println(view.region)
}
''',True,''),
}
expected_lines={'request_move':6,'handle_move':7,'snapshot_escape':4,'private_mutation':4}
results=[]
for name,(source,expected,diagnostic) in fixtures.items():
 path=root/'build'/f'bedrock_ownership_{name}.v';path.parent.mkdir(exist_ok=True);path.write_text(source)
 cmd=[compiler,'-ownership','-enable-globals','-nocache','-no-parallel','-check',str(path)]
 run=subprocess.run(cmd,cwd=root,text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
 own_errors=[(int(m[1]),m[2]) for m in re.finditer(r'(?:^|[/\\])'+re.escape(path.name)+r':(\d+):\d+: error:([^\n]+)',run.stdout,re.M)]
 passed=(run.returncode==0) if expected else (run.returncode!=0 and any(line==expected_lines[name] and diagnostic.lower() in message.lower() for line,message in own_errors))
 results.append({'name':name,'expected_compile':expected,'passed':passed,'exit_code':run.returncode,'fixture':str(path.relative_to(root)),'output':run.stdout.replace(str(root),'<repo>')})
 print(f'{name}: {"PASS" if passed else "FAIL"}')
 if not passed: print(run.stdout)
(validation_output(root, 'bedrock_ownership_validation.json')).write_text(json.dumps({'compiler':Path(compiler).name,'flags':['-ownership','-enable-globals','-nocache','-no-parallel','-check'],'checks':results},indent=2)+'\n')
raise SystemExit(not all(r['passed'] for r in results))
