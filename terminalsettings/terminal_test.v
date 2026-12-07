// vtest vflags: -ownership
module terminalsettings

fn test_line_height_defaults_and_clamping() {
	assert TerminalLineHeight{}.value() == f32(1.618)
	assert TerminalLineHeight{ kind: .standard }.value() == f32(1.3)
	assert TerminalLineHeight{ kind: .custom, custom: 0.4 }.value() == 1
	assert TerminalLineHeight{ kind: .custom, custom: 2.2 }.value() == f32(2.2)
	custom := '{"custom":1.234}'
	value := line_height_from_json(&custom) or { panic(err) }
	assert value.to_json() == '{"custom":1.23}'
}

fn test_regex_serde_preserves_single_and_multiline_forms() {
	input := '["...",["..."],["(?x)","# comment","...","(?<path>file)"],"first\\nsecond",["first","second"]]'
	regexes := regexes_from_json(&input) or { panic(err) }
	assert regexes.to_json() == input
	assert regexes.entries[0].is_rest()
	assert !regexes.entries[1].is_rest()
}

fn test_regex_merge_splices_and_keeps_first_representation() {
	input := '["...",["..."],"first\\nsecond",["(?x)","# comment","(?<path>file)"]]'
	layer := '[["first","second"],"...","(?x)\\n# comment\\n(?<path>file)","..."]'
	mut regexes := regexes_from_json(&input) or { panic(err) }
	overrides := regexes_from_json(&layer) or { panic(err) }
	regexes.merge_from(&overrides)
	assert regexes.to_json() == '[["first","second"],"...",["..."],["(?x)","# comment","(?<path>file)"]]'
	regexes.merge_from(&PathHyperlinkRegexes{})
	assert regexes.entries.len == 0
}

fn test_venv_defaults_and_explicit_borrows() {
	off := VenvSettings{}
	assert off.as_option() == none
	on := VenvSettings{ enabled: true }
	content := on.as_option() or { panic('on missing') }
	assert content.activate_script == .default && content.conda_manager == .auto
	assert *content.venv_name == '' && content.directories.len == 0
	input := '{"on":{"activate_script":"fish","venv_name":"dev","directories":[".venv"],"conda_manager":"mamba"}}'
	parsed := venv_from_json(&input) or { panic(err) }
	view := parsed.as_option() or { panic('on missing') }
	assert *view.venv_name == 'dev' && (*view.directories)[0] == '.venv'
	assert parsed.to_json() == input
}

fn test_shell_and_working_directory_wire_forms() {
	input := '{"with_arguments":{"program":"bash","args":["--login"],"title_override":"Shell"}}'
	shell := shell_from_json(&input) or { panic(err) }
	assert shell.kind == .with_arguments && shell.program == 'bash'
	assert shell.to_json() == input
	program := '{"program":"/bin/zsh"}'
	assert (shell_from_json(&program) or { panic(err) }).kind == .program
	directory_json := '{"always":{"directory":"~/src"}}'
	directory := working_directory_from_json(&directory_json) or { panic(err) }
	assert directory.directory == '~/src' && directory.to_json() == directory_json
}

fn test_terminal_fallible_options_flatten_and_false_serialization() {
	input := '{"shell":"system","font_size":"invalid","font_family":"Mono","button":false,"minimum_contrast":45.126,"font_features":{"liga":false,"ss01":1}}'
	decoded := terminal_from_json(&input) or { panic(err) }
	assert decoded.settings.font_size == none
	assert decoded.issues.len == 1
	assert (decoded.settings.font_family or { '' }) == 'Mono'
	assert decoded.settings.to_json().contains('"button":false')
	assert decoded.settings.to_json().contains('"minimum_contrast":45.13')
	assert decoded.settings.to_json().contains('"shell":"system"')
	assert !decoded.settings.to_json().contains('"project"')
}

fn test_settings_merge_maps_nested_and_regex_overrides() {
	base_json := '{"env":{"ONE":"1","TWO":"2"},"path_hyperlink_regexes":["base"],"detect_venv":{"on":{"venv_name":"dev","directories":[".venv"]}},"button":true,"toolbar":{"breadcrumbs":true}}'
	next_json := '{"env":{"TWO":"new"},"path_hyperlink_regexes":["override","..."],"detect_venv":{"on":{"conda_manager":"conda"}},"button":false,"toolbar":{}}'
	base := terminal_from_json(&base_json) or { panic(err) }
	layer := terminal_from_json(&next_json) or { panic(err) }
	mut merged := base.settings.clone()
	merged.merge_from(&layer.settings)
	env := (merged.project.env or { panic('env missing') }).clone()
	assert env.len == 2 && env['TWO'] == 'new'
	venv := merged.project.detect_venv or { panic('venv missing') }
	assert venv.venv_name == 'dev' && (venv.conda_manager or { CondaManager.auto }) == .conda
	regexes := merged.project.path_hyperlink_regexes or { panic('regexes missing') }
	assert regexes.to_json() == '["override","base"]'
	assert !(merged.button or { true })
	toolbar := merged.toolbar or { panic('toolbar missing') }
	assert toolbar.breadcrumbs or { false }
	assert base.settings.button or { false }
}

fn test_nested_fallible_options_keep_container_and_report_field() {
	source := '{"toolbar":{"breadcrumbs":42},"scrollbar":{"show":"invalid"}}'
	decoded := terminal_from_json(&source) or { panic(err) }
	toolbar := decoded.settings.toolbar or { panic('toolbar must remain present') }
	scrollbar := decoded.settings.scrollbar or { panic('scrollbar must remain present') }
	assert toolbar.breadcrumbs == none
	assert scrollbar.show == none
	assert decoded.issues.len == 2
	assert decoded.issues[0].starts_with('toolbar.breadcrumbs:')
	assert decoded.issues[1].starts_with('scrollbar.show:')
	assert decoded.settings.to_json().contains('"toolbar":{"breadcrumbs":null}')
	assert decoded.settings.to_json().contains('"scrollbar":{"show":null}')
}
