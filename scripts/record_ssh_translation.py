#!/usr/bin/env python3
"""Record rank 89's exact source, all production bodies and adapted comments."""
from repository_layout import repo_path
from pathlib import Path
import hashlib,json,re,sys
from source_inventory import inventory,mask_rust
from check_translation import declarations,check
from audit_ranks_94_96_98 import closure_sites
ROOT=Path(__file__).resolve().parents[1]
SOURCE='crates/remote/src/transport/ssh.rs'
COMMIT='1ee5d079e0c70319134f3579db345be210b808bb'
BLOB='1693f5ebaedd851d81023fa593a8fcd15810e16c'
MAP={
69:['SshConnectionHost.to_bracketed_string'],77:['SshConnectionHost.to_string'],81:['SshConnectionHost.to_cow','SshConnectionHost.into_owned','SshConnectionHost.source_was_borrowed'],90:['host_from_str'],100:['host_from_string'],110:['default_host'],115:['bracket_ipv6'],123:['escape_sftp_path'],138:['sftp_put_command'],159:['options_from_settings'],191:['posix_script'],209:['windows_script'],242:['parse_posix_environment'],265:['parse_windows_environment','windows_architecture'],309:['new_master_posix'],342:['MasterProcess.wait_connected_posix','ConnectionWait.poll'],357:['new_master_windows'],390:['MasterProcess.wait_connected_windows','ConnectionWait.poll'],415:['MasterProcess.as_ref'],421:['MasterProcess.as_mut'],428:['SshRemoteConnection.kill'],439:['SshRemoteConnection.has_been_killed'],443:['SshRemoteConnection.connection_options'],447:['SshRemoteConnection.shell'],451:['SshRemoteConnection.default_system_shell'],455:['SshRemoteConnection.build_command'],506:['SshRemoteConnection.build_stdio_command'],547:['SshRemoteConnection.build_forward_ports_command'],571:['SshRemoteConnection.upload_directory'],631:['SshRemoteConnection.start_proxy','ProxyTask.wait'],706:['SshRemoteConnection.path_style'],710:['SshRemoteConnection.remote_platform'],714:['SshRemoteConnection.remote_os_version'],718:['SshRemoteConnection.has_wsl_interop'],726:['find_existing_control_master'],804:['new_connection','wait_connection_race','move_socket'],1018:['SshRemoteConnection.ensure_server_binary'],1151:['SshRemoteConnection.download_binary_on_server','ensure_parent'],1251:['SshRemoteConnection.upload_local_server_binary','ensure_parent'],1293:['SshRemoteConnection.extract_server_binary'],1309:['SshRemoteConnection.extract_server_binary_posix'],1344:['SshRemoteConnection.extract_server_binary_windows'],1380:['SshRemoteConnection.build_scp_command'],1412:['SshRemoteConnection.build_sftp_command'],1434:['SshRemoteConnection.upload_file'],1489:['is_sftp_available'],1496:['new_socket_posix'],1505:['new_socket_windows'],1532:['SshSocket.ssh_command'],1577:['SshSocket.run_command'],1588:['SshSocket.ssh_options'],1622:['SshSocket.ssh_command_options'],1642:['SshSocket.environment_posix_command'],1646:['SshSocket.environment_posix_argument_command'],1650:['SshSocket.environment_posix','probe_environment_posix'],1660:['SshSocket.os_version'],1674:['SshSocket.home_dir'],1693:['SshSocket.platform_windows'],1718:['SshSocket.probe_is_windows'],1733:['SshSocket.environment_windows','encode_powershell'],1768:['command_output'],1795:['probe_environment_posix'],1817:['parse_port_number'],1823:['split_port_forward_tokens'],1857:['parse_port_forward_spec'],1892:['parse_command_line'],2013:['SshConnectionOptions.ssh_destination_args'],2028:['SshConnectionOptions.additional_args_for_scp'],2032:['SshConnectionOptions.additional_args'],2068:['SshConnectionOptions.scp_destination'],2076:['SshConnectionOptions.connection_string'],2091:['build_command_posix'],2142:['posix_working_dir_prefix'],2183:['ssh_command_template'],2224:['build_command_windows','encode_powershell']}
OWNERSHIP='Inputs that Rust borrows use & and destructive child readers use mut. Consuming options, commands, channels and constructors take V values. Host uses real sync.arc ownership; child/askpass/proxy/temp-directory/mutex-slot/RPC resources are unique Drop owners. NativeApi executor operations retain their V owners across readiness waits and must propagate cancellation; execute concurrently drains stdout/stderr while writing+closing stdin. NativeApi creates askpass forwarding callbacks and owns their delegate context through Host, and password proxies own encrypted-password captures. Returned strings/arrays own storage; to_cow returns a direct named-lifetime reference to the host: hostname text is borrowed, while preformatted canonical IP storage permits deferring its independent allocation to into_owned. No ownership suppression or compiler modification is used.'

IMPL=json.loads((ROOT/'translations/reports/ssh_method_cleanup_adaptations.json').read_text())['implementations']
for source_line,symbols in MAP.items():
 MAP[source_line]=[entry for symbol in symbols for entry in ([symbol,IMPL[symbol]] if symbol in IMPL else [symbol])]

def write(suffix,value):
 (repo_path(ROOT, Path("docs") / (f'ssh_{suffix}.json'))).write_text(json.dumps(value,indent=2,ensure_ascii=False)+'\n')

def record(path):
 raw=path.read_bytes();blob=hashlib.sha1(b'blob '+str(len(raw)).encode()+b'\0'+raw).hexdigest()
 assert blob==BLOB,(blob,BLOB)
 inv=inventory(path,True,True,True,True);inv['file']=SOURCE
 assert len(inv['functions'])==75 and len(inv['comments'])==108
 assert inv['production_sections']==[{'start_line':1,'end_line':2332}]
 write('source_inventory',inv)
 found=declarations('remotessh')
 def targets(symbols):
  assert all(s in found for s in symbols),[s for s in symbols if s not in found]
  return {'v_symbols':symbols,'v_files':sorted({found[s] for s in symbols})}
 def fn_for(line):
  return next(f for f in inv['functions'] if f['source_line']<=line<=f['end_line'])
 functions=[]
 for f in inv['functions']:
  entry={k:f[k] for k in ('source_line','end_line','rust_owner','rust_name')}
  entry.update(status='translated',**targets(MAP[f['source_line']]))
  functions.append(entry)
 production=''.join(raw.decode().splitlines(keepends=True)[:2332]);masked,_=mask_rust(production)
 line_at=lambda pos:masked[:pos].count('\n')+1
 macros=[];closures=[];asyncs=[];derives=[]
 for m in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]',masked):
  line=line_at(m.start());macros.append({'source_line':line,'rust_name':m[1]+'!','status':'translated',**targets(MAP[fn_for(line)['source_line']])})
 for line,start,end in closure_sites(masked):
  closures.append({'source_line':line,'source_parameters':production[start:end],'status':'translated','ownership':OWNERSHIP,**targets(MAP[fn_for(line)['source_line']])})
 for m in re.finditer(r'\basync\s+(?:move\s+)?\{',masked):
  line=line_at(m.start());asyncs.append({'source_line':line,'status':'translated','ownership':OWNERSHIP,**targets(MAP[fn_for(line)['source_line']])})
 for m in re.finditer(r'#\[derive\([^]]*\)\]',masked):
  line=line_at(m.start())
  owner='SshConnectionHost' if line<100 else 'SshConnectionOptions'
  symbols=[owner+'.equals',owner+'.serialize',owner+'.debug',owner+'.hash','deserialize_host' if line<100 else 'deserialize_options']
  if line>100:symbols.append('default_options')
  derives.append({'source_line':line,'status':'translated','adaptation':'IClone creates independent owned strings and arrays. Concrete equals methods compare active variants and optionality; scalar fields remain copyable. DerivedApi explicitly supplies missing serde, Formatter and Hasher runtimes: externally tagged Hostname/IpAddr host enum, original snake_case options fields and null Option values, Rust debug formatting and original variant/field hash feed order. No V-native implicit struct JSON format is substituted.',**targets(symbols)})
 write('translation_map',{'source':SOURCE,'commit':COMMIT,'module':'remotessh','functions':functions,'macros':macros,'closures':closures,'async_blocks':asyncs,'derives':derives,'ownership_adaptations':{'mode':'Unmodified V -ownership with -no-skip-unused','borrows':OWNERSHIP,'async':'Native executor scheduling and I/O are typed integration boundaries. Translated executor/worker entrypoints preserve the original await ordering, cancellation race and errors; proxy retains a concrete native task owner. See ssh_adapters.md.'}})
 for target in (ROOT/'modules/remote/remotessh').glob('*.v'):
  if target.name=='source_comments.v':continue
  value=re.sub(r'^// BEGIN ssh adapted L\d+\n.*?^// END ssh adapted\n','',target.read_text(),flags=re.M|re.S)
  target.write_text(value)
 ledger=['// SPDX-License-Identifier: GPL-3.0-or-later','// Copyright Zed Industries, Inc. Original production comments retained verbatim.','module remotessh','']
 comments=[]
 for i,c in enumerate(inv['comments'],1):
  line=c['line'];marker=f'ssh.rs:L{line}:C{i:03d}'
  ledger+=['// '+marker]+['// '+part for part in c['text'].splitlines()]+['']
  if line==42:symbol='wait_connection_race'
  elif line in (48,49):symbol='SshRemoteConnection.kill'
  elif line==178:symbol='new_socket_windows'
  elif line in (723,724):symbol='find_existing_control_master'
  else:symbol=MAP[fn_for(line)['source_line']][0]
  symbol=IMPL.get(symbol,symbol)
  filename=found[symbol];target=repo_path(ROOT, filename);value=target.read_text();name=symbol.split('.')[-1]
  rx=r'^(?:pub\s+)?fn\s+(?:\([^\n]*\)\s+)?'+re.escape(name)+r'(?:\[[^\n]*?\])?\('
  matches=list(re.finditer(rx,value,re.M))
  if '.' in symbol:
   owner=symbol.split('.')[0];matches=[m for m in matches if re.search(r'\([^)]*\b'+re.escape(owner)+r'(?:\[[^\n]*?\])?\)',m[0])]
  assert matches,(line,symbol,filename)
  adapted=re.sub(r'^\s*//[/!]?\s?','',c['text']).replace('`None`','an empty optional value').replace('`master_process`','the master-process slot')
  if not adapted:adapted='Continue the explanation below.'
  if line==1899:adapted='The source disallowed-options comment lists -F, but its actual ALLOWED_ARGS permits -F; retain the executable allowlist, including this pinned discrepancy.'
  if 2259<=line<=2267:
   replacements={2259:'The disabled V equivalent would iterate: for key, value in input.env {',2260:'    assignment := key + "=" + value',2261:'    // Write an environment assignment to the PowerShell command.',2262:'    // Prefix its variable with $env: and quote its value.',2263:'    // Keep the original environment key.',2264:'    // Use NativeApi.quote(.powershell, &value) for the value.',2265:'    // Separate assignments with sequential_and(.powershell).',2266:'    // Propagate any quoting error before command construction.',2267:'} // Keep this block disabled until the Windows command-length limit is addressed.'}
   adapted=replacements[line]
  block=f'// BEGIN ssh adapted L{line}\n// {adapted}\n// END ssh adapted\n'
  position=matches[0].start();target.write_text(value[:position]+block+value[position:])
  comments.append({'source_line':line,'text':c['text'],'marker':marker,'v_file':'remotessh/source_comments.v','translated_v_file':filename,'translated_comment':adapted,'implementation_symbols':[symbol]})
 (ROOT/'modules/remote/remotessh/source_comments.v').write_text('\n'.join(ledger).rstrip()+'\n')
 write('comment_preservation',{'source':SOURCE,'comments':comments})
 write('upstream',{'rank':89,'repository':'https://github.com/zed-industries/zed','commit':COMMIT,'path':SOURCE,'url':f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}','git_blob':BLOB,'sha256':hashlib.sha256(raw).hexdigest(),'bytes':len(raw),'lines':raw.count(b'\n'),'production_bytes':inv['production_bytes'],'production_sections':inv['production_sections'],'production_functions':75,'interface_declarations':0,'production_comments':108,'production_macros':len(macros),'closures':len(closures),'derives':len(derives),'separate_async_blocks':len(asyncs),'excluded_test_helpers':0,'excluded_inline_test_modules':inv['excluded_inline_test_modules'],'license':'GPL-3.0-or-later','license_source':'crates/remote/Cargo.toml','license_source_blob':'54b95140ee8bcd3a8ce1a18da91bfcadb5ec348e'})
 assert check('remotessh','ssh_translation_map.json','ssh_source_inventory.json',75)
 print(f'Recorded rank89:75 functions,108 comments,{len(macros)} macros,{len(closures)} closures,{len(derives)} derives,{len(asyncs)} async blocks.')
if __name__=='__main__':record(Path(sys.argv[1]))
