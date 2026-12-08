// SPDX-License-Identifier: GPL-3.0-or-later
module contextserverclient

import sync.arc
import sync.stdatomic

pub const json_rpc_version='2.0'
pub const default_request_timeout_ms=u64(60000)
// Standard JSON-RPC error codes
pub const parse_error=-32700
pub const invalid_request=-32600
pub const method_not_found=-32601
pub const invalid_params=-32602
pub const internal_error=-32603
pub type RequestId=int|string
@[heap]
pub struct JsonValue implements IClone { pub: text string='null' }
pub struct RpcError implements IClone { pub: message string code int }
pub enum MessageKind { request response notification unhandled }
pub struct ParsedMessage implements IClone { pub: kind MessageKind=.unhandled id RequestId method string params JsonValue result ?JsonValue failure ?RpcError }
pub struct Request['a] { pub: id RequestId method &'a string params &'a JsonValue }
pub struct Notification['a] { pub: method &'a string params &'a JsonValue }
pub struct AnyRequest['a] { pub: id &'a RequestId method &'a string params &'a JsonValue }
pub struct CspResult implements IClone { pub: result ?JsonValue error_value ?RpcError is_error bool }
pub struct Response implements IClone { pub: id RequestId value CspResult }
pub struct StdinPrefix implements IClone { pub: bytes []u8 }
pub fn (prefix &StdinPrefix) str() string { return 'StdinPrefix([REDACTED ${prefix.bytes.len} bytes])' }
pub struct ModelContextServerBinary implements IClone { pub: executable string args []string env ?map[string]string timeout_seconds ?u64 stdin_prefix ?StdinPrefix }
pub struct ContextServerId implements IClone { owner arc.Arc[string] }
pub fn server_id(text string) ContextServerId { return ContextServerId{owner:arc.new(text)} }
pub fn (id &ContextServerId) clone() ContextServerId { return ContextServerId{owner:id.owner.clone()} }
pub fn (id &ContextServerId) str() string { return id.owner.get().clone() }
@[noinit]
pub struct Resource implements Drop { pub: id u64 release fn(u64) @[required] }
pub fn (mut value Resource) drop() { value.release(value.id) }
pub fn resource(id u64,release fn(u64)) arc.Arc[Resource] { return arc.new(Resource{id:id,release:release}) }
pub struct ChannelPair implements Owned { pub: sender arc.Arc[Resource] receiver arc.Arc[Resource] }
pub enum PollState { pending ready done }
pub struct StringPoll implements IClone { pub: state PollState message string }
pub struct AuthChallenge implements IClone { pub: payload string }
pub struct ShutdownPoll implements IClone { pub: state PollState challenge ?AuthChallenge }
pub struct RequestPoll implements IClone { pub: state PollState result ?JsonValue error_value ?ClientError }
pub enum ClientErrorKind { ordinary request_canceled }
pub struct ClientError implements IClone { pub: kind ClientErrorKind message string }
pub struct RequestCanceled implements IError {}
pub fn (_ &RequestCanceled) msg() string { return 'Context server request was canceled' }
pub fn (_ &RequestCanceled) code() int { return 0 }
pub fn (_ &RequestCanceled) str() string { return 'Context server request was canceled' }
struct ResponseState { mut: delivered bool canceled bool response string }
pub struct ResponseCell { mut: data shared ResponseState }
struct PendingResponses { mut: alive bool=true handlers map[string]arc.Arc[ResponseCell] }
pub struct ResponseRegistry { mut: data shared PendingResponses }
struct LastError { mut: error_value ?string }
pub struct ErrorCell { mut: data shared LastError }
struct ShutdownState { mut: receiver []arc.Arc[Resource] }
pub struct ShutdownCell { mut: data shared ShutdownState }
struct TaskState { mut: tasks []arc.Arc[Resource] }
pub struct TaskCell { mut: data shared TaskState }
struct IdCounter { mut: next stdatomic.AtomicVal[int] }
pub struct Client implements Owned {
 server_id ContextServerId
 name arc.Arc[string]
 counter arc.Arc[IdCounter]
 outbound arc.Arc[Resource]
 subscriptions arc.Arc[SubscriptionCell]
 responses arc.Arc[ResponseRegistry]
 tasks arc.Arc[TaskCell]
 shutdown arc.Arc[ShutdownCell]
 executor arc.Arc[Resource]
 transport arc.Arc[Resource]
 app arc.Arc[Resource]
 request_timeout ?u64
 last_error arc.Arc[ErrorCell]
}
pub struct ShutdownFuture implements Owned { receiver arc.Arc[Resource] transport arc.Arc[Resource] }
pub struct RequestFuture['a] implements Owned {
 client &'a Client
 receiver arc.Arc[ResponseCell]
 method string
 id int
 started u64
 timeout ?u64
 cancel []arc.Arc[Resource]
mut:
 done bool
}
pub struct InputJob implements Owned { transport arc.Arc[Resource] subscriptions arc.Arc[SubscriptionCell] responses arc.Arc[ResponseRegistry] requests arc.Arc[RequestRegistry] app arc.Arc[Resource] mut: ended bool }
pub struct ErrorJob implements Owned { transport arc.Arc[Resource] mut: ended bool }
pub struct OutputJob implements Owned, Drop { transport arc.Arc[Resource] receiver arc.Arc[Resource] responses arc.Arc[ResponseRegistry] last_error arc.Arc[ErrorCell] mut: signal []arc.Arc[Resource] ended bool }
pub struct IoJobs implements Owned { pub: input InputJob stderr ErrorJob output OutputJob }
pub interface NotificationHandler { mut: call(payload JsonValue,app arc.Arc[Resource]) }
pub interface RequestHandler { mut: call(id RequestId,params &JsonValue,app arc.Arc[Resource]) }
pub interface Host {
mut:
 stdio_transport(binary ModelContextServerBinary,working_directory ?string,app &Resource) !arc.Arc[Resource]
 unbounded_channel() ChannelPair
 barrier_channel() ChannelPair
 background_executor(app &Resource) arc.Arc[Resource]
 spawn_io(jobs IoJobs,app &Resource,executor &Resource) []arc.Arc[Resource]
 receive(transport &Resource) StringPoll
 receive_err(transport &Resource) StringPoll
 send(transport &Resource,message string) !
 try_send(sender &Resource,message string) !
 receive_outbound(receiver &Resource) StringPoll
 signal_ready(receiver &Resource) bool
 auth_challenge(transport &Resource) ?AuthChallenge
 set_protocol_version(transport &Resource,version &string)
 cancel_ready(receiver &Resource) bool
 monotonic_ms() u64
 yield_now()
 log(level &string,message &string)
}
