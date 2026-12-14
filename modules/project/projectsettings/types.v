module projectsettings

import math
import json2
import sync.arc
import encoding.utf8

pub struct NodeBinarySettings implements IClone {
pub:
	path                  ?string
	npm_path              ?string
	ignore_system_version bool
}

pub struct NodeBinaryContent implements IClone {
pub:
	path                  ?string
	npm_path              ?string
	ignore_system_version ?bool
}

pub fn node_binary_from_content(content NodeBinaryContent) NodeBinarySettings {
	return NodeBinarySettings{ path: content.path, npm_path: content.npm_path, ignore_system_version: content.ignore_system_version or { false } }
}

pub struct SessionSettings {
pub:
	restore_unsaved_buffers bool
	trust_all_worktrees     bool
}

pub struct LspNotificationSettings {
pub:
	dismiss_timeout_ms ?u64 = u64(5000)
}

pub fn default_lsp_notifications() LspNotificationSettings { return LspNotificationSettings{} }

pub struct Duration {
pub:
	seconds     u64
	nanoseconds u32
}

pub struct GlobalLspSettings implements IClone {
pub:
	button                 bool = true
	request_timeout        u64  = 120
	max_buffer_line_length u32  = 20000
	notifications          LspNotificationSettings
	semantic_token_rules   string = '{}'
}

pub fn default_global_lsp_settings() GlobalLspSettings { return GlobalLspSettings{} }

// Zero seconds means no timeout; callers can use it without special Option logic.
pub fn (settings &GlobalLspSettings) get_request_timeout() Duration {
	return Duration{ seconds: settings.request_timeout }
}

pub struct OAuthClientSettings implements IClone {
pub:
	client_id     string @[required]
	client_secret ?string
}

pub struct ContextServerCommand implements IClone {
pub:
	command string
	args    []string
	env     map[string]string
}

pub enum ContextServerSource {
	stdio
	http
	extension
}

// Tagged content preserves the active source and all values of the Rust enum.
pub struct ContextServerSettings implements IClone {
pub:
	source        ContextServerSource
	remote        bool
	command       ContextServerCommand
	url           string
	headers       map[string]string
	timeout       ?u64
	oauth         ?OAuthClientSettings
	settings_json string = '{}'
pub mut:
	enabled_flag bool = true
}

pub type ContextServerSettingsContent = ContextServerSettings

pub fn context_server_from_content(content ContextServerSettingsContent) ContextServerSettings {
	return content
}

pub fn (settings ContextServerSettings) into_content() ContextServerSettingsContent {
	return settings
}

pub fn default_extension() ContextServerSettings {
	return ContextServerSettings{ source: .extension }
}

pub fn (settings &ContextServerSettings) enabled() bool { return settings.enabled_flag }

pub fn (mut settings ContextServerSettings) set_enabled(enabled bool) {
	settings.enabled_flag = enabled
}

pub enum DiagnosticSeverity {
	off
	error
	warning
	info
	hint
}

pub enum DiagnosticSeverityContent {
	off
	error
	warning
	info
	hint
	all
}

pub fn (severity DiagnosticSeverity) into_lsp() ?int {
	return match severity {
		.off { none }
		.error { 1 }
		.warning { 2 }
		.info { 3 }
		.hint { 4 }
	}
}

pub fn diagnostic_severity_from_content(value DiagnosticSeverityContent) DiagnosticSeverity {
	return match value {
		.off { .off }
		.error { .error }
		.warning { .warning }
		.info { .info }
		.hint, .all { .hint }
	}
}

pub enum GoToDiagnosticSeverity {
	hint        = 0
	information = 1
	warning     = 2
	error       = 3
}

pub fn goto_severity_from_lsp(severity int) GoToDiagnosticSeverity {
	return match severity {
		2 { .warning }
		3 { .information }
		4 { .hint }
		else { .error }
	}
}

pub fn min_goto_severity() GoToDiagnosticSeverity { return .hint }

pub fn max_goto_severity() GoToDiagnosticSeverity { return .error }

pub struct GoToDiagnosticSeverityFilter {
pub:
	only ?GoToDiagnosticSeverity
	min  GoToDiagnosticSeverity = .hint
	max  GoToDiagnosticSeverity = .error
}

pub fn default_goto_filter() GoToDiagnosticSeverityFilter { return GoToDiagnosticSeverityFilter{} }

pub fn (filter &GoToDiagnosticSeverityFilter) matches(severity int) bool {
	value := goto_severity_from_lsp(severity)
	if only := filter.only { return only == value }
	return int(value) >= int(filter.min) && int(value) <= int(filter.max)
}

pub struct GitEnabledSettings {
pub:
	status bool
	diff   bool
}

pub struct AutoFetchSettings {
pub:
	enabled       bool
	interval_secs u64
}

pub enum GitPathStyle {
	file_name_first
	file_path_first
}

pub fn git_path_style_from_content(value GitPathStyle) GitPathStyle { return value }

pub enum InlineBlameLocation {
	inline
	status_bar
}

pub fn inline_blame_location_from_content(value InlineBlameLocation) InlineBlameLocation {
	return value
}

pub enum GitDateStyle {
	relative
	absolute
}

pub struct InlineBlameSettings {
pub:
	date_style          GitDateStyle
	enabled             bool
	delay_ms            u64
	location            InlineBlameLocation
	padding             u32
	min_column          u32
	show_commit_summary bool
}

pub struct BlameSettings {
pub:
	date_style  GitDateStyle
	show_avatar bool
}

pub struct StashPickerSettings {
pub:
	date_style GitDateStyle
}

pub struct BranchPickerSettings {
pub:
	date_style       GitDateStyle = .relative
	show_author_name bool         = true
}

pub fn default_branch_picker() BranchPickerSettings { return BranchPickerSettings{} }

pub enum DateFormatKind {
	locale
	iso
	custom
}

pub struct CompiledDateFormat implements IClone {
pub:
	strftime string
}

pub struct GitDateFormat {
pub:
	kind   DateFormatKind
	custom ?arc.Arc[CompiledDateFormat]
}

pub fn (format &GitDateFormat) clone() GitDateFormat {
	return GitDateFormat{
		kind:   format.kind
		custom: if value := format.custom {
			value.clone()
		} else {
			none
		}
	}
}

pub struct Timestamp {
pub:
	year         int
	month        int
	day          int
	hour         int
	minute       int
	unix_seconds i64
}

pub interface DateHost {
mut:
	parse_strftime(format &string) !CompiledDateFormat
	format_date(format &CompiledDateFormat, timestamp Timestamp) !string
	warn(message string)
}

pub struct MissingDateHost {}

fn (mut host MissingDateHost) parse_strftime(_ &string) !CompiledDateFormat {
	return error('dependency unavailable: time.format_description.parse_strftime_owned')
}

fn (mut host MissingDateHost) format_date(_ &CompiledDateFormat, _ Timestamp) !string {
	return error('dependency unavailable: time.OffsetDateTime.format')
}

fn (mut host MissingDateHost) warn(message string) { eprintln(message) }

pub fn parse_git_date_format(format &string, mut host DateHost) GitDateFormat {
	if *format == 'locale' || is_blank(format) { return GitDateFormat{} }
	if *format == 'iso' { return GitDateFormat{ kind: .iso } }
	compiled := host.parse_strftime(format) or {
		host.warn('Invalid git.date_format: ${err}')
		return GitDateFormat{}
	}
	return GitDateFormat{ kind: .custom, custom: arc.new(compiled) }
}

pub fn (format &GitDateFormat) format(timestamp Timestamp, mut host DateHost) ?string {
	match format.kind {
		.locale { return none }
		.iso {
			return '${timestamp.year:04}-${timestamp.month:02}-${timestamp.day:02} ${timestamp.hour:02}:${timestamp.minute:02}'
		}
		.custom {
			if custom := format.custom {
				return host.format_date(custom.get(), timestamp) or {
					host.warn(err.msg())
					return none
				}
			}
			return none
		}
	}
}

pub struct GitSettings implements IClone {
pub:
	date_format                GitDateFormat
	enabled                    GitEnabledSettings
	git_gutter                 string
	gutter_debounce            u64
	inline_blame               InlineBlameSettings
	blame                      BlameSettings
	branch_picker              BranchPickerSettings
	stash_picker               StashPickerSettings
	hunk_style                 string
	diff_base                  string
	path_style                 GitPathStyle
	show_stage_restore_buttons bool
	worktree_directory         string
	auto_fetch                 AutoFetchSettings
}

pub fn (settings &GitSettings) inline_blame_delay() ?Duration {
	value := settings.inline_blame.delay_ms
	if value > 0 {
		return Duration{ seconds: value / 1000, nanoseconds: u32(value % 1000) * 1000000 }
	}
	return none
}

pub struct LspPullDiagnosticsSettings {
pub:
	enabled     bool
	debounce_ms u64
}

pub struct InlineDiagnosticsSettings {
pub:
	enabled            bool
	update_debounce_ms u64
	padding            u32
	min_column         u32
	max_severity       ?DiagnosticSeverity
}

pub struct DiagnosticsSettings {
pub:
	button               bool
	include_warnings     bool
	lsp_pull_diagnostics LspPullDiagnosticsSettings
	inline               InlineDiagnosticsSettings
}

pub struct DapBinary implements IClone {
pub:
	custom ?string
}

pub struct DapSettings implements IClone {
pub:
	binary DapBinary
	args   ?[]string
	env    ?map[string]string
}

pub struct DapSettingsContent implements IClone {
pub:
	binary ?string
	args   ?[]string
	env    ?map[string]string
}

pub fn dap_from_content(content DapSettingsContent) DapSettings {
	return DapSettings{ binary: DapBinary{ custom: content.binary }, args: content.args, env: content.env }
}

pub struct LspSettings implements IClone {
pub:
	json string
}

pub struct ProjectSettings implements IClone {
pub:
	lsp                    map[string]LspSettings
	global_lsp_settings    GlobalLspSettings
	dap                    map[string]DapSettings
	context_servers        map[string]ContextServerSettings
	context_server_timeout u64
	diagnostics            DiagnosticsSettings
	git                    GitSettings
	node                   NodeBinarySettings
	load_direnv            string
	session                SessionSettings
}

// Content types below model the borrowed, already-default-merged SettingsContent.
// Required Option fields retain Rust unwrap behavior through explicit failures.
pub struct GlobalLspContent implements IClone {
pub:
	button                 ?bool
	request_timeout        ?u64
	max_buffer_line_length ?u32
	notifications          ?LspNotificationSettings
	semantic_token_rules   ?string
}

pub struct DiagnosticsContent {
pub:
	button               ?bool
	include_warnings     ?bool
	lsp_pull_diagnostics ?LspPullContent
	inline               ?InlineDiagnosticsContent
}

pub struct LspPullContent {
pub:
	enabled     ?bool
	debounce_ms ?u64
}

pub struct InlineDiagnosticsContent {
pub:
	enabled            ?bool
	update_debounce_ms ?u64
	padding            ?u32
	min_column         ?u32
	max_severity       ?DiagnosticSeverityContent
}

pub struct GitContent implements IClone {
pub:
	date_format                ?string
	enabled                    ?GitEnabledSettings
	git_gutter                 ?string
	gutter_debounce            ?u64
	inline_blame               ?InlineBlameSettings
	blame                      ?BlameSettings
	branch_picker              ?BranchPickerSettings
	stash_picker               ?StashPickerSettings
	hunk_style                 ?string
	diff_base                  ?string
	path_style                 ?GitPathStyle
	show_stage_restore_buttons ?bool
	worktree_directory         ?string
	auto_fetch                 ?AutoFetchContent
}

pub struct AutoFetchContent {
pub:
	enabled       ?bool
	interval_secs ?u64
}

pub struct SessionContent {
pub:
	restore_unsaved_buffers ?bool
	trust_all_worktrees     ?bool
}

pub struct ProjectContent implements IClone {
pub:
	context_servers        map[string]ContextServerSettings
	context_server_timeout ?u64
	lsp                    map[string]LspSettings
	dap                    map[string]DapSettingsContent
	load_direnv            ?string
}

pub struct SettingsContent implements IClone {
pub:
	project             ProjectContent
	diagnostics         ?DiagnosticsContent
	git                 ?GitContent
	global_lsp_settings ?GlobalLspContent
	node                ?NodeBinaryContent
	session             ?SessionContent
}

pub fn from_settings(content &SettingsContent, mut host DateHost) ProjectSettings {
	diagnostics := content.diagnostics or { panic('missing diagnostics defaults') }
	pull := diagnostics.lsp_pull_diagnostics or { panic('missing diagnostics.lsp_pull_diagnostics defaults') }
	inline := diagnostics.inline or { panic('missing diagnostics.inline defaults') }
	git := content.git or { panic('missing git defaults') }
	date := git.date_format or { panic('missing git.date_format defaults') }
	auto := git.auto_fetch or { AutoFetchContent{} }
	global := content.global_lsp_settings or { panic('missing global_lsp_settings defaults') }
	node := content.node or { panic('missing node defaults') }
	session := content.session or { panic('missing session defaults') }
	mut contexts := map[string]ContextServerSettings{}
	for key, value in content.project.context_servers { contexts[key] = value.clone() }
	mut dap := map[string]DapSettings{}
	for key, value in content.project.dap { dap[key] = dap_from_content(value.clone()) }
	return ProjectSettings{
		context_servers:        contexts
		context_server_timeout: content.project.context_server_timeout or { 60 }
		lsp:                    content.project.lsp.clone()
		dap:                    dap
		global_lsp_settings:    GlobalLspSettings{
			button:                 global.button or { panic('missing global_lsp_settings.button') }
			request_timeout:        global.request_timeout or { panic('missing global_lsp_settings.request_timeout') }
			max_buffer_line_length: global.max_buffer_line_length or { panic('missing global_lsp_settings.max_buffer_line_length') }
			notifications:          global.notifications or { panic('missing global_lsp_settings.notifications') }
			semantic_token_rules:   global.semantic_token_rules or { panic('missing global_lsp_settings.semantic_token_rules') }
		}
		diagnostics:            DiagnosticsSettings{
			button:               diagnostics.button or { panic('missing diagnostics.button') }
			include_warnings:     diagnostics.include_warnings or { panic('missing diagnostics.include_warnings') }
			lsp_pull_diagnostics: LspPullDiagnosticsSettings{ enabled: pull.enabled or { panic('missing pull.enabled') }, debounce_ms: pull.debounce_ms or { panic('missing pull.debounce_ms') } }
			inline:               InlineDiagnosticsSettings{
				enabled:            inline.enabled or { panic('missing inline.enabled') }
				update_debounce_ms: inline.update_debounce_ms or { panic('missing inline.update_debounce_ms') }
				padding:            inline.padding or { panic('missing inline.padding') }
				min_column:         inline.min_column or { panic('missing inline.min_column') }
				max_severity:       if severity := inline.max_severity {
					diagnostic_severity_from_content(severity)
				} else {
					none
				}
			}
		}
		git:                    GitSettings{
			date_format:                parse_git_date_format(&date, mut host)
			enabled:                    git.enabled or { panic('missing git.enabled') }
			git_gutter:                 git.git_gutter or { panic('missing git.git_gutter') }
			gutter_debounce:            git.gutter_debounce or { 0 }
			inline_blame:               git.inline_blame or { panic('missing git.inline_blame') }
			blame:                      git.blame or { panic('missing git.blame') }
			branch_picker:              git.branch_picker or { panic('missing git.branch_picker') }
			stash_picker:               git.stash_picker or { panic('missing git.stash_picker') }
			hunk_style:                 git.hunk_style or { panic('missing git.hunk_style') }
			diff_base:                  git.diff_base or { 'head' }
			path_style:                 git.path_style or { panic('missing git.path_style') }
			show_stage_restore_buttons: git.show_stage_restore_buttons or { true }
			worktree_directory:         git.worktree_directory or { '../worktrees' }
			auto_fetch:                 AutoFetchSettings{ enabled: auto.enabled or { false }, interval_secs: math.max(auto.interval_secs or { 60 }, 15) }
		}
		node:                   node_binary_from_content(node.clone())
		load_direnv:            content.project.load_direnv or { panic('missing load_direnv') }
		session:                SessionSettings{ restore_unsaved_buffers: session.restore_unsaved_buffers or { panic('missing restore_unsaved_buffers') }, trust_all_worktrees: session.trust_all_worktrees or { panic('missing trust_all_worktrees') } }
	}
}

struct ContextServerHeader {
	source  string @[required]
	enabled bool = true
}

struct ContextServerRemote {
	remote bool
}

struct ExtensionSettingsWire {
	remote   bool
	settings string @[raw; required]
}

pub fn context_server_from_json(text &string) !ContextServerSettings {
	header := json2.decode[ContextServerHeader](text, strict: true)!
	match header.source {
		'stdio' {
			remote := json2.decode[ContextServerRemote](text, strict: true)!
			command := json2.decode[ContextServerCommand](text, strict: true)!
			return ContextServerSettings{ source: .stdio, enabled_flag: header.enabled, remote: remote.remote, command: command }
		}
		'extension' {
			// Raw JSON retains serde_json::Value integer precision and arbitrary keys.
			settings := json2.decode[ExtensionSettingsWire](text, strict: true)!
			return ContextServerSettings{ source: .extension, enabled_flag: header.enabled, remote: settings.remote, settings_json: settings.settings }
		}
		'http' {
			data := json2.decode[HttpContent](text, strict: true)!
			// A missing headers field defaults to {}, while explicit null is invalid.
			// Decode the raw field separately because json2 clears null struct maps
			// before applying strict mode. Rust's HashMap rejects explicit null.
			headers := json2.decode[map[string]string](data.headers, strict: true)!
			mut timeout := ?u64(none)
			if data.timeout != 'null' {
				// Strict numeric conversion still accepts 1.0 and 1e0 in json2.
				// serde's Option<u64> requires an unsigned integer JSON token.
				for digit in data.timeout {
					if digit < `0` || digit > `9` {
						return error('HTTP context server timeout must be an unsigned integer or null')
					}
				}
				timeout = json2.decode[u64](data.timeout, strict: true)!
			}
			return ContextServerSettings{ source: .http, enabled_flag: header.enabled, url: data.url, headers: headers, timeout: timeout, oauth: data.oauth }
		}
		else { return error('unknown context server source: ${header.source}') }
	}
}

struct HttpContent {
	url     string          @[required]
	headers string = '{}'   @[raw]
	timeout string = 'null' @[raw]
	oauth   ?OAuthClientSettings
}

pub fn context_server_to_json(settings &ContextServerSettings) string {
	mut fields := ['"source":' + json2.encode(settings.source.str()),
		'"enabled":' + settings.enabled_flag.str()]
	match settings.source {
		.stdio {
			fields << '"remote":' + settings.remote.str()
			command := json2.encode(&settings.command)
			fields << command[1..command.len - 1].clone()
		}
		.extension {
			fields << '"remote":' + settings.remote.str()
			fields << '"settings":' + settings.settings_json
		}
		.http {
			fields << '"url":' + json2.encode(settings.url)
			if settings.headers.len > 0 { fields << '"headers":' + json2.encode(settings.headers) }
			fields << '"timeout":' + if timeout := settings.timeout {
				timeout.str()
			} else {
				'null'
			}
			if oauth := settings.oauth {
				mut entries := ['"client_id":' + json2.encode(oauth.client_id)]
				if secret := oauth.client_secret {
					entries << '"client_secret":' + json2.encode(secret)
				}
				fields << '"oauth":{' + entries.join(',') + '}'
			}
		}
	}
	return '{' + fields.join(',') + '}'
}

fn is_blank(text &string) bool {
	for c in text.runes() { if !utf8.is_space(c) { return false } }
	return true
}
