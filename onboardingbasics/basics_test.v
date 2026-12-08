module onboardingbasics

fn test_theme_family_pairing_and_unknown_system_theme() {
	name := 'Ayu Dark'.to_owned()
	light, dark := get_theme_family_themes(&name) or { panic('family missing') }
	assert light == 'Ayu Light' && dark == 'Ayu Dark'
	assert name == 'Ayu Dark'
	mut cx := Context{}
	mut effects := Effects{}
	write_theme_change('Custom'.to_owned(), .system, mut cx, mut effects)
	assert cx.settings.theme.light == 'Custom'
	assert cx.settings.theme.dark == 'Custom'
	assert (cx.settings.theme.mode or { ThemeMode.light }) == ThemeMode.system
	assert effects.settings_changed
}

fn test_theme_previews_follow_system_appearance_and_own_action_names() {
	mut cx := Context{system_appearance: .light}
	cx.settings.theme.mode = .system
	cx.settings.theme.light = 'Ayu Light'
	mut tabs := TabOrder{}
	previews := render_theme_previews(mut tabs, &cx)
	assert previews.len == 3 && tabs.next == 3
	assert previews[1].selected
	assert previews[1].action.value == 'Ayu Light'
	assert previews[1].secondary_theme == 'Ayu Dark'
	assert previews[1].seed == 48879
	assert cx.settings.theme.light == 'Ayu Light'
}

fn test_indeterminate_controls_do_not_write_and_telemetry_respects_opt_out() {
	mut cx := Context{}
	mut effects := Effects{}
	activate(&Action{kind: .metrics}, .indeterminate, mut cx, mut effects)
	assert !effects.settings_changed
	activate(&Action{kind: .metrics}, .unselected, mut cx, mut effects)
	assert !cx.settings.metrics && effects.telemetry.len == 0
	activate(&Action{kind: .vim}, .selected, mut cx, mut effects)
	assert cx.settings.vim_mode && effects.telemetry.len == 0
	activate(&Action{kind: .trust}, .selected, mut cx, mut effects)
	assert cx.settings.trust_all_worktrees
}

fn test_agent_install_does_not_overwrite_custom_settings() {
	mut cx := Context{settings: Settings{agent_servers: {'codex-acp': 'custom'}}}
	mut effects := Effects{}
	activate(&Action{kind: .install_agent value: 'codex-acp'}, .selected, mut cx, mut effects)
	assert cx.settings.agent_servers['codex-acp'] == 'custom'
	assert effects.dispatch[0].kind == .select_agent
	activate(&Action{kind: .install_agent value: 'claude-acp'}, .selected, mut cx, mut effects)
	assert cx.settings.agent_servers['claude-acp'] == 'registry'
}

fn test_authentication_and_plan_button_states() {
	mut cx := Context{status: .authentication_error plan: .free}
	assert render_zed_agent_button(&cx).description == 'Sign In'
	cx.status = .signing_in
	assert render_zed_agent_button(&cx).description == 'Signing In…'
	assert render_zed_agent_button(&cx).animation_seconds == 2
	cx.status = .signed_in
	assert render_zed_agent_button(&cx).action.kind == .start_trial
	cx.plan = .trial
	assert render_zed_agent_button(&cx).disabled
}

fn test_page_sections_tab_order_and_featured_agent_order() {
	cx := Context{registry_agents: [RegistryAgent{id: 'cursor' name: 'Cursor'}, RegistryAgent{id: 'codex-acp' name: 'Codex'}, RegistryAgent{id: 'unfeatured' name: 'Hidden'}]}
	page := render_basics_page(&cx)
	assert page.children.len == 8
	assert page.children[2].columns == 5
	assert page.children[2].children.len == 3
	assert page.children[2].children[1].label == 'Codex'
	assert page.children[2].children[2].label == 'Cursor'
	assert page.children[3].children[0].action.kind == .import_vscode
	assert page.children[7].children[1].tab_index > page.children[7].children[0].tab_index
}
