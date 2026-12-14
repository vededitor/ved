// SPDX-License-Identifier: GPL-3.0-or-later
module commandpalette

struct BackgroundSlot implements Owned {
	token u64
mut:
	jobs []BackgroundJob
}

struct ReceiverSlot implements Owned {
	token u64
mut:
	jobs []ReceiverJob
}

struct HistorySlot implements Owned {
	token u64
mut:
	jobs []HistoryJob
}

struct InvocationSlot implements Owned {
	token u64
mut:
	jobs []InvocationJob
}

struct Fixture {
mut:
	next_id             u64 = 1
	actions             []Action
	focus               []Entity
	bound               []WeakPicker
	palettes            []Palette
	observers           []RegistrationObserver
	toggles             []ToggleAction
	subscriptions       []Resource
	background          []BackgroundSlot
	receivers           []ReceiverSlot
	histories           []HistorySlot
	invocations         []InvocationSlot
	detached            []Task
	events              []string
	trace               []string
	logs                []string
	recent              []string
	usage               []UsageEntry
	fuzzy_ids           []int
	last_candidates     []string
	last_query          string
	alias_from          string
	alias_to            string
	intercept_key       string
	intercept_name      string
	intercept_exclusive bool
	interceptor_enabled bool
	intercept_calls     int
	hidden              string
	status              ModalStatus
	hide_ok             bool = true
	hide_calls          int
	read_history        int
	read_usage          int
	history_enabled     bool = true
	db_fail             bool
	delete_fail         bool
	write_fail          bool
	refreshes           int
	dismisses           int
	prevented           int
	stopped             int
	binding             bool
	blocked             bool
	reenter             bool
	settings            int
	hooks               int
	last_config         PickerConfig
}

__global (
	fx          Fixture
	created     [8192]int
	released    [8192]int
	action_keys [8192]string
)

fn release_native(id u64) {
	released[int(id)]++
	for i in 0 .. fx.background.len {
		if fx.background[i].token == id {
			fx.background.delete(i)
			break
		}
	}
	for i in 0 .. fx.receivers.len {
		if fx.receivers[i].token == id {
			fx.receivers.delete(i)
			break
		}
	}
	for i in 0 .. fx.histories.len {
		if fx.histories[i].token == id {
			fx.histories.delete(i)
			break
		}
	}
	for i in 0 .. fx.invocations.len {
		if fx.invocations[i].token == id {
			fx.invocations.delete(i)
			break
		}
	}
}

fn native() Resource {
	id := fx.next_id
	fx.next_id++
	created[int(id)]++
	return Resource{ id: id, release: release_native }
}

fn make_test_action(name string, key string) Action {
	resource := native()
	action_keys[int(resource.id)] = key
	return Action{ name: name, native: resource, ops: ActionOps{ boxed_clone: clone_action, partial_eq: equal_actions } }
}

fn clone_action(source &Resource) Resource {
	fx.trace << 'clone'
	resource := native()
	action_keys[int(resource.id)] = action_keys[int(source.id)].clone()
	return resource
}

fn equal_actions(a &Resource, b &Resource) bool {
	return action_keys[int(a.id)] == action_keys[int(b.id)]
}

fn reenter() {
	if fx.reenter && fx.bound.len > 0 {
		if picker := fx.bound[0].upgrade() {
			view := picker.view()
			assert view.commands().len >= 0
			drop_owned(view)
			drop_owned(picker)
		}
	}
}

fn reset(name string) {
	eprintln(name)
	fx.actions = []Action{}
	fx.focus = []Entity{}
	fx.bound = []WeakPicker{}
	fx.palettes = []Palette{}
	fx.observers = []RegistrationObserver{}
	fx.toggles = []ToggleAction{}
	fx.subscriptions = []Resource{}
	fx.background = []BackgroundSlot{}
	fx.receivers = []ReceiverSlot{}
	fx.histories = []HistorySlot{}
	fx.invocations = []InvocationSlot{}
	fx.detached = []Task{}
	fx.events = []string{}
	fx.trace = []string{}
	fx.logs = []string{}
	fx.recent = []string{}
	fx.usage = []UsageEntry{}
	fx.fuzzy_ids = []int{}
	fx.last_candidates = []string{}
	fx.last_query = ''
	fx.alias_from = ''
	fx.alias_to = ''
	fx.intercept_key = ''
	fx.intercept_name = ''
	fx.intercept_exclusive = false
	fx.interceptor_enabled = false
	fx.intercept_calls = 0
	fx.hidden = ''
	fx.status = ModalStatus{}
	fx.hide_ok = true
	fx.hide_calls = 0
	fx.read_history = 0
	fx.read_usage = 0
	fx.history_enabled = true
	fx.db_fail = false
	fx.delete_fail = false
	fx.write_fail = false
	fx.refreshes = 0
	fx.dismisses = 0
	fx.prevented = 0
	fx.stopped = 0
	fx.binding = false
	fx.blocked = false
	fx.reenter = false
	fx.settings = 0
	fx.hooks = 0
	fx.last_config = PickerConfig{}
	fx.next_id = 1
	created = [8192]int{}
	released = [8192]int{}
}

fn finish() {
	fx.detached = []Task{}
	fx.background = []BackgroundSlot{}
	fx.receivers = []ReceiverSlot{}
	fx.histories = []HistorySlot{}
	fx.invocations = []InvocationSlot{}
	fx.palettes = []Palette{}
	fx.bound = []WeakPicker{}
	fx.actions = []Action{}
	fx.focus = []Entity{}
	fx.observers = []RegistrationObserver{}
	fx.toggles = []ToggleAction{}
	fx.subscriptions = []Resource{}
	for i in 1 .. int(fx.next_id) {
		assert created[i] == released[i], 'resource ${i}: ${created[i]} created; ${released[i]} released'
	}
}

fn settings_mock(_ &Resource) { fx.settings++ }

fn hooks_mock(_ &Resource) { fx.hooks++ }

fn observe_mock(_ &Resource, observer RegistrationObserver) Resource {
	fx.observers << observer
	return native()
}

fn detach_subscription_mock(resource Resource) { fx.subscriptions << resource }

fn register_mock(_ &Resource, _ &Entity, action ToggleAction) { fx.toggles << action }

fn modal_mock(_ &Resource, _ &Entity) ModalStatus { return fx.status }

fn hide_mock(_ &Resource, _ &Entity) bool {
	fx.hide_calls++
	return fx.hide_ok
}

fn focused_mock(_ &Resource) []Entity {
	mut result := []Entity{}
	for i in 0 .. fx.focus.len { result << fx.focus[i].clone() }
	return result
}

fn show_mock(_ &Resource, _ &Entity, factory PaletteFactory) {
	fx.palettes << build_palette(factory)
}

fn actions_mock(_ &Resource) []Action {
	mut result := []Action{}
	for i in 0 .. fx.actions.len { result << fx.actions[i].clone() }
	return result
}

fn hidden_mock(_ &Resource, action &Action) bool { return action.name == fx.hidden }

fn palette_mock(_ &Resource) Resource { return native() }

fn picker_mock(_ &Resource, config PickerConfig) Resource {
	fx.last_config = config
	return native()
}

fn bind_mock(_ &Resource, picker WeakPicker) { fx.bound << picker }

fn query_mock(_ &Resource, _ &Resource, query &string) { fx.events << 'query:${*query}' }

fn focus_handle_mock(_ &Resource, _ &Resource) Entity { return new_entity(native()) }

fn refresh_mock(_ &Resource, _ &Resource) {
	reenter()
	fx.refreshes++
	fx.events << 'refresh'
}

fn dismiss_mock(_ &Resource, _ &Resource) {
	reenter()
	fx.dismisses++
	fx.events << 'dismiss'
}

fn focus_mock(_ &Resource, focus &Entity) {
	reenter()
	fx.events << 'focus:${focus.id()}'
}

fn dispatch_mock(_ &Resource, action Action) {
	reenter()
	fx.events << 'dispatch:${action.name}:${action_keys[int(action.native.id)]}'
	drop_owned(action)
}

fn make_action_mock(_ &Resource, request UiActionRequest) Action {
	defer { drop_owned(request) }
	name := match request.kind {
		.change_keybinding { 'zed::ChangeKeybinding' }
		.secondary_confirm { 'menu::SecondaryConfirm' }
		.confirm { 'menu::Confirm' }
		.open_zed_url { 'zed::OpenZedUrl' }
	}
	return make_test_action(name, request.text.clone())
}

fn binding_mock(_ &Resource, _ &Action, _ &Entity) KeyBinding {
	reenter()
	return KeyBinding{ present: fx.binding, label: 'ctrl-x' }
}

fn control_binding_mock(_ &Resource, kind UiAction, _ &Entity) KeyBinding {
	return KeyBinding{ present: true, label: kind.str() }
}

fn alias_mock(_ &Resource, query &string) ?string {
	if *query == fx.alias_from && query.len > 0 { return fx.alias_to.clone() }
	return none
}

fn history_enabled_mock(_ &Resource) bool { return fx.history_enabled }

fn usage_mock(_ &Resource) ![]UsageEntry {
	fx.trace << 'usage'
	fx.read_usage++
	if fx.db_fail { return error('usage failed') }
	return fx.usage.clone()
}

fn recent_mock(_ &Resource) ![]string {
	fx.read_history++
	if fx.db_fail { return error('recent failed') }
	return fx.recent.clone()
}

fn link_mock(_ &Resource, query &string) bool {
	fx.trace << 'link'
	return query.starts_with('zed://')
}

fn intercept_mock(_ &Resource, _ &string, workspace WeakEntity) []Resource {
	fx.trace << 'intercept'
	drop_owned(workspace)
	mut result := []Resource{}
	if fx.interceptor_enabled { result << native() }
	return result
}

fn await_intercept_mock(_ &Resource, _ &Resource) InterceptResult {
	fx.intercept_calls++
	mut result := InterceptResult{ exclusive: fx.intercept_exclusive }
	if fx.intercept_name.len > 0 {
		result.items << new_intercept(make_test_action('intercept::Action', fx.intercept_key.clone()), fx.intercept_name.clone(), [
			0,
			2,
		])
	}
	return result
}

fn fuzzy_mock(_ &Resource, candidates &[]Candidate, query &string, limit int) []StringMatch {
	assert limit == 10000
	reenter()
	fx.last_query = query.clone()
	fx.last_candidates = []string{}
	for i in 0 .. candidates.len { fx.last_candidates << candidates[i].name.clone() }
	mut result := []StringMatch{}
	for id in fx.fuzzy_ids {
		result << StringMatch{ candidate_id: id, text: candidates[id].name.clone(), positions: [0], score: f64(100 - id) }
	}
	return result
}

fn background_mock(_ &Resource, job BackgroundJob) Resource {
	resource := native()
	mut jobs := []BackgroundJob{}
	jobs << job
	fx.background << BackgroundSlot{ token: resource.id, jobs: jobs }
	return resource
}

fn receiver_mock(_ &Resource, job ReceiverJob) Resource {
	resource := native()
	mut jobs := []ReceiverJob{}
	jobs << job
	fx.receivers << ReceiverSlot{ token: resource.id, jobs: jobs }
	return resource
}

fn history_mock(_ &Resource, job HistoryJob) Resource {
	resource := native()
	mut jobs := []HistoryJob{}
	jobs << job
	fx.histories << HistorySlot{ token: resource.id, jobs: jobs }
	return resource
}

fn invocation_mock(_ &Resource, job InvocationJob) Resource {
	resource := native()
	mut jobs := []InvocationJob{}
	jobs << job
	fx.invocations << InvocationSlot{ token: resource.id, jobs: jobs }
	return resource
}

fn detach_mock(task Task) { fx.detached << task }

fn block_mock(_ &Resource, receiver &Receiver, _ u64) Delivery {
	if fx.blocked { return Delivery{ kind: .timeout } }
	return receiver.poll()
}

fn delete_mock(_ &Resource, name &string) ! {
	fx.events << 'delete:${*name}'
	if fx.delete_fail { return error('delete failed') }
}

fn write_mock(_ &Resource, name &string, query &string) ! {
	fx.events << 'write:${*name}:${*query}'
	if fx.write_fail { return error('write failed') }
}

fn telemetry_mock(_ &Resource, event &string, source &string, name &string) {
	reenter()
	assert *event == 'Action Invoked'
	assert *source == 'command palette'
	fx.events << 'telemetry:${*name}'
}

fn prevent_mock(_ &Resource) { fx.prevented++ }

fn stop_mock(_ &Resource) { fx.stopped++ }

fn log_mock(_ &Resource, message &string) { fx.logs << message.clone() }

fn new_host_fixture() HostOwner {
	return new_host(Host{ native: native(), register_settings: settings_mock, init_hooks: hooks_mock, observe_new: observe_mock, detach_subscription: detach_subscription_mock, register_toggle: register_mock, modal_status: modal_mock, hide_modal: hide_mock, focused: focused_mock, show_modal: show_mock, available_actions: actions_mock, is_hidden: hidden_mock, create_palette: palette_mock, create_picker: picker_mock, bind_picker: bind_mock, set_query: query_mock, focus_handle: focus_handle_mock, refresh: refresh_mock, emit_dismiss: dismiss_mock, focus: focus_mock, dispatch: dispatch_mock, make_action: make_action_mock, key_binding: binding_mock, control_binding: control_binding_mock, command_alias: alias_mock, use_history: history_enabled_mock, command_usage: usage_mock, recent_queries: recent_mock, is_zed_link: link_mock, intercept: intercept_mock, await_intercept: await_intercept_mock, fuzzy_match: fuzzy_mock, spawn_background: background_mock, spawn_receiver: receiver_mock, spawn_history: history_mock, spawn_invocation: invocation_mock, detach: detach_mock, block_timeout: block_mock, delete_history: delete_mock, write_invocation: write_mock, telemetry: telemetry_mock, prevent_default: prevent_mock, stop_propagation: stop_mock, log: log_mock })
}

fn palette_fixture(host &HostOwner) Palette {
	workspace := new_entity(native())
	focus := new_entity(native())
	query := 'initial'
	palette := new_palette(focus, &query, workspace.downgrade(), host)
	drop_owned(workspace)
	return palette
}

fn run_next_background() {
	mut slot := fx.background.pop_left()
	job := slot.jobs.pop()
	run_background(job)
	drop_owned(slot)
}

fn run_next_receiver() bool {
	mut slot := fx.receivers.pop_left()
	job := slot.jobs.pop()
	done := job.poll()
	if done {
		drop_owned(job)
		drop_owned(slot)
	} else {
		slot.jobs << job
		fx.receivers << slot
	}
	return done
}

fn run_next_history() {
	mut slot := fx.histories.pop_left()
	job := slot.jobs.pop()
	run_history(job)
	drop_owned(slot)
}

fn run_next_invocation() {
	mut slot := fx.invocations.pop_left()
	job := slot.jobs.pop()
	run_invocation(job)
	drop_owned(slot)
}

fn install_matches(picker &Picker, names []string, used bool) {
	mut commands := []Command{}
	mut matches := []StringMatch{}
	for i in 0 .. names.len {
		commands << new_command(names[i].clone(), make_test_action('action::${names[i]}', names[i].clone()), if used {
			?CommandUsage(CommandUsage{ last_invoked: i64(i), invocations: 1 })
		} else {
			none
		})
		matches << StringMatch{ candidate_id: i, text: names[i].clone(), positions: [0] }
	}
	picker.matches_updated('query', MatchPayload{ commands: commands, matches: matches })
}

fn test_unicode_names_and_query_normalization() {
	for pair in [['editor::OpenURL', 'editor: open URL'],
		['UI::OpenHTTPServer', ' UI: open HTTP server'], ['ΣİTest', ' Σİ test'],
		['x::İ', 'x: i\u0307'], ['x___Y', 'x   y'], ['x:::z', 'x: :z']] {
		assert humanize_action_name(&pair[0]) == pair[1]
	}
	input := '\u2003editor::__Open\t  File\u3000'
	assert normalize_action_query(&input) == 'editor: Open\tFile'
	underscore := '__x__'
	assert normalize_action_query(&underscore) == ' x '
	mut upper := 0
	mut lower := 0
	for value in 0 .. 0x110000 {
		if unicode_upper(rune(value)) { upper++ }
		if unicode_lower(rune(value)) { lower++ }
	}
	assert upper == 2026
	assert lower == 2740
	assert unicode_lowercase(rune(0x130)) == 'i\u0307'
	assert unicode_lowercase(`Σ`) == 'σ'
	assert delegate_name() == 'command palette'
	assert placeholder_text() == 'Execute a command...'
}

fn test_query_history_prefix_navigation_dedup_and_lazy_load() {
	reset(@FN)
	{
		host := new_host_fixture()
		fx.recent = ['alpha', 'beta', 'alpine']
		palette := palette_fixture(&host)
		picker := palette.picker()
		picker.set_selected_index(2)
		q := 'al'
		assert picker.select_history(.up, &q) == none
		assert picker.select_history(.down, &q) == none
		assert fx.read_history == 0
		picker.set_selected_index(0)
		assert picker.select_history(.up, &q) or { '' } == 'alpine'
		a := 'alpine'
		assert picker.select_history(.up, &a) or { '' } == 'alpha'
		b := 'alpha'
		assert picker.select_history(.down, &b) or { '' } == 'alpine'
		assert picker.select_history(.down, &a) or { '' } == 'al'
		assert fx.read_history == 1
		mut history := QueryHistory{}
		history.history(host.get())
		history.add('beta')
		assert *history.entries() == ['alpha', 'alpine', 'beta']
		assert !history.is_navigating()
		assert history.previous(&q) or { -1 } == 1
		edit := 'beta'
		assert history.next(&edit) == none
		assert !history.is_navigating()
		drop_owned(history)
		drop_owned(picker)
		drop_owned(palette)
		drop_owned(host)
	}
	finish()
}

fn test_registration_modal_gates_construction_and_focus() {
	reset(@FN)
	{
		host := new_host_fixture()
		workspace := new_entity(native())
		query := 'test'
		init(&host)
		assert fx.settings == 1 && fx.hooks == 1
		fx.observers[0].invoke(&workspace)
		assert fx.toggles.len == 1
		fx.status = ModalStatus{ palette_active: true, any_active: true }
		toggle(&workspace, &query, &host)
		assert fx.hide_calls == 1 && fx.palettes.len == 0
		fx.status = ModalStatus{ any_active: true }
		fx.hide_ok = false
		toggle(&workspace, &query, &host)
		assert fx.hide_calls == 2 && fx.palettes.len == 0
		fx.status = ModalStatus{}
		toggle(&workspace, &query, &host)
		assert fx.palettes.len == 0
		fx.focus << new_entity(native())
		fx.actions << make_test_action('editor::Open', 'open')
		fx.actions << make_test_action('editor::Hidden', 'hide')
		fx.hidden = 'editor::Hidden'
		fx.toggles[0].invoke(&workspace)
		assert fx.palettes.len == 1
		assert fx.last_config.width_rem == 38 && !fx.last_config.reopenable && fx.last_config.scrollbar && fx.last_config.uniform_list
		palette := fx.palettes.pop()
		picker := palette.picker()
		view := picker.view()
		assert view.commands().len == 1
		assert (*view.commands())[0].name == 'editor: open'
		drop_owned(view)
		focus := palette.focus_handle()
		assert focus.id() > 0
		drop_owned(focus)
		palette.set_query(&query)
		assert fx.events.last() == 'query:test'
		plan := palette.render()
		assert plan.vertical_flex && plan.key_context == 'CommandPalette'
		assert plan.picker.id() == picker.id()
		drop_owned(plan)
		drop_owned(picker)
		drop_owned(palette)
		drop_owned(workspace)
		drop_owned(host)
	}
	finish()
}

fn test_background_usage_order_fuzzy_stability_and_receiver() {
	reset(@FN)
	{
		host := new_host_fixture()
		for name in ['z', 'b', 'a', 'c'] { fx.actions << make_test_action(name.clone(), name) }
		fx.usage = [
			UsageEntry{ name: 'z', usage: CommandUsage{ last_invoked: 8, invocations: 1 } },
			UsageEntry{ name: 'b', usage: CommandUsage{ last_invoked: 9, invocations: 1 } },
			UsageEntry{ name: 'z', usage: CommandUsage{ last_invoked: 9, invocations: 2 } },
		]
		fx.fuzzy_ids = [3, 2, 1, 0]
		palette := palette_fixture(&host)
		picker := palette.picker()
		fx.reenter = true
		task := picker.update_matches(' x__:: y ')
		assert !run_next_receiver()
		run_next_background()
		assert fx.last_candidates == ['z', 'b', 'a', 'c']
		assert fx.last_query == 'x : y'
		assert run_next_receiver()
		view := picker.view()
		assert view.matches().len == 4
		assert (*view.matches())[0].candidate_id == 0
		assert (*view.matches())[1].candidate_id == 1
		assert (*view.matches())[2].candidate_id == 3
		assert (*view.matches())[3].candidate_id == 2
		assert *view.latest_query() == ' x__:: y '
		assert !view.updating()
		drop_owned(view)
		drop_owned(task)
		drop_owned(picker)
		drop_owned(palette)
		drop_owned(host)
	}
	finish()
}

fn test_alias_interception_duplicate_replacement_and_exclusive() {
	reset(@FN)
	{
		host := new_host_fixture()
		fx.actions << make_test_action('a', 'same')
		fx.actions << make_test_action('b', 'other')
		fx.fuzzy_ids = [0, 1, 0]
		fx.alias_from = 'alias'
		fx.alias_to = 'a___'
		fx.interceptor_enabled = true
		fx.intercept_key = 'same'
		fx.intercept_name = 'intercepted'
		palette := palette_fixture(&host)
		picker := palette.picker()
		fx.trace = []string{}
		task := picker.update_matches('alias')
		assert fx.trace == ['intercept', 'link', 'clone', 'clone', 'usage']
		run_next_background()
		assert run_next_receiver()
		assert fx.last_query == 'a '
		assert fx.intercept_calls == 1
		view := picker.view()
		assert *view.latest_query() == 'a___'
		assert view.matches().len == 3
		assert (*view.matches())[0].candidate_id == 2
		assert (*view.matches())[0].positions == [0, 2]
		assert (*view.matches())[1].candidate_id == 1
		assert (*view.matches())[2].candidate_id == 0
		drop_owned(view)
		drop_owned(task)
		fx.intercept_exclusive = true
		second := picker.update_matches('x')
		run_next_background()
		assert run_next_receiver()
		assert picker.match_count() == 1
		drop_owned(second)
		drop_owned(picker)
		drop_owned(palette)
		drop_owned(host)
	}
	finish()
}

fn test_zed_link_precedes_interceptor_and_history_disabled() {
	reset(@FN)
	{
		host := new_host_fixture()
		fx.actions << make_test_action('a', 'a')
		fx.fuzzy_ids = [0]
		fx.history_enabled = false
		fx.interceptor_enabled = true
		fx.intercept_name = 'ignored'
		palette := palette_fixture(&host)
		picker := palette.picker()
		task := picker.update_matches('zed://channel/1')
		run_next_background()
		assert run_next_receiver()
		assert fx.intercept_calls == 0 && fx.read_usage == 0
		view := picker.view()
		assert view.matches().len == 2
		assert (*view.matches())[0].text == 'zed://channel/1'
		assert (*view.commands())[1].action().name == 'zed::OpenZedUrl'
		drop_owned(view)
		drop_owned(task)
		drop_owned(picker)
		drop_owned(palette)
		drop_owned(host)
	}
	finish()
}

fn test_replacing_and_dropping_tasks_cancels_owned_captures() {
	reset(@FN)
	{
		host := new_host_fixture()
		fx.actions << make_test_action('a', 'a')
		fx.fuzzy_ids = [0]
		fx.interceptor_enabled = true
		palette := palette_fixture(&host)
		picker := palette.picker()
		first := picker.update_matches('one')
		first_control := first.cancellation()
		first_background := fx.background[0].token
		second := picker.update_matches('two')
		assert released[int(first_background)] == 1
		assert fx.background.len == 1
		assert !first_control.canceled()
		drop_owned(first)
		assert first_control.canceled()
		drop_owned(first_control)
		assert fx.receivers.len == 1
		drop_owned(second)
		assert fx.receivers.len == 0
		assert fx.background.len == 1
		drop_owned(picker)
		drop_owned(palette)
		assert fx.background.len == 0
		drop_owned(host)
	}
	finish()
}

fn test_finalize_timeout_ready_and_closed_restores_bundle() {
	reset(@FN)
	{
		host := new_host_fixture()
		fx.actions << make_test_action('a', 'a')
		fx.fuzzy_ids = [0]
		palette := palette_fixture(&host)
		picker := palette.picker()
		assert picker.finalize_update_matches('none', 1)
		task := picker.update_matches('query')
		fx.blocked = true
		assert !picker.finalize_update_matches('query', 7)
		assert fx.background.len == 1
		fx.blocked = false
		run_next_background()
		assert picker.finalize_update_matches('provided', 8)
		assert picker.match_count() == 1
		assert run_next_receiver()
		drop_owned(task)
		closed := picker.update_matches('closed')
		fx.background = []BackgroundSlot{}
		assert !picker.finalize_update_matches('closed', 1)
		view := picker.view()
		assert view.updating()
		drop_owned(view)
		drop_owned(closed)
		drop_owned(picker)
		drop_owned(palette)
		drop_owned(host)
	}
	finish()
}

fn test_history_delete_callbacks_error_and_weak_target() {
	reset(@FN)
	{
		host := new_host_fixture()
		palette := palette_fixture(&host)
		picker := palette.picker()
		install_matches(&picker, ['a'], true)
		fx.reenter = true
		button := picker.render_history_button(0, 'a')
		assert button.debug_selector == 'command-history-0' && button.close_absolute && button.history_hidden_on_group_hover
		button.mouse_down_left()
		button.mouse_up_right()
		assert fx.stopped == 2 && fx.prevented == 2
		button.click()
		assert fx.prevented == 3
		run_next_history()
		assert fx.refreshes == 1
		drop_owned(button)
		fx.delete_fail = true
		palette.remove_selected()
		run_next_history()
		assert fx.refreshes == 1 && fx.logs.len == 1 && fx.logs[0].contains('removing "a" from command history')
		fx.delete_fail = false
		late := picker.remove_command_history('late')
		drop_owned(picker)
		drop_owned(palette)
		run_next_history()
		assert fx.refreshes == 1
		drop_owned(late)
		drop_owned(host)
	}
	finish()
}

fn test_primary_confirmation_order_and_invocation_error() {
	reset(@FN)
	{
		host := new_host_fixture()
		fx.recent = ['old']
		palette := palette_fixture(&host)
		picker := palette.picker()
		install_matches(&picker, ['a', 'b', 'c'], true)
		picker.set_selected_index(1)
		fx.reenter = true
		fx.events = []string{}
		picker.confirm(false)
		assert fx.events.len == 4
		assert fx.events[0] == 'telemetry:b'
		assert fx.events[1].starts_with('focus:')
		assert fx.events[2] == 'dismiss'
		assert fx.events[3] == 'dispatch:action::b:b'
		assert picker.match_count() == 0
		view := picker.view()
		assert view.commands().len == 0
		drop_owned(view)
		fx.write_fail = true
		run_next_invocation()
		assert fx.events.last() == 'write:b:query'
		assert fx.logs.last() == 'write failed'
		drop_owned(picker)
		drop_owned(palette)
		drop_owned(host)
	}
	finish()
}

fn test_secondary_empty_and_headless_confirmation() {
	reset(@FN)
	{
		host := new_host_fixture()
		palette := palette_fixture(&host)
		picker := palette.picker()
		picker.confirm(true)
		assert fx.dismisses == 0
		picker.confirm(false)
		assert fx.dismisses == 1
		install_matches(&picker, ['a'], false)
		fx.events = []string{}
		picker.confirm(true)
		assert fx.events == ['dispatch:zed::ChangeKeybinding:action::a', 'dismiss']
		assert picker.match_count() == 1
		picker.set_selected_index(7)
		picker.confirm(true)
		assert fx.events.len == 2
		drop_owned(picker)
		drop_owned(palette)
		drop_owned(host)
	}
	finish()
}

fn test_render_rows_footer_bindings_and_owned_actions() {
	reset(@FN)
	{
		host := new_host_fixture()
		palette := palette_fixture(&host)
		picker := palette.picker()
		assert picker.render_match(0, false) == none
		assert picker.render_footer() == none
		install_matches(&picker, ['a'], true)
		fx.reenter = true
		row := picker.render_match(0, true) or { panic('row') }
		assert row.selected && row.sparse && row.inset && row.truncate && row.trailing_flex_shrink_zero
		assert row.padding_y_px == 1 && row.gap == 2
		assert row.history.len == 1 && row.positions == [0]
		drop_owned(row)
		footer := picker.render_footer() or { panic('footer') }
		assert footer.keybinding_button.id == 'add'
		assert footer.keybinding_button.key_binding_size_px == 12 && footer.border_color == 'border_variant'
		footer.keybinding_button.click()
		footer.run_button.click()
		drop_owned(footer)
		fx.binding = true
		changed := picker.render_footer() or { panic('footer') }
		assert changed.keybinding_button.id == 'change' && changed.keybinding_button.label == 'Change Keybinding…'
		drop_owned(changed)
		assert fx.events[fx.events.len - 2..] == ['dispatch:menu::SecondaryConfirm:',
			'dispatch:menu::Confirm:']
		drop_owned(picker)
		drop_owned(palette)
		drop_owned(host)
	}
	finish()
}

fn test_channel_capacity_receiver_clones_and_closed_delivery() {
	reset(@FN)
	{
		mut pipe := channel()
		sender := pipe.senders.pop()
		receiver := pipe.receivers.pop()
		other := receiver.clone()
		sender.send(MatchPayload{}) or { panic(err) }
		mut failed := false
		sender.send(MatchPayload{}) or { failed = true }
		assert failed
		mut delivery := other.poll()
		assert delivery.kind == .value && delivery.values.len == 1
		drop_owned(delivery.values.pop())
		drop_owned(delivery)
		drop_owned(receiver)
		drop_owned(sender)
		closed := other.poll()
		assert closed.kind == .closed
		drop_owned(closed)
		drop_owned(other)
		drop_owned(pipe)
		mut owning_pipe := channel()
		owning_sender := owning_pipe.senders.pop()
		owning_receiver := owning_pipe.receivers.pop()
		mut commands := []Command{}
		commands << new_command('held', make_test_action('held', 'held'), none)
		owning_sender.send(MatchPayload{ commands: commands }) or { panic(err) }
		drop_owned(owning_receiver)
		mut rejected_commands := []Command{}
		rejected_commands << new_command('rejected', make_test_action('rejected', 'rejected'), none)
		mut rejected := false
		owning_sender.send(MatchPayload{ commands: rejected_commands }) or { rejected = true }
		assert rejected
		drop_owned(owning_sender)
		drop_owned(owning_pipe)
	}
	finish()
}

fn test_usage_errors_selected_clamp_and_action_debug() {
	reset(@FN)
	{
		host := new_host_fixture()
		palette := palette_fixture(&host)
		picker := palette.picker()
		fx.db_fail = true
		assert picker.command_usage().len == 0
		install_matches(&picker, ['a', 'b'], false)
		picker.set_selected_index(30)
		install_matches(&picker, ['x'], false)
		assert picker.selected_index() == 0
		view := picker.view()
		record := (*view.commands())[0].debug_record()
		assert record.type_name == 'Command' && record.name == 'x' && record.non_exhaustive
		drop_owned(record)
		drop_owned(view)
		install_matches(&picker, []string{}, false)
		assert picker.match_count() == 0 && picker.selected_index() == 0
		drop_owned(picker)
		drop_owned(palette)
		drop_owned(host)
	}
	finish()
}
