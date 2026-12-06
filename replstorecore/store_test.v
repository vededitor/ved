// SPDX-License-Identifier: GPL-3.0-or-later
module replstorecore
import sync.arc

struct TestTrace {
mut:
 notifications int
 shows int
 hides int
 subscriptions int
 canceled int
 detached int
 discoveries int
 closed int
 killed int
}
struct TestCell { mut: value shared TestTrace }
struct TestSubscription { trace arc.Arc[TestCell] }
fn (mut value TestSubscription) cancel() {
 cell := value.trace.get()
 lock cell.value { cell.value.canceled++ }
 value.trace.drop()
}
struct TestKernels {
 trace arc.Arc[TestCell]
 fail bool
mut:
 values SpecificationList
 delay int
 closed bool
}
fn (mut job TestKernels) poll() !KernelPoll {
 if job.delay > 0 { job.delay--; return KernelPoll{} }
 if job.fail { return error('discovery failed') }
 return KernelPoll{ready: true, specifications: take_specifications(mut job.values)}
}
fn (mut job TestKernels) close() {
 if job.closed { return }
 job.closed = true
 cell := job.trace.get()
 lock cell.value { cell.value.closed++ }
 job.values.drop()
 job.trace.drop()
}
struct TestToolchain { trace arc.Arc[TestCell] path ?string mut: delay int closed bool }
fn (mut job TestToolchain) poll() !ToolchainPoll {
 if job.delay > 0 { job.delay--; return ToolchainPoll{} }
 return ToolchainPoll{ready: true, path: job.path}
}
fn (mut job TestToolchain) close() {
 if job.closed { return }; job.closed = true
 cell := job.trace.get(); lock cell.value { cell.value.closed++ }
 job.trace.drop()
}
struct TestHost {
 MissingHost
 trace arc.Arc[TestCell]
 enabled bool = true
 environment_values map[string]string
 selections map[string]string
 python_fail bool
 local_fail bool
 wsl_fail bool
 remote_fail bool
 python_delay int
 toolchain_delay int
 active_path ?string
}
fn (host &TestHost) jupyter_enabled() !bool { return host.enabled }
fn (host &TestHost) kernel_selections() !map[string]string { return host.selections.clone() }
fn (host &TestHost) environment(name string) ?string {
 if value := host.environment_values[name] { return value.clone() }; return none
}
fn (host &TestHost) observe_settings(callback SettingsChanged) !Subscription {
 mut owned := callback; owned.drop()
 cell := host.trace.get(); lock cell.value { cell.value.subscriptions++ }
 return subscription(TestSubscription{trace: host.trace.clone()})
}
fn (host &TestHost) on_app_quit(callback Quit) !Subscription {
 mut owned := callback; owned.drop()
 cell := host.trace.get(); lock cell.value { cell.value.subscriptions++ }
 return subscription(TestSubscription{trace: host.trace.clone()})
}
fn (host &TestHost) hide_namespace(name string) ! {
 assert name == 'repl'; cell := host.trace.get(); lock cell.value { cell.value.hides++ }
}
fn (host &TestHost) show_namespace(name string) ! {
 assert name == 'repl'; cell := host.trace.get(); lock cell.value { cell.value.shows++ }
}
fn (host &TestHost) notify(_ &arc.Arc[ReplStore]) ! {
 cell := host.trace.get(); lock cell.value { cell.value.notifications++ }
}
fn (host &TestHost) python_kernels(_ &arc.Arc[Project], _ u64) KernelDiscovery {
 cell := host.trace.get(); lock cell.value { cell.value.discoveries++ }
 return TestKernels{trace: host.trace.clone(), fail: host.python_fail, delay: host.python_delay,
  values: specification_list([make_spec(.python_env, 'python', '/active', 'python', true)])}
}
fn (host &TestHost) active_toolchain(_ &arc.Arc[Project], _ u64, path string, language string) ToolchainDiscovery {
 assert path == '' && language == 'Python'
 return TestToolchain{trace: host.trace.clone(), path: host.active_path, delay: host.toolchain_delay}
}
fn (host &TestHost) local_kernels(filesystem arc.Arc[Filesystem]) KernelDiscovery {
 mut owned := filesystem; defer { owned.drop() }
 assert owned.get().native_name() == 'unavailable filesystem'
 return TestKernels{trace: host.trace.clone(), fail: host.local_fail,
  values: specification_list([make_spec(.python_env, 'local', '/local', 'python', false)])}
}
fn (host &TestHost) wsl_kernels() KernelDiscovery {
 return TestKernels{trace: host.trace.clone(), fail: host.wsl_fail,
  values: specification_list([make_spec(.wsl_remote, 'wsl', 'distro', 'python', false)])}
}
fn (host &TestHost) remote_kernels(server RemoteServer) KernelDiscovery {
 assert server.base_url == 'http://kernel' && server.token == 'token'
 return TestKernels{trace: host.trace.clone(), fail: host.remote_fail,
  values: specification_list([make_spec(.python_env, 'remote', 'http://kernel', 'python', false)])}
}
fn (host &TestHost) detach_and_log(task RefreshTask) ! {
 mut owned := task; defer { owned.drop() }
 cell := host.trace.get(); lock cell.value { cell.value.detached++ }
 for !(owned.poll(host) or { panic(err) }) {}
}
fn make_spec(kind SpecificationKind, name string, path string, language string, installed bool) KernelSpecification {
 return specification(kind, name, path, language, installed, arc.new[KernelPayload](MissingKernelPayload{}))
}
fn make_store(host &Host) arc.Arc[ReplStore] { return new_store(arc.new[Filesystem](MissingFilesystem{}), host) or { panic(err) } }
struct TestLanguage { name string }
fn (language &TestLanguage) code_fence_block_name() string { return language.name.clone() }
fn (language &TestLanguage) matches_kernel_language(value string) bool { return value.to_lower() == language.name.to_lower() }
fn make_language() arc.Arc[Language] { return arc.new[Language](TestLanguage{name: 'python'}) }
struct Names { mut: values []string kinds []SpecificationKind }
fn (mut visitor Names) visit(spec &KernelSpecification) bool {
 visitor.values << spec.data().name.clone(); visitor.kinds << spec.data().kind; return true
}

fn test_enabled_changes_and_retained_subscriptions() {
 trace := arc.new(TestCell{})
 host := TestHost{trace: trace.clone(), enabled: false}
 mut store := make_store(&host)
 assert !store.get().is_enabled()
 set_enabled(&store, false, &host) or { panic(err) }
 set_enabled(&store, true, &host) or { panic(err) }
 set_enabled(&store, true, &host) or { panic(err) }
 set_enabled(&store, false, &host) or { panic(err) }
 cell := trace.get()
 rlock cell.value {
  assert cell.value.subscriptions == 2 && cell.value.shows == 1 && cell.value.hides == 2
  assert cell.value.notifications == 1
 }
 weak := store.downgrade()
 store.drop()
 assert weak.upgrade() == none
 rlock cell.value { assert cell.value.canceled == 2 }
}

fn test_python_refresh_deduplication_pending_and_remote_wsl() {
 trace := arc.new(TestCell{})
 host := TestHost{trace: trace.clone(), python_delay: 1, toolchain_delay: 1, active_path: '/active'}
 store := make_store(&host)
 project := arc.new(Project{is_remote: true})
 mut task := refresh_python_kernelspecs(&store, 7, &project, &host)
 mut duplicate := refresh_python_kernelspecs(&store, 7, &project, &host)
 assert duplicate.poll(&host) or { panic(err) }
 assert !(task.poll(&host) or { panic(err) })
 assert !store.get().has_python_kernelspecs(7)
 assert !(task.poll(&host) or { panic(err) })
 assert 7 !in store.get().fetching_python
 assert task.poll(&host) or { panic(err) }
 assert store.get().has_python_kernelspecs(7) && 7 in store.get().remote_worktrees
 assert *(store.get().active_python_toolchain_path(7) or { panic('path') }) == '/active'
 mut globals := refresh_kernelspecs(&store, &host)
 assert globals.poll(&host) or { panic(err) }
 mut remote := Names{}
 store.get().kernel_specifications_for_worktree(7, mut remote)
 assert remote.values == ['python']
 wsl := arc.new(Project{is_remote: true, is_wsl_remote: true})
 mut wsl_task := refresh_python_kernelspecs(&store, 7, &wsl, &host)
 for !(wsl_task.poll(&host) or { panic(err) }) {}
 mut all := Names{}
 store.get().kernel_specifications_for_worktree(7, mut all)
 assert all.values == ['python', 'local', 'wsl']
}

fn test_refresh_errors_and_global_failure_rules() {
 trace := arc.new(TestCell{})
 host := TestHost{trace: trace.clone(), python_fail: true}
 store := make_store(&host)
 project := arc.new(Project{})
 mut python := refresh_python_kernelspecs(&store, 2, &project, &host)
 if _ := python.poll(&host) { assert false } else { assert err.msg() == 'getting python kernelspecs: discovery failed' }
 assert 2 !in store.get().fetching_python && !store.get().has_python_kernelspecs(2)
 mut initial := refresh_kernelspecs(&store, &host)
 assert initial.poll(&host) or { panic(err) }
 failing := TestHost{trace: trace.clone(), local_fail: true}
 mut failed := refresh_kernelspecs(&store, &failing)
 assert failed.poll(&failing) or { panic(err) }
 mut preserved := Names{}
 store.get().pure_jupyter_kernel_specifications(mut preserved)
 assert preserved.values == ['local', 'wsl']
 optional_failure := TestHost{trace: trace.clone(), wsl_fail: true, remote_fail: true,
  environment_values: {'JUPYTER_SERVER': 'http://kernel', 'JUPYTER_TOKEN': 'token'}}
 mut optional := refresh_kernelspecs(&store, &optional_failure)
 assert optional.poll(&optional_failure) or { panic(err) }
 mut local_only := Names{}
 store.get().pure_jupyter_kernel_specifications(mut local_only)
 assert local_only.values == ['local'] && local_only.kinds == [.jupyter]
}

fn test_kernel_priority_legacy_names_and_copy_on_install() {
 trace := arc.new(TestCell{})
 host := TestHost{trace: trace.clone(), selections: {'python': 'LEGACY'}}
 store := make_store(&host)
 mut state := unsafe { store.get() }
 state.specifications = specification_list([
  make_spec(.jupyter, 'legacy', '/legacy', 'other', true),
  make_spec(.jupyter, 'default', '/default', 'python', true)])
 env := make_spec(.python_env, 'candidate', '/candidate', 'python', false)
 original := env.clone()
 state.by_worktree[1] = specification_list([env,
  make_spec(.python_env, 'first', '/first', 'python', true),
  make_spec(.python_env, 'recommended', '/recommended', 'python', true)])
 state.active_python[1] = '/recommended'
 recommended := state.active_kernelspec(1, make_language(), &host) or { panic('recommended') }
 assert recommended.data().name == 'recommended'
 state.active_python[1] = '/candidate'
 assert *(state.active_python_toolchain_path(1) or { panic('path') }) == '/candidate'
 assert !state.is_recommended_kernel(1, &recommended)
 assert !original.has_ipykernel()
 first := state.active_kernelspec(1, make_language(), &host) or { panic('first') }
 assert first.data().name == 'first'
 mark_ipykernel_installed(&store, &original, &host) or { panic(err) }
 installed := state.active_kernelspec(1, make_language(), &host) or { panic('installed') }
 assert installed.data().name == 'candidate' && installed.has_ipykernel()
 assert !original.has_ipykernel()
 assert state.is_recommended_kernel(1, &installed)
 // With no environment entries, the configured Jupyter name wins even if its
 // language differs. This is the legacy source behavior.
 legacy := state.active_kernelspec(2, make_language(), &host) or { panic('legacy') }
 assert legacy.data().name == 'legacy'
 no_name := TestHost{trace: trace.clone()}
 fallback := state.active_kernelspec(2, make_language(), &no_name) or { panic('fallback') }
 assert fallback.data().name == 'default'
 assert state.active_kernelspec(2, none, &host) == none
 state.set_active_kernelspec(2, make_spec(.python_env, 'explicit', '/explicit', 'other', false))
 selected := state.active_kernelspec(2, none, &host) or { panic('explicit') }
 assert selected.data().name == 'explicit'
}

fn test_environment_gating_kind_wrapping_and_ensure_once() {
 trace := arc.new(TestCell{})
 absent := TestHost{trace: trace.clone(), environment_values: {'JUPYTER_SERVER': 'http://kernel'}}
 remote_missing := get_remote_kernel_specifications(&absent) == none
 assert remote_missing
 host := TestHost{trace: trace.clone(), environment_values: {'JUPYTER_SERVER': 'http://kernel', 'JUPYTER_TOKEN': 'token'}}
 store := make_store(&host)
 ensure_kernelspecs(&store, &host) or { panic(err) }
 ensure_kernelspecs(&store, &host) or { panic(err) }
 mut all := Names{}
 store.get().pure_jupyter_kernel_specifications(mut all)
 assert all.values == ['local', 'wsl', 'remote']
 assert all.kinds == [.jupyter, .wsl_remote, .jupyter_server]
 cell := trace.get()
 rlock cell.value { assert cell.value.detached == 1 && cell.value.closed == 3 }
}

struct TestKernelResource { trace arc.Arc[TestCell] }
fn (mut resource TestKernelResource) kill() {
 cell := resource.trace.get(); lock cell.value { cell.value.killed++ }
}
fn (mut resource TestKernelResource) close() {
 cell := resource.trace.get(); lock cell.value { cell.value.closed++ }
 resource.trace.drop()
}
fn test_shutdown_replaces_every_state_and_releases_sessions() {
 trace := arc.new(TestCell{})
 host := TestHost{trace: trace.clone()}
 store := make_store(&host)
 mut state := unsafe { store.get() }
 running := arc.new(Session{state: .running, resources: [KernelResource(TestKernelResource{trace: trace.clone()})]})
 starting := arc.new(Session{state: .starting, resources: [KernelResource(TestKernelResource{trace: trace.clone()})]})
 state.insert_session(1, running.clone())
 state.insert_session(2, starting.clone())
 assert arc.ptr_eq(state.get_session(1) or { panic('session') }, &running)
 state.shutdown_all_sessions()
 assert running.get().state == .shutdown && starting.get().state == .shutdown
 assert state.get_session(1) == none && state.get_session(2) == none
 state.shutdown_all_sessions()
 cell := trace.get()
 rlock cell.value { assert cell.value.killed == 1 && cell.value.closed == 2 }
}

fn released_store(host &Host) arc.Weak[ReplStore] {
 store := make_store(host)
 assert store.get().is_enabled()
 return store.downgrade()
}
fn released_specification(host &Host) arc.Weak[KernelPayload] {
 store := make_store(host)
 mut state := unsafe { store.get() }
 spec := make_spec(.python_env, 'owned', '/owned', 'python', true)
 weak := spec.data.get().payload.downgrade()
 state.set_active_kernelspec(1, spec)
 return weak
}
fn released_language(host &Host, selected bool) arc.Weak[Language] {
 store := make_store(host)
 mut state := unsafe { store.get() }
 if selected { state.set_active_kernelspec(1, make_spec(.jupyter, 'chosen', '/chosen', 'python', true)) }
 language := make_language()
 weak := language.downgrade()
 drop_owned(state.active_kernelspec(1, language, host))
 return weak
}
fn expired_task(host &Host) RefreshTask {
 store := make_store(host)
 project := arc.new(Project{})
 return refresh_python_kernelspecs(&store, 1, &project, host)
}
fn test_actual_weak_owners_expire_after_scope_and_late_task() {
 trace := arc.new(TestCell{})
 host := TestHost{trace: trace.clone()}
 weak_store := released_store(&host)
 assert weak_store.upgrade() == none
 weak_payload := released_specification(&host)
 assert weak_payload.upgrade() == none
 weak_language := released_language(&host, false)
 assert weak_language.upgrade() == none
 selected_language := released_language(&host, true)
 assert selected_language.upgrade() == none
 mut task := expired_task(&host)
 if _ := task.poll(&host) { assert false } else { assert err.msg() == 'REPL store was released' }
 task.drop()
 cell := trace.get()
 rlock cell.value { assert cell.value.closed == 2 }
}
