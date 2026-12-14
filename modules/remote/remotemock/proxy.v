// SPDX-License-Identifier: GPL-3.0-or-later
module remotemock

import sync.arc

pub struct ReadyProxy { pub: exit_code int }
pub struct ForwardedProxy { activity Sender }
pub struct ProxyPump {
 client_incoming Sender
 server_incoming Sender
 activity Sender
 interceptors MessageInterceptors
mut:
 client_outgoing Receiver
 server_outgoing Receiver
 finished bool
}
pub type ProxyTask = ForwardedProxy | ProxyPump | ReadyProxy

// Ui2's background executor polls this future. Drain ready messages before
// yielding pending, retaining the original server-first select_biased ordering.
pub fn (mut task ProxyTask) poll() ?int {
 match mut task {
  ReadyProxy { return task.exit_code }
  ForwardedProxy { return none }
  ProxyPump {
   if task.finished { return 1 }
   for {
    server := task.server_outgoing.poll()
    if server.closed { task.finished = true; return 1 }
    if server.ready {
     mut message := server.message
     api := task.interceptors.owner.get()
     api.server_to_client(api.context, mut message)
     task.activity.send(Envelope{}) or {}
     task.client_incoming.send(message) or {}
     continue
    }
    client := task.client_outgoing.poll()
    if client.closed { task.finished = true; return 1 }
    if client.ready {
     mut message := client.message
     api := task.interceptors.owner.get()
     api.client_to_server(api.context, mut message)
     task.server_incoming.send(message) or {}
     continue
    }
    return none
   }
  }
 }
}
pub fn (connection &MockRemoteConnection) start_proxy(_ string, _ bool, client_incoming Sender, client_outgoing Receiver, activity Sender, delegate arc.Arc[MockDelegate], cx &Ui2Context) ProxyTask {
 mut owned_delegate := delegate
 defer { owned_delegate.drop() }
 return start_proxy_impl(connection, client_incoming, client_outgoing, activity, cx)
}
fn start_proxy_impl(connection &MockRemoteConnection, client_incoming Sender, client_outgoing Receiver, activity Sender, cx &Ui2Context) ProxyTask {
 if code := proxy_exit_code(connection) { return ReadyProxy{exit_code: code} }
 if mut forwarder := proxy_forwarder_snapshot(connection) {
  defer { forwarder.drop() }
  api := forwarder.owner.get()
  api.forward(api.context, client_incoming, client_outgoing) or { panic(err) }
  return ForwardedProxy{activity: activity}
 }
 server_incoming, server_incoming_receiver := channel(0)
 server_outgoing_sender, server_outgoing := channel(0)
 mut async_context := connection.owner.get().server_cx.get(cx)
 defer { async_context.drop() }
 connection.owner.get().server.reconnect(server_incoming_receiver, server_outgoing_sender)
 interceptors := interceptor_snapshot(connection)
 return ProxyPump{client_incoming: client_incoming, client_outgoing: client_outgoing, server_incoming: server_incoming, server_outgoing: server_outgoing, activity: activity, interceptors: interceptors}
}
