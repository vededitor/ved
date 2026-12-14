// SPDX-License-Identifier: GPL-3.0-or-later
// Combined public-API smoke for the 20 ranks in top1000_gaps20_selection.json.
// Native services are represented by explicit missing or in-memory adapters.
module main

import modules.agent.acp.acpruntime
import modules.storage.appdatabase
import modules.gpui.assetcache
import modules.llm.providers.bedrockcapabilities
import modules.llm.providers.bedrockcatalog
import modules.llm.providers.cloudllmclient
import modules.collaboration.collabcontacts
import modules.ui.controlcharacters
import modules.storage.dbquery
import modules.editor.editorconfig
import modules.agent.edit_prediction.editpredictiontypes
import modules.git.gitcore
import modules.language.highlightcache
import modules.language.keycontextview
import modules.agent.mentioncrease
import modules.agent.edit_prediction.predictionloadproject
import modules.remote.remotemock
import modules.gpui.scapcapture
import modules.ui.svgpreviewview
import sync.arc
import modules.foundation.utilprocess
import modules.platform.windows.windowsclipboard

// Public API checks for ranks 620, 674, 779, 876 and 884. All adapters below
// operate in memory; no process, network connection or capture session starts.
fn check_toolchain_modules() {
	check_toolchain_remote_channel()
	check_toolchain_bedrock_routes()
	check_toolchain_process_wrapper()
	check_toolchain_capture_metadata()
	check_toolchain_asset_cache()
}

fn check_toolchain_remote_channel() {
	mut sender, receiver := remotemock.channel(1)
	sender.send(remotemock.Envelope{id: 7, payload: [u8(1), 2, 3]}) or { panic(err) }
	mut full := false
	sender.send(remotemock.Envelope{id: 8}) or {
		full = true
		assert err.msg() == 'channel is full'
	}
	assert full
	first := receiver.poll()
	assert first.ready && first.message.id == 7
	assert first.message.payload == [u8(1), 2, 3]
	mut retained := sender.clone()
	sender.drop()
	pending := receiver.poll()
	assert !pending.ready && !pending.closed
	retained.send(remotemock.Envelope{id: 9, payload: [u8(4)]}) or { panic(err) }
	retained.drop()
	last := receiver.poll()
	assert last.ready && last.message.id == 9
	closed := receiver.poll()
	assert !closed.ready && closed.closed
}

fn check_toolchain_bedrock_routes() {
	foundations := [bedrockcatalog.FoundationModel{
		id: 'vendor.chat'
		name: 'Example chat model'
		input: [.text, .image]
		output: [.text]
		streaming: true
		active: true
	}]
	profiles := [
		bedrockcatalog.InferenceProfile{
			id: 'global.vendor.chat'
			arn: 'arn:example:inference-profile/global.vendor.chat'
			active: true
			kind: .system_defined
			model_arns: ['arn:example:foundation-model/vendor.chat']
		},
		bedrockcatalog.InferenceProfile{
			id: 'eu.vendor.chat'
			arn: 'arn:example:inference-profile/eu.vendor.chat'
			active: true
			kind: .system_defined
			model_arns: ['arn:example:foundation-model/vendor.chat']
		},
	]
	catalog := bedrockcatalog.new_catalog(&profiles, &foundations)
	capabilities := bedrockcapabilities.CapabilityCatalog{}
	regional := catalog.models(false, &capabilities)
	global := catalog.models(true, &capabilities)
	assert regional.len == 1 && global.len == 1
	assert regional[0].request_id == 'eu.vendor.chat'
	assert global[0].request_id == 'global.vendor.chat'
	assert regional[0].supports_images && regional[0].foundation_model_known
	alias := 'arn:example:inference-profile/eu.vendor.chat'
	resolved := catalog.model_for_request_id(&alias, &capabilities) or { panic('route alias missing') }
	assert resolved.id == alias && resolved.request_id == alias
	assert resolved.route == .automatic
}

struct ToolchainProcessHost {
mut:
	spawned int
}

fn (host &ToolchainProcessHost) job_api() utilprocess.JobApi { return utilprocess.JobApi{} }
fn (host &ToolchainProcessHost) redact_command(_ &utilprocess.Command) string { return 'example-command' }
fn (host &ToolchainProcessHost) log_error(message string) { panic(message) }
fn (mut host ToolchainProcessHost) spawn(command utilprocess.Command, stdin utilprocess.Stdio, stdout utilprocess.Stdio, stderr utilprocess.Stdio) !utilprocess.Process {
	assert command.new_session
	assert command.program == 'in-memory-example' && command.args == ['argument']
	assert stdin == .null && stdout == .pipe && stderr == .pipe
	host.spawned++
	return utilprocess.Process{id: 42, handle: 42, collect: toolchain_collect_process,
		terminate: toolchain_terminate_process, close: toolchain_close_process,
		kill_group: toolchain_kill_process_group}
}

fn toolchain_collect_process(handle u64) !utilprocess.Output {
	assert handle == 42
	return utilprocess.Output{status: 3, stdout: [u8(65), 66], stderr: [u8(67)]}
}
fn toolchain_terminate_process(_ u64) ! { return error('Unix child must use its process group') }
fn toolchain_close_process(handle u64) { assert handle == 42 }
fn toolchain_kill_process_group(pid u32, signal int) int {
	assert pid == 42 && signal == 9
	return -1 // The source wrapper deliberately ignores killpg's return status.
}

fn check_toolchain_process_wrapper() {
	mut host := ToolchainProcessHost{}
	mut child := utilprocess.spawn_unix(utilprocess.Command{program: 'in-memory-example', args: ['argument']},
		.null, .pipe, .pipe, mut host) or { panic(err) }
	assert host.spawned == 1
	activity := child.has_running_processes() or { panic(err) }
	assert !activity.available
	child.kill() or { panic(err) }
	output := child.output() or { panic(err) }
	assert output.status == 3 && output.stdout == [u8(65), 66] && output.stderr == [u8(67)]
}

fn toolchain_enumerate_targets(context u64) ![]scapcapture.Target {
	assert context == 101
	return [
		scapcapture.Target{kind: .window, display: scapcapture.Display{id: 1, title: 'window'}},
		scapcapture.Target{kind: .display, display: scapcapture.Display{id: 2, title: 'Screen', width: 1920, height: 1080}},
	]
}
fn toolchain_unused_capture(_ u64, _ scapcapture.CaptureOptions) !scapcapture.Capturer {
	return error('metadata example does not start native capture')
}
fn toolchain_release_capture(context u64) { assert context == 101 }

fn check_toolchain_capture_metadata() {
	host := scapcapture.capture_host(scapcapture.CaptureApi{context: 101,
		enumerate: toolchain_enumerate_targets, build: toolchain_unused_capture,
		release: toolchain_release_capture})
	sources := scapcapture.get_screen_targets(&host) or { panic(err) }
	assert sources.len == 1
	for source in sources {
		match source {
			scapcapture.ScapCaptureSource {
				metadata := source.metadata()
				assert metadata.id == 2 && metadata.label or { '' } == 'Screen'
				assert metadata.resolution.width == 1920 && metadata.resolution.height == 1080
				assert metadata.is_main == none
			}
			scapcapture.ScapDefaultTargetCaptureSource { panic('enumeration returned an already-started capture') }
		}
	}
	for kind in [scapcapture.FrameKind.yuv, .rgb, .rgbx, .xbgr, .bgrx, .bgr0, .bgra] {
		frame := scapcapture.Frame{kind: kind, width: 640, height: 480}
		size := scapcapture.frame_size(&frame)
		assert size.width == 640 && size.height == 480
	}
}

fn toolchain_cancel_asset_task(id u64) { assert id == 201 }
fn toolchain_release_asset_task(id u64) { assert id == 201 }
fn toolchain_notify_asset_view(id u64, view u64) { assert id == 202 && view == 9 }
fn toolchain_release_asset_notifier(id u64) { assert id == 202 }

fn check_toolchain_asset_cache() {
	task := assetcache.Task{id: 201, cancel: toolchain_cancel_asset_task, release: toolchain_release_asset_task}
	notifier := assetcache.notifier(assetcache.NotifyApi{id: 202, notify: toolchain_notify_asset_view,
		release: toolchain_release_asset_notifier})
	mut cache, completion := assetcache.new_cached_load[string](task, notifier)
	assert cache.get() == none
	assert cache.use_by(9) == none
	assert cache.use_by(9) == none
	assert completion.publish('cached image'.to_owned())
	retained := cache.use_by(10) or { panic('published cache is empty') }
	assert retained == 'cached image'
	cache.drop()
	assert !completion.publish('discarded late result'.to_owned())
	assert retained == 'cached image'
	resource := assetcache.from_path('/assets/icon.svg')
	clone := resource.clone()
	assert clone.kind == .path && clone.text() == '/assets/icon.svg'
	assert resource.text() == '/assets/icon.svg'
}

// The example uses a synthetic identity with no associated native allocation.
fn release_core_example_identity(_ u64) {}

fn check_core_model_clone(model &cloudllmclient.LanguageModelId) {
	shared_model := model.clone()
	assert shared_model == *model
	assert model.text.strong_count() == 2
}

fn check_core_buffer_clone(buffer &editpredictiontypes.BufferEntity) {
	shared_buffer := buffer.clone()
	assert shared_buffer.owner.get().id == 23
	assert buffer.owner.strong_count() == 2
}

fn check_core_modules() {
	// Cache hits retain live grammar owners; changing the revision invalidates
	// the stored map without dropping the caller's independent owner.
	chunks := ['fn ', 'main']
	key := highlightcache.new_text_highlight_key(&chunks, 7)
	grammar := highlightcache.new_grammar(31, 1)
	resolved := highlightcache.ResolvedHighlights{
		sources: [highlightcache.SourceEntry{grammar: grammar.clone(), map_: highlightcache.HighlightMap{grammar_identity: 31, generation: 1}}]
		runs: arc.new([highlightcache.HighlightRun{start: 0, end: 7, highlight_id: 4}])
	}
	mut cache := highlightcache.new_text_cache()
	retained := cache.insert(key, 'fn main'.to_owned(), resolved)
	assert retained.is_current()
	hit := cache.get(key, &chunks) or { panic('expected a cached highlight') }
	clipped := hit.runs_in_range(1, 5)
	assert clipped == [highlightcache.HighlightRun{start: 0, end: 4, highlight_id: 4}]
	grammar.get().generation.store(2)
	assert !retained.is_current()
	assert cache.get(key, &chunks) == none

	// The cloud protocol keeps signed limits and consumes each event exactly once.
	limit_text := '-2147483648'
	limit := cloudllmclient.usage_limit_from_str(&limit_text) or { panic(err) }
	assert limit.limit == i32(-2147483648)
	limit_json := limit.to_json()
	assert (cloudllmclient.decode_usage_limit(&limit_json) or { panic(err) }) == limit
	model := cloudllmclient.new_model_id('example-model'.to_owned())
	check_core_model_clone(&model)
	assert model.text.strong_count() == 1
	event := cloudllmclient.model_event('completion'.to_owned())
	assert (event.into_event() or { panic('expected event payload') }) == 'completion'

	// Git OIDs right-pad abbreviated SHA-1 input and keep byte snapshots owned.
	hexadecimal := 'AbC'
	oid := gitcore.oid_from_str(&hexadecimal) or { panic(err) }
	assert oid.display_short() == 'abc0000'
	bytes := oid.as_bytes()
	assert bytes.len == 20 && bytes[0] == 0xab && bytes[1] == 0xc0
	branch := '\u00a0feature branch\n'
	assert gitcore.normalize_branch_name(&branch) == 'feature-branch'

	// Migration ordering is source-local and ignores absent optional domains.
	registrations := [
		appdatabase.DomainMigration{name: 'editor', dependencies: ['base', 'optional']},
		appdatabase.DomainMigration{name: 'base'},
	]
	assert appdatabase.topological_sort(&registrations) == [1, 0]
	directory := '/example/db'
	scope := appdatabase.DbScope(appdatabase.GlobalDbScope{})
	assert appdatabase.db_path(&directory, &scope) == '/example/db/0-global/db.sqlite'

	// Unbound database dependencies fail explicitly before any external effect.
	query := dbquery.new_query('lookup'.to_owned(), 'SELECT ?'.to_owned(), [dbquery.Value(i64(7))], .single)
	assert query.operation() == .select_row_bound
	mut connection := dbquery.Connection(dbquery.MissingConnection{})
	mut rejected := false
	query.run(mut connection) or {
		rejected = true
		assert err.msg() == 'Sqlez statement preparation is not connected'
	}
	assert rejected

	// The prediction types expose UI2 identifiers and real shared entity owners.
	icons := editpredictiontypes.new_icon_set(editpredictiontypes.IconName{id: 10}).with_error(editpredictiontypes.IconName{id: 11})
	assert icons.base.id == 10 && icons.error.id == 11
	state := editpredictiontypes.DataCollectionState{kind: .disabled, open_source: true}
	assert state.is_supported() && !state.is_enabled() && state.is_project_open_source()
	buffer := editpredictiontypes.new_buffer_entity(23, release_core_example_identity)
	check_core_buffer_clone(&buffer)
	assert buffer.owner.strong_count() == 1
}

fn check_tail_modules() {
	check_tail_project_loading()
	check_tail_editor_config()
	check_tail_windows_clipboard()
	check_tail_acp_runtime()
	check_tail_collab_contacts()
}

fn check_tail_project_loading() {
	text := 'prefix aaa suffix'
	excerpt := 'aa'
	assert predictionloadproject.unique_excerpt_offset(&text, &excerpt) or { panic(err) } == 7
	duplicate := 'aaaa'
	if _ := predictionloadproject.unique_excerpt_offset(&duplicate, &excerpt) {
		panic('duplicate cursor excerpt was accepted')
	} else {
		assert err.msg() == 'More than one cursor position match found'
	}
	path := 'zed/crates/editor.rs'
	assert predictionloadproject.without_first_component(&path) == 'crates/editor.rs'
	mut host := predictionloadproject.MissingHost{}
	if _ := host.start_load_project() {
		panic('missing project host unexpectedly started')
	} else {
		assert err.msg().contains('adapter is not connected')
	}
}

fn check_tail_editor_config() {
	minimap := editorconfig.MinimapVisibility{enabled: true, setting_configuration: true}
	assert minimap.visible()
	assert !minimap.hidden().visible()
	breadcrumbs := editorconfig.BreadcrumbsVisibility{setting_configuration: true}
	assert breadcrumbs.visible()
	assert !breadcrumbs.toggle_visibility().visible()
	mut editor := editorconfig.Editor{}
	editor.set_delegate_open_excerpts(true)
	editor.set_delegate_expand_excerpts(true)
	editor.set_suppress_selection_callback(true)
	assert editor.delegate_open_excerpts && editor.delegate_expand_excerpts
	assert editor.suppress_selection_callback
}

fn check_tail_windows_clipboard() {
	mut dib := []u8{len: 40}
	dib[0] = 40
	dib[14] = 24
	bmp := windowsclipboard.convert_dib_to_bmp(&dib) or { panic('valid DIB rejected') }
	assert bmp.len == 54 && bmp[0] == `B` && bmp[1] == `M`
	assert bmp[10] == 54
	short := []u8{len: 39}
	assert windowsclipboard.convert_dib_to_bmp(&short) == none
}

fn tail_release_runtime_resource(_ u64) {}

fn check_tail_acp_runtime() {
	mut executor := acpruntime.MissingExecutor{}
	context := acpruntime.resource(7, tail_release_runtime_resource)
	if _ := acpruntime.new_runtime(context.clone(), mut executor) {
		panic('missing ACP executor unexpectedly started')
	} else {
		assert err.msg() == 'acpruntime: channel adapter is not connected'
	}
	assert context.strong_count() == 1
	protocol_error := acpruntime.ProtocolError{rpc_code: -32603, message: 'Internal error', data: 'ACP connection receiver dropped'}
	assert protocol_error.rpc_code == -32603
	assert protocol_error.msg() == 'ACP connection receiver dropped'
}

fn check_tail_collab_contacts() {
	pending := collabcontacts.ContactRow{user_id_a: 1, user_id_b: 2, a_to_b: true}
	crossed := collabcontacts.ContactRow{user_id_a: 1, user_id_b: 2, a_to_b: false}
	assert collabcontacts.conflict_update_allowed(&pending, &crossed)
	assert !collabcontacts.conflict_update_allowed(&pending, &pending)
	incoming := collabcontacts.ContactFilter{user_id: 2, accepted: false}
	assert incoming.matches(&pending)
	mut backend := collabcontacts.MissingBackend{}
	db := collabcontacts.Database{}
	if _ := db.get_contacts(1, mut backend) {
		panic('missing contact backend unexpectedly returned contacts')
	} else {
		assert err.msg() == 'collabcontacts: database backend is not connected'
	}
}

// These resources exist only in this in-memory UI2 description exercise.
fn release_root_example_resource(id u64) { assert id > 0 }

fn check_control_text() {
	input := controlcharacters.text_owner('plain é'.to_owned())
	unchanged := controlcharacters.replace_control_characters(&input)
	assert unchanged.is_borrowed() && unchanged.shares_input(&input)
	assert unchanged.str() == 'plain é'
	source := 'a\té\n'
	mut offsets := [0, 1, 2, 4, 5, 99]
	output := controlcharacters.replace_control_characters_remapping_offsets(&source, mut offsets) or { panic('expected control characters') }
	assert output == 'a␉é⏎'
	assert offsets == [0, 1, 4, 6, 9, 9]
}

fn check_mention_frame() arc.Weak[mentioncrease.WorkspaceIdentity] {
	workspace := mentioncrease.new_workspace(80, release_root_example_resource)
	settings := mentioncrease.ThemeSettings{agent_buffer_font_size: 14, buffer_font: 'monospace'}
	frame := mentioncrease.new('mention'.to_owned(), 'File'.to_owned(), 'a\tb'.to_owned())
		.workspace([workspace.downgrade()]).is_toggled(true).is_loading(true)
		.tooltip('Open source'.to_owned()).render(&settings, 20)
	assert frame.label == 'a␉b'
	assert frame.button_height == 19 && frame.font_size == 14
	assert frame.toggled && frame.loading
	assert frame.tooltip_text() or { panic('missing tooltip') } == 'Open source'
	assert workspace.strong_count() == 1
	path := '/skills/demo/./SKILL.md'
	assert mentioncrease.skill_content_buffer_title(&path) == 'demo'
	return workspace.downgrade()
}

fn check_svg_snapshot() arc.Weak[svgpreviewview.Resource] {
	owner := svgpreviewview.resource(81, release_root_example_resource)
	buffer := svgpreviewview.MultiBuffer{buffers: [svgpreviewview.Buffer{
		owner: owner.clone(), has_file: true, file_name: 'drawing.SVG', path: '/drawing.SVG'
	}]}
	assert svgpreviewview.is_svg_file(&buffer)
	items := [svgpreviewview.PreviewItem{index: 3, buffer_id: 81}]
	assert svgpreviewview.find_existing_preview_item_idx(&items, &buffer) or { panic('expected existing preview') } == 3
	path := 'drawing.svg/.'
	assert svgpreviewview.is_svg_path(&path)
	return owner.downgrade()
}

struct CombinedKeyHost {
mut:
	next_id u64 = 100
	notifications int
}
fn (mut host CombinedKeyHost) lease() arc.Arc[keycontextview.Resource] {
	host.next_id++
	return keycontextview.resource(host.next_id, release_root_example_resource)
}
fn (mut _ CombinedKeyHost) register_open_action(_ &string, _ &string) ! {}
fn (mut host CombinedKeyHost) create_focus() !arc.Arc[keycontextview.Resource] { return host.lease() }
fn (mut host CombinedKeyHost) create_scroll() !arc.Arc[keycontextview.Resource] { return host.lease() }
fn (mut host CombinedKeyHost) subscribe(_ keycontextview.Observer) !arc.Arc[keycontextview.Resource] { return host.lease() }
fn (mut _ CombinedKeyHost) bindings_for_input(pending &[]keycontextview.Keystroke) ![]keycontextview.Binding {
	assert pending.len == 2
	return [keycontextview.Binding{action: keycontextview.Action{name: 'editor::Other'}, predicate: 'Editor'},
		keycontextview.Binding{action: keycontextview.Action{name: 'editor::Comment'}, predicate: 'Editor'}]
}
fn (mut _ CombinedKeyHost) predicate_depth(predicate &string, stack &[]keycontextview.KeyContext) !keycontextview.MatchDepth {
	assert *predicate == 'Editor' && stack.len == 1
	return keycontextview.MatchDepth{depth: 0}
}
fn (mut host CombinedKeyHost) notify() { host.notifications++ }
fn (mut _ CombinedKeyHost) defer_context_refresh() ! { return error('no native event queue in this smoke') }
fn (mut _ CombinedKeyHost) open_url(_ &string) ! { return error('no browser in this smoke') }
fn (mut _ CombinedKeyHost) dispatch_action(_ &string) ! { return error('no native action dispatcher in this smoke') }

fn check_key_context_frame() arc.Weak[keycontextview.Resource] {
	mut host := CombinedKeyHost{}
	mut view := keycontextview.new(mut host) or { panic(err) }
	view.observe_pending_input(true, [keycontextview.Keystroke{unparsed: 'ctrl-k'}], mut host)
	view.observe_keystrokes(keycontextview.KeystrokeEvent{
		keystroke: keycontextview.Keystroke{unparsed: 'ctrl-c'},
		context_stack: [keycontextview.KeyContext{primary: 'Editor'}],
		action: [keycontextview.Action{name: 'editor::Comment'}]
	}, mut host) or { panic(err) }
	frame := view.render(&[]keycontextview.KeyEquivalent{}, false)
	assert frame.input_line == 'Typed: "ctrl-k ctrl-c"'
	assert frame.possibilities.len == 2
	assert frame.possibilities[0].status == '(match)'
	assert frame.possibilities[1].status == '(low precedence)'
	assert host.notifications == 2
	focus := view.focus_handle()
	return focus.downgrade()
}

fn main() {
	check_toolchain_modules()
	check_core_modules()
	check_tail_modules()
	check_control_text()
	mention := check_mention_frame()
	assert mention.upgrade() == none
	svg := check_svg_snapshot()
	assert svg.upgrade() == none
	keyboard := check_key_context_frame()
	assert keyboard.upgrade() == none
	println('All 20 selected translations passed the combined ownership smoke.')
}
