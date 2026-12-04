module languagesettings

import strconv
import sync.arc

pub fn all_language_settings['a](file ?File, cx &'a SettingsContext) &'a AllLanguageSettings {
	if value := file {
		key := location_key(&value)
		for index in 0 .. cx.local.len { if cx.local[index].key == key { return &cx.local[index].settings } }
	}
	return &cx.global
}
pub fn (settings &IndentGuideSettings) visible_line_width(active bool) ?u32 {
	if settings.coloring == 'disabled' { return none }
	width := if active { settings.active_line_width } else { settings.line_width }
	return if width < 1 { u32(1) } else if width > 10 { u32(10) } else { width }
}
pub fn for_buffer(buffer &Buffer, cx &SettingsContext) arc.Arc[LanguageSettings] {
	return resolve(buffer, none, cx)
}
pub fn for_buffer_at(buffer &Buffer, offset int, cx &SettingsContext) arc.Arc[LanguageSettings] {
	return resolve(buffer, buffer.language_at(offset), cx)
}
pub fn for_buffer_snapshot(buffer &BufferSnapshot, offset ?int, cx &SettingsContext) arc.Arc[LanguageSettings] {
	language := if position := offset { buffer.language_at(position) } else { buffer.language }
	if buffer.resolved_settings.len > 0 && language == buffer.language { return buffer.resolved_settings[0].clone() }
	all := all_language_settings(buffer.file, cx)
	settings := all.language(buffer.file, language, cx)
	if modeline := buffer.modeline {
		mut resolved_copy := settings.get().clone()
		merge_with_modeline(mut resolved_copy, &modeline)
		return arc.new(resolved_copy)
	}
	return settings
}
pub fn resolve(buffer ?&Buffer, override_language ?string, cx &SettingsContext) arc.Arc[LanguageSettings] {
	if value := buffer {
		if value.resolved_settings.len > 0 && (override_language == none || override_language == value.language) { return value.resolved_settings[0].clone() }
		return resolve_uncached(value, override_language, cx)
	}
	return cx.global.language(none, override_language, cx)
}
pub fn resolve_uncached(buffer &Buffer, override_language ?string, cx &SettingsContext) arc.Arc[LanguageSettings] {
	language := if name := override_language { ?string(name.clone()) } else { buffer.language }
	all := all_language_settings(buffer.file, cx)
	settings := all.language(buffer.file, language, cx)
	if modeline := buffer.modeline {
		mut resolved_copy := settings.get().clone()
		merge_with_modeline(mut resolved_copy, &modeline)
		return arc.new(resolved_copy)
	}
	return settings
}
pub fn (settings &LanguageSettings) customized_language_servers(available &[]string) []string {
	return resolve_language_servers(&settings.language_servers, available)
}
pub fn resolve_language_servers(configured &[]ConfiguredLanguageServer, available &[]string) []string {
	mut disabled := []string{}
	mut enabled := []string{}
	for server in configured {
		if server.disabled { disabled << server.name.clone() } else { enabled << server.name.clone() }
	}
	mut rest := []string{}
	for server in available { if server !in disabled && server !in enabled { rest << server.clone() } }
	mut result := []string{}
	for server in enabled {
		if server == '...' { result << rest.clone() } else { result << server.clone() }
	}
	return result
}
pub fn (settings &InlayHintSettings) enabled_inlay_hint_kinds() []InlayHintKind {
	mut kinds := []InlayHintKind{}
	if settings.show_type_hints { kinds << .type_hint }
	if settings.show_parameter_hints { kinds << .parameter }
	if settings.show_other_hints { kinds << .other }
	return kinds
}
pub fn (settings &EditPredictionSettings) enabled_for_file(file &File) bool {
	for glob in settings.disabled_globs {
		if glob.is_absolute {
			if path := file.absolute_path { if glob.is_match(&path) { return false } }
		} else if glob.is_match(&file.path) { return false }
	}
	return true
}
pub fn (settings &EditPredictionSettings) debounce_for(provider EditPredictionProvider) u64 {
	return match provider {
		.copilot { settings.copilot.prediction_debounce }
		.codestral { settings.codestral.prediction_debounce }
		.ollama { if value := settings.ollama { value.prediction_debounce } else { u64(0) } }
		.open_ai_compatible_api { if value := settings.open_ai_compatible_api { value.prediction_debounce } else { u64(0) } }
		.zed { settings.zed.prediction_debounce }
		.mercury { settings.mercury.prediction_debounce }
		.none { u64(0) }
	}
}
pub fn (settings &EditPredictionSettings) debounce_for_delegate(name &string) u64 {
	return match *name {
		'copilot' { settings.copilot.prediction_debounce }
		'codestral' { settings.codestral.prediction_debounce }
		'zed-predict' { settings.debounce_for(settings.provider) }
		else { u64(0) }
	}
}
pub fn prompt_format_from(value EditPredictionPromptFormat) EditPredictionPromptFormat {
	// The external content enum and runtime enum share this exhaustive V type;
	// zeta, zeta2 and zeta2_1 retain the three distinct source version payloads.
	return match value {
		.infer { .infer } .zeta { .zeta } .zeta2 { .zeta2 } .zeta2_1 { .zeta2_1 }
		.code_llama { .code_llama } .star_coder { .star_coder } .deepseek_coder { .deepseek_coder }
		.qwen { .qwen } .code_gemma { .code_gemma } .codestral { .codestral } .glm { .glm } .sweep { .sweep }
	}
}
pub fn (settings &AllLanguageSettings) language(file ?File, name ?string, cx &SettingsContext) arc.Arc[LanguageSettings] {
	mut resolved := settings.defaults.clone()
	if language := name {
		if language in settings.languages { resolved = settings.languages[language].clone() }
	}
	if source := file {
		key := location_key(&source)
		if key in cx.editorconfig {
			mut resolved_copy := resolved.get().clone()
			properties := cx.editorconfig[key].clone()
			merge_with_editorconfig(mut resolved_copy, &properties)
			return arc.new(resolved_copy)
		}
	}
	return resolved
}
pub fn (settings &AllLanguageSettings) edit_predictions_enabled_for_file(file &File) bool {
	return settings.edit_predictions.enabled_for_file(file)
}
pub fn (settings &AllLanguageSettings) show_edit_predictions(name ?string, cx &SettingsContext) bool {
	language := settings.language(none, name, cx)
	return language.get().show_edit_predictions
}
pub fn (settings &AllLanguageSettings) edit_predictions_mode() string { return settings.edit_predictions.mode.clone() }
pub fn merge_with_modeline(mut settings LanguageSettings, modeline &ModelineSettings) {
	if value := modeline.tab_size { if value > 0 { settings.tab_size = value } }
	if value := modeline.hard_tabs { settings.hard_tabs = value }
	if value := modeline.preferred_line_length { settings.preferred_line_length = u32(value) }
	if value := modeline.auto_indent { settings.auto_indent = if value { .syntax_aware } else { .none } }
	if value := modeline.show_trailing_whitespace { if value { settings.show_whitespaces = .trailing } }
	if value := modeline.ensure_final_newline { settings.ensure_final_newline_on_save = value }
}
fn unsigned_property(cfg &EditorconfigProperties, name string) ?u32 {
	if name !in cfg.values { return none }
	value := cfg.values[name].clone()
	parsed := strconv.parse_uint(value, 10, 64) or { return none }
	return u32(parsed)
}
fn bool_property(cfg &EditorconfigProperties, name string) ?bool {
	if name !in cfg.values { return none }
	value := cfg.values[name].clone()
	return match value.to_lower() { 'true' { ?bool(true) } 'false' { ?bool(false) } else { none } }
}
pub fn merge_with_editorconfig(mut settings LanguageSettings, cfg &EditorconfigProperties) {
	if value := unsigned_property(cfg, 'max_line_length') { settings.preferred_line_length = value }
	mut tab_size := unsigned_property(cfg, 'indent_size')
	if cfg.values['indent_size'] == 'tab' { tab_size = unsigned_property(cfg, 'tab_width') }
	if value := tab_size { if value > 0 { settings.tab_size = value } }
	if 'indent_style' in cfg.values {
		value := cfg.values['indent_style'].clone()
		if value == 'tab' { settings.hard_tabs = true } else if value == 'space' { settings.hard_tabs = false }
	}
	// Avoid re-enabling destructive whitespace trimming when Zed settings have
	// disabled it, e.g. for Markdown hard breaks.
	if value := bool_property(cfg, 'trim_trailing_whitespace') {
		if !value || settings.remove_trailing_whitespace_on_save { settings.remove_trailing_whitespace_on_save = value }
	}
	if value := bool_property(cfg, 'insert_final_newline') { settings.ensure_final_newline_on_save = value }
	match cfg.values['end_of_line'] {
		'lf' { settings.line_ending = .enforce_lf }
		'crlf' { settings.line_ending = .enforce_crlf }
		else {}
	}
}
pub fn load_from_content(content LanguageSettings) LanguageSettings {
	mut result := content
	if prettier_parser_empty(&result.prettier) { result.prettier.parser = none }
	return result
}
pub fn from_settings(content &SettingsContent) AllLanguageSettings {
	defaults := arc.new(load_from_content(content.defaults.clone()))
	mut languages := map[string]arc.Arc[LanguageSettings]{}
	for name, patch in content.languages {
		mut settings := content.defaults.clone()
		patch.apply(mut settings)
		languages[name] = arc.new(load_from_content(settings))
	}
	mut predictions := content.edit_predictions.clone()
	mut disabled := []DisabledGlob{}
	mut seen := []string{}
	for pattern in content.disabled_globs {
		if pattern in seen { continue }
		seen << pattern.clone()
		expanded := if pattern == '~' { content.home_directory.clone() } else if pattern.starts_with('~/') { content.home_directory + pattern[1..] } else { pattern.clone() }
		glob := compile_glob(&expanded) or { continue }
		disabled << glob
	}
	predictions.disabled_globs = disabled.clone()
	if ollama_empty(&predictions) { predictions.ollama = none }
	if openai_empty(&predictions) { predictions.open_ai_compatible_api = none }
	mut file_types := map[string]FileType{}
	for language, patterns in content.file_types {
		mut matchers := []DisabledGlob{}
		for pattern in patterns {
			glob := compile_glob(&pattern) or { eprintln('Failed to parse a file_types pattern for ${language}. Skipping this pattern: ${err}'); continue }
			matchers << glob
		}
		file_types[language] = FileType{matchers: matchers, patterns: patterns.clone()}
	}
	return AllLanguageSettings{edit_predictions: predictions, defaults: defaults, languages: languages, file_types: file_types}
}

fn prettier_parser_empty(settings &PrettierSettings) bool {
    if parser := settings.parser { return parser.len == 0 }
    return false
}
fn ollama_empty(settings &EditPredictionSettings) bool {
    if value := settings.ollama { return value.model.len == 0 }
    return false
}
fn openai_empty(settings &EditPredictionSettings) bool {
    if value := settings.open_ai_compatible_api { return value.model.len == 0 || value.api_url.len == 0 }
    return false
}
