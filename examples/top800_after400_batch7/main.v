// SPDX-License-Identifier: GPL-3.0-or-later
// Integration of the twenty batch-seven ownership positive controls.
module main

import modules.llm.providers.bedrockclient
import modules.git.bitbucketprovider
import modules.agent.createdirectorytool
import modules.platform.windows.directxatlas
import modules.search.fuzzymatcher
import modules.search.fuzzynucleostrings
import modules.git.githubprovider
import modules.gpui.gpuiinput
import modules.sandbox.hostfilesystemlocation
import modules.language.languageselector
import modules.platform.macos.macpasteboard
import modules.platform.macos.metalatlas
import modules.language.modeline
import os
import modules.vim.pendingbindings
import modules.project.projectsymbols
import modules.network.proxyhandshake
import modules.network.proxyhandshakestate
import modules.terminal.replplainoutput
import modules.network.reqwestclient
import sync.arc
import modules.platform.macos.systemnotifications
import modules.text.textpatch

// Imported ownership fixture: createdirectorytool
fn createdirectorytool_release(_ u64) {}

fn check_createdirectorytool() ! {
	tool := arc.new(createdirectorytool.new(createdirectorytool.project(1, createdirectorytool_release)))
	input := createdirectorytool.CreateDirectoryToolInput{ path: 'new' }
	assert tool.get().initial_title(input.clone()) == 'Create directory `new`'
	work := createdirectorytool.run(tool, createdirectorytool.ready_input(input), createdirectorytool.event_stream(2, createdirectorytool_release))
	drop_owned(work)
	assert createdirectorytool.kind() == .edit
}

// Imported ownership fixture: pendingbindings
fn pendingbindings_release(_ u64) {}

fn check_pendingbindings() ! {
	rows := pendingbindings.group_bindings([
		pendingbindings.PendingBinding{
			remaining_keystrokes: [
				pendingbindings.Keystroke{ key: 'g' },
				pendingbindings.Keystroke{ key: 'h' },
			]
			action_name:          'first'
		},
		pendingbindings.PendingBinding{
			remaining_keystrokes: [
				pendingbindings.Keystroke{ key: 'g' },
				pendingbindings.Keystroke{ key: 'j' },
			]
			action_name:          'second'
		},
	])
	assert rows.len == 1 && rows[0].is_group
	assert *rows[0].action_name.get() == '+2 keybinds'
	panel := pendingbindings.new('panel'.to_owned(), arc.new([]pendingbindings.Keystroke{}), arc.new(rows), pendingbindings.scroll_handle(1, pendingbindings_release), 400, 200)
	mut runtime := pendingbindings.UnavailableRuntime{}
	panel.render(mut runtime) or {
		assert err.msg().contains('unavailable')
		return
	}
	assert false
}

// Imported ownership fixture: modeline
fn check_modeline() ! {
	lines := ['vim:ft=rust:ts=4']
	settings := modeline.parse_modeline(&lines, &[]string{}) or { panic('settings') }
	copy := settings.clone()
	assert lines[0] == 'vim:ft=rust:ts=4'
	assert settings.mode or { '' } == 'rust'
	assert copy.tab_size or { 0 } == 4
}

// Imported ownership fixture: proxyhandshakestate
fn check_proxyhandshakestate() ! {
	spec := proxyhandshake.ProxySpec{ scheme: .socks5 }
	target := proxyhandshakestate.domain('example.com', 443)
	mut handshake := proxyhandshakestate.new(&spec, &target) or { panic(err) }
	greeting := handshake.advance(&[]u8{}) or { panic(err) }
	assert greeting.bytes == [u8(5), 1, 0]
	connect := handshake.advance(&[u8(5), 0]) or { panic(err) }
	assert connect.kind == .send
	done := handshake.advance(&[u8(5), 0, 0, 1, 0, 0, 0, 0, 0, 0, 9]) or { panic(err) }
	assert done.kind == .done
	assert done.bytes == [u8(9)]
	assert target.host == 'example.com'
}

// Imported ownership fixture: hostfilesystemlocation
fn check_hostfilesystemlocation() ! {
	path := os.getwd()
	mut location := hostfilesystemlocation.capture(&path) or { panic(err) }
	copy := location.clone()
	display := location.display()
	fd := location.linux_fd()
	location.drop()
	assert display.canonical_path.str() == copy.linux_canonical_path()
	assert fd.identity() != none
}

// Imported ownership fixture: projectsymbols
fn projectsymbols_release(_ u64) {}

fn check_projectsymbols() ! {
	workspace := arc.new(projectsymbols.Workspace{ native: projectsymbols.resource(1, projectsymbols_release) })
	delegate := projectsymbols.new(workspace.downgrade(), arc.new(projectsymbols.Project{ native: projectsymbols.resource(2, projectsymbols_release) }))
	assert delegate.match_count() == 0 && delegate.try_get_preview_data_for_match() == none
	query := 'module::name'.to_owned()
	assert projectsymbols.query_filter(&query) == 'name' && query == 'module::name'
	text := 'café'
	assert projectsymbols.ceil_char_boundary(&text, 4) == 5
}

// Imported ownership fixture: languageselector
fn languageselector_release(_ u64) {}

fn check_languageselector() ! {
	owner := languageselector.resource(1, languageselector_release)
	retained := owner.clone()
	assert owner.id() == 1 && retained.id() == 1
	assert languageselector.name() == 'language selector'
	assert languageselector.placeholder_text() == 'Select a language…'
}

// Imported ownership fixture: fuzzynucleostrings
fn check_fuzzynucleostrings() ! {
	factory := fuzzynucleostrings.new_factory(fuzzynucleostrings.UnavailableRuntime{})
	options := fuzzynucleostrings.default_options()
	query := ''
	candidates := [fuzzynucleostrings.new(0, 'alpha')]
	matches := fuzzynucleostrings.match_strings_async(&candidates, &query, &options, fuzzynucleostrings.BackgroundExecutor{4}, &factory) or { panic(err) }
	snapshot := matches.get(0)
	owned := matches
	value := owned.get(0)
	assert *snapshot.string.get() == 'alpha'
	assert *value.string.get() == 'alpha'
	assert *candidates[0].string.get() == 'alpha'
}

// Imported ownership fixture: fuzzymatcher
struct FuzzymatcherFound {
	score     f64
	positions []int
}

fn fuzzymatcher_build_result(_ &fuzzymatcher.StringCandidate, score f64, positions &[]int) FuzzymatcherFound {
	return FuzzymatcherFound{score, positions.clone()}
}

fn check_fuzzymatcher() ! {
	query := 'ab'
	mut matcher := fuzzymatcher.from_query(&query, false, true)
	candidates := [fuzzymatcher.string_candidate(1, 'abc')]
	flag := arc.new_atomic(false)
	mut results := []FuzzymatcherFound{}
	matcher.match_candidates[fuzzymatcher.StringCandidate, FuzzymatcherFound](&[]rune{}, &[]rune{}, &candidates, mut results, &flag, fuzzymatcher_build_result)
	assert results[0].positions == [0, 1]
	assert candidates[0].text == 'abc'
	assert query == 'ab'
}

// Imported ownership fixture: githubprovider
fn check_githubprovider() ! {
	provider := githubprovider.public_instance()
	copy := provider.clone()
	snapshot := provider.base_url()
	assert copy.name() == provider.name()
	assert snapshot.text == 'https://github.com/'
	email := '<a@b>'.to_owned()
	normalized := githubprovider.normalize_author_email(&email)
	assert email == '<a@b>' && normalized == 'a@b'
}

// Imported ownership fixture: bitbucketprovider
fn check_bitbucketprovider() ! {
	provider := bitbucketprovider.public_instance()
	copy := provider.clone()
	base := provider.base_url()
	assert provider.name() == copy.name()
	assert base.text == 'https://bitbucket.org/'
	remote := 'git@bitbucket.org:team/repo'.to_owned()
	parsed := provider.parse_remote_url(&remote) or { panic('remote') }
	assert remote.len > 0 && parsed.repo == 'repo'
}

// Imported ownership fixture: gpuiinput
fn gpuiinput_release(_ u64) {}

fn gpuiinput_text(_ u64, _ gpuiinput.Range, mut _ gpuiinput.AdjustedRange, mut _ gpuiinput.Window, _ gpuiinput.Context) ?string {
	return none
}

fn gpuiinput_selected(_ u64, _ bool, mut _ gpuiinput.Window, _ gpuiinput.Context) ?gpuiinput.Selection {
	return none
}

fn gpuiinput_marked(_ u64, mut _ gpuiinput.Window, _ gpuiinput.Context) ?gpuiinput.Range {
	return none
}

fn gpuiinput_unmark(_ u64, mut _ gpuiinput.Window, _ gpuiinput.Context) {}

fn gpuiinput_replace(_ u64, _ ?gpuiinput.Range, _ &string, mut _ gpuiinput.Window, _ gpuiinput.Context) {}

fn gpuiinput_replace_mark(_ u64, _ ?gpuiinput.Range, _ &string, _ ?gpuiinput.Range, mut _ gpuiinput.Window, _ gpuiinput.Context) {}

fn gpuiinput_bounds(_ u64, _ gpuiinput.Range, _ gpuiinput.Bounds, mut _ gpuiinput.Window, _ gpuiinput.Context) ?gpuiinput.Bounds {
	return none
}

fn gpuiinput_character(_ u64, _ gpuiinput.Point, mut _ gpuiinput.Window, _ gpuiinput.Context) ?uint {
	return none
}

fn gpuiinput_view() gpuiinput.EntityView {
	return gpuiinput.entity_view(1, gpuiinput_release, gpuiinput.ViewApi{ text_for_range: gpuiinput_text, selected_text_range: gpuiinput_selected, marked_text_range: gpuiinput_marked, unmark_text: gpuiinput_unmark, replace_text_in_range: gpuiinput_replace, replace_and_mark_text_in_range: gpuiinput_replace_mark, bounds_for_range: gpuiinput_bounds, character_index_for_point: gpuiinput_character })
}

fn check_gpuiinput() ! {
	original := gpuiinput_view()
	first := gpuiinput.new(gpuiinput.Bounds{ width: 5 }, original.clone())
	second := gpuiinput.new(gpuiinput.Bounds{ width: 9 }, original)
	mut window := gpuiinput.Window{}
	app := gpuiinput.App{}
	first_bounds := first.element_bounds() or { panic('first bounds') }
	assert first_bounds.width == 5
	second_bounds := second.element_bounds() or { panic('second bounds') }
	assert second_bounds.width == 9
	assert first.accepts_text_input(mut window, &app)
}

// Imported ownership fixture: metalatlas
fn metalatlas_release(_ u64) {}

fn check_metalatlas() ! {
	device := metalatlas.native_handle(1, metalatlas_release)
	atlas := metalatlas.new(device, true, metalatlas.TextureApi{})
	retained := atlas.clone()
	id := metalatlas.TextureId{}
	assert atlas.metal_texture(id) == none && retained.metal_texture(id) == none
	bytes := [u8(1), 2, 3, 4]
	upload := metalatlas.new_upload(.monochrome, metalatlas.Size{ width: 2, height: 2 }, &bytes) or { panic(err) }
	assert bytes.len == upload.bytes.len
}

// Imported ownership fixture: textpatch
fn check_textpatch() ! {
	mut patch := textpatch.empty[int](textpatch.compare_int)
	patch.push(textpatch.Edit[int]{textpatch.Range[int]{1, 3}, textpatch.Range[int]{1, 4}})
	snapshot := patch.edits[int]()
	owned := textpatch.into_inner[int](patch)
	assert snapshot == owned
	ops := textpatch.integer_arithmetic()
	original := textpatch.new[int](owned, textpatch.compare_int)
	composed := original.compose[int, int]([]textpatch.Edit[int]{}, &ops)
	assert original.edits[int]() == composed.edits[int]()
}

// Imported ownership fixture: reqwestclient
fn reqwestclient_release(_ u64) {}

fn reqwestclient_eof(_ u64, mut bytes []u8) !reqwestclient.ReadPoll {
	return reqwestclient.ReadPoll{ state: .ready }
}

fn check_reqwestclient() ! {
	reader := reqwestclient.async_reader(reqwestclient.native_handle(1, reqwestclient_release), reqwestclient_eof)
	mut stream := reqwestclient.new_stream_reader(reader)
	assert (stream.poll_next() or { panic(err) }).state == .eof
	assert (stream.poll_next() or { panic(err) }).state == .eof
	text := 'https://example.test/?monkey=secret&key=&key=value'.to_owned()
	url := reqwestclient.parse_url(&text) or { panic(err) }
	source := reqwestclient.HttpError{ message: 'failed', url: url }
	redacted := reqwestclient.redact_error(&source)
	assert (redacted.url or { panic('url') }).text.ends_with('monkey=REDACTED&key=&key=REDACTED')
	assert source.msg().contains('secret') && text.contains('secret')
	config := reqwestclient.builder(reqwestclient.Duration{ seconds: 90 })
	assert config.connect_timeout.seconds == 10 && (config.read_timeout or { panic('timeout') }).seconds == 90
}

// Imported ownership fixture: macpasteboard
fn macpasteboard_release(_ u64) {}

fn check_macpasteboard() ! {
	handle := macpasteboard.native_board(1, macpasteboard_release, macpasteboard.NativeApi{})
	retained := handle.clone()
	board := macpasteboard.new(handle)
	other := macpasteboard.new(retained)
	assert board.read() == none && other.read() == none
	kind := macpasteboard.png()
	text := kind.inner()
	assert text == kind.inner()
}

// Imported ownership fixture: bedrockclient
fn bedrockclient_release(_ u64) {}

fn bedrockclient_receive(_ u64) bedrockclient.Receive { return bedrockclient.Receive{ kind: .end } }

fn bedrockclient_send(_ u64, request &bedrockclient.PreparedRequest) !bedrockclient.Stream {
	assert request.model == 'model'
	return bedrockclient.stream(0, bedrockclient_release, bedrockclient_receive)
}

fn check_bedrockclient() ! {
	client := bedrockclient.client(0, bedrockclient_release, bedrockclient_send)
	mut result := bedrockclient.stream_completion(client.clone(), bedrockclient.Request{ model: 'model' }, [])!
	assert result.next() == none
	value := bedrockclient.Value{ kind: .unsigned, unsigned: u64(18446744073709551615) }
	document := bedrockclient.value_to_aws_document(&value)
	assert document.positive == value.unsigned
	assert bedrockclient.wire_max_tokens(2147483647)! == 2147483647
}

// Imported ownership fixture: replplainoutput
fn check_replplainoutput() ! {
	original := 'a \n\nb\r\n'.to_owned()
	assert replplainoutput.sanitize_terminal_text(original.clone()) == 'a\nb\n'
	assert original.len > 0
	mut metrics := replplainoutput.UnavailableMetrics{}
	window := replplainoutput.Window{ line_height: 20 }
	settings := replplainoutput.Settings{ max_lines: 10, max_columns: 80 }
	size := replplainoutput.terminal_size(&window, &settings, mut metrics)
	assert size.cell_width == 0 && size.bounds.height == 200
	assert replplainoutput.max_width_for_columns(0, &window, &settings, mut metrics) == none
}

// Imported ownership fixture: systemnotifications
fn systemnotifications_release(_ u64) {}

fn systemnotifications_respond(_ u64, _ &systemnotifications.CallbackHandle, _ systemnotifications.Response) {}

fn systemnotifications_present(options systemnotifications.PresentationOptions) {
	assert options.banner && options.list
}

fn check_systemnotifications() ! {
	state := systemnotifications.new()
	moved := state
	callback := systemnotifications.response_callback(0, systemnotifications_release, systemnotifications_respond)
	moved_callback := callback
	assert moved_callback.str().len > 0
	assert moved.str().len > 0
	systemnotifications.will_present_notification(systemnotifications_present)
}

// Imported ownership fixture: directxatlas
fn directxatlas_release(_ u64) {}

fn check_directxatlas() ! {
	device := directxatlas.native_handle(1, directxatlas_release)
	context := directxatlas.native_handle(2, directxatlas_release)
	atlas := directxatlas.new(&device, &context, directxatlas.TextureApi{})
	retained := atlas.clone()
	assert device.id() == 1 && context.id() == 2
	assert atlas.get_texture_view(directxatlas.TextureId{}) == none
	assert retained.get_texture_view(directxatlas.TextureId{}) == none
}

fn main() {
	check_createdirectorytool()!
	check_pendingbindings()!
	check_modeline()!
	check_proxyhandshakestate()!
	check_hostfilesystemlocation()!
	check_projectsymbols()!
	check_languageselector()!
	check_fuzzynucleostrings()!
	check_fuzzymatcher()!
	check_githubprovider()!
	check_bitbucketprovider()!
	check_gpuiinput()!
	check_metalatlas()!
	check_textpatch()!
	check_reqwestclient()!
	check_macpasteboard()!
	check_bedrockclient()!
	check_replplainoutput()!
	check_systemnotifications()!
	check_directxatlas()!
	println('All 20 batch-seven ownership integration checks passed.')
}
