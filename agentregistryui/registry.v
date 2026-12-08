module agentregistryui

pub enum RegistryFilter { all installed not_installed }
pub enum RegistryInstallStatus { not_installed installed_registry installed_custom }
pub enum EditorEvent { edited selection_changed other }
pub enum ActionKind { none install remove select_agent open_url retry set_filter }

pub struct RegistryAgent {
pub:
	id string
	name string
	description string
	version string
	icon_path string
	repository string
	website string
	license_url string
	supports_platform bool = true
}

pub struct Action {
pub:
	kind ActionKind
	value string
	filter RegistryFilter
}

// A typed GPUI adapter value. Labels, tooltips, URLs, and action payloads move
// into the rendered tree so callbacks do not retain borrowed registry rows.
pub struct Node {
pub:
	kind string
	id string
	text string
	icon string
	style string
	tooltip string
	disabled bool
	selected bool
	action Action
	children []Node
}

pub struct AgentRegistryCard {
pub mut:
	children []Node
}

pub fn new_card() AgentRegistryCard { return AgentRegistryCard{} }

pub fn (mut card AgentRegistryCard) extend(elements []Node) {
	card.children << elements
}

pub fn (card AgentRegistryCard) render() Node {
	return Node{kind: 'card' style: 'full-width p-3 mt-4 min-height-86 gap-2 elevated-surface-half-opacity border-variant rounded-md' children: card.children}
}

fn release_unattached_subscription(_ u64) {}

// GPUI supplies these IDs and the unsubscribe function. Destruction mirrors
// Subscription's Rust drop rather than silently retaining registry observers.
pub struct Subscription implements Drop {
pub:
	id u64
	release fn (u64) = release_unattached_subscription
}

fn (mut subscription Subscription) drop() {
	if subscription.id != 0 { subscription.release(subscription.id) }
}

pub struct AgentRegistryPage {
pub mut:
	registry_agents []RegistryAgent
	filtered_registry_indices []int
	installed_statuses map[string]RegistryInstallStatus
	settings map[string]RegistryInstallStatus
	query string
	filter RegistryFilter
	scroll_x f32
	scroll_y f32
	notifications int
	refresh_requested bool
	is_fetching bool
	fetch_error ?string
	query_read_only bool
	query_focus_handle u64
	ui_font_family string
	ui_font_features []string
	ui_font_fallbacks []string
	ui_font_weight int = 400
	subscriptions []Subscription
}

pub fn new_page(agents []RegistryAgent, settings map[string]RegistryInstallStatus, subscriptions []Subscription) AgentRegistryPage {
	mut page := AgentRegistryPage{settings: settings subscriptions: subscriptions}
	page.reload_registry_agents(agents)
	page.refresh_requested = true
	return page
}

fn compare_agents(a &RegistryAgent, b &RegistryAgent) int {
	left := a.name.to_lower()
	right := b.name.to_lower()
	if left < right { return -1 }
	if left > right { return 1 }
	left_id := a.id.to_lower()
	right_id := b.id.to_lower()
	return if left_id < right_id { -1 } else if left_id > right_id { 1 } else { 0 }
}

pub fn (mut page AgentRegistryPage) reload_registry_agents(agents []RegistryAgent) {
	page.registry_agents = agents
	page.registry_agents.sort_with_compare(compare_agents)
	page.filter_registry_agents()
}

pub fn (mut page AgentRegistryPage) refresh_installed_statuses() {
	page.installed_statuses.clear()
	for id, status in page.settings { page.installed_statuses[id.clone()] = status }
}

pub fn (page &AgentRegistryPage) install_status(id &string) RegistryInstallStatus {
	return page.installed_statuses[*id] or { RegistryInstallStatus.not_installed }
}

pub fn (page &AgentRegistryPage) search_query() ?string {
	if page.query.trim_space() == '' { return none }
	return page.query.clone()
}

pub fn (mut page AgentRegistryPage) filter_registry_agents() {
	page.refresh_installed_statuses()
	search := page.search_query() or { '' }
	query := search.to_lower()
	mut indices := []int{}
	for index, agent in page.registry_agents {
		matches_search := query == '' || agent.id.to_lower().contains(query) || agent.name.to_lower().contains(query) || agent.description.to_lower().contains(query)
		status := page.installed_statuses[agent.id] or { RegistryInstallStatus.not_installed }
		matches_filter := match page.filter {
			.all { true }
			.installed { status != .not_installed }
			.not_installed { status == .not_installed }
		}
		if matches_search && matches_filter { indices << index }
	}
	page.filtered_registry_indices = indices
	page.notifications++
}

pub fn (mut page AgentRegistryPage) scroll_to_top() {
	page.scroll_x = 0
	page.scroll_y = 0
	page.notifications++
}

pub fn (mut page AgentRegistryPage) on_query_change(event EditorEvent) {
	if event == .edited { page.filter_registry_agents(); page.scroll_to_top() }
}

pub fn (page &AgentRegistryPage) render_search() Node {
	return Node{kind: 'search' style: 'BufferSearchBar height-32 min-width-384 flex-1 px-6 gap-2 border rounded-md' children: [Node{kind: 'icon' icon: 'MagnifyingGlass' style: 'muted'}, page.render_text_input()]}
}

pub fn (page &AgentRegistryPage) render_text_input() Node {
	return Node{kind: 'single-line-editor' id: 'registry-search' text: page.query.clone() tooltip: 'Search agents...' style: '${page.ui_font_family}:weight-${page.ui_font_weight}:font-size-0.875rem:line-height-1.3:editor-background:${if page.query_read_only { 'text-disabled' } else { 'text' }}:${page.ui_font_features.join(',')}:${page.ui_font_fallbacks.join(',')}'}
}

pub fn (page &AgentRegistryPage) render_empty_state() Node {
	has_search := page.search_query() != none
	has_error := page.fetch_error != none
	message := if page.is_fetching { 'Loading registry...' } else if has_error { 'Failed to load the agent registry. Please check your connection and try again.' } else {
		match page.filter {
			.all { if has_search { 'No agents match your search.' } else { 'No agents available.' } }
			.installed { if has_search { 'No installed agents match your search.' } else { 'No installed agents.' } }
			.not_installed { if has_search { 'No uninstalled agents match your search.' } else { 'No uninstalled agents.' } }
		}
	}
	mut children := []Node{}
	if has_error { children << Node{kind: 'icon' icon: 'Warning' style: 'small warning'} }
	children << Node{kind: 'label' text: message}
	if fetch_error := page.fetch_error {
		children << Node{kind: 'label' text: fetch_error.clone() style: 'small muted'}
		children << Node{kind: 'button' id: 'retry-agent-registry' text: 'Retry' style: 'outlined compact' action: Action{kind: .retry}}
	}
	return Node{kind: 'row' style: 'py-4 min-w-0 full-width gap-1.5 items-start' children: children}
}

pub fn (page &AgentRegistryPage) render_agents(start int, end int) []AgentRegistryCard {
	mut cards := []AgentRegistryCard{}
	for i in start .. end {
		if i < 0 || i >= page.filtered_registry_indices.len { cards << page.render_missing_agent(); continue }
		index := page.filtered_registry_indices[i]
		if index < 0 || index >= page.registry_agents.len { cards << page.render_missing_agent(); continue }
		cards << page.render_registry_agent(&page.registry_agents[index])
	}
	return cards
}

pub fn (page &AgentRegistryPage) render_missing_agent() AgentRegistryCard {
	return AgentRegistryCard{children: [Node{kind: 'label' text: 'Missing registry entry.' style: 'small muted'}]}
}

pub fn (page &AgentRegistryPage) render_registry_agent(agent &RegistryAgent) AgentRegistryCard {
	mut header := [Node{kind: 'icon' icon: if agent.icon_path != '' { agent.icon_path.clone() } else { 'Sparkle' } style: 'medium muted'}, Node{kind: 'headline' text: agent.name.clone() style: 'small'}, Node{kind: 'label' text: 'v${agent.version}' style: 'muted'}]
	if !agent.supports_platform { header << Node{kind: 'label' text: 'Not supported on this platform' style: 'small warning'} }
	header << page.install_button(agent, page.install_status(&agent.id), agent.supports_platform)
	mut details := [Node{kind: 'label' text: agent.description.clone() style: 'small truncate'}, Node{kind: 'label' text: 'ID: ${agent.id}' style: 'small muted truncate'}]
	if agent.repository != '' { details << Node{kind: 'icon-button' id: 'agent-repo-${agent.id}' icon: 'Github' style: 'small' tooltip: 'Visit Agent Repository:${agent.repository}' action: Action{kind: .open_url value: agent.repository.clone()}} }
	if agent.website != '' { details << Node{kind: 'icon-button' id: 'agent-website-${agent.id}' icon: 'Link' style: 'small' tooltip: 'Visit Agent Website:${agent.website}' action: Action{kind: .open_url value: agent.website.clone()}} }
	if agent.license_url != '' { details << Node{kind: 'icon-button' id: 'agent-license-${agent.id}' icon: 'FileTextOutlined' style: 'small' tooltip: 'View Agent License or Terms of Service:${agent.license_url}' action: Action{kind: .open_url value: agent.license_url.clone()}} }
	return AgentRegistryCard{children: [Node{kind: 'row' style: 'gap-2 justify-between' children: header}, Node{kind: 'row' style: 'gap-2 justify-between' children: details}]}
}

pub fn (page &AgentRegistryPage) install_button(agent &RegistryAgent, status RegistryInstallStatus, supports_platform bool) Node {
	id := 'install-agent-${agent.id}'
	if !supports_platform { return Node{kind: 'button' id: id text: 'Unavailable' style: 'outlined-ghost' disabled: true} }
	return match status {
		.not_installed { Node{kind: 'button' id: id text: 'Install' style: 'tinted-accent' icon: 'Download' action: Action{kind: .install value: agent.id.clone()}} }
		.installed_registry { Node{kind: 'button' id: id text: 'Remove' style: 'outlined-ghost' action: Action{kind: .remove value: agent.id.clone()}} }
		.installed_custom { Node{kind: 'button' id: id text: 'Installed' style: 'outlined-ghost' disabled: true} }
	}
}

pub fn (page &AgentRegistryPage) render(registry_blog_url string, visible_start int, visible_end int) Node {
	mut filters := []Node{}
	for i, label in ['All', 'Installed', 'Not Installed'] { filters << Node{kind: 'toggle' text: label selected: int(page.filter) == i action: Action{kind: .set_filter filter: [RegistryFilter.all, .installed, .not_installed][i]}} }
	mut content := []Node{}
	if page.filtered_registry_indices.len == 0 { content << page.render_empty_state() } else {
		for card in page.render_agents(visible_start, visible_end) { content << card.render() }
	}
	return Node{kind: 'column' style: 'full-size editor-background' children: [Node{kind: 'header' style: 'p-4 gap-4 border-bottom border-variant' children: [Node{kind: 'headline' text: 'ACP Registry' style: 'large'}, Node{kind: 'button' id: 'learn-more' text: 'Learn More' style: 'outlined medium' icon: 'ArrowUpRight' action: Action{kind: .open_url value: registry_blog_url}}, page.render_search(), Node{kind: 'toggle-group' id: 'registry-filter-buttons' style: 'outlined height-30 auto-width default-label' children: filters}]}, Node{kind: 'virtual-list' id: 'registry-entries' style: 'px-4 full-size overflow-y-hidden flex-grow pb-4 vertical-scrollbar' children: content}]}
}

pub fn (page &AgentRegistryPage) focus_handle() u64 { return page.query_focus_handle }
pub fn (page &AgentRegistryPage) tab_content_text() string { return 'ACP Registry' }
pub fn (page &AgentRegistryPage) telemetry_event_text() ?string { return 'ACP Registry Page Opened' }
pub fn (page &AgentRegistryPage) show_toolbar() bool { return false }
pub fn to_item_events(event int, emit fn (int)) { emit(event) }

// The host persists changed settings and dispatches returned action values.
// A stale Remove callback must never delete a newly installed custom entry.
pub fn (mut page AgentRegistryPage) activate(action &Action) []Action {
	match action.kind {
		.install {
			if action.value !in page.settings { page.settings[action.value.clone()] = .installed_registry }
			page.filter_registry_agents()
			return [Action{kind: .select_agent value: action.value.clone()}]
		}
		.remove {
			if status := page.settings[action.value] { if status == .installed_registry { page.settings.delete(action.value) } }
			page.filter_registry_agents()
		}
		.set_filter { page.filter = action.filter; page.filter_registry_agents(); page.scroll_to_top() }
		.retry { page.refresh_requested = true }
		.open_url { return [Action{kind: .open_url value: action.value.clone()}] }
		else {}
	}
	return []Action{}
}
