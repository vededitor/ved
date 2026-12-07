module xtaskgpui

import toml

pub enum CommandKind {
	/// Print the publish plan in dependency-first order
	plan
	/// Show the dependency paths that put a crate in the publish list
	why
}

pub struct GpuiArgs implements Owned {
pub:
	/// Full commit SHA to use when checking out workspace crates
	sha string
	/// Whether this is a dry-run
	dry_run bool = true
}

pub struct GpuiCommand implements Owned {
pub:
	kind CommandKind
	args GpuiArgs
	/// Original Cargo package name
	crate_name string
}

pub struct PublishGpuiArgs implements Owned {
pub:
	/// Perform a dry-run and wait for user confirmation before each publish
	dry_run bool
	/// Skip to a specific package (by package name or crate name) and start from there
	skip_to ?string
}

// Typed values supplied by crate_graph, publish_plan, validation, and registry.
pub struct Graph implements IClone {
pub:
	roots []string
	links []DependencyLink
}

pub struct DependencyLink implements IClone {
pub:
	from     string
	to       string
	dev_only bool
}

pub struct PlanEntry implements IClone {
pub:
	original_name string
	crate_name    string
	repository    string
}

pub enum PublishState {
	not_published
	published
	other
}

pub struct CheckedCrate implements IClone {
pub:
	name              string
	state             PublishState
	target_crate_name string
	state_debug       string
}

pub struct ProcessCommand implements Owned {
pub:
	program      string
	arguments    []string
	stdout_piped bool
	stderr_piped bool
}

pub struct ProcessOutput implements Owned {
pub:
	success bool
	status  string
	stdout  string
	stderr  string
}

pub struct ProcessHandle implements Owned {
pub:
	id u64
}

pub interface Host {
mut:
	env(name string) !string
	read_file(path string) !string
	write_file(path string, content string) !
	current_dir() !string
	exists(path string) bool
	spawn_process(command &ProcessCommand) !ProcessHandle
	wait_process(child ProcessHandle) !ProcessOutput
	print(message string)
	flush_stdout() !
	read_line() !string
	now_seconds() f64
	configure_registry(token &string, user_agent string) !
	create_runtime() !
	load_workspace_graph() !Graph
	build_publish_plan(graph &Graph) ![]PlanEntry
	validate(plan &[]PlanEntry) !
	check_plan(token &string, plan &[]PlanEntry) ![]CheckedCrate
	update_crates(token &string, checked &[]CheckedCrate) !
	explain_crate(graph &Graph, name &string) !Graph
	display_repository(entry &PlanEntry, args &GpuiArgs) string
}

pub fn run_gpui(command GpuiCommand, mut host Host) ! {
	match command.kind {
		.plan {
			token := host.env('CARGO_REGISTRY_TOKEN') or { return error('CARGO_REGISTRY_TOKEN is required to inspect crates.io trusted publishing: ${err.msg()}') }
			host.configure_registry(&token, 'Zed GPUI releases')!
			host.create_runtime() or { return error('failed to create Tokio runtime: ${err.msg()}') }
			graph := host.load_workspace_graph()!
			plan := host.build_publish_plan(&graph)!
			host.validate(&plan)!
			mut checked := host.check_plan(&token, &plan)!
			if !command.args.dry_run {
				host.update_crates(&token, &checked)!
				checked = host.check_plan(&token, &plan)!
			}
			host.print('GPUI publish plan (${plan.len} crates, dependencies first):')
			limit := if plan.len < checked.len { plan.len } else { checked.len }
			for i in 0 .. limit {
				name := if checked[i].state == .not_published {
					checked[i].target_crate_name.clone()
				} else {
					checked[i].name.clone()
				}
				repository := host.display_repository(&plan[i], &command.args)
				host.print('${plan[i].original_name} -> ${name} (${repository}) [${checked[i].state_debug}]')
			}
		}
		.why {
			graph := host.load_workspace_graph()!
			explanation := host.explain_crate(&graph, &command.crate_name)!
			host.print('Why `${command.crate_name}` is in the GPUI publish list (A -> B means A depends on B):')
			for root in explanation.roots { host.print('  ${root} is a GPUI workspace root') }
			for link in explanation.links {
				if !link.dev_only { host.print('  ${link.from} -> ${link.to}') }
			}
		}
	}
}

pub fn run_publish_gpui(args PublishGpuiArgs, mut host Host) ! {
	suffix := if args.dry_run { ' (with dry-run)' } else { '' }
	host.print('Starting GPUI publish process${suffix}...')
	start := host.now_seconds()
	check_workspace_root(mut host)!
	if args.skip_to == none {
		check_git_clean(mut host)!
	} else {
		host.print('Skipping git clean check due to --skip-to flag')
	}
	version := read_gpui_version(mut host)!
	host.print('Updating GPUI to version: ${version}')
	publish_dependencies(&version, args.dry_run, args.skip_to, mut host)!
	publish_gpui(&version, args.dry_run, mut host)!
	host.print('GPUI published in ${f32(host.now_seconds() - start)}s')
}

pub fn read_gpui_version(mut host Host) !string {
	contents := host.read_file('crates/gpui/Cargo.toml') or { return error('Failed to read crates/gpui/Cargo.toml: ${err.msg()}') }
	doc := toml.parse_text(contents) or { return error('Failed to parse crates/gpui/Cargo.toml: ${err.msg()}') }
	version := doc.value('package.version')
	if version is string { return version.clone() }
	return error('Failed to find version in crates/gpui/Cargo.toml')
}

pub struct Dependency implements IClone {
pub:
	package_name string
	crate_name   string
	package_dir  string
}

pub fn dependencies() []Dependency {
	return [Dependency{'collections', 'gpui_collections', 'crates'},
		Dependency{'perf', 'gpui_perf', 'tooling'},
		Dependency{'util_macros', 'gpui_util_macros', 'crates'},
		Dependency{'util', 'gpui_util', 'crates'}, Dependency{'gpui_macros', 'gpui-macros', 'crates'},
		Dependency{'http_client', 'gpui_http_client', 'crates'},
		Dependency{'derive_refineable', 'gpui_derive_refineable', 'crates/refineable'},
		Dependency{'refineable', 'gpui_refineable', 'crates'},
		Dependency{'semantic_version', 'gpui_semantic_version', 'crates'},
		Dependency{'sum_tree', 'gpui_sum_tree', 'crates'}, Dependency{'media', 'gpui_media', 'crates'}]
}

pub fn publish_dependencies(new_version &string, dry_run bool, skip_to ?string, mut host Host) ! {
	mut should_skip := skip_to != none
	target := skip_to or { '' }
	for dependency in dependencies() {
		if should_skip {
			if dependency.package_name == target || dependency.crate_name == target {
				host.print('Found skip target: ${dependency.crate_name} (${dependency.package_name})')
				should_skip = false
			} else {
				host.print('Skipping: ${dependency.crate_name} (${dependency.package_name})')
				continue
			}
		}
		host.print('Publishing dependency: ${dependency.crate_name} (package: ${dependency.package_name})')
		update_crate_cargo_toml(&dependency.package_name, &dependency.crate_name, &dependency.package_dir, new_version, mut host)!
		update_workspace_dependency_version(&dependency.package_name, &dependency.crate_name, new_version, mut host)!
		publish_crate(&dependency.crate_name, dry_run, mut host)!
	}
	if should_skip { return error("Could not find package or crate named '${target}' to skip to") }
}

pub fn publish_gpui(new_version &string, dry_run bool, mut host Host) ! {
	gpui := 'gpui'
	crates := 'crates'
	update_crate_cargo_toml(&gpui, &gpui, &crates, new_version, mut host)!
	publish_crate(&gpui, dry_run, mut host)!
}

pub fn update_crate_cargo_toml(package_name &string, crate_name &string, package_dir &string, new_version &string, mut host Host) ! {
	path := '${*package_dir}/${*package_name}/Cargo.toml'
	contents := host.read_file(path.clone()) or { return error('Failed to read ${path}: ${err.msg()}') }
	updated := update_crate_package_fields(&contents, crate_name, new_version)!
	host.write_file(path.clone(), updated) or { return error('Failed to write ${path}: ${err.msg()}') }
}

pub fn update_crate_package_fields(contents &string, crate_name &string, new_version &string) !string {
	mut doc := parse_document(contents)!
	if !doc.has_table('package') { return error('Failed to find [package] section') }
	doc.set_table_field('package', 'name', quote(crate_name))!
	doc.set_table_field('package', 'version', quote(new_version))!
	doc.set_table_field('package', 'publish', 'true')!
	return doc.content
}

pub fn publish_crate(crate_name &string, dry_run bool, mut host Host) ! {
	if dry_run {
		publish_crate_impl(crate_name, true, mut host)!
		host.print('Press Enter to publish for real (or ctrl-c to abort)...')
		host.flush_stdout()!
		_ := host.read_line()!
	}
	publish_crate_impl(crate_name, false, mut host)!
}

fn publish_crate_impl(crate_name &string, dry_run bool, mut host Host) ! {
	cargo := host.env('CARGO') or { 'cargo' }
	mut arguments := ['publish', '--allow-dirty', '-p', crate_name.clone()]
	if dry_run { arguments << '--dry-run' }
	command := ProcessCommand{ program: cargo, arguments: arguments }
	_ := run_command(&command, mut host)!
}

pub fn update_workspace_dependency_version(package_name &string, crate_name &string, new_version &string, mut host Host) ! {
	contents := host.read_file('Cargo.toml') or { return error('Failed to read workspace Cargo.toml: ${err.msg()}') }
	mut doc := parse_document(&contents)!
	update_dependency_version_in_doc(mut doc, package_name, crate_name, new_version)!
	update_profile_override_in_doc(mut doc, package_name, crate_name)!
	host.write_file('Cargo.toml', doc.content) or { return error('Failed to write workspace Cargo.toml: ${err.msg()}') }
}

pub fn update_dependency_version_in_doc(mut doc TomlDocument, package_name &string, crate_name &string, new_version &string) ! {
	target := 'workspace.dependencies.${*package_name}'
	if !doc.has_value(&target) {
		return error('Failed to find ${*package_name} in workspace dependencies')
	}
	if !doc.has_table(target.clone()) {
		return error('${*package_name} is not a table in workspace dependencies')
	}
	doc.set_table_field(target.clone(), 'version', quote(new_version))!
	doc.set_table_field(target.clone(), 'package', quote(crate_name))!
}

pub fn update_profile_override_in_doc(mut doc TomlDocument, package_name &string, crate_name &string) ! {
	if !doc.has_table('profile.dev.package') { return }
	target := 'profile.dev.package.${*package_name}'
	if doc.has_value(&target) {
		doc.rename_table_entry('profile.dev.package', package_name, crate_name)!
	}
}

pub fn check_workspace_root(mut host Host) ! {
	cwd := host.current_dir() or { return error('Failed to get current directory: ${err.msg()}') }
	// Check if Cargo.toml exists in the current directory
	path := '${cwd}/Cargo.toml'
	if !host.exists(path.clone()) {
		return error('Cargo.toml not found in current directory. Please run this command from the workspace root.')
	}
	// Check if it's a workspace by looking for [workspace] section
	contents := host.read_file(path) or { return error('Failed to read Cargo.toml: ${err.msg()}') }
	if !contents.contains('[workspace]') {
		return error('Current directory does not appear to be a workspace root. Please run this command from the workspace root.')
	}
}

pub fn check_git_clean(mut host Host) ! {
	command := ProcessCommand{ program: 'git', arguments: ['status', '--porcelain'], stdout_piped: true, stderr_piped: true }
	output := run_command(&command, mut host)!
	if !output.success { return error('git status command failed') }
	if !output.stdout.trim_space().is_blank() {
		return error('Working directory is not clean. Please commit or stash your changes before publishing.')
	}
}

pub fn run_command(command &ProcessCommand, mut host Host) !ProcessOutput {
	arguments := command.arguments.join(' ')
	command_string := if arguments.len == 0 {
		command.program.clone()
	} else {
		'${command.program} ${arguments}'
	}
	host.print('+ ${command_string}')
	child := host.spawn_process(command) or { return error('failed to spawn child process: ${err.msg()}') }
	output := host.wait_process(child) or { return error('failed to wait for child process: ${err.msg()}') }
	if !output.success { return error('Command failed with status ${output.status}') }
	return output
}
