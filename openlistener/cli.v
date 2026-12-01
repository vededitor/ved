// SPDX-License-Identifier: GPL-3.0-or-later
module openlistener

pub fn handle_cli_connection(connection CliConnection, host &Host) {
	mut active := connection
	received := active.requests.receive()
	if received.present && received.message.kind == .cli {
		handle_cli_request(received.message.cli.clone(), mut active.requests, &active.responses, host)
	}
}
pub fn handle_cli_request(request CliRequest, mut requests Receiver, responses &Native, host &Host) {
	match request.kind {
		.open {
			if request.urls.len > 0 {
				parsed := parse(RawOpenRequest{urls: request.urls.clone(), diff_paths: request.diff_paths.clone(), diff_all: request.diff_all,
					dev_container: request.dev_container, wsl: request.wsl.clone(), open_behavior: BehaviorOption{present: true, value: request.open_behavior}}, host) or {
					send_logged(host, responses, CliResponse{kind: .stderr, message: err.msg()})
					send_logged(host, responses, CliResponse{kind: .exit, status: 1})
					return
				}
				call(host, HostRequest{op: .activate}) or { report_cli_adapter_error(host, responses, err.msg()); return }
				dispatch_open_request(parsed, host) or { report_cli_adapter_error(host, responses, err.msg()); return }
				send_logged(host, responses, CliResponse{kind: .exit, status: 0})
				return
			}
			mut behavior := request.open_behavior
			if behavior == .default_behavior {
				resolved := resolve_open_behavior(&request.paths, responses, mut requests, host) or { report_cli_adapter_error(host, responses, err.msg()); return }
				if resolved.present { behavior = resolved.value }
			}
			if behavior == .default_behavior {
				behavior = open_behavior_for_default_setting(host) or { report_cli_adapter_error(host, responses, err.msg()); return }
			}
			call(host, HostRequest{op: .activate}) or { report_cli_adapter_error(host, responses, err.msg()); return }
			mut status := 0
			open_workspaces(&request, behavior, responses, host) or { status = 1 }
			send_logged(host, responses, CliResponse{kind: .exit, status: status})
		}
		.set_open_behavior {
			// We handle this case in a situation-specific way in
			// resolve_open_behavior
			$if debug { panic('unexpected SetOpenBehavior message') }
			$else { log_error(host, 'unexpected SetOpenBehavior message') }
		}
		.debug_state {
			// Deliberately does not activate the app: activation redraws
			// windows and would disturb the state being inspected.
			mut response := CliResponse{}
			mut status := 0
			if reply := call(host, HostRequest{op: .debug_state_json}) {
				response = CliResponse{kind: .stdout, message: reply.text.clone()}
			} else {
				status = 1
				response = CliResponse{kind: .stderr, message: 'failed to serialize debug state: ${err.msg()}'}
			}
			send_logged(host, responses, response)
			send_logged(host, responses, CliResponse{kind: .exit, status: status})
		}
	}
}

fn report_cli_adapter_error(host &Host, responses &Native, message string) {
	// Native App operations are infallible in Rust. Missing port integrations
	// are explicit failures: report them rather than strand a connected CLI.
	log_error(host, message.clone())
	send_logged(host, responses, CliResponse{kind: .stderr, message: message})
	send_logged(host, responses, CliResponse{kind: .exit, status: 1})
}
