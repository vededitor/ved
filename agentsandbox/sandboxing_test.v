// vtest vflags: -ownership -enable-globals -gc none
module agentsandbox

__global released_locations int
__global policy_merges int
__global protected_attachments int

fn release_fixture_location(_token u64) { released_locations++ }

struct TestServices {
	win_shell string = r'C:\Windows\System32\cmd.exe'
	root      ?string
mut:
	warnings []string
}

fn (_host &TestServices) capture(path string) !HostFilesystemLocation {
	if path.contains('missing') { return error('missing path') }
	return captured_location(path, 7, release_fixture_location)
}

fn (host &TestServices) reopen(grant &GrantedWritePath) !HostFilesystemLocation {
	path := grant.canonical_or_requested()
	return host.capture(path.clone())
}

fn (_host &TestServices) normalize_locations(locations []HostFilesystemLocation) []HostFilesystemLocation {
	return locations
}

fn (_host &TestServices) merge_policies(first SandboxPolicy, second SandboxPolicy) SandboxPolicy {
	policy_merges++
	return SandboxPolicy{ fs: first.fs, network: second.network }
}

fn (_host &TestServices) attach_protected(policy SandboxPolicy, paths []HostFilesystemLocation) SandboxPolicy {
	protected_attachments++
	return SandboxPolicy{ fs: SandboxFsPolicy{ unrestricted: policy.fs.unrestricted, writable_paths: policy.fs.writable_paths, protected_paths: paths, protected_file_names: policy.fs.protected_file_names, paths_disallowing_reads: policy.fs.paths_disallowing_reads, paths_allowing_reads: policy.fs.paths_allowing_reads }, network: policy.network, allowed_unix_sockets: policy.allowed_unix_sockets }
}

fn (_host &TestServices) parse_host(raw &string) !HostPattern {
	if raw.len == 0 || raw.contains(' ') || raw.contains('/') { return error('invalid host') }
	return parsed_host_pattern(raw.to_lower())
}

fn (_host &TestServices) host_covers(granted &HostPattern, requested &HostPattern) bool {
	if granted.canonical == requested.canonical { return true }
	return granted.canonical.starts_with('*.') && requested.canonical.ends_with(granted.canonical[1..])
}

fn (_host &TestServices) path_is_within(path &string, root &string) bool {
	return *path == *root || path.starts_with(root.trim_right('/') + '/')
}

fn (_host &TestServices) join_path(root &string, child &string) string {
	return root.trim_right('/') + '/' + *child
}

fn (host &TestServices) windows_system_shell() string { return host.win_shell.clone() }

fn (_host &TestServices) default_system_shell_preferring_bash() string {
	return '/bin/bash'.to_owned()
}

fn (host &TestServices) system_root() ?string {
	if value := host.root { return value.clone() }
	return none
}

fn (_host &TestServices) shell_kind(shell &string, windows_paths bool) string {
	separator := if windows_paths { '\\' } else { '/' }
	return shell.all_after_last(separator).trim_string_right('.exe')
}

fn (mut host TestServices) warn(message string) { host.warnings << message }

fn fixture_network_hosts(values []string) NetworkRequest {
	mut items := []HostPattern{}
	for index in 0 .. values.len { items << parsed_host_pattern(values[index].clone()) }
	return NetworkRequest{ kind: .hosts, hosts: items }
}

fn grant(path string) GrantedWritePath { return GrantedWritePath{ requested: path } }

fn test_platform_surface_and_shell_selection() {
	mut host := TestServices{}
	project := Project{ is_local: true }
	app := App{ platform: .linux, sandboxing_flag: true }
	assert sandboxing_enabled_for_project(&project, &app)
	assert !sandboxing_available_for_project(&Project{ is_local: false }, &app)
	assert !sandboxing_available_for_project(&project, &App{ platform: .other, sandboxing_flag: true })
	assert !sandboxing_enabled_for_project(&project, &App{ platform: .linux, sandboxing_flag: true, permissions: SandboxPermissions{ allow_unsandboxed: true } })
	assert terminal_shell_name(&project, &app, mut host) == 'bash'
	assert terminal_shell(&Project{ remote_default_shell: '/remote/zsh'.to_owned() }, &app, mut host) == '/remote/zsh'
	windows := App{ platform: .windows, sandboxing_flag: true }
	assert terminal_shell(&project, &windows, mut host) == r'C:\Windows\System32\cmd.exe'
	mut msix := TestServices{ win_shell: r'C:\Program Files\WindowsApps\PowerShell.exe', root: r'D:\Windows'.to_owned() }
	assert terminal_shell(&project, &windows, mut msix) == r'D:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe'
	mut fallback := TestServices{ win_shell: r'C:\WindowsApps\pwsh.exe' }
	assert terminal_shell(&project, &windows, mut fallback) == r'C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe'
}

fn test_project_git_metadata_and_owned_path_snapshots() {
	mut host := TestServices{}
	project := Project{ worktrees: [
		Worktree{ abs_path: '/b', root_repo_common_dir: '/common'.to_owned() },
		Worktree{ abs_path: '/a' },
	], repositories: [Repository{ dot_git_abs_path: '/b/.git', repository_dir_abs_path: '/repo', common_dir_abs_path: '/common' }] }
	app := App{}
	assert sandbox_worktree_writable_paths(&project, &app) == ['/b', '/a']
	assert sandbox_git_dirs(&project, &app, mut host) == ['/a/.git', '/b/.git', '/common', '/repo']
	assert project.worktrees[0].abs_path == '/b'
}

fn test_request_escalation_and_borrowed_host_patterns() {
	assert !SandboxRequest{}.needs_escalation()
	assert SandboxRequest{ allow_fs_write_all: true }.needs_escalation()
	assert SandboxRequest{ unsandboxed: true }.needs_escalation()
	assert SandboxRequest{ write_paths: [grant('/x')] }.needs_escalation()
	request := fixture_network_hosts(['one.example'])
	view := request.host_patterns()
	assert request.is_requested()
	assert view.len == 1 && (*view)[0].canonical == 'one.example'
	assert NetworkRequest{ kind: .any_host }.is_requested()
	assert NetworkRequest{}.host_patterns().len == 0
}

fn test_coverage_uses_grant_union_and_canonical_subtree_boundaries() {
	mut host := TestServices{}
	mut grants := ThreadSandboxGrants{}
	standing := SandboxRequest{ network: fixture_network_hosts(['*.example.com']), write_paths: [GrantedWritePath{ requested: '/alias', canonical: '/real', has_canonical: true }] }
	grants.record(&standing, mut host)
	persistent := SandboxPermissions{ network_hosts: ['registry.test'], write_paths: [grant('/persistent')] }
	request := SandboxRequest{ network: fixture_network_hosts(['api.example.com', 'registry.test']), write_paths: [
		grant('/real/child'),
		grant('/persistent/x'),
	] }
	assert grants.covers_with_persistent(&request, &persistent, mut host)
	assert !grants.covers_with_persistent(&SandboxRequest{ write_paths: [grant('/realish')] }, &persistent, mut host)
	assert !grants.covers_with_persistent(&SandboxRequest{ network: fixture_network_hosts(['example.com']) }, &persistent, mut host)
	assert !grants.covers_with_persistent(&SandboxRequest{ network: NetworkRequest{ kind: .any_host } }, &persistent, mut host)
	assert !grants.covers_with_persistent(&SandboxRequest{ unsandboxed: true }, &SandboxPermissions{ allow_unsandboxed: true }, mut host)
	assert grants.covers_with_persistent(&SandboxRequest{ allow_fs_write_all: true, write_paths: [grant('/any')] }, &SandboxPermissions{ allow_fs_write_all: true }, mut host)
	assert !grants.covers_with_persistent(&SandboxRequest{ network: fixture_network_hosts(['not-granted.test']) }, &SandboxPermissions{ allow_fs_write_all: true }, mut host)
}

fn test_record_prunes_redundant_hosts_and_canonical_paths() {
	mut host := TestServices{}
	mut grants := ThreadSandboxGrants{}
	grants.record(&SandboxRequest{ network: fixture_network_hosts(['api.example.com']), write_paths: [grant('/root/child')] }, mut host)
	grants.record(&SandboxRequest{ network: fixture_network_hosts(['*.example.com']), write_paths: [GrantedWritePath{ requested: '/symlink', canonical: '/root', has_canonical: true }] }, mut host)
	grants.record(&SandboxRequest{ network: fixture_network_hosts(['other.example.com']), write_paths: [grant('/root/deeper')] }, mut host)
	db := grants.to_db()
	assert db.network_hosts == ['*.example.com']
	assert db.write_paths.len == 1
	assert db.write_paths[0].requested == '/symlink'
	assert *db.write_paths[0].canonical_or_requested() == '/root'
	assert !grants.unsandboxed_granted()
	grants.record(&SandboxRequest{ unsandboxed: true }, mut host)
	assert grants.unsandboxed_granted()
	assert grants.thread_sandbox(mut host).is_unsandboxed()
}

fn test_database_round_trip_drops_invalid_hosts_and_preserves_fallback() {
	mut host := TestServices{}
	db := DbSandboxGrants{ network_hosts: ['API.EXAMPLE.COM', 'bad host', '*.example.com'], write_paths: [grant('/persisted')], sandbox_fallback: true }
	grants := grants_from_db(&db, mut host)
	assert grants.fallback_granted_for_thread()
	assert grants.thread_sandbox(mut host).is_unsandboxed()
	roundtrip := grants.to_db()
	assert roundtrip.network_hosts == ['*.example.com']
	assert roundtrip.write_paths[0].requested == '/persisted'
	assert host.warnings.len == 1
	assert host.warnings[0].contains('bad host')
	mut new_grants := ThreadSandboxGrants{}
	new_grants.record_fallback()
	assert new_grants.fallback_granted_for_thread()
}

fn test_effective_permissions_keep_once_grants_separate_from_thread_state() {
	mut host := TestServices{}
	mut grants := ThreadSandboxGrants{}
	grants.record(&SandboxRequest{ network: fixture_network_hosts(['*.example.com']), write_paths: [grant('/thread')], unsandboxed: true }, mut host)
	persistent := SandboxPermissions{ network_hosts: ['registry.test', 'bad host'], write_paths: [grant('/persistent')], allow_fs_write_all: true }
	request := SandboxRequest{ network: fixture_network_hosts(['api.example.com', 'once.test']), write_paths: [grant('/once')] }
	effective := grants.effective_with_persistent(&request, &persistent, mut host)
	assert effective.network.kind == .hosts
	assert effective.network.hosts.len == 3
	assert effective.write_paths.len == 3
	assert effective.allow_fs_write_all
	assert !effective.unsandboxed
	assert grants.to_db().write_paths.len == 1
	assert host.warnings.len == 1
	wide := grants.effective_with_persistent(&SandboxRequest{ network: NetworkRequest{ kind: .any_host }, unsandboxed: true }, &persistent, mut host)
	assert wide.network.kind == .any_host && wide.unsandboxed
}

fn fixture_policy_scope() {
	mut host := TestServices{}
	persistent := SandboxPermissions{ network_hosts: ['*.example.com'], write_paths: [
		grant('/good'),
		grant('/missing'),
	] }
	layer := settings_thread_sandbox(&persistent, mut host)
	assert !layer.is_unsandboxed()
	assert layer.policy.fs.writable_paths.len == 1
	assert layer.policy.network.kind == .restricted
	assert layer.policy.network.allow_system_network_services
	assert host.warnings.len == 1
	protected := layer.with_protected_paths(['/git', '/missing'], mut host)
	assert protected.policy.fs.protected_paths.len == 1
	assert *protected.policy.fs.protected_paths[0].canonical_path() == '/git'
}

fn test_policies_reopen_fail_closed_and_release_native_owners() {
	before := released_locations
	fixture_policy_scope()
	assert released_locations == before + 2
	assert protected_attachments > 0
	mut host := TestServices{}
	policy := settings_sandbox_policy(&SandboxPermissions{ allow_fs_write_all: true, allow_all_hosts: true }, mut host)
	assert policy.fs.unrestricted && policy.network.kind == .unrestricted
	assert policy.fs.protected_paths.len == 0
	assert settings_thread_sandbox(&SandboxPermissions{ allow_unsandboxed: true }, mut host).is_unsandboxed()
	mut grants := ThreadSandboxGrants{}
	grants.record(&SandboxRequest{ network: fixture_network_hosts(['example.com']), write_paths: [grant('/thread')] }, mut host)
	thread_policy := grants.to_policy(mut host)
	assert thread_policy.network.allowed_domains == ['example.com']
	assert thread_policy.fs.writable_paths.len == 1
}

fn test_sandbox_merge_dispatches_only_when_both_layers_are_sandboxed() {
	mut host := TestServices{}
	before := policy_merges
	merged := sandboxed_layer(SandboxPolicy{}).merge(sandboxed_layer(SandboxPolicy{ network: SandboxNetPolicy{ kind: .unrestricted } }), mut host)
	assert merged.sandboxed && merged.policy.network.kind == .unrestricted
	assert policy_merges == before + 1
	assert unsandboxed_layer().merge(sandboxed_layer(SandboxPolicy{}), mut host).is_unsandboxed()
	assert sandboxed_layer(SandboxPolicy{}).merge(unsandboxed_layer(), mut host).is_unsandboxed()
	assert policy_merges == before + 1
}

fn location_weak_scope() {
	location := captured_location('/pinned'.to_owned(), 1, release_fixture_location)
	copy := location.clone()
	weak := location.weak_identity()
	if strong := weak.upgrade() {
		assert strong.get().canonical == '/pinned'
	} else {
		assert false
	}
	assert *copy.canonical_path() == '/pinned'
}

fn test_native_location_clones_share_one_release() {
	before := released_locations
	location_weak_scope()
	assert released_locations == before + 1
}
