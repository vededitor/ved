module main

import modules.agent.contextserverhttp
import modules.debugger.debuggeruicore
import modules.editor.editordocumentcolors
import modules.git.filediffview
import modules.git.gitblame
import modules.llm.providers.googleprovider
import modules.telemetry.hangtelemetry
import modules.project.lspdocumentcolors
import modules.project.lspinlayhints
import modules.project.lspservertree
import modules.llm.providers.ollamaclient
import modules.llm.providers.openaicompatible
import tooling.perfrunner
import modules.ui.pickerpreview
import modules.ui.pickerrender
import modules.agent.edit_prediction.predictioncontextretrieval
import modules.agent.edit_prediction.predictionjumps
import modules.agent.storedprompts
import sync.arc
import modules.ui.tabulartable
import modules.ui.uiindentguides

fn check_text_and_prompts() {
	text := 'α\n界'.to_owned()
	assert (predictioncontextretrieval.line_start_offset(&text, 1) or { panic('line') }) == 3
	classification := predictionjumps.new_classification(2, 1, 1, 1, 0, 0)
	assert classification.lines_counts().true_positives == 2
	assert classification.lines_f1 > 0.66 && classification.files_f1 == 1
	quoted := '"a\\040b"'.to_owned()
	assert gitblame.unquote_git_path(&quoted) == 'a b'
	sha := '1234'.to_owned()
	assert (gitblame.parse_oid(&sha) or { panic(err) }).str().starts_with('1234')
	context := storedprompts.new_project_context([]).with_skills([
		storedprompts.SkillSummary{ name: 'smoke'.to_owned(), description: 'catalog'.to_owned(), location: '/skill'.to_owned() },
	])
	skills := context.skills()
	assert skills.len() == 1 && skills.get(0).name == 'smoke'
	assert context.has_skills() && storedprompts.project_context_json(&context).contains('catalog')
}

fn check_providers_and_telemetry() {
	mut perf := perfrunner.blank()
	name := 'smoke'
	perf.failure(&name, none, none, .skipped)
	assert !perf.is_empty() && perf.str().contains('smoke')
	ollama_name := 'qwen:latest'
	model := ollamaclient.new_model(&ollama_name, none, none, none, none, none)
	assert *model.display_name() == 'qwen' && model.max_token_count() == 4096
	mut hangs := hangtelemetry.new_reporter(0)
	event := hangs.take_event(2_000_000_000)
	assert event.report_window_seconds == 2 && event.incidents.len == 0
	compat := openaicompatible.AvailableModel{ reasoning_effort: .medium }
	assert openaicompatible.supported_thinking_effort_levels(&compat).len == 6
	entry := googleprovider.AvailableModel{ name: 'custom', max_tokens: 4096 }
	config := googleprovider.available_model_to_google_model(&entry)
	google_model := googleprovider.language_model(&config)
	assert google_model.provider_name == 'Google AI' && google_model.max_token_count == 4096
	mut sse := contextserverhttp.SseState{}
	assert sse.process_line('data: hello'.to_owned()).kind == .none
	message := sse.process_line(''.to_owned())
	assert message.kind == .message && message.message == 'hello'
	sse.finish_event()
	assert sse.data.len == 0
}

fn check_language_services() {
	color := lspdocumentcolors.DocumentColor{ color: lspdocumentcolors.Rgba{ red: 1, alpha: 1 } }
	other := color.clone()
	assert lspdocumentcolors.same_color(&color, &other)
	assert lspinlayhints.InvalidationStrategy{ kind: .buffer_edited }.should_invalidate()
	assert !lspinlayhints.InvalidationStrategy{ kind: .none }.should_invalidate()
	owner := arc.new(lspservertree.inner_new('example', lspservertree.ProjectPath{}, lspservertree.LspSettings{}, none))
	node := lspservertree.node_from(owner.downgrade())
	assert node.server_id() == none
	assert (node.name() or { panic('name') }) == 'example'
}

fn check_ui() {
	assert debuggeruicore.action_definitions().len == 28
	filter := debuggeruicore.TaskFilter{ kind: .tag, text: 'debug' }
	task := debuggeruicore.TaskSpec{ label: 'check', tags: ['debug'] }
	assert filter.matches(&task) && debuggeruicore.workspace_bindings().actions.len == 6
	mut colors := editordocumentcolors.LspColorData{ render_mode: .border }
	assert !colors.set_colors(1, [])
	assert (colors.render_mode_updated(.inlay) or { panic('transition') }).is_empty()
	indents := [u64(0), 1, 1]
	guides := uiindentguides.compute_indent_guides(&indents, 3, false)
	assert guides.len == 1 && guides[0].offset.y == 4 && guides[0].length == 2
	selection := tabulartable.single_cell(tabulartable.DataCellId{ row: 3, col: 1 })
	assert selection.is_single_cell()
	position := tabulartable.move_position(tabulartable.CellPosition{ row: 1, column: 1 }, .down, .page, 30, 4, 10, 110)
	assert position.row == 9
	element := pickerrender.native_element('combined'.to_owned(), pickerrender.EmptyPayload{})
	view := element.read()
	copied := element.clone()
	assert view.id == 'combined' && copied.read().kind == .native_element
	assert pickerrender.picker_actions().len == 20
	preview_message := pickerpreview.plain_message('preview'.to_owned())
	preview := pickerpreview.message_element(&preview_message)
	assert preview.children.len == 1 && preview.children[0].text == 'preview'
	toolbar := filediffview.new_toolbar()
	assert toolbar.render().empty
	assert filediffview.recalculate_diff_debounce_ms == 250
}

fn main() {
	check_text_and_prompts()
	check_providers_and_telemetry()
	check_language_services()
	check_ui()
	println('top800 after-400 batch 10: all 20 modules passed combined smoke checks')
}
