// Zed crates/onboarding/src/multibuffer_hint.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module multibufferhint

import ui
pub const number_of_hints = 10
pub const shown_count_key = 'MULTIBUFFER_HINT_SHOWN_COUNT'
pub enum ToolbarLocation {
	hidden
	secondary
}
pub struct ItemInfo {
pub:
	id u64
	singleton bool
	breadcrumbs bool
	can_save bool
}
pub type Cancel = fn (u64)
fn noop(_ u64) {}
// App owns a single counter shared by all hints; the V UI host retains item
// handles and owns event dispatch, persistence and subscription lifetimes.
pub interface HintHost {
	item_info(id u64) ?ItemInfo
	shown_count() int
mut:
	set_count(count int)
	subscribe_item(id u64) u64
	notify()
	change_location(location ToolbarLocation)
	open_url(url &string)
}
pub struct MultibufferHint implements Drop {
mut:
	shown_on map[u64]bool
	active_item ?u64
	subscription u64
	cancel Cancel = noop
}
pub fn new(cancel Cancel) MultibufferHint { return MultibufferHint{cancel:cancel} }
pub fn initial_count(value ?string) int {
	if text := value {
		for b in text.bytes() { if b < 48 || b > 57 { return 0 } }
		return text.int()
	}
	return 0
}
pub fn (mut h MultibufferHint) drop() {
	if h.subscription != 0 { h.cancel(h.subscription); h.subscription=0 }
}
pub fn (mut h MultibufferHint) dismiss(mut host HintHost) {
	host.set_count(number_of_hints)
	host.change_location(.hidden)
}
// Determines the toolbar location for this MultibufferHint.
pub fn (mut h MultibufferHint) determine_toolbar_location(mut host HintHost) ToolbarLocation {
	if host.shown_count() >= number_of_hints { return .hidden }
	id := h.active_item or { return .hidden }
	item := host.item_info(id) or { return .hidden }
	if item.singleton || !item.breadcrumbs || !item.can_save { return .hidden }
	if item.id !in h.shown_on {
		h.shown_on[item.id] = true
		host.set_count(host.shown_count()+1)
	}
	return .secondary
}
pub fn (mut h MultibufferHint) set_active_pane_item(item ?u64, mut host HintHost) ToolbarLocation {
	host.notify()
	h.active_item = item
	id := item or { return .hidden }
	if h.subscription != 0 { h.cancel(h.subscription) }
	h.subscription = host.subscribe_item(id)
	return h.determine_toolbar_location(mut host)
}
pub fn (mut h MultibufferHint) update_breadcrumbs(mut host HintHost) {
	host.notify()
	location := h.determine_toolbar_location(mut host)
	host.change_location(location)
}
pub fn learn_more(mut host HintHost) {
	url := 'https://zed.dev/docs/multibuffers'
	host.open_url(&url)
}
pub fn (h &MultibufferHint) render(frame ui.Rect) ui.Element {
	return ui.view('multibuffer-hint',frame,ui.BoxStyle{bg:0x303840,radius:4},[
		ui.label('', 'ⓘ  Edit and save files directly in the results multibuffer!',ui.rect(8,0,frame.width-170,frame.height),ui.TextStyle{}),
		ui.label('open_docs','Learn More ⇗',ui.rect(frame.width-150,0,120,frame.height),ui.TextStyle{}),
		ui.label('dismiss','×',ui.rect(frame.width-28,0,24,frame.height),ui.TextStyle{align:.center}),
	])
}
