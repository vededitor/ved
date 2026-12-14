// Public API and ownership demonstration for the 20 translated batch17 source files.
module main

import modules.collaboration.callcore
import modules.editor.editorclipboard
import modules.extensions.extensionheadless
import modules.language.extensionlspadapter
import modules.gpui.gpuiinputexample
import modules.vim.helixboundary
import modules.language.languagegrammar
import modules.llm.providers.llamacppclient
import modules.project.lspextcommand
import modules.telemetry.miniprofilerui
import modules.llm.providers.openrouterclient
import modules.gpui.pathwinding
import modules.agent.edit_prediction.predictionrunner
import tooling.releasetasks
import modules.remote.remoteconnectionapi
import modules.terminal.replkernels
import modules.runtime.schedulerexecutor
import sync.arc
import modules.language.syntaxtreeview
import modules.ui.uikeybinding
import modules.platform.web.webimemirror

// #462: crates/gpui/src/path_winding.rs
fn pathwinding_consume(value pathwinding.PathTiles) { assert value.tiles().len == 0 }
fn demonstrate_pathwinding() {
	input := []pathwinding.PathCurve{}
	owner := pathwinding.bin(&input,false,1)
	assert owner.tiles().len == 0
	assert owner.curves().len == 0
	assert input.len == 0
	pathwinding_consume(owner)
}

// #464: crates/scheduler/src/executor.rs
fn demonstrate_schedulerexecutor() {
	task := schedulerexecutor.ready('move-only task'.clone())
	assert task.is_ready()
	assert task.fmt() == 'Task::Ready'
	task.detach()
}

// #466: crates/open_router/src/open_router.rs
fn openrouterclient_inspect(request &openrouterclient.Request) int { return request.messages.len }
fn demonstrate_openrouterclient() {
	request := openrouterclient.Request{ model: 'owned'.clone() }
	assert openrouterclient_inspect(&request) == 0
	assert request.model == 'owned'
	model := openrouterclient.default_model()
	assert *model.id() == 'openrouter/auto'
}

// #468: crates/ui/src/components/keybinding.rs
fn demonstrate_uikeybinding() {
 binding:=uikeybinding.from_keystrokes([uikeybinding.Keystroke{key:'x'}],false)
 clone:=binding.clone()
 window:=uikeybinding.BindingWindow{}
 assert binding.keyboard_shortcut_text(&window) or {''} == 'X'
 assert clone.keyboard_shortcut_text(&window) or {''} == 'X'
}

// #469: crates/gpui/examples/input.rs
fn demonstrate_gpuiinputexample() {
 mut input:=gpuiinputexample.new_text_input('a😀b','',1)
 mut host:=gpuiinputexample.InputHost{}
 input.move_to(1,mut host)
 input.delete(mut host)
 assert input.content=='ab'
 assert input.text_length_utf16()==2
}

// #470: crates/repl/src/kernels/mod.rs
fn demonstrate_replkernels() {
	spec := replkernels.PythonEnvKernelSpecification{name: 'A', path: '/python', environment_kind: 'uv'}
	assert spec.is_uv()
	assert spec.as_local_spec().path == '/python'
	assert spec.is_uv()
}

// #472: crates/vim/src/helix/boundary.rs
fn demonstrate_helixboundary() {
	s := helixboundary.snapshot('one two'.to_owned())
	word := helixboundary.BoundaryObject{kind:.word}
	assert word.next_start(&s,1,false) or { panic('boundary') } == 4
	assert *s.contents() == 'one two'
}

// #474: crates/llama_cpp/src/llama_cpp.rs
fn llamacppclient_inspect(request &llamacppclient.ChatCompletionRequest) int { return request.messages.len }
fn demonstrate_llamacppclient() {
	request := llamacppclient.ChatCompletionRequest{ model: 'owned'.clone() }
	assert llamacppclient_inspect(&request) == 0 && request.model == 'owned'
	progress := llamacppclient.LoadProgress{ current: 'text_model', value: 0.5 }
	assert progress.progress_label() == 'Loading weights 50%'
}

// #475: crates/remote_connection/src/remote_connection.rs
fn demonstrate_remoteconnectionapi() {
	options := remoteconnectionapi.RemoteConnectionOptions{ connection_string: 'Ubuntu'.clone(), kind: .wsl }
	assert remoteconnectionapi.connection_info(&options).is_wsl
	assert options.connection_string == 'Ubuntu'
	mut tx, rx := remoteconnectionapi.cancellation_channel()
	assert !rx.is_cancelled()
	tx.send()
	assert rx.is_cancelled()
}

// #476: crates/extension_host/src/headless_host.rs
fn extensionheadless_inspect(value &extensionheadless.ExtensionVersion) int { return value.id.len }
fn demonstrate_extensionheadless() {
	version := extensionheadless.ExtensionVersion{ id: 'a'.clone(), version: '1'.clone() }
	assert extensionheadless_inspect(&version) == 1 && version.id == 'a'
	registration := extensionheadless.language_registration_from_config(extensionheadless.LanguageConfig{ name: 'V' })
	assert registration.load().config.name == 'V'
}

// #479: crates/language_core/src/grammar.rs
fn demonstrate_languagegrammar() {
 source := 'highlights'
 name := 'variable'
 compiler := languagegrammar.new_compiler(languagegrammar.CompilerContext{fixtures: {'highlights': languagegrammar.QueryDefinition{capture_names: ['variable']}}}, languagegrammar.fixture_query_compiler)
 native := languagegrammar.placeholder_language(42)
 second_owner := native.clone()
 assert native.id() == second_owner.id()
 grammar := languagegrammar.new(languagegrammar.from_language(second_owner), compiler)
 identity := grammar.id()
 configured := grammar.with_highlights_query(&source) or { panic(err) }
 assert configured.id() == identity
 configured.set_highlight_map(languagegrammar.HighlightMap{identity: 17, entries: {u32(0): u32(8)}})
 assert configured.highlight_id_for_name(&name) == ?u32(8)
 snapshot := configured.highlight_map()
 assert configured.highlight_map_matches(&snapshot)
 assert native.id() == 42
}

// #480: crates/edit_prediction_cli/src/predict.rs
fn predictionrunner_inspect(value &predictionrunner.Prompt) int { return value.input.len }
fn demonstrate_predictionrunner() {
	value := predictionrunner.Prompt{input: 'owned'.to_owned()}
	assert predictionrunner_inspect(&value) == 5
	assert value.clone().input == value.input
}

// #481: crates/editor/src/clipboard.rs
fn editorclipboard_consume(editor editorclipboard.Editor) int {return editor.contents().len}
fn demonstrate_editorclipboard() {
	mut editor:=editorclipboard.new_editor('owned'.to_owned(),[editorclipboard.Selection{start:0,end:5}])
	assert *editor.contents()=='owned'
	text:='retained'
	editor.do_paste(&text,none,true,&editorclipboard.Services{})
	assert *editor.contents()=='retained'
	assert text=='retained'
	assert editorclipboard_consume(editor)==8
}

// #482: crates/miniprofiler_ui/src/miniprofiler_ui.rs
fn demonstrate_miniprofilerui() {
 mut window:=miniprofilerui.new(miniprofilerui.nanos(0),true)
 snapshot:=window.display_timings.clone()
 window.rebuild_display_timings(miniprofilerui.nanos(5))
 assert snapshot.get().values.len==0
 assert window.now_nanos(miniprofilerui.nanos(5))==miniprofilerui.nanos(5)
}

// #483: crates/call/src/call_impl/mod.rs
fn demonstrate_callcore() {
	call := callcore.init(arc.new(callcore.Client{services: callcore.Services{}}))
	assert !call.is_in_room()
	assert call.room_id() == none
	first := call.client()
	second := call.client()
	assert arc.ptr_eq(&first, &second)
}

// #484: crates/language_extension/src/extension_lsp_adapter.rs
fn extensionlspadapter_inspect(value &extensionlspadapter.LspCompletion) int { return value.label.len }
fn demonstrate_extensionlspadapter() {
	completion := extensionlspadapter.LspCompletion{ label: 'keep'.clone() }
	assert extensionlspadapter_inspect(&completion) == 4 && completion.label == 'keep'
	assert extensionlspadapter.lsp_completion_item_kind_to_extension(3).kind == .function_
}

// #490: crates/project/src/lsp_store/lsp_ext_command.rs
fn lspextcommand_take(command lspextcommand.Command) {assert command.check_capabilities()}
fn demonstrate_lspextcommand() {
	command := lspextcommand.Command{kind:.expand_macro,server_id:2}
	assert command.display_name()=='Expand macro'
	assert command.language_server_to_query()==2
	lspextcommand_take(command)
}

// #491: crates/gpui_web/src/ime_mirror.rs
fn demonstrate_webimemirror() {
 mut mirror:=webimemirror.new(false)
 doc:=webimemirror.Document{text:'hello',selection:webimemirror.Range{start:5,end:5}}
 task:=mirror.schedule_sync() or {panic('task')}
 mirror.run_scheduled(task,&doc)
 assert mirror.value()=='hello'
 assert mirror.is_focused()
}

// #494: tooling/xtask/src/tasks/workflows/release.rs
fn demonstrate_releasetasks() {
	source := releasetasks.MessageSource{value: 'owned'.to_owned()}
	assert source.message() == 'owned'
	context := releasetasks.ComplianceContext{kind: .scheduled, scheduled_tag: 'v1'}
	assert context.tag_source() or { panic('missing tag') } == 'v1'
	assert context.tag_source() or { panic('missing tag') } == 'v1'
}

// #497: crates/language_tools/src/syntax_tree_view.rs
fn demonstrate_syntaxtreeview() {
 workspace:=syntaxtreeview.new_workspace()
 view:=syntaxtreeview.new(&workspace,100,none)
 clone:=view.clone()
 assert view.focus_handle()==100 && clone.focus_handle()==100
 assert view.tab_content_text()=='Syntax Tree'
}

fn main() {
	demonstrate_pathwinding()
	demonstrate_schedulerexecutor()
	demonstrate_openrouterclient()
	demonstrate_uikeybinding()
	demonstrate_gpuiinputexample()
	demonstrate_replkernels()
	demonstrate_helixboundary()
	demonstrate_llamacppclient()
	demonstrate_remoteconnectionapi()
	demonstrate_extensionheadless()
	demonstrate_languagegrammar()
	demonstrate_predictionrunner()
	demonstrate_editorclipboard()
	demonstrate_miniprofilerui()
	demonstrate_callcore()
	demonstrate_extensionlspadapter()
	demonstrate_lspextcommand()
	demonstrate_webimemirror()
	demonstrate_releasetasks()
	demonstrate_syntaxtreeview()
	println('Validated 20 translated source modules with V ownership.')
}
