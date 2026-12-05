module sandboxbroker

struct AskGroup implements IClone {
	handler u64
	first   Permission
mut:
	requests []RequestedAccess
}

pub fn (broker &Broker) authorize(checks &[]RequestedAccess) ! {
	api := broker.shared_state.services.get()
	execution := broker.execution
	mut granted := []RequestedAccess{}
	for {
		policy := api.api.policy(execution.sandbox)
		mut asks := []AskGroup{}
		for check in checks {
			if granted.any(it.permission == check.permission && it.path == check.path) { continue }
			access := api.api.fs_access(&policy, &check.path, check.permission)
			match access.kind {
				.allow {}
				.deny {
					denied := [check.clone()]
					api.api.report_denial(execution.sandbox, &denied, broker.request.tid)
					return errno(denied_errno(check.permission))
				}
				.ask {
					mut found := false
					for mut group in asks {
						if group.handler == access.handler {
							group.requests << check.clone()
							found = true
							break
						}
					}
					if !found {
						asks << AskGroup{ handler: access.handler, first: check.permission, requests: [check.clone()] }
					}
				}
			}
		}
		if asks.len == 0 { return }
		group := asks[0].clone()
		match api.api.ask(execution.sandbox, group.handler, &group.requests, broker.request.tid, broker.request.listener, broker.request.id) {
			.granted { granted << group.requests.clone() }
			.denied {
				api.api.report_denial(execution.sandbox, &group.requests, broker.request.tid)
				return errno(denied_errno(group.first))
			}
			.retry {}
		}
	}
}

fn denied_errno(permission Permission) int {
	return if permission == .write { erofs } else { eacces }
}

pub fn (broker &Broker) refuse_existing_entry(parent &OwnedFd, name &string) ! {
	if entry_exists(parent, name)! { return errno(eexist) }
}

pub fn (broker &Broker) check_move(parent &OwnedFd, name &string, from &string, to &string) ! {
	api := broker.shared_state.services.get()
	directory := is_directory_entry(parent, name)!
	for permission in [Permission.read, .write, .connect] {
		allowed := if directory {
			api.api.same_beneath(broker.policy, from, to, permission)
		} else {
			!api.api.widens(broker.policy, from, to, permission)
		}
		if !allowed { return errno(eacces) }
	}
}

fn (broker &Broker) check_link_source(source &string, destination &string) ! {
	broker.authorize(&[RequestedAccess{ permission: .write, path: destination.clone() }])!
	api := broker.shared_state.services.get()
	for permission in [Permission.read, .write, .connect] {
		if api.api.widens(broker.policy, source, destination, permission) { return errno(eacces) }
	}
}
