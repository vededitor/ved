// SPDX-License-Identifier: GPL-3.0-or-later
// Combined ownership checks for all twenty announced top1000 source ports.
// Native work is represented by typed host adapters; this example does not
// access credentials, send network requests, create files or open GUI windows.
module main

import modules.project.activetoolchain
import modules.llm.lmrequestconversion
import modules.terminal.ptyinfo
import tooling.runbundling
import modules.gpui.gradientexample
import modules.telemetry.journalcore
import modules.ui.mermaidelementfixup
import modules.agent.agentprofile
import modules.vim.vimsubstitute
import modules.agent.edit_prediction.predictionqa
import modules.gpui.gpuifacade
import modules.vim.helixduplicate
import modules.project.gitconflictset
import modules.editor.encodingselector
import modules.editor.editorlspext
import modules.terminal.remotekernels
import modules.platform.macos.appledisplaylink
import modules.platform.macos.applekeychain
import modules.agent.diagnosticstool
import modules.foundation.utilmacros
import sync.arc

fn check_activetoolchain() {
	workspace := arc.new(activetoolchain.WorkspaceIdentity{id: 1})
	weak := workspace.downgrade()
	mut host := activetoolchain.MissingHost{}
	active := activetoolchain.new(weak.clone(), mut host)
	assert active.render().hidden
	assert active.hide_setting() == none
	if owner := weak.upgrade() {
		assert owner.get().id == 1
	} else {
		panic('workspace should still be alive')
	}
}

fn check_lmrequestconversion() {
	image := arc.new(lmrequestconversion.EncodedImage{format: .svg})
	task := lmrequestconversion.from_image(image.clone())
	codec := lmrequestconversion.ImageCodec(lmrequestconversion.MissingImageCodec{})
	assert task.run(&codec) == none
	assert image.strong_count() == 2
	bytes := 'image payload'.bytes()
	assert lmrequestconversion.encode_bytes_as_base64(&bytes) == 'aW1hZ2UgcGF5bG9hZA=='
	size := lmrequestconversion.ImageSize{width: 24, height: 12}
	assert lmrequestconversion.gpui_size_to_image_size(lmrequestconversion.image_size_to_gpui(size)) == size
}

fn check_ptyinfo() {
	mut host := ptyinfo.MissingProcessHost{}
	info := ptyinfo.new(ptyinfo.new_process_id_getter(3, 7), .unix, mut host)
	assert info.pid_getter().fallback_pid() == 7
	assert info.pid(mut host) or { 0 } == 7
	assert info.process_count() == 0
}

fn check_runbundling() {
	dependencies := ['build'.to_owned()]
	job := runbundling.bundle_job(&dependencies)
	assert dependencies[0] == job.needs[0]
	named := runbundling.NamedJob{name: 'job', job: job}
	assert named.job.condition == ''
	assert named.job.needs[0] == 'build'
	empty := []string{}
	assert runbundling.bundle_job(&empty).condition.contains('run-bundling')
	assert runbundling.set_release_channel_to_nightly(.windows).shell == 'pwsh'
}

fn check_gradientexample() {
	mut viewer := gradientexample.new()
	first := viewer.render()
	assert first.children.len == 8
	first_gradient := first.children[2].children[0].gradient or { panic('missing gradient') }
	assert first_gradient.angle == 45
	viewer.toggle_color_space()
	second := viewer.render()
	gradient := second.children[2].children[0].gradient or { panic('missing gradient') }
	assert gradient.color_space == .oklab
	path := viewer.paint_gradient_path(gradientexample.Bounds{y: 20, width: 500})
	assert path.points[0] == gradientexample.Point{x: 50, y: 100}
}

fn check_journalcore() {
	workspace := arc.new(journalcore.WorkspaceIdentity{id: 1})
	app := arc.new(journalcore.AppState{id: 2})
	settings := journalcore.JournalSettings{path: '/tmp'}
	env := journalcore.Environment{}
	trees := []journalcore.Worktree{}
	task := journalcore.new_journal_entry(&settings, &env,
		journalcore.Clock{year: 2026, month: 1, day: 1, hour: 15, minute: 9}, &trees,
		workspace.downgrade(), app.clone()) or { panic('journal path') }
	assert task.entry_path == '/tmp/journal/2026/01/01.md'
	assert task.heading == '# 3:09 PM'
	assert app.strong_count() == 2
}

fn check_mermaidelementfixup() {
	events := [mermaidelementfixup.XmlResult{event: mermaidelementfixup.Event{
		kind: .empty
		element: mermaidelementfixup.Element{name: 'text', attributes: [
			mermaidelementfixup.Attribute{name: 'fill', value: '#333'},
		]}
	}}]
	theme := mermaidelementfixup.Theme{text_color_css: '#ddd', font_family: 'Mono'}
	mut pipeline := mermaidelementfixup.process(events, &theme)
	value := pipeline.next() or { panic('missing event result') }
	event := value.event or { panic('missing event') }
	assert event.element.attributes[0].value == '#ddd'
	assert event.element.attributes.len == 3
	assert pipeline.next() == none
}

fn check_agentprofile() {
	id := agentprofile.ProfileId{value: 'owned'.to_owned()}
	profile := agentprofile.new(id.clone())
	assert profile.id().value == id.value
}

struct ActionRegistry {
mut:
	names []string
}

fn (mut registry ActionRegistry) register_action(name string, _ vimsubstitute.ActionHandler) {
	registry.names << name
}

fn check_vimsubstitute() {
	mut registry := ActionRegistry{}
	vimsubstitute.register(mut registry)
	assert registry.names.len == 2
	assert registry.names[0] != registry.names[1]
}

fn check_predictionqa() {
	text := '{"reasoning":"owned","confidence":5}'.to_owned()
	result := predictionqa.parse_response(&text)
	copy := result.clone()
	assert result.confidence or { 0 } == 5
	assert copy.reasoning or { '' } == 'owned'
	assert text.len > 0
}

fn observe_global(mut specs gpuifacade.GpuSpecs, mut context gpuifacade.GlobalContext[gpuifacade.GpuSpecs]) int {
	assert !context.has_global()
	return specs.device_name.len
}

fn check_gpuifacade() {
	mut context := gpuifacade.GlobalContext[gpuifacade.GpuSpecs]{}
	specs := gpuifacade.GpuSpecs{device_name: 'owned GPU'.to_owned()}
	gpuifacade.set_global[gpuifacade.GpuSpecs, gpuifacade.GlobalContext[gpuifacade.GpuSpecs]](mut context, specs.clone())
	assert context.has_global()
	length := gpuifacade.update_global[gpuifacade.GpuSpecs, int, gpuifacade.GlobalContext[gpuifacade.GpuSpecs]](mut context, observe_global)
	assert length == 9 && context.has_global()
	assert specs.device_name == 'owned GPU'
}

struct DisplayMap {
	text string
}

fn (_ &DisplayMap) max_point() helixduplicate.Point {
	return helixduplicate.Point{row: 1}
}

fn (_ &DisplayMap) to_buffer_point(p helixduplicate.Point) helixduplicate.Point {
	return p
}

fn (_ &DisplayMap) point_to_utf16(p helixduplicate.Point) helixduplicate.Point {
	return p
}

fn (_ &DisplayMap) line_len_utf16(_ int) int {
	return 10
}

fn (_ &DisplayMap) utf16_to_point(p helixduplicate.Point) helixduplicate.Point {
	return p
}

fn (_ &DisplayMap) to_display_point(p helixduplicate.Point, _ helixduplicate.Bias) helixduplicate.Point {
	return p
}

fn (_ &DisplayMap) clip_point(p helixduplicate.Point, _ helixduplicate.Bias) helixduplicate.Point {
	return p
}

fn (_ &DisplayMap) to_offset(p helixduplicate.Point, _ helixduplicate.Bias) int {
	return p.row * 11 + p.column
}

fn check_helixduplicate() {
	snapshot := helixduplicate.new_snapshot(DisplayMap{text: 'owned snapshot'.to_owned()})
	origin := helixduplicate.DisplayRange{start: helixduplicate.Point{column: 1}, end: helixduplicate.Point{column: 2}}
	duplicate := helixduplicate.find_next_valid_duplicate_space(origin, &snapshot, .below) or { panic('missing duplicate') }
	assert duplicate.start.row == 1
	assert snapshot.max_point().row == 1
}

fn check_gitconflictset() {
	set := gitconflictset.new(7, true)
	snapshot := set.snapshot()
	copy := snapshot.clone()
	assert snapshot.buffer_id == copy.buffer_id
	assert snapshot.conflicts.strong_count() == 3
}

fn check_encodingselector() {
	selector := encodingselector.new(arc.new(encodingselector.BufferHandle{id: 1}), 2, 3, 4)
	task := selector.delegate.update_matches(''.to_owned())
	host := encodingselector.FuzzyHost(encodingselector.MissingFuzzyHost{})
	matches := task.run(&host)
	assert matches.len == 38
	assert selector.focus_handle() == 4
}

fn check_editorlspext() {
	sources := [editorlspext.TaskSource{server_name: 'unavailable', buffer_ids: [u64(1)]}]
	assert editorlspext.placeholder_tasks(&sources).len == 0
	selection := editorlspext.EditorSelection{project_available: false}
	assert editorlspext.placeholder_find(&selection, 'missing') == none
}

fn check_remotekernels() {
	sender := remotekernels.RequestSender{channel: remotekernels.handle(7, fn (_ u64) {})}
	other := sender.clone()
	assert sender.channel.get().id == other.channel.get().id
	assert sender.channel.strong_count() == 2
	first := remotekernels.RemoteKernelSpecification{name: 'python', url: 'https://example.invalid', token: 'first'}
	second := remotekernels.RemoteKernelSpecification{name: 'python', url: 'https://example.invalid', token: 'second'}
	assert first.equals(&second)
}

fn frame_callback() {}

fn check_appledisplaylink() {
	mut link := appledisplaylink.new_paused(appledisplaylink.MainThreadMarker{}, appledisplaylink.create_native_placeholder, frame_callback)
	assert link.is_paused()
	link.set_paused(false)
	assert !link.is_paused()
	link.invalidate()
	assert link.is_invalidated()
}

fn check_applekeychain() {
	credentials := applekeychain.Credentials{account: 'alice'.to_owned(), password: [u8(1), 2]}
	copy := credentials.clone()
	assert copy.account == credentials.account
	applekeychain.check_status(.read, 0) or { panic(err) }
	created := applekeychain.create_status(applekeychain.err_sec_duplicate_item) or { panic(err) }
	assert !created
}

fn check_diagnosticstool() {
	tool := diagnosticstool.new(diagnosticstool.ProjectHandle{id: 1})
	assert tool.initial_title(none) == 'Check project diagnostics'
	assert diagnosticstool.kind() == .read
}

fn check_utilmacros() {
	text := '/root/file'.to_owned()
	assert utilmacros.path(&text, .windows) == 'C:\\root\\file'
	assert utilmacros.path(&text, .other) == '/root/file'
	assert text == '/root/file'
	input := utilmacros.FunctionDefinition{name: 'test_case'.to_owned(), body: 'assert true'.to_owned()}
	generated := utilmacros.perf(&[]utilmacros.PerfArgument{}, input.clone(), false) or { panic(err) }
	assert generated.len == 1
	assert input.name == 'test_case'
}

fn main() {
	check_activetoolchain()
	check_lmrequestconversion()
	check_ptyinfo()
	check_runbundling()
	check_gradientexample()
	check_journalcore()
	check_mermaidelementfixup()
	check_agentprofile()
	check_vimsubstitute()
	check_predictionqa()
	check_gpuifacade()
	check_helixduplicate()
	check_gitconflictset()
	check_encodingselector()
	check_editorlspext()
	check_remotekernels()
	check_appledisplaylink()
	check_applekeychain()
	check_diagnosticstool()
	check_utilmacros()
	println('20 ownership translations: combined checks passed')
}
