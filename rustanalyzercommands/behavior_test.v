// vtest vflags: -ownership
module rustanalyzercommands

import sync.arc

struct TestHost {
mut:
	servers []Server
	upstream ?u64
	buffer ?Buffer
	open_error bool
	request_error bool
	local_error bool
	missing_local bool
	requests []FlycheckRequest
	local []FlycheckOperation
	logs []string
	updates []LanguageServerUpdate
}
fn (host &TestHost) upstream_project_id(_ &Project) ?u64 { return host.upstream }
fn (host &TestHost) language_server_statuses(_ &Project) []Server {
	mut result := []Server{}
	for server in host.servers { result << Server{server.id, server.name.clone()} }
	return result
}
fn (host &TestHost) language_server_exists(_ &Project, _ u64) bool { return !host.missing_local }
fn (mut host TestHost) open_buffer(_ &Project, _ &string) !Buffer {
	if host.open_error { return error('buffer failed') }
	return host.buffer or { Buffer{remote_id: 77} }
}
fn (mut host TestHost) request_upstream(request FlycheckRequest) ! {
	if host.request_error { return error('transport failed') }
	host.requests << request
}
fn (mut host TestHost) notify_local(_ &Project, _ u64, operation FlycheckOperation) ! {
	if host.local_error { return error('notify failed') }
	host.local << operation
}
fn (mut host TestHost) log_status(_ ServerHealth, message &string) { host.logs << message.clone() }
fn (mut host TestHost) emit_update(_ &Project, update LanguageServerUpdate) ! { host.updates << update }

fn test_server_selection_buffer_unique_fallback_and_ambiguity() {
	project := Project{id: 1}
	mut host := TestHost{servers: [Server{10, 'rust-analyzer'}, Server{11, 'other'}]}
	assert find_rust_analyzer_server(&project, none, &host)? == 10
	assert find_rust_analyzer_server(&project, Buffer{rust_analyzer_server_id: 9}, &host)? == 9
	host.servers << Server{12, 'rust-analyzer'}
	assert find_rust_analyzer_server(&project, none, &host) == none
}

fn test_all_three_commands_route_upstream_and_local() {
	project := arc.new(Project{id: 1})
	mut host := TestHost{servers: [Server{10, 'rust-analyzer'}], upstream: 42, buffer: Buffer{remote_id: 77}}
	t1 := cancel_flycheck(project.clone(), none, mut host)
	t1.run(mut host)!
	t2 := run_flycheck(project.clone(), 'main.rs'.to_owned(), mut host)
	t2.run(mut host)!
	t3 := clear_flycheck(project.clone(), none, mut host)
	t3.run(mut host)!
	assert host.requests.len == 3
	assert host.requests[0].operation == .cancel
	assert host.requests[1].operation == .run
	assert host.requests[1].buffer_id? == 77
	assert host.requests[1].project_id == 42 && !host.requests[1].current_file_only
	assert host.requests[2].operation == .clear
	host.upstream = none
	t4 := cancel_flycheck(project.clone(), none, mut host)
	t4.run(mut host)!
	t5 := run_flycheck(project.clone(), none, mut host)
	t5.run(mut host)!
	t6 := clear_flycheck(project.clone(), none, mut host)
	t6.run(mut host)!
	assert host.local == [.cancel, .run, .clear]
}

fn test_errors_and_disappeared_servers() {
	project := arc.new(Project{id: 1})
	mut host := TestHost{servers: [Server{10, 'rust-analyzer'}], open_error: true}
	open := run_flycheck(project.clone(), 'main.rs'.to_owned(), mut host)
	if _ := open.run(mut host) { assert false } else { assert err.msg() == 'buffer failed' }
	host.open_error = false
	host.request_error = true
	host.upstream = 42
	remote := clear_flycheck(project.clone(), none, mut host)
	if _ := remote.run(mut host) { assert false } else { assert err.msg().starts_with('lsp ext clear flycheck proto request:') }
	host.upstream = none
	host.missing_local = true
	missing := run_flycheck(project.clone(), none, mut host)
	missing.run(mut host)!
	assert host.local.len == 0
}

fn expired_subscription() NotificationSubscription {
	project := arc.new(Project{id: 9})
	server := Server{1, 'rust-analyzer'}
	return register_notifications(project.downgrade(), &server)
}

fn test_status_logging_and_weak_subscription_lifetime() {
	project := arc.new(Project{id: 1})
	server := Server{10, 'rust-analyzer'}
	subscription := register_notifications(project.downgrade(), &server)
	mut host := TestHost{}
	subscription.handle(ServerStatusParams{health: .warning, message: 'busy'.to_owned()}, mut host)
	assert host.logs == ['Language server rust-analyzer (id 10) status update: busy']
	assert host.updates.len == 1 && host.updates[0].status == .warning
	assert host.updates[0].message? == 'busy'
	expired := expired_subscription()
	expired.handle(ServerStatusParams{health: .error, message: 'gone'.to_owned()}, mut host)
	assert host.logs.len == 2 && host.updates.len == 1
}
