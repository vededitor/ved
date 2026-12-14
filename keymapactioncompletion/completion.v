// Zed crates/keymap_editor/src/action_completion_provider.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module keymapactioncompletion

pub struct ActionCompletionProvider {
	action_names []string
	humanized_names map[string]string
}
pub fn new(action_names []string, humanized_names map[string]string) ActionCompletionProvider {
	return ActionCompletionProvider{action_names: action_names, humanized_names: humanized_names}
}
pub struct AnchorRange {
pub:
	start u64
	end u64
}
pub struct Candidate {
pub:
	id int
	text string
}
pub struct Match {
pub:
	candidate_id int
}
pub struct Completion {
pub:
	replace_range AnchorRange
	label string
	new_text string
	source string = 'Custom'
	documentation ?string
	icon_path ?string
	icon_color ?u32
	match_start ?int
	snippet_deduplication_key ?string
	insert_text_mode ?string
	confirm ?u64
	group ?string
}
pub struct CompletionResponse {
pub:
	completions []Completion
	dynamic_width bool
	is_incomplete bool
}
// The sibling buffer supplies stable anchors and the fuzzy engine supplies
// ranked matches. The V UI executor must own snapshots until completion.
pub interface CompletionHost {
	reversed_chars_at(position u64) []rune
	to_offset(position u64) int
	anchor_before(offset int) u64
	text_for_range(range AnchorRange) string
	normalize_action_query(query &string) string
	match_strings(candidates &[]Candidate, query &string, smart_case bool, match_word bool, limit int) []Match
}
fn valid_action_char(c rune) bool {
	return (c >= `a` && c <= `z`) || (c >= `A` && c <= `Z`) || (c >= `0` && c <= `9`) || c == `_` || c == `:`
}
fn (provider &ActionCompletionProvider) humanized(name &string) string {
	if display := provider.humanized_names[*name] { return display.clone() }
	return name.clone()
}
pub fn (provider &ActionCompletionProvider) completions(position u64, host &CompletionHost) ![]CompletionResponse {
	mut count_back := 0
	for c in host.reversed_chars_at(position) {
		if !valid_action_char(c) { break }
		count_back++
	}
	offset := host.to_offset(position)
	start := host.anchor_before(if offset > count_back { offset - count_back } else { 0 })
	replace_range := AnchorRange{start: start, end: position}
	query := host.text_for_range(replace_range)
	normalized := host.normalize_action_query(&query)
	mut candidates := []Candidate{cap: provider.action_names.len}
	for i in 0 .. provider.action_names.len {
		candidates << Candidate{id: i, text: provider.humanized(&provider.action_names[i])}
	}
	matches := host.match_strings(&candidates, &normalized, true, true, provider.action_names.len)
	mut completions := []Completion{}
	for i in 0 .. matches.len {
		if i >= 50 { break }
		index := matches[i].candidate_id
		if index < 0 || index >= provider.action_names.len { return error('invalid candidate ID') }
		name := &provider.action_names[index]
		completions << Completion{replace_range: replace_range, label: provider.humanized(name), new_text: name.clone()}
	}
	return [CompletionResponse{completions: completions, dynamic_width: true, is_incomplete: false}]
}
pub fn (provider &ActionCompletionProvider) is_completion_trigger(text &string) bool {
	if text.len == 0 { return false }
	return valid_action_char(rune((*text)[text.len - 1]))
}
