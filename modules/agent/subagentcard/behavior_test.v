// vtest vflags: -ownership
module subagentcard

import sync.arc

fn test_reported_state_requires_explicit_success_and_trims_error() {
	assert from_reported_state(none).status == .unknown
	assert from_reported_state(ReportedState{kind:.requires_action}).status == .running
	assert from_reported_state(ReportedState{kind:.idle}).status == .idle
	assert from_reported_state(ReportedState{kind:.idle,stop_reason:.end_turn}).status == .completed
	assert from_reported_state(ReportedState{kind:.idle,stop_reason:.cancelled}).status == .canceled
	failed := from_reported_state(ReportedState{kind:.idle,stop_reason:.error,error_message:'  reason\n'})
	assert failed.status == .failed && failed.error? == 'reason'
	assert from_reported_state(ReportedState{kind:.idle,stop_reason:.error,error_message:'  '}).error == none
	assert from_reported_state(ReportedState{kind:.idle,stop_reason:.max_tokens}).status == .failed
}
fn test_tool_status_cancellation_and_error_precedence() {
	for status in [ToolCallStatus.pending,.in_progress,.paused,.waiting_for_confirmation] {
		assert status_from_tool_call(&ToolCall{status:status,content:['User canceled']}) == .running
	}
	assert status_from_tool_call(&ToolCall{status:.failed,content:['User canceled']}) == .canceled
	assert tool_call_error(&ToolCall{status:.failed,content:['','User canceled','real error']})? == 'real error'
	assert tool_call_error(&ToolCall{status:.rejected,content:['real error']}) == none
}
fn test_title_and_entry_preview_policy() {
	card := SubagentCardState{label:'Parent',label_wins:true,status:.completed,entries:SubagentEntries{2,8}}
	assert card.title('Child') == 'Parent'
	assert card.fullscreen_entry()? == 2
	assert card.preview_range(7,3) == EntryRange{4,7}
	assert card.preview_range(4,99) == EntryRange{2,4}
	running := SubagentCardState{status:.running}
	assert running.fullscreen_entry() == none
	assert running.title(none) == 'Spawning Agent…'
	assert SubagentCardState{status:.failed}.title(none) == 'Subagent Failed'
}
fn test_retry_last_outcome_and_next_user_boundary() {
	call := ToolCall{status:.completed,entries:SubagentEntries{0,1}}
	transcript := Thread{has_association:true,can_cancel:true,foreground_active:true,
		foreground_state:ReportedState{kind:.running},entries:[Entry{kind:.other},Entry{kind:.other},Entry{kind:.other}],
		outcomes:[Outcome{2,ReportedState{kind:.idle,stop_reason:.error}},Outcome{3,ReportedState{kind:.idle,stop_reason:.end_turn}}]}
	card := for_subagent_tool_call(&call,&transcript)
	assert card.status == .running && card.can_stop
	assert card.entries?.end? == 2
	stopped := Thread{has_association:true,entries:[Entry{},Entry{},Entry{},Entry{kind:.user_message}],outcomes:transcript.outcomes.clone()}
	assert for_subagent_tool_call(&call,&stopped).status == .completed
}
fn test_earlier_acp_message_uses_first_outcome_and_parent_label() {
	transcript := Thread{label:'parent label',has_association:true,can_cancel:true,foreground_state:ReportedState{kind:.running},
		outcomes:[Outcome{2,ReportedState{kind:.idle,stop_reason:.end_turn}},Outcome{4,ReportedState{kind:.idle,stop_reason:.error}}]}
	prior := from_acp_subagent(&transcript,SubagentEntries{0,1})
	assert prior.status == .completed && !prior.can_stop
	assert prior.title('own title') == 'parent label'
	assert from_acp_subagent(&transcript,none).status == .running
}
fn child_lookup(recipient &string) ?arc.Arc[Thread] {
	if *recipient != 'child' { return none }
	return arc.new(Thread{session_id:'child',linked_messages:{'m':0},entries:[Entry{kind:.session_message},Entry{},Entry{kind:.session_message,message:SessionMessage{sender:'parent',recipient:'child'}}]})
}
fn test_linked_card_bounds_and_unkeyed_exclusion() {
	parent := Thread{session_id:'parent'}
	message := SessionMessage{id:'m',sender:'parent',recipient:'child'}
	card := acp_subagent_card(&parent,0,&message,child_lookup)?
	assert card.id.str() == 'session-message-m'
	assert card.entries?.start == 0 && card.entries?.end? == 1
	assert acp_subagent_card(&parent,0,&SessionMessage{sender:'parent',recipient:'child'},child_lookup) == none
}
