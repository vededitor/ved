// Zed crates/context_server/src/protocol.rs, rank 1268.
// This module implements parts of the Model Context Protocol.
//
// It handles lifecycle messages and provides a general interface for interacting
// with an MCP server. It uses the generic JSON-RPC client to read/write messages
// and the protocol types for serialization/deserialization.
module contextserverprotocol

import time

pub const latest_protocol_version = '2025-11-25'

pub struct Implementation {
pub:
	name string
	version string
}

pub struct InitializeParams {
pub:
	protocol_version string
	client_info Implementation
	// Empty client capabilities and absent metadata, as in the source.
}

pub struct ServerCapabilities {
pub:
	experimental bool
	logging bool
	prompts bool
	resources bool
	tools bool
}

pub struct InitializeResponse {
pub:
	protocol_version string
	server_info Implementation
	capabilities ServerCapabilities
}

pub enum ServerCapability {
	experimental
	logging
	prompts
	resources
	tools
}

pub struct RequestOptions {
pub:
	cancel_receiver ?u64
	timeout ?time.Duration
}

// The transport owns the actual future, one-shot receiver, subscription,
// callback and authentication challenge. These typed IDs are temporary
// boundaries until the JSON-RPC client is connected to the V event loop.
pub struct NotificationSubscription {
pub:
	id u64
}

pub struct ShutdownWaiter {
pub:
	id u64
}

pub interface ClientTransport {
mut:
	initialize(params InitializeParams) !InitializeResponse
	set_protocol_version(version &string)
	request(method &string, params string, options RequestOptions) !string
	notify(method &string, params string) !
	wait_for_shutdown() ?ShutdownWaiter
	on_notification(method &string, callback_id u64) NotificationSubscription
}

pub struct ModelContextProtocol {
mut:
	inner ClientTransport
}

pub fn new(client ClientTransport) ModelContextProtocol {
	return ModelContextProtocol{inner: client}
}

pub fn supported_protocols() []string {
	return [latest_protocol_version, '2025-06-18', '2025-03-26', '2024-11-05']
}

// Initialization consumes the uninitialized connection owner.
pub fn (protocol ModelContextProtocol) initialize(client_info Implementation) !InitializedContextServerProtocol {
	mut client := protocol.inner
	response := client.initialize(InitializeParams{
		protocol_version: latest_protocol_version
		client_info: client_info
	})!
	if response.protocol_version !in supported_protocols() {
		return error('Unsupported protocol version: ${response.protocol_version}')
	}
	// Per MCP 2025-06-18, HTTP transport must attach the negotiated version
	// as MCP-Protocol-Version on every post-initialize request.
	client.set_protocol_version(&response.protocol_version)
	method := 'notifications/initialized'
	client.notify(&method, 'null')!
	return InitializedContextServerProtocol{inner: client, initialize: response}
}

pub struct InitializedContextServerProtocol {
pub:
	initialize InitializeResponse
mut:
	inner ClientTransport
}

// Check if the server supports a specific capability.
pub fn (protocol &InitializedContextServerProtocol) capable(capability ServerCapability) bool {
	capabilities := protocol.initialize.capabilities
	return match capability {
		.experimental { capabilities.experimental }
		.logging { capabilities.logging }
		.prompts { capabilities.prompts }
		.resources { capabilities.resources }
		.tools { capabilities.tools }
	}
}

pub fn (mut protocol InitializedContextServerProtocol) request(method &string, params string) !string {
	return protocol.inner.request(method, params, RequestOptions{})
}

pub fn (mut protocol InitializedContextServerProtocol) request_with(method &string, params string, options RequestOptions) !string {
	return protocol.inner.request(method, params, options)
}

pub fn (mut protocol InitializedContextServerProtocol) notify(method &string, params string) ! {
	protocol.inner.notify(method, params)!
}

// A future resolves once the underlying transport's output loop terminates,
// after a send failure or when the client drops, yielding the authentication
// challenge recorded by the transport if it shut down on 401 Unauthorized.
//
// Servers may accept initialize unauthenticated and only challenge a later
// request or notification. Awaiting this lets the connection owner notice a
// challenge even when no request was in flight to carry a typed error back.
// There is one signal per client; none means it has already been claimed.
pub fn (mut protocol InitializedContextServerProtocol) wait_for_shutdown() ?ShutdownWaiter {
	return protocol.inner.wait_for_shutdown()
}

pub fn (mut protocol InitializedContextServerProtocol) on_notification(method &string, callback_id u64) NotificationSubscription {
	return protocol.inner.on_notification(method, callback_id)
}
