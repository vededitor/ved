module editorsignaturehelp
import sync.arc

fn test_bracket_transitions_and_hidden_reason() {
 mut editor := new_editor('foo(a, b)'.to_owned(), [BracketPair{Range{3, 4}, Range{8, 9}}])
 editor.selection_head = 4
 assert editor.should_open_signature_help_automatically(2)
 editor.signature_help_state.hidden_by = .escape
 assert !editor.should_open_signature_help_automatically(5)
 reason := editor.signature_help_state.hidden_by or { panic('no reason') }
 assert reason == .escape
 editor.signature_help_state.hidden_by = .selection
 assert editor.should_open_signature_help_automatically(5)
 editor.selection_empty = false
 editor.selection_tail = 8
 assert !editor.should_open_signature_help_automatically(5)
 mut quote := new_editor('"hi"'.to_owned(), [BracketPair{Range{0, 1}, Range{3, 4}}])
 quote.selection_head = 2
 assert !quote.should_open_signature_help_automatically(0)
}
fn test_task_cancellation_delay_and_render() {
 mut editor := new_editor('call()'.to_owned(), [])
 editor.show_signature_help_auto()
 old := editor.signature_help_state.task_status() or { panic('no task') }
 editor.show_signature_help()
 assert old.get().cancelled.load()
 assert !editor.complete_signature_help(1, [], false)
 signatures := [new_signature('call(a)'.to_owned()), new_signature('call(a, b)'.to_owned())]
 assert editor.complete_signature_help(2, [ServerHelp{signatures: signatures, active_signature: 99}], false)
 assert editor.signature_help_state.has_multiple_signatures()
 view := editor.signature_help_state.popover_value.render(Size{200, 80})
 assert view.label == 'call(a, b)' && view.page == '2/2'
 assert view.stop_left_mouse_down && view.stop_mouse_move && view.controls
 assert editor.hide_signature_help(.escape)
 assert !editor.hide_signature_help(.auto_close)
 editor.show_signature_help_auto()
 assert !editor.complete_signature_help(3, [], false)
 editor.clock_ms = 300
 assert editor.complete_signature_help(3, [], false)
 assert !editor.signature_help_state.is_shown()
}
struct SelectSignature {
mut:
 calls int
}
fn (mut update SelectSignature) apply(mut popover SignatureHelpPopover) {
 popover.current_signature = 3
 update.calls++
}
fn test_highlight_merge_and_scoped_popover_mutation() {
 first := [Highlight{Range{1, 4}, HighlightStyle{underline: true}}]
 second := [Highlight{Range{0, 6}, HighlightStyle{color: u32(123)}}]
 merged := combine_highlights(&first, &second)
 assert merged.len == 3
 assert merged[1].style.underline && (merged[1].style.color or { 0 }) == u32(123)
 mut state := SignatureHelpState{}
 mut update := SelectSignature{}
 assert !state.popover_mut(mut update)
 assert update.calls == 0
 state.set_popover(SignatureHelpPopover{})
 assert state.popover_mut(mut update)
 assert state.popover_value.current_signature == 3 && update.calls == 1
 state.hide(.escape)
 assert !state.popover_mut(mut update)
 assert update.calls == 1
}

fn test_markdown_url_callback_uses_weak_workspace() {
 owner := arc.new(EditorEntity{workspace: u64(7)})
 context := RenderContext{editor: owner.downgrade()}
 popover := SignatureHelpPopover{}
 rendered := popover.render_with_context(Size{100, 100}, &context)
 request := rendered.on_url_click('https://example.com'.to_owned())
 assert (request.workspace or { 0 }) == 7
 assert request.link == 'https://example.com'
}

fn released_task_weak() arc.Weak[TaskStatus] {
 mut editor := new_editor('call()'.to_owned(), [])
 editor.show_signature_help()
 status := editor.signature_help_state.task_status() or { panic('missing status') }
 return status.downgrade()
}
fn test_task_drop_releases_status_owner() {
 weak := released_task_weak()
 assert weak.upgrade() == none
}
