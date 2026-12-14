module onboardingbasics

// Port of crates/onboarding/src/basics_page.rs. GPUI, the settings-file
// writer, telemetry, authentication and action dispatch are host adapters.
// Render values own their labels and action payloads; Context is only borrowed.
pub const light_themes = ['One Light', 'Ayu Light', 'Gruvbox Light']!
pub const dark_themes = ['One Dark', 'Ayu Dark', 'Gruvbox Dark']!
pub const family_names = ['One', 'Ayu', 'Gruvbox']!
pub const featured_agent_ids = ['claude-acp', 'codex-acp', 'github-copilot-cli', 'cursor']!

pub enum Appearance { light dark }
pub enum ThemeMode { light dark system }
pub enum ToggleState { unselected selected indeterminate }
pub enum BaseKeymap { zed vscode jetbrains sublime_text atom emacs cursor textmate none }
pub enum ClientStatus { signed_out signing_in signed_in authentication_error connection_error }
pub enum Plan { unknown free pro trial other }
pub enum ActionKind { none theme_mode theme keymap metrics diagnostics vim trust import_vscode import_cursor install_agent select_agent sign_in start_trial }

pub struct ThemeSelection {
pub mut:
	mode ?ThemeMode
	light string = 'One Light'
	dark string = 'One Dark'
}

pub struct Settings {
pub mut:
	theme ThemeSelection
	base_keymap BaseKeymap
	metrics bool = true
	diagnostics bool = true
	vim_mode bool
	trust_all_worktrees bool
	agent_servers map[string]string
}

pub struct RegistryAgent {
pub:
	id string
	name string
	icon_path string
}

pub struct Context {
pub mut:
	settings Settings
	system_appearance Appearance = .dark
	registry_agents []RegistryAgent
	status ClientStatus = .signed_out
	plan Plan = .unknown
	vscode_imported bool
	cursor_imported bool
}

pub struct Action {
pub:
	kind ActionKind
	value string
	mode ThemeMode
	keymap BaseKeymap
}

// Node is the typed GPUI placeholder. The host renders layout/style tokens and
// dispatches the owned Action on click; no callback borrows a temporary view.
pub struct Node {
pub:
	kind string
	id string
	label string
	description string
	icon string
	style string
	tooltip string
	action Action
	selected bool
	disabled bool
	tab_index int = -1
	columns int
	seed f32
	secondary_theme string
	animation_seconds f32
	animation_min f32
	animation_max f32
	children []Node
}

pub struct TelemetryEvent {
pub:
	name string
	fields map[string]string
}

pub struct Effects {
pub mut:
	settings_changed bool
	telemetry []TelemetryEvent
	dispatch []Action
}

pub struct TabOrder {
pub mut:
	next int
}

fn (mut order TabOrder) take() int {
	index := order.next
	order.next++
	return index
}

pub fn get_theme_family_themes(theme_name &string) ?(string, string) {
	for i in 0 .. light_themes.len {
		if light_themes[i] == *theme_name || dark_themes[i] == *theme_name {
			return light_themes[i], dark_themes[i]
		}
	}
	return none
}

fn active_mode(cx &Context) ThemeMode {
	return cx.settings.theme.mode or { if cx.system_appearance == .light { ThemeMode.light } else { ThemeMode.dark } }
}

pub fn render_theme_section(mut tabs TabOrder, cx &Context) Node {
	mode := active_mode(cx)
	mut buttons := []Node{}
	for i, label in ['Light', 'Dark', 'System'] {
		buttons << Node{kind: 'toggle' label: label tab_index: tabs.take() selected: int(mode) == i action: Action{kind: .theme_mode mode: [ThemeMode.light, .dark, .system][i]}}
	}
	previews := render_theme_previews(mut tabs, cx)
	return Node{kind: 'column' label: 'Theme' style: 'gap-2' children: [Node{kind: 'toggle-group' id: 'theme-selector-onboarding-dark-light' style: 'outlined medium width-192' children: buttons}, Node{kind: 'row' style: 'gap-2 justify-between' children: previews}]}
}

pub fn render_theme_previews(mut tabs TabOrder, cx &Context) []Node {
	mode := active_mode(cx)
	appearance := if mode == .system { cx.system_appearance } else if mode == .light { Appearance.light } else { Appearance.dark }
	current := if appearance == .light { cx.settings.theme.light.clone() } else { cx.settings.theme.dark.clone() }
	mut previews := []Node{}
	for i in 0 .. 3 {
		name := if appearance == .light { light_themes[i] } else { dark_themes[i] }
		previews << Node{
			kind: 'theme-preview' id: name.clone() label: family_names[i]
	style: if mode == .system { 'side-by-side rounded border-2 focus-border' } else { 'bordered rounded border-2 focus-border' }
			selected: name == current tab_index: tabs.take() seed: 48879
			secondary_theme: if mode == .system { dark_themes[i] } else { '' }
			description: if mode == .system { light_themes[i] } else { name.clone() }
			action: Action{kind: .theme value: name mode: mode}
		}
	}
	return previews
}

pub fn write_mode_change(mode ThemeMode, mut cx Context, mut effects Effects) {
	cx.settings.theme.mode = mode
	effects.settings_changed = true
}

pub fn write_theme_change(theme string, mode ThemeMode, mut cx Context, mut effects Effects) {
	match mode {
		.system {
			light, dark := get_theme_family_themes(&theme) or { theme.clone(), theme.clone() }
			cx.settings.theme = ThemeSelection{mode: .system light: light dark: dark}
		}
		.light { cx.settings.theme.light = theme.clone() }
		.dark { cx.settings.theme.dark = theme.clone() }
	}
	effects.settings_changed = true
}

pub fn render_telemetry_section(mut tabs TabOrder, cx &Context) Node {
	// This telemetry event shouldn't fire when it's off. If it does we'll be alerted
	// and can fix it in a timely manner to respect a user's choice.
	tabs.next++
	metrics_tab := tabs.next
	tabs.next++
	diagnostics_tab := tabs.next
	return Node{kind: 'column' style: 'gap-4' children: [
		Node{kind: 'switch' id: 'onboarding-telemetry-metrics' description: 'Help improve Zed by sending anonymous usage data' selected: cx.settings.metrics tab_index: metrics_tab action: Action{kind: .metrics}},
		Node{kind: 'switch' id: 'onboarding-telemetry-crash-reports' description: 'Help fix Zed by sending crash reports so we can fix critical issues fast' selected: cx.settings.diagnostics tab_index: diagnostics_tab action: Action{kind: .diagnostics}},
	]}
}

pub fn render_base_keymap_section(mut tabs TabOrder, cx &Context) Node {
	mut buttons := []Node{}
	labels := ['Zed', 'VS Code', 'JetBrains', 'Sublime Text', 'Atom', 'Emacs', 'Cursor', 'TextMate']
	icons := ['AiZed', 'EditorVsCode', 'EditorJetBrains', 'EditorSublime', 'EditorAtom', 'EditorEmacs', 'EditorCursor', 'Keyboard']
	for i in 0 .. labels.len {
		buttons << Node{kind: 'toggle' label: labels[i]
	icon: icons[i]
	selected: int(cx.settings.base_keymap) == i tab_index: tabs.take() action: Action{kind: .keymap keymap: [BaseKeymap.zed, .vscode, .jetbrains, .sublime_text, .atom, .emacs, .cursor, .textmate][i]}}
	}
	return Node{kind: 'two-row-toggle-group' id: 'base_keymap_selection' label: 'Base Keymap' style: 'outlined medium full-width gap-2' children: buttons}
}

pub fn write_keymap_base(keymap BaseKeymap, mut cx Context, mut effects Effects) {
	cx.settings.base_keymap = keymap
	effects.settings_changed = true
	effects.telemetry << TelemetryEvent{name: 'Welcome Keymap Changed' fields: {'keymap': keymap.str()}}
}

pub fn render_vim_mode_switch(mut tabs TabOrder, cx &Context) Node {
	return Node{kind: 'switch' id: 'onboarding-vim-mode' label: 'Vim Mode' description: 'Coming from Neovim? Use our first-class implementation of Vim Mode' selected: cx.settings.vim_mode tab_index: tabs.take() action: Action{kind: .vim}}
}

pub fn render_worktree_auto_trust_switch(mut tabs TabOrder, cx &Context) Node {
	return Node{kind: 'switch' id: 'onboarding-auto-trust-worktrees' label: 'Trust All Projects By Default' description: "Automatically mark all new projects as trusted to unlock all Zed's features" tooltip: 'Zed can only allow services like language servers, project settings, and MCP servers to run after you mark a new project as trusted.' selected: cx.settings.trust_all_worktrees tab_index: tabs.take() action: Action{kind: .trust}}
}

pub fn render_setting_import_button(tab_index int, label string, action Action, imported bool) Node {
	return Node{kind: 'button' id: label.clone() label: label style: if imported { 'tinted-accent success outlined-ghost medium small-label' } else { 'outlined-ghost medium small-label' } icon: if imported { 'Check' } else { '' } selected: imported tab_index: tab_index action: action}
}

pub fn render_import_settings_section(mut tabs TabOrder, cx &Context) Node {
	return Node{kind: 'row' label: 'Import Settings' description: 'Automatically pull your settings from other editors' style: 'gap-2 wrap justify-between' children: [
		render_setting_import_button(tabs.take(), 'VS Code', Action{kind: .import_vscode}, cx.vscode_imported),
		render_setting_import_button(tabs.take(), 'Cursor', Action{kind: .import_cursor}, cx.cursor_imported),
	]}
}

pub fn render_registry_agent_button(agent &RegistryAgent, installed bool) Node {
	return Node{kind: 'agent-setup' id: '${agent.id}-onboarding' label: agent.name.clone() icon: if agent.icon_path != '' { agent.icon_path.clone() } else { 'Sparkle' } description: if installed { 'Check' } else { 'Install' } style: 'xsmall-icon muted small-state' disabled: installed action: Action{kind: .install_agent value: agent.id.clone()}}
}

pub fn render_zed_agent_button(cx &Context) Node {
	is_free := cx.plan in [.unknown, .free]
	is_signed_out := cx.status in [.signed_out, .authentication_error, .connection_error]
	is_signing_in := cx.status == .signing_in
	state := if is_signed_out { 'Sign In' } else if is_signing_in { 'Signing In…' } else if is_free { 'Start Free Trial' } else { 'Check' }
	return Node{kind: 'agent-setup' id: 'zed-agent-onboarding' label: 'Zed Agent' icon: 'ZedAgent' description: state disabled: cx.plan in [.trial, .pro]
	animation_seconds: if is_signing_in { f32(2) } else { f32(0) } animation_min: 0.4 animation_max: 0.8 action: Action{kind: if !is_signed_out && is_free { ActionKind.start_trial } else { ActionKind.sign_in }}}
}

pub fn render_ai_section(cx &Context) Node {
	mut agents := [render_zed_agent_button(cx)]
	for id in featured_agent_ids {
		for agent in cx.registry_agents {
			if agent.id == id {
				agents << render_registry_agent_button(&agent, id in cx.settings.agent_servers)
				break
			}
		}
	}
	return Node{kind: 'grid' label: 'Agent Setup' description: 'Install your favorite agents and start your first thread.' columns: 5 style: 'full-width mt-1.5 gap-2' children: agents}
}

pub fn render_basics_page(cx &Context) Node {
	mut tabs := TabOrder{}
	return Node{kind: 'column' id: 'basics-page' style: 'gap-6' children: [render_theme_section(mut tabs, cx), render_base_keymap_section(mut tabs, cx), render_ai_section(cx), render_import_settings_section(mut tabs, cx), render_vim_mode_switch(mut tabs, cx), render_worktree_auto_trust_switch(mut tabs, cx), Node{kind: 'divider' style: 'horizontal border-variant'}, render_telemetry_section(mut tabs, cx)]}
}

// UI callbacks are translated here rather than left inside an opaque renderer.
pub fn activate(action &Action, selection ToggleState, mut cx Context, mut effects Effects) {
	match action.kind {
		.theme_mode { old := active_mode(&cx); write_mode_change(action.mode, mut cx, mut effects); effects.telemetry << TelemetryEvent{name: 'Welcome Theme mode Changed' fields: {'from': old.str(), 'to': action.mode.str()}} }
		.theme { old := if cx.system_appearance == .light { cx.settings.theme.light.clone() } else { cx.settings.theme.dark.clone() }; write_theme_change(action.value.clone(), action.mode, mut cx, mut effects); effects.telemetry << TelemetryEvent{name: 'Welcome Theme Changed' fields: {'from': old, 'to': action.value.clone()}} }
		.keymap { write_keymap_base(action.keymap, mut cx, mut effects) }
		.metrics, .diagnostics, .vim, .trust {
			if selection == .indeterminate { return }
			enabled := selection == .selected
			match action.kind {
				.metrics { cx.settings.metrics = enabled }
				.diagnostics { cx.settings.diagnostics = enabled }
				.vim { cx.settings.vim_mode = enabled }
				.trust { cx.settings.trust_all_worktrees = enabled }
				else {}
			}
			effects.settings_changed = true
			// This telemetry event shouldn't fire when it's off. If it does we'll be alerted
			// and can fix it in a timely manner to respect a user's choice.
			if cx.settings.metrics {
				name := match action.kind {
					.metrics { 'Welcome Page Telemetry Metrics Toggled' }
					.diagnostics { 'Welcome Page Telemetry Diagnostics Toggled' }
					.vim { 'Welcome Vim Mode Toggled' }
					else { 'Welcome Page Worktree Auto Trust Toggled' }
				}
				effects.telemetry << TelemetryEvent{name: name fields: {'options': if enabled { 'on' } else { 'off' }}}
			}
		}
		.install_agent {
			if action.value !in cx.settings.agent_servers { cx.settings.agent_servers[action.value.clone()] = 'registry'; effects.settings_changed = true }
			effects.telemetry << TelemetryEvent{name: 'Welcome Agent Install Clicked' fields: {'agent': action.value.clone()}}
			effects.dispatch << Action{kind: .select_agent value: action.value.clone()}
		}
		.import_vscode, .import_cursor { effects.telemetry << TelemetryEvent{name: 'Welcome Import Settings' fields: {'import_source': if action.kind == .import_vscode { 'VS Code' } else { 'Cursor' }}}; effects.dispatch << Action{kind: action.kind} }
		.sign_in { effects.telemetry << TelemetryEvent{name: 'Welcome Zed Agent Sign In Clicked'}; effects.dispatch << Action{kind: .sign_in value: 'optional-connect:true'} }
		.start_trial { effects.telemetry << TelemetryEvent{name: 'Start Trial Clicked' fields: {'state': 'post-sign-in'}}; effects.dispatch << Action{kind: .start_trial} }
		else {}
	}
}
