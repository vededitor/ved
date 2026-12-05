// SPDX-License-Identifier: GPL-3.0-or-later
module dapstore

pub fn (mut task BinaryTask) poll(mut host Host) !BinaryPoll {
 if task.phase==.done{return error('binary task already completed')}
 if task.phase==.binary {
  mut result:=host.poll_binary(&task.request[0])!
  if result.pending{return BinaryPoll{pending:true}}
  if result.values.len==0{return error('adapter returned no binary')}
  if task.store_owner.len>0 {
   _=task.store_owner[0].upgrade() or {return error('DAP store was released')}
  }
  task.binary=[result.values.pop()]
  task.request=[host.begin_environment(&task.environment[0],&task.worktree[0])]
  task.phase=.environment
 }
 if task.phase==.environment {
  result:=host.poll_environment(&task.request[0])!
  if result.pending{return BinaryPoll{pending:true}}
  if result.present {
   mut merged:=result.values.clone()
   for key,value in task.binary[0].envs {merged[key]=value.clone()}
   task.binary[0].envs=merged
  }
  task.phase=.done
  completed:=task.binary
  task.binary=[]DebugAdapterBinary{}
  return BinaryPoll{values:completed}
 }
 if task.phase==.remote {
  mut result:=host.poll_binary(&task.request[0])!
  if result.pending{return BinaryPoll{pending:true}}
  if result.values.len==0{return error('remote returned no binary')}
  binary:=result.values.pop()
  mapped:=adapt_remote_binary(&task.remote[0],binary,mut host)!
  task.phase=.done
  return BinaryPoll{values:[mapped]}
 }
 return BinaryPoll{pending:true}
}
pub fn adapt_remote_binary(remote &Entity,binary DebugAdapterBinary,mut host Host) !DebugAdapterBinary {
 if binary.connection.len>0 {
  connection:=&binary.connection[0]
  timeout:=connection.timeout or {host.default_timeout()}
  proxies:=host.proxy_commands(remote,connection,timeout,&binary)!
  if proxies.len>0 {
   empty:=[]PortForward{}
   command:=host.build_command(remote,proxies[0].proxy.program.clone(),&proxies[0].proxy.args,&binary.envs,binary.cwd,&empty)!
   child:=host.build_command(remote,proxies[0].child.program.clone(),&proxies[0].child.args,&binary.envs,binary.cwd,&empty)!
   return DebugAdapterBinary{command:command.program.clone(),arguments:command.args.clone(),envs:command.env.clone(),connection:[TcpArguments{host:connection.host.clone(),port:connection.port,timeout:timeout,proxy:[StdioProxy{command:child.program.clone(),arguments:child.args.clone()}]}],request_args:binary.request_args}
  }
 }
 mut forwarding:=[]PortForward{}
 mut connections:=[]TcpArguments{}
 if binary.connection.len>0 {
  original:=&binary.connection[0]
  local_host:='127.0.0.1'
  mut port:=original.port
  if !host.shares_network(remote) {
   port=host.unused_port(&local_host)!
   forwarding<<PortForward{local_port:port,remote_host:original.host.clone(),remote_port:original.port}
  }
  connections<<TcpArguments{host:local_host,port:port,timeout:original.timeout}
 }
 command:=host.build_command(remote,binary.command,&binary.arguments,&binary.envs,binary.cwd,&forwarding)!
 return DebugAdapterBinary{command:command.program.clone(),arguments:command.args.clone(),envs:command.env.clone(),connection:connections,request_args:binary.request_args}
}

pub fn (mut task ScenarioTask) poll(mut host Host) !ScenarioPoll {
 if task.done{return ScenarioPoll{}}
 for task.index<task.locators.len {
  if task.request.len==0 {task.request=[host.begin_scenario(&task.locators[task.index],&task.build,&task.label,&task.adapter)]}
  result:=host.poll_scenario(&task.request[0])!
  if result.pending{return ScenarioPoll{pending:true}}
  task.request=[]Entity{}
  if result.values.len>0 {task.done=true;return result}
  task.index++
 }
 task.done=true
 return ScenarioPoll{}
}
pub fn (task &LocatorTask) poll(mut host Host) !RequestPoll {
 result:=host.poll_request(&task.request) or {
  if !task.local{return err}
  host.log_error(err.msg())
  return error('None of the locators for task `${task.label}` completed successfully')
 }
 if result.pending{return result}
 if result.values.len==0{return error('None of the locators for task `${task.label}` completed successfully')}
 return result
}
pub fn (mut task BootTask) poll(mut host Host) !bool {
 if task.done{return true}
 if task.request.len==0 {
  mut binary:=task.binary.poll(mut host)!
  if binary.pending{return false}
  if binary.values.len==0{return error('adapter returned no binary')}
  task.request=[host.begin_boot(&task.session,binary.values.pop(),task.worktree.clone(),task.store.clone())]
 }
 result:=host.poll_unit(&task.request[0])!
 if result.pending{return false}
 task.done=true
 return true
}
pub fn (mut task ShutdownTask) poll(mut host Host) !bool {
 if task.error_message.len>0{return error(task.error_message.clone())}
 if task.stage==3{return true}
 if task.stage==0 {
  mut pending:=false
  for i in 0..task.children.len {
   done:=task.children[i].poll(mut host) or {true}
   if !done{pending=true}
  }
  if pending{return false}
  task.stage=1
 }
 if task.stage==1 {
  if task.own.len>0 {
   // Session::shutdown has no error result; host failures are logged at the
   // external boundary without changing parent shutdown ordering.
   result:=host.poll_unit(&task.own[0]) or {host.log_error(err.msg());UnitPoll{}}
   if result.pending{return false}
  }
  task.stage=2
 }
 if task.parent.len>0 {
  if !task.parent[0].poll(mut host)!{return false}
 }
 task.stage=3
 return true
}

pub fn format_value(input string) string {
 mut value:=input
 if index:=value.index('\n') {value=value[..index]+'…'}
 if value.len>100 {
  mut index:=100
  // If index isn't a char boundary truncate will cause a panic
  for index>0 && value[index]&0xc0==0x80 {index--}
  value=value[..index]+'…'
 }
 return ': ${value}'
}
pub fn (store &DapStore) resolve_inline_value_locations(session Entity,frame u64,buffer Entity,locations []InlineLocation,mut host Host) InlineTask {
 _=store.mode
 snapshot:=host.buffer_snapshot(&buffer)
 locals:=host.variables(&session,frame,false,true)
 globals:=host.variables(&session,frame,true,false)
 return InlineTask{session:session,snapshot:snapshot,frame_id:frame,locations:locations,local_variables:locals,global_variables:globals}
}
fn variable_value(values &[]Variable,name &string) ?string {
 for i in 0..values.len {if values[i].name==*name{return values[i].value.clone()}}
 return none
}
pub fn (mut task InlineTask) poll(mut host Host) ![]InlayHint {
 if task.done{return []InlayHint{}}
 for task.index<task.locations.len {
  location:=&task.locations[task.index]
  position:=host.anchor_after(&task.snapshot,location.row,location.column)
  if location.lookup==.variable {
   mut value:=?string(none)
   if location.scope==.local {value=variable_value(&task.local_variables,&location.variable_name)}
   if value==none {value=variable_value(&task.global_variables,&location.variable_name)}
   if text:=value {task.hints<<InlayHint{position:position,label:format_value(text.clone())}}
  } else {
   if task.request.len==0 {task.request=[host.begin_evaluate(&task.session,task.frame_id,location.variable_name.clone(),'variables')]}
   result:=host.poll_string(&task.request[0]) or {
    host.log_error(err.msg());task.request=[]Entity{};task.index++;continue
   }
   if result.pending{return []InlayHint{}}
   if result.values.len>0 {task.hints<<InlayHint{position:position,label:format_value(result.values[0].clone())}}
   task.request=[]Entity{}
  }
  task.index++
 }
 task.done=true
 result:=task.hints
 task.hints=[]InlayHint{}
 return result
}
pub fn (task &InlineTask) completed() bool{return task.done}

pub fn (mut task IgnoreTask) poll(mut host Host) !bool {
 if task.done {return true}
 result:=host.poll_unit(&task.request[0])!
 if result.pending {return false}
 task.done=true
 return true
}
