#!/usr/bin/env python3
"""Record rank59's exact function/comment/closure inventory and V lowering sites."""
from repository_layout import repo_path
from pathlib import Path
import hashlib,json,re,sys
from source_inventory import inventory,mask_rust
from check_translation import declarations,check,check_ranked_comments_and_macros
ROOT=Path(__file__).resolve().parents[1]
SOURCE='crates/collab/src/rpc.rs'
COMMIT='1ee5d079e0c70319134f3579db345be210b808bb'
SHA256='54087c8bd2502a815d9879445bfb36840ff123296d10998af2921af4a4111a5c'
SPECIAL={
98:['try_acquire_global_connection','try_acquire_connection'],113:['ConnectionGuard.drop'],125:['response_send'],139:['stream_response_send'],144:['stream_response_end'],162:['principal_update_span'],182:['context_session'],188:['forward_request','record_host_wait'],208:['forward_request_stream','stream_next','ResponseStream.drop'],256:['session_db','acquire_db','db_query','DbHandle.drop'],265:['session_connection_pool','acquire_pool','ConnectionPoolGuard.drop'],276:['Session.is_staff'],282:['Session.user_id'],290:['Session.debug_string'],306:['db_query','db_host'],326:['new_server','registrations'],545:['server_start','cleanup_server','cleanup_query','cleanup_user_contacts'],716:['server_teardown'],735:['add_handler','run_handler','run_job','record_handler_timing'],779:['add_message_handler','dispatch_message'],789:['add_request_handler','run_handler','respond_handler_error'],832:['add_request_stream_handler','run_handler','respond_handler_error'],875:['handle_connection','poll_connection','begin_connection_lost','cancel_foreground','ConnectionLoop.drop','Job.drop'],1046:['send_initial_client_update','initial_contacts','initial_pool_update','initial_incoming_call'],1102:['pool_host','pool_snapshot'],1108:['pool_update'],1114:['ConnectionPoolGuard.drop'],1139:['protocol_version_name'],1144:['protocol_version_decode'],1159:['protocol_version_encode'],1166:['app_version_name'],1171:['app_version_decode','parse_version'],1186:['app_version_encode'],1195:['release_channel_name'],1200:['release_channel_decode'],1215:['release_channel_encode'],1344:['connection_lost','finish_connection_lost','begin_connection_lost','poll_connection'],1597:['notify_rejoined_projects','stream_project_state','notify_project_reconnection'],1973:['join_project','join_project_database','stream_project_state','same_features'],3440:['join_channel_response','join_room_response'],3443:['join_channel_response'],3448:['join_room_response'],4225:['trace_err'],4235:['trace_err'],4247:['user_to_proto']}
OWNERSHIP={
'ConnectionGuard':'Unique Drop owner; process-global seq-cst AtomicVal cap and rollback. Independent injected counter is available for focused verification.',
'Host/Server/Session':'sync.arc retains shared services/server/session storage. Cloning preserves allocation identity. Native callbacks are kept alive until their final owner drops.',
'Response':'Consumed response owns a peer lease and shared Atomic[bool]. send marks response before transport; stream end marks ended on both success and failure.',
'Database':'Session mutex guards and separate native transaction guard tokens are owning Drop values. Temporary lookups return independent replies before awaiting forwarded transport. Lock-bearing replies retain transactions through broadcasts.',
'Stream':'An owned ResponseStream retains the peer service and native stream token, validates each response type, propagates per-item errors, and closes on drop.',
'Connection':'Upgrade owns the pre-upgrade connection guard. ConnectionLoop owns socket/session/server and cancellable foreground tokens; detached jobs retain their own owners and shared semaphore count.',
'Callbacks':'Message jobs consume envelopes, carry cloned sessions, and release their permit on completion/cancellation. DB/network/LiveKit/executor callbacks are external leaves, not local policy implementations.',
'Value data':'Strings/collections/protocol snapshots are inferred owners; borrowed inputs use &Type and retained independent records clone explicit contents. Optional wire fields retain absence; native guards use owning arrays.'}

def write(name,value): (repo_path(ROOT, Path("docs") / (name))).write_text(json.dumps(value,indent=2,ensure_ascii=False)+'\n')
def record(path):
 raw=path.read_bytes();assert hashlib.sha256(raw).hexdigest()==SHA256
 inv=inventory(path,include_production_suffix=True,include_const_fns=True,classify_nested_test_cfg=True,include_qualified_fns=True)
 inv['file']=SOURCE
 assert len(inv['functions'])==138 and len(inv['comments'])==112
 assert sum(f['test_only'] for f in inv['functions'])==2
 write('collab_rpc_source_inventory.json',inv)
 ledger='collabrpc/source_comments.v'; lines=['// SPDX-License-Identifier: GPL-3.0-or-later','// Copyright Zed Industries, Inc. Original production comments retained verbatim.','module collabrpc',''];comments=[]
 for i,c in enumerate(inv['comments'],1):
  marker=f"rpc.rs:L{c['line']}:C{i:03d}";lines+=['// '+marker]+['// '+s for s in c['text'].splitlines()]+['']
  comments.append({'source_line':c['line'],'text':c['text'],'marker':marker,'v_files':[ledger]})
 (repo_path(ROOT, ledger)).write_text('\n'.join(lines))
 write('collab_rpc_comment_preservation.json',{'source':SOURCE,'source_commit':COMMIT,'comments':comments})
 found={k:v for k,v in declarations('collabrpc').items() if not v.endswith('_test.v')}
 mapped=[]
 for f in inv['functions']:
  record={k:f[k] for k in ['rust_owner','rust_name','source_line','end_line']}
  if f['test_only']:mapped.append(record|{'status':'excluded_test','v_symbols':[],'v_files':[]});continue
  symbols=SPECIAL.get(f['source_line'],[f['rust_name']]);assert all(s in found for s in symbols),symbols
  mapped.append(record|{'status':'translated','v_symbols':symbols,'v_files':sorted({found[s] for s in symbols})})
 def at(line):
  candidates=[f for f in mapped if f['status']!='excluded_test' and f['source_line']<=line<=f['end_line']]
  return min(candidates,key=lambda f:f['end_line']-f['source_line'])['v_symbols'] if candidates else ['new_server']
 def mapping(line):
  symbols=at(line);return {'source_line':line,'status':'translated','v_symbols':symbols,'v_files':sorted({found[s] for s in symbols})}
 original=raw.decode();masked,_=mask_rust(original)
 macros=[]
 for m in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]',masked):
  line=masked[:m.start()].count('\n')+1
  macros.append(mapping(line)|{'rust_name':m[1]+'!'})
 closures=[];closing=set()
 for m in re.finditer(r'\|',masked):
  start=m.start()
  if start in closing or (start>0 and masked[start-1]=='|'):continue
  if not re.search(r'(?:\b(?:async\s+)?move\s*|[(,=:]\s*|\breturn\s*|=>\s*)$',masked[max(0,start-120):start]):continue
  end=masked.find('|',start+1)
  if end<0 or re.search(r'[;{}]',masked[start+1:end]):continue
  closing.add(end);line=masked[:start].count('\n')+1
  closures.append(mapping(line)|{'source_parameters':original[start:end+1],'ownership':'Synchronous collection/log closures borrow lexical state; escaping server jobs and stream callbacks own retained Host/Session/service tokens. See ownership_adaptations and mapped functions.'})
 derives=[mapping(masked[:m.start()].count('\n')+1)|{'rust_derive':m[1]} for m in re.finditer(r'#\[derive\(([^)]*)\)\]',masked)]
 async_blocks=[mapping(masked[:m.start()].count('\n')+1)|{'source_prefix':m[0],'ownership':'The continuation/executor job owns its captures; ConnectionLoop polls transport readiness with source priority. External await leaves finish in worker jobs.'} for m in re.finditer(r'\basync(?:\s+move)?\s*\{',masked)]
 assert (len(macros),len(closures),len(derives),len(async_blocks))==(80,81,4,11)
 write('collab_rpc_translation_map.json',{'source':SOURCE,'source_commit':COMMIT,'module':'collabrpc','functions':mapped,'macros':macros,'closures':closures,'derives':derives,'async_blocks':async_blocks,'ownership_adaptations':OWNERSHIP,'support_symbols':{'v_symbols':sorted(found),'v_files':sorted(set(found.values()))}})
 write('collab_rpc_upstream.json',{'rank':59,'repository':'https://github.com/zed-industries/zed','commit':COMMIT,'path':SOURCE,'url':f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}','sha256':SHA256,'blob_sha':'80f364f2b909d3ba1fd1868cb5b2c348c61fd23a','bytes':len(raw),'lines':len(raw.splitlines()),'production_sections':inv['production_sections'],'production_lines':inv['production_lines'],'production_bytes':inv['production_bytes'],'production_bodies':134,'interface_declarations':2,'production_comments':112,'production_macros':80,'closures':81,'async_blocks':11,'derive_sites':4,'excluded_helpers':['Server.reset (test-support)','Server.id (test-support)'],'license':'GPL-3.0-or-later','license_source':'crates/collab/Cargo.toml','supplemental_sources':[{'path':'crates/collab/src/rpc/connection_pool.rs','commit':COMMIT,'sha256':'04fa8920539afc0413634b684db29be8016d6af32c3eadb2c788bc2df40800bc','scope':'ZedVersion.can_collaborate minimum 0.204.1 and source capability contracts'},{'path':'crates/proto/proto/call.proto','commit':COMMIT,'sha256':'bcf376b95154ac30a99710ad6ba131a6275fcdcdc83d7b1988f380d1be6855c9','scope':'ContactRequestResponse Accept0 Decline1 Block2 Dismiss3'},{'path':'crates/collab/src/db/ids.rs','commit':COMMIT,'sha256':'7b509bc9cf4e262ae2e97433d0dd0a52594ebd2e45e5f4b285d457c4a037dac7','scope':'Five channel roles, visibility and microphone permission methods, database enum defaults'},{'path':'crates/proto/proto/channel.proto','commit':COMMIT,'sha256':hashlib.sha256((path.parents[2]/'proto/proto/channel.proto').read_bytes()).hexdigest(),'scope':'ChannelRole Admin0 Member1 Guest2 Banned3 Talker4; Visibility Public0 Members1'}]})
 assert check('collabrpc','collab_rpc_translation_map.json','collab_rpc_source_inventory.json',136)
 assert check_ranked_comments_and_macros('collabrpc','collab_rpc','rpc.rs',112,4256,80)
 print('Recorded rank59:134 function bodies,2 trait declarations,112 comments,80 macros,81 closures,4 derives,11 async blocks.')
if __name__=='__main__':record(Path(sys.argv[1]))
