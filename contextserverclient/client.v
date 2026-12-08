// SPDX-License-Identifier: GPL-3.0-or-later
module contextserverclient

import os
import sync.arc

/// Creates a new Client instance for a context server.
///
/// This function initializes a new Client by spawning a child process for the context server,
/// setting up communication channels, and initializing handlers for input/output operations.
/// It takes a server ID, binary information, and an async app context as input.
pub fn stdio(id ContextServerId,binary ModelContextServerBinary,working_directory ?string,app arc.Arc[Resource],mut host Host) !Client {
 log(mut host,'debug','starting context server (executable=${binary.executable}, args=${binary.args})')
 server_name:=executable_name(&binary.executable)
 timeout:=if seconds:=binary.timeout_seconds {?u64(seconds*1000)} else {none}
 transport:=host.stdio_transport(binary,working_directory,app.get())!
 return new_client(id,arc.new(server_name),transport,timeout,app,mut host)
}
fn executable_name(path &string) string {
 // Path::file_name ignores trailing separators and dot components, but an
 // empty path, a root, or a final parent component has no file name.
 normalized:=path.trim_right(os.path_separator)
 if normalized.len==0 { return '' }
 mut components:=normalized.split(os.path_separator)
 for components.len>0 && (components.last()=='.' || components.last().len==0) { components.pop() }
 if components.len==0 || components.last()=='..' { return '' }
 return components.last().clone()
}
/// Creates a new Client instance for a context server.
pub fn new_client(id ContextServerId,name arc.Arc[string],transport arc.Arc[Resource],timeout ?u64,app arc.Arc[Resource],mut host Host) !Client {
 outbound:=host.unbounded_channel();signal:=host.barrier_channel()
 subscriptions:=arc.new(SubscriptionCell{})
 responses:=arc.new(ResponseRegistry{})
 requests:=arc.new(RequestRegistry{})
 last_error:=arc.new(ErrorCell{})
 executor:=host.background_executor(app.get())
 jobs:=IoJobs{input:InputJob{transport:transport.clone(),subscriptions:subscriptions.clone(),responses:responses.clone(),requests:requests,app:app.clone()},stderr:ErrorJob{transport:transport.clone()},output:OutputJob{transport:transport.clone(),receiver:outbound.receiver.clone(),responses:responses.clone(),last_error:last_error.clone(),signal:[signal.sender.clone()]}}
 tasks:=host.spawn_io(jobs,app.get(),executor.get())
 return Client{server_id:id,name:name,counter:arc.new(IdCounter{}),outbound:outbound.sender.clone(),subscriptions:subscriptions,responses:responses,tasks:arc.new(TaskCell{data:TaskState{tasks:tasks}}),shutdown:arc.new(ShutdownCell{data:ShutdownState{receiver:[signal.receiver.clone()]}}),executor:executor,transport:transport,app:app,request_timeout:timeout,last_error:last_error}
}
fn log(mut host Host,level string,message string) { host.log(&level,&message) }
/// A future that resolves once the transport's output loop has terminated
/// — after a send failure, or when this client is dropped — yielding the
/// authentication challenge recorded by the transport if it shut down on a
/// `401 Unauthorized` response.
///
/// Unlike `last_transport_error`, this does not require a request to be in
/// flight when the transport fails. Returns `None` if the shutdown signal
/// was already claimed: there is a single signal per client.
pub fn (client &Client) wait_for_shutdown() ?ShutdownFuture {
 cell:=client.shutdown.get()
 lock cell.data {
  if cell.data.receiver.len==0 { return none }
  return ShutdownFuture{receiver:cell.data.receiver.pop(),transport:client.transport.clone()}
 }
}
pub fn (future &ShutdownFuture) poll(mut host Host) ShutdownPoll {
 if !host.signal_ready(future.receiver.get()) { return ShutdownPoll{state:.pending} }
 return ShutdownPoll{state:.ready,challenge:host.auth_challenge(future.transport.get())}
}
/// Sends a notification to the context server without expecting a response.
/// This function serializes the notification and sends it through the outbound channel.
pub fn (client &Client) notify['b](method &'b string,params &'b JsonValue,mut host Host) ! {
 message:=Notification{method:method,params:params}.encode()
 host.try_send(client.outbound.get(),message)!
}
/// Notify the underlying transport of the negotiated MCP protocol version
/// so it can stamp subsequent requests (e.g. HTTP's `MCP-Protocol-Version`
/// header required from 2025-06-18 onward).
pub fn (client &Client) set_protocol_version(version &string,mut host Host) { host.set_protocol_version(client.transport.get(),version) }
pub fn (client &Client) str() string { return 'Context Server Client { id: "${client.server_id.str()}", name: "${*client.name.get()}", .. }' }
