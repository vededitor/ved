module main

import modules.collaboration.dbrooms
import modules.debugger.debuggerbreakpointlist
import modules.git.gituiinit
import modules.gpui.gpuistylemacros
import modules.project.lsplogstore
import modules.language.lsplogview
import modules.agent.mentionset
import modules.agent.edit_prediction.ratepredictionmodal
import modules.settings.themecontent
import modules.ui.uidatatable
import modules.platform.web.webevents

// This executable links every production declaration from all ten ports.
// It exercises local algorithms; native GUI, DOM and database adapters are
// intentionally left to their typed integration contracts.
fn main() {
	methods := gpuistylemacros.border_style_methods('') or { panic(err) }
	mut style := gpuistylemacros.Style{}
	mut applied := false
	for method in methods {
		if method.name == 'border_x_4' {
			method.apply(mut style, gpuistylemacros.SetterValue{}) or { panic(err) }
			applied = true
		}
	}
	assert applied && style.lengths['border_widths.left'].value == 4
	assert style.lengths['border_widths.right'].value == 4

	mut columns := uidatatable.new_resizable_columns(2,
		[uidatatable.pixels(100), uidatatable.rems(4)],
		[uidatatable.ResizeBehavior{resizable: true}, uidatatable.ResizeBehavior{resizable: true, min_rems: 2}])
	columns.drag_to(1, 110, 16)
	assert columns.pinned_width(2, 16) == 132

	mut click := webevents.ClickState{}
	assert click.register_click(webevents.Point{x: 10, y: 20}, 500) == 1
	assert click.register_click(webevents.Point{x: 11, y: 20}, 600) == 2
	event := webevents.DomEvent{key: 'ArrowLeft'}
	assert webevents.dom_key_to_gpui_key(&event) == 'left'

	logs := []lsplogstore.LogMessage{}
	assert lsplogview.log_contents(&logs, .info) == ''

	mut app := gituiinit.App{}
	gituiinit.init(mut app)
	assert app.registrations.len == 7
	adapter := 'lldb'
	assert debuggerbreakpointlist.kvp_key(&adapter) == 'debug_adapter_`lldb`_persistence'

	text := 'aéz'
	assert ratepredictionmodal.floor_char_boundary(&text, 2) == 1
	assert ratepredictionmodal.ceil_char_boundary(&text, 2) == 3
	assert ratepredictionmodal.ceil_char_boundary(&text, 20) == text.len

	theme := themecontent.default_theme_selection()
	assert theme.kind == .dynamic && theme.mode == .system
	assert themecontent.font_size(14.125).str() == '14.12'
	assert themecontent.font_size(14.125).to_json() == '14.13'

	participant := dbrooms.ParticipantRow{answering_connection_id: 7, answering_connection_server_id: 3}
	connection := participant.answering_connection() or { panic('missing connection') }
	assert connection.id == 7 && connection.owner_id == 3

	task := mentionset.ready_mention(mentionset.text_mention('linked mention'.to_owned(), []))
	shared_task := task.clone()
	assert task.strong_count() == 2
	result := shared_task.peek()
	assert !result.pending && result.value.len == 1
	assert result.value[0].content == 'linked mention'
	println('top400 batch 10: all ten modules linked; local smoke checks passed')
}
