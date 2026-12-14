#!/usr/bin/env python3
"""Compile positive and negative ownership probes through rank59 public APIs."""
from repository_layout import validation_output
from pathlib import Path
import json,os,re,subprocess
ROOT=Path(__file__).resolve().parents[1]
BUILD=ROOT/'build'/'collabrpc'/'ownership';BUILD.mkdir(parents=True,exist_ok=True)
COMPILER=os.environ.get('V_COMPILER','v')
FLAGS=['-ownership','-enable-globals','-nocache','-no-parallel','-check','-path',str(ROOT)+'|@vlib|@vmodules']
PREFIX='module main\nimport modules.collaboration.collabrpc\n'
CASES={
'connection_guard_move':('''fn main() {
 counter:=collabrpc.new_connection_counter()
 value:=collabrpc.try_acquire_connection(&counter) or {panic(err)}
 collabrpc.release_connection_guard(value)
 println(value.global_count) // rejected here
}
''','use of moved value'),
'response_stream_move':('''fn main() {
 host:=collabrpc.new_host(collabrpc.Services{})
 value:=collabrpc.ResponseStream{host:host.clone(),token:9,response_type:'Ack'}
 collabrpc.close_response_stream(value)
 println(value.token) // rejected here
}
''','use of moved value'),
'response_move':('''fn main() {
 host:=collabrpc.new_host(collabrpc.Services{})
 value:=collabrpc.new_response(&host,1)
 collabrpc.response_send(value,collabrpc.Packet{name:'Ack'}) or {}
 println(value.receipt) // rejected here
}
''','use of moved value'),
'response_borrow':('''fn main() {
 host:=collabrpc.new_host(collabrpc.Services{})
 value:=collabrpc.new_response(&host,1)
 borrowed:=&value
 collabrpc.response_send(value,collabrpc.Packet{name:'Ack'}) or {} // rejected here
 println(borrowed.receipt)
}
''','borrowed'),
'stream_response_move':('''fn main() {
 host:=collabrpc.new_host(collabrpc.Services{})
 value:=collabrpc.new_stream_response(&host,1)
 collabrpc.stream_response_end(value) or {}
 println(value.receipt) // rejected here
}
''','use of moved value'),
'host_move':('''fn main() {
 value:=collabrpc.new_host(collabrpc.Services{})
 server:=collabrpc.new_server(1,value)
 println(value.services.strong_count()) // rejected here
 println(server.core.get().id)
}
''','use of moved value'),
'host_borrow':('''fn main() {
 value:=collabrpc.new_host(collabrpc.Services{})
 borrowed:=&value
 server:=collabrpc.new_server(1,value) // rejected here
 println(borrowed.services.strong_count())
 println(server.core.get().id)
}
''','borrowed'),
'socket_message_move':('''fn main() {
 value:=collabrpc.SocketMessage{kind:.binary,bytes:[u8(1)]}
 converted:=collabrpc.to_axum_message(value) or {panic(err)}
 println(value.bytes.len) // rejected here
 println(converted.bytes.len)
}
''','use of moved value'),
'local_service_escape':('''fn escape() &collabrpc.Services {
 value:=collabrpc.new_host(collabrpc.Services{})
 return value.services.get() // rejected here
}
fn main() {println(escape().callback_token)}
''','local storage'),
}
POSITIVE='''module main
import modules.collaboration.collabrpc
fn main() {
 host:=collabrpc.new_host(collabrpc.Services{})
 borrowed:=&host
 assert borrowed.services.strong_count()==1
 response:=collabrpc.new_response(&host,1)
 flag:=response.responded.clone()
 collabrpc.response_send(response,collabrpc.Packet{name:'Ack'}) or {}
 assert flag.load()
 server:=collabrpc.new_server(1,host.clone())
 assert server.core.get().id==1
 assert host.services.strong_count()>0
}
'''
def diagnostic_lines(text):
 text=re.sub(r'\x1b\[[0-9;]*m','',text)
 return [(Path(p).resolve(),int(line),message) for p,line,message in re.findall(r'^(.+?\.v):(\d+):\d+: error: (.*)$',text,re.M)]
def run(name,source):
 path=BUILD/(name+'.v');path.write_text(source)
 result=subprocess.run([COMPILER,*FLAGS,str(path)],cwd=ROOT,text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
 (BUILD/(name+'.log')).write_text(result.stdout)
 return path,result
records=[]
path,result=run('positive',POSITIVE)
assert result.returncode==0,result.stdout
records.append({'case':'positive','status':'accepted','exit_code':result.returncode})
for name,(body,phrase) in CASES.items():
 source=PREFIX+body;path,result=run(name,source)
 (ROOT/'tests'/'ownership'/('collabrpc_'+name+'.v.txt')).write_text(source)
 line=next(i for i,text in enumerate(source.splitlines(),1) if '// rejected here' in text)
 errors=diagnostic_lines(result.stdout)
 valid=result.returncode!=0 and errors and all(p==path.resolve() and l==line and phrase in message for p,l,message in errors)
 assert valid,name+' did not produce the required ownership diagnostic:\n'+result.stdout
 records.append({'case':name,'status':'rejected','exit_code':result.returncode,'expected_line':line,'expected_diagnostic':phrase,'diagnostics':[{'line':l,'message':m} for _,l,m in errors]})
 print(name+': rejected at intended use',flush=True)
(validation_output(ROOT, 'collab_rpc_ownership_validation.json')).write_text(json.dumps({'module':'collabrpc','flags':FLAGS[:4],'cases':records,'all_passed':True},indent=2)+'\n')
print('collabrpc: positive control and 9 ownership-negative probes passed')
