// vtest vflags: -ownership
module xtaskgpui

struct FakeHost {
mut:
	files      map[string]string
	commands   []string
	messages   []string
	checks     int
	updates    int
	prompts    int
	process_ok bool = true
	git_output string
}

fn (mut h FakeHost) env(name string) !string {
	if name == 'CARGO_REGISTRY_TOKEN' { return 'token'.to_owned() }
	return error('unset')
}

fn (mut h FakeHost) read_file(path string) !string {
	if path !in h.files { return error('not found') }
	return h.files[path].clone()
}

fn (mut h FakeHost) write_file(path string, content string) ! { h.files[path] = content }

fn (mut h FakeHost) current_dir() !string { return '/workspace'.to_owned() }

fn (mut h FakeHost) exists(path string) bool { return path in h.files }

fn (mut h FakeHost) spawn_process(command &ProcessCommand) !ProcessHandle {
	h.commands << '${command.program} ${command.arguments.join(' ')}'
	return ProcessHandle{ id: 1 }
}

fn (mut h FakeHost) wait_process(child ProcessHandle) !ProcessOutput {
	assert child.id == 1
	return ProcessOutput{ success: h.process_ok, status: if h.process_ok { '0' } else { '1' }, stdout: h.git_output.clone() }
}

fn (mut h FakeHost) print(message string) { h.messages << message }

fn (mut h FakeHost) flush_stdout() ! { h.prompts++ }

fn (mut h FakeHost) read_line() !string { return ''.to_owned() }

fn (mut h FakeHost) now_seconds() f64 { return 1 }

fn (mut h FakeHost) configure_registry(token &string, user_agent string) ! {
	assert user_agent == 'Zed GPUI releases'
	assert *token == 'token'
}

fn (mut h FakeHost) create_runtime() ! {}

fn (mut h FakeHost) load_workspace_graph() !Graph {
	return Graph{ roots: ['gpui'], links: [DependencyLink{'gpui', 'util', false},
		DependencyLink{'gpui', 'test', true}] }
}

fn (mut h FakeHost) build_publish_plan(graph &Graph) ![]PlanEntry {
	return [PlanEntry{'util', 'gpui_util', 'repository'}]
}

fn (mut h FakeHost) validate(plan &[]PlanEntry) ! {
	assert plan.len == 1
}

fn (mut h FakeHost) check_plan(token &string, plan &[]PlanEntry) ![]CheckedCrate {
	h.checks++
	return [CheckedCrate{ name: 'util', state: .not_published, target_crate_name: 'gpui_util', state_debug: 'NotPublished' }]
}

fn (mut h FakeHost) update_crates(token &string, checked &[]CheckedCrate) ! { h.updates++ }

fn (mut h FakeHost) explain_crate(graph &Graph, name &string) !Graph { return graph.clone() }

fn (mut h FakeHost) display_repository(entry &PlanEntry, args &GpuiArgs) string {
	return '${entry.repository}@${args.sha}'
}

fn test_package_and_dependency_toml_updates() {
	input := '[package]\nname = "collections"\nversion = "0.1.0"\npublish = false\n# keep the license comment\nlicense = "GPL-3.0-or-later"\n[dependencies]\nserde = "1.0"\n'
	name := 'gpui_collections'
	version := '0.2.0'
	output := update_crate_package_fields(&input, &name, &version) or { panic(err) }
	assert output.contains('name = "gpui_collections"')
	assert output.contains('version = "0.2.0"')
	assert output.contains('publish = true\n# keep the license comment')
	workspace := '[workspace]\nresolver = "2"\n[workspace.dependencies]\n# retain this\ncollections = { path = "crates/collections" }\n[profile.dev.package]\ncollections = { codegen-units = 256 }\nutil = { opt-level = 3 }\n'
	mut doc := parse_document(&workspace) or { panic(err) }
	package := 'collections'
	update_dependency_version_in_doc(mut doc, &package, &name, &version) or { panic(err) }
	update_profile_override_in_doc(mut doc, &package, &name) or { panic(err) }
	assert doc.content.contains('# retain this')
	assert doc.content.contains('path = "crates/collections"')
	assert doc.content.contains('package = "gpui_collections"')
	assert doc.content.contains('util = { opt-level = 3 }\ngpui_collections = { codegen-units = 256 }')
}

fn test_publish_dry_run_still_confirms_and_publishes() {
	mut host := FakeHost{}
	name := 'gpui'
	publish_crate(&name, true, mut host) or { panic(err) }
	assert host.commands == ['cargo publish --allow-dirty -p gpui --dry-run',
		'cargo publish --allow-dirty -p gpui']
	assert host.prompts == 1
	assert name == 'gpui'
}

fn test_plan_write_rechecks_registry_and_why_filters_dev_edges() {
	mut host := FakeHost{}
	run_gpui(GpuiCommand{ kind: .plan, args: GpuiArgs{ sha: '0123456789abcdef0123456789abcdef01234567', dry_run: false } }, mut host) or { panic(err) }
	assert host.checks == 2 && host.updates == 1
	assert host.messages[1].contains('util -> gpui_util')
	run_gpui(GpuiCommand{ kind: .why, crate_name: 'util' }, mut host) or { panic(err) }
	assert host.messages.last() == '  gpui -> util'
}

fn test_missing_skip_target_and_failed_command() {
	mut host := FakeHost{}
	version := '1.0.0'
	publish_dependencies(&version, false, 'missing', mut host) or {
		assert err.msg().contains("Could not find package or crate named 'missing'")
		assert host.commands.len == 0
	}
	host.process_ok = false
	command := ProcessCommand{ program: 'false' }
	run_command(&command, mut host) or {
		assert err.msg() == 'Command failed with status 1'
		return
	}
	assert false
}
