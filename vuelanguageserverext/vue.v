// Zed crates/project/src/lsp_store/vue_language_server_ext.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module vuelanguageserverext

pub const request_method = 'tsserver/request'
pub const response_method = 'tsserver/response'
pub const vue_server_name = 'vue-language-server'
pub const vtsls = 'vtsls'
pub const ts_ls = 'typescript-language-server'
pub struct VueServerRequest {
pub:
	id u64
	command string
	payload_json string
}
pub struct TypescriptServerResponse {
pub:
	id u64
	body_json string = 'null'
}
pub struct LanguageServer {
pub:
	id u64
	name string
}
pub enum ResponseKind {
	success
	request_error
	no_response
}
pub struct CommandResponse {
pub:
	kind ResponseKind
	body_json ?string
	detail string
}
// The host resolves weak LSP store references, retains server handles for
// each detached request, and extracts an optional body from a JSON object.
pub interface LspHost {
	server_for_id(store u64,id u64) ?LanguageServer
	local_servers(store u64) []LanguageServer
	request_timeout_ms() int
mut:
	register_notification(store u64,server_id u64,method &string)
	spawn_request(target u64,vue u64,request VueServerRequest,timeout_ms int)
	execute_command(target u64,method &string,command &string,payload &string,timeout_ms int) CommandResponse
	notify(server u64,method &string,responses []TypescriptServerResponse) !
	warn(message &string)
}
pub fn register_requests(store u64,server &LanguageServer,mut host LspHost) {
	if server.name != vue_server_name { return }
	method := request_method
	host.register_notification(store,server.id,&method)
}
pub fn forward_requests(store u64,vue_server_id u64,requests []VueServerRequest,mut host LspHost) {
	vue := host.server_for_id(store,vue_server_id) or { return }
	servers := host.local_servers(store)
	mut target_id := ?u64(none)
	for i in 0 .. servers.len {
		if servers[i].name in [vtsls,ts_ls] { target_id=servers[i].id; break }
	}
	id := target_id or {
		null_responses(vue.id,&requests,mut host)
		return
	}
	target := host.server_for_id(store,id) or {
		null_responses(vue.id,&requests,mut host)
		return
	}
	timeout := host.request_timeout_ms()
	for i in 0 .. requests.len {
		req := &requests[i]
		host.spawn_request(target.id,vue.id,VueServerRequest{id:req.id,command:req.command.clone(),payload_json:req.payload_json.clone()},timeout)
	}
}
fn null_responses(vue u64,requests &[]VueServerRequest,mut host LspHost) {
	message := 'vue-language-server forwarding skipped: language server not found. Returning null tsserver responses'
	host.warn(&message)
	if requests.len == 0 { return }
	mut responses := []TypescriptServerResponse{}
	for i in 0 .. requests.len { responses << TypescriptServerResponse{id:(*requests)[i].id} }
	method := response_method
	host.notify(vue,&method,responses) or {}
}
pub fn execute_request(target u64,vue u64,request VueServerRequest,timeout_ms int,mut host LspHost) {
	method := 'typescript.tsserverRequest'
	response := host.execute_command(target,&method,&request.command,&request.payload_json,timeout_ms)
	mut body := 'null'
	match response.kind {
		.success { if value := response.body_json { body=value } }
		.request_error {
			message := 'typescript.tsserverRequest failed: ${response.detail} for request ${request.id}'
			host.warn(&message)
		}
		.no_response {
			message := 'typescript.tsserverRequest did not return a response: ${response.detail} for request ${request.id}'
			host.warn(&message)
		}
	}
	notify_method := response_method
	host.notify(vue,&notify_method,[TypescriptServerResponse{id:request.id,body_json:body}]) or {
		message := 'Failed to notify vue-language-server of tsserver response: ${err.msg()}'
		host.warn(&message)
	}
}
