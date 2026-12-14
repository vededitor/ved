// SPDX-License-Identifier: GPL-3.0-or-later
// Combined ownership exercise for all twenty translated sources.
module main

import modules.settings.audiotestwindow
import modules.debugger.debuggerpersistence
import modules.telemetry.diagnosticrenderer
import tooling.displaymapbench
import modules.search.fuzzypaths
import tooling.gpuiregistry
import modules.gpui.headlessappcontext
import modules.gpui.imagegalleryexample
import modules.llm.providers.lmprovidersettings
import modules.platform.macos.macscreencapture
import tooling.markdownrendererbench
import modules.ui.mermaidcore
import modules.agent.edit_prediction.predictionfim
import modules.project.rustanalyzercommands
import modules.settings.settingsfile
import sync.arc
import modules.ui.tablecolumnfilter
import modules.foundation.utilshellenv
import modules.vim.vimdigraphinput
import modules.vim.whichkey
import modules.workspace.workspacesettings

fn exercise_gpuiregistry() {
	name := 'gpui'.to_owned()
	config := gpuiregistry.expected_workflow(&name)
	assert config.crate_name == name
	assert config.workflow_filename == 'publish_gpui.yml'
	assert gpuiregistry.owner_matches(&gpuiregistry.OwnerLogin{kind: .github_team,
		organization: 'zed-industries', team: 'crates-io'}, &gpuiregistry.Owner{is_team: true,
		login: 'github:zed-industries:crates-io'})
}

fn exercise_whichkey() {
	assert whichkey.filtered_keystrokes().len == 19
	binding := whichkey.PendingBinding{action_name: arc.new('Open'.to_owned())}
	peer := binding.action_name.clone()
	assert binding.action_name.strong_count() == 2
	assert *peer.get() == 'Open'
}

fn exercise_debuggerpersistence() {
	layout := debuggerpersistence.SerializedLayout{dock_axis: .vertical,
		panes: debuggerpersistence.SerializedPaneLayout{pane: debuggerpersistence.SerializedPane{
			children: [.console, .variables], active_item: .variables}}}
	encoded := debuggerpersistence.encode_layout(&layout)
	decoded := debuggerpersistence.decode_layout(&encoded) or { panic(err) }
	assert decoded.panes.pane.children == [.console, .variables]
	assert decoded.dock_axis == .vertical
}

fn exercise_diagnosticrenderer() {
	diagnostic := diagnosticrenderer.Diagnostic{message: 'expected *value*'.to_owned(), source: 'checker'}
	message := diagnosticrenderer.markdown(&diagnostic)
	assert message == 'expected \\*value\\*'
	assert diagnosticrenderer.append_source_and_code(message, &diagnostic) == 'expected \\*value\\* (checker)'
}

fn exercise_tablecolumnfilter() {
	rows := [tablecolumnfilter.TableRow{cells: [tablecolumnfilter.CellValue{text: 'a'}]},
		tablecolumnfilter.TableRow{cells: [tablecolumnfilter.CellValue{text: 'b'}]}]
	mut engine := tablecolumnfilter.new_engine(rows, 1)
	assert engine.toggle_filter(0, tablecolumnfilter.CellValue{text: 'a'}) or { panic(err) }
	assert tablecolumnfilter.retain_rows(&engine.contents.get().rows, &engine.filter_stack, none) == [0]
	entries := engine.get_filters_for_column(0) or { panic(err) }
	assert entries.get().entries.len == 2
}

fn exercise_utilshellenv() {
	output := 'startup noise {"EDITOR":"ved"} shutdown noise'.to_owned()
	environment := utilshellenv.parse_env_map_from_noisy_output(&output) or { panic(err) }
	assert environment['EDITOR'] == 'ved'
	assert output.starts_with('startup')
	fd, redirection := utilshellenv.capture_output_redirection(.pwsh)
	assert fd == 0 && redirection == '> /dev/fd/0'
}

fn exercise_predictionfim() {
	model := 'qwen2.5-coder:3b'.to_owned()
	format := predictionfim.infer_prompt_format(&model) or { panic('missing format') }
	prefix := 'fn main() {'.to_owned()
	suffix := '}'.to_owned()
	prompt := predictionfim.format_fim_prompt(format, &prefix, &suffix)
	assert prompt.contains('<|fim_middle|>')
	response := 'println(42)<|endoftext|>'.to_owned()
	assert predictionfim.clean_fim_completion(&response) == 'println(42)'
	assert predictionfim.fim_stop_tokens(format).len <= 4
	assert model == 'qwen2.5-coder:3b'
}

fn exercise_vimdigraphinput() {
	settings := vimdigraphinput.Digraphs{}
	text := vimdigraphinput.lookup_digraph(`:`, `o`, &settings)
	assert *text.get() == 'ö'
	again := vimdigraphinput.lookup_digraph(`o`, `:`, &settings)
	assert arc.ptr_eq(&text, &again)
}

fn exercise_lmprovidersettings() {
	resolver := lmprovidersettings.ProviderHeaderResolver{}
	provider := 'OpenAI'.to_owned()
	headers := lmprovidersettings.custom_headers_from(&provider, {'X-Trace': 'test'}, &lmprovidersettings.empty_reserved, &resolver)
	assert headers.values['x-trace'] == 'test'
	assert provider == 'OpenAI'
	assert lmprovidersettings.preserved_keys == ['version']
}

fn exercise_workspacesettings() {
	app := workspacesettings.Ui2App{settings: workspacesettings.WorkspaceSettings{accessible_mode: true, window_title_format: 'project'.to_owned()}}
	assert app.accessible_mode()
	assert workspacesettings.closing_last_window_quits_app_on_platform(&app, false)
	assert !workspacesettings.closing_last_window_quits_app_on_platform(&app, true)
	assert app.settings.window_title_format == 'project'
}

fn root_consume_subscription(_ rustanalyzercommands.NotificationSubscription) {}

fn exercise_rustanalyzercommands() {
	project := arc.new(rustanalyzercommands.Project{id: 1})
	server := rustanalyzercommands.Server{id: 2, name: 'rust-analyzer'.to_owned()}
	subscription := rustanalyzercommands.register_notifications(project.downgrade(), &server)
	root_consume_subscription(subscription)
	assert project.strong_count() == 1 && server.name == 'rust-analyzer'
	assert rustanalyzercommands.server_status_method == 'experimental/serverStatus'
}

fn root_render_mermaid(source &string, theme &mermaidcore.MermaidTheme) !string {
	assert source.len > 0 && theme.font_family == 'UI2'
	return '<svg>raw</svg>'.to_owned()
}
fn root_postprocess_mermaid(svg &string, _ &mermaidcore.MermaidTheme) !string {
	assert *svg == '<svg>raw</svg>'
	return '<svg>themed</svg>'.to_owned()
}
fn exercise_mermaidcore() {
	source := 'graph TD; A-->B'.to_owned()
	theme := mermaidcore.MermaidTheme{font_family: 'UI2'.to_owned()}
	renderer := mermaidcore.Ui2SvgRenderer{render_mermaid: root_render_mermaid, postprocess: root_postprocess_mermaid}
	assert mermaidcore.render_to_svg(&source, &theme, &renderer) or { panic(err) } == '<svg>themed</svg>'
	assert mermaidcore.css_color(mermaidcore.Hsla{h: 0, s: 1, l: 0.5, a: 0.5}) == '#ff000080'
	assert source.len > 0 && theme.font_family == 'UI2'
}

fn exercise_fuzzypaths() {
	query := 'main'.to_owned()
	candidates := [fuzzypaths.candidate('src/main.rs'.to_owned(), false), fuzzypaths.candidate('src/lib.rs'.to_owned(), false)]
	results := fuzzypaths.match_fixed_path_set(candidates, 3, none, &query, false, 1, .unix)
	assert results.len == 1 && *results[0].path.get() == 'src/main.rs'
	assert results[0].positions == [4, 5, 6, 7]
}

fn exercise_displaymapbench() {
	input := displaymapbench.highlight_input(2)
	assert input.ranges.len == 8
	first := input.ranges[0]
	assert input.text[first.start..first.end] == 'alpha_highlight'
	corpora := displaymapbench.corpora()
	assert corpora.len == 4 && corpora[3].line.contains('\u2060')
}

struct RootSettingsHost {
mut:
	text string
	messages []string
	polls int
}
fn (mut _ RootSettingsHost) new_channel() (settingsfile.SettingsSender, settingsfile.SettingsReceiver) {
	return settingsfile.SettingsSender{id: 1}, settingsfile.SettingsReceiver{id: 1}
}
fn (mut _ RootSettingsHost) canonicalize(_ &settingsfile.FsIdentity, path &string) !string { return path.clone() }
fn (mut host RootSettingsHost) load(_ &settingsfile.FsIdentity, _ &string) !string { return host.text.clone() }
fn (mut _ RootSettingsHost) metadata_exists(_ &settingsfile.FsIdentity, _ &string) !bool { return true }
fn (mut _ RootSettingsHost) watch(_ &settingsfile.FsIdentity, _ &string, latency int) settingsfile.WatchStream {
	assert latency == 100
	return settingsfile.WatchStream{id: 2}
}
fn (mut host RootSettingsHost) next_events(_ u64) settingsfile.EventPoll {
	host.polls++
	return settingsfile.EventPoll{kind: if host.polls == 1 { .batch } else { .end }}
}
fn (mut host RootSettingsHost) send(_ u64, contents string) ! { host.messages << contents }
fn (mut _ RootSettingsHost) detach(_ settingsfile.WatchTask) {}
fn (mut _ RootSettingsHost) update_global_settings(_ arc.Arc[settingsfile.FsIdentity], _ settingsfile.SettingsUpdate) {}
fn (mut _ RootSettingsHost) update_global_settings_with_completion(_ arc.Arc[settingsfile.FsIdentity], _ settingsfile.SettingsUpdate) settingsfile.CompletionReceiver {
	return settingsfile.CompletionReceiver{id: 3}
}
fn exercise_settingsfile() {
	fs := arc.new(settingsfile.FsIdentity{id: 1})
	mut host := RootSettingsHost{text: 'A'.to_owned()}
	receiver, mut task := settingsfile.watch_config_file(fs.clone(), 'settings.json'.to_owned(), mut host)
	assert receiver.id == 1 && task.poll(mut host)
	host.text = 'B'.to_owned()
	assert task.poll(mut host)
	assert !task.poll(mut host)
	assert host.messages == ['A', 'B']
}

fn exercise_markdownrendererbench() {
 registry := markdownrendererbench.markdown_language_registry()
 document := markdownrendererbench.build_markdown('# UI2 benchmark'.to_owned(), registry)
 view := markdownrendererbench.MarkdownBenchView{markdown:arc.new(document)}
 first := view.render()
 second := view.render()
 assert first.document.get().source == '# UI2 benchmark'
 assert second.document.get().render_metadata_blocks
 assert markdownrendererbench.markdown_sizes(true).last() == 1000000
}

fn exercise_audiotestwindow() {
 settings := audiotestwindow.AudioSettings{input:audiotestwindow.DeviceId{present:true,value:'Microphone'}}
 mut window := audiotestwindow.new(&settings,true,7)
 view := window.render(true)
 assert view.children.len == 1
 assert window.focus_handle() == 7 && !window.is_testing()
 window.close()
}

fn exercise_imagegalleryexample() {
 gallery := imagegalleryexample.new_gallery()
 view := gallery.render()
 assert view.children[3].cache_capacity == 30
 mut cache := imagegalleryexample.new_cache(2,imagegalleryexample.MissingImageHost{})
 resource := 'placeholder'.to_owned()
 result := cache.load(&resource,1)
 assert result.state == .failed
 assert resource == 'placeholder'
 cache.release()
}

fn exercise_macscreencapture() {
 source := macscreencapture.MacScreenCaptureSource{
  display:arc.new(macscreencapture.NativeDisplay{id:1,width:1920,height:1080})
  meta:macscreencapture.ScreenMeta{label:'Primary',is_main:true}
 }
 retained := source.clone()
 label := retained.metadata().label or { panic('missing screen label') }
 assert label == 'Primary'
 assert source.metadata().width == 1920
}

fn ui_read_entity(handle &headlessappcontext.Entity[int]) u64 { return handle.id.id }

fn exercise_headlessappcontext() {
 handle := headlessappcontext.Entity[int]{id:headlessappcontext.EntityId{id:9}}
 assert ui_read_entity(&handle) == 9
 assert ui_read_entity(&handle) == 9
 task := headlessappcontext.Task[int]{wait_fn:fn () int {return 42}}
 result := task.wait()
 assert result == 42
}

fn main() {
	exercise_gpuiregistry()
	exercise_whichkey()
	exercise_debuggerpersistence()
	exercise_diagnosticrenderer()
	exercise_tablecolumnfilter()
	exercise_utilshellenv()
	exercise_predictionfim()
	exercise_vimdigraphinput()
	exercise_lmprovidersettings()
	exercise_markdownrendererbench()
	exercise_audiotestwindow()
	exercise_imagegalleryexample()
	exercise_rustanalyzercommands()
	exercise_workspacesettings()
	exercise_macscreencapture()
	exercise_mermaidcore()
	exercise_fuzzypaths()
	exercise_headlessappcontext()
	exercise_displaymapbench()
	exercise_settingsfile()
	println('All 20 translated modules passed the combined ownership example.')
}
