// Zed crates/feedback/src/feedback.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module feedbackactions

import strings

fn percent_encode(text &string) string {
	mut out := strings.new_builder(text.len)
	hex := '0123456789ABCDEF'
	for b in text.bytes() {
		if (b >= `a` && b <= `z`) || (b >= `A` && b <= `Z`) || (b >= `0` && b <= `9`) || b in [`-`, `_`, `.`, `~`] {
			out.write_u8(b)
		} else {
			out.write_u8(`%`)
			out.write_u8(hex[b >> 4])
			out.write_u8(hex[b & 15])
		}
	}
	return out.str()
}

pub enum Action {
	copy_system_specs
	// Opens the Zed repository on GitHub.
	open_zed_repo
	// Copies installed extensions to the clipboard for bug reports.
	copy_installed_extensions
	request_feature
	file_bug_report
	email_zed
}
pub const zed_repo_url = 'https://github.com/zed-industries/zed'
pub const request_feature_url = 'https://github.com/zed-industries/zed/discussions/new/choose'
pub fn file_bug_report_url(specs &string) string {
	encoded := percent_encode(specs)
	return 'https://github.com/zed-industries/zed/issues/new?template=10_bug_report.yml&environment=${encoded}'
}
pub fn email_body(specs &string) string {
	body := '\n\nSystem Information:\n\n${*specs}'
	return percent_encode(&body)
}
pub fn email_zed_url(specs &string) string { return 'mailto:hi@zed.dev?body=${email_body(specs)}' }

pub struct ExtensionEntry {
pub:
	id string
	name string
	version string
	dev bool
}
pub fn format_installed_extensions_for_clipboard(entries &[]ExtensionEntry) string {
	mut lines := []string{cap: entries.len}
	for i in 0 .. entries.len {
		e := &(*entries)[i]
		suffix := if e.dev { ' (dev)' } else { '' }
		lines << '- ${e.name} (${e.id}) v${e.version}${suffix}'
	}
	lines.sort()
	if lines.len == 0 { return 'No extensions installed.' }
	return 'Installed extensions (${lines.len}):\n${lines.join('\n')}'
}

// Native V UI application handles clipboard, URLs, system specs and prompts.
// The source's asynchronous actions must be scheduled by the UI host.
pub interface FeedbackHost {
	system_specs() !string
	installed_extensions() []ExtensionEntry
mut:
	observe_workspaces()
	register_action(workspace u64, action Action)
	write_clipboard(text string)
	prompt_info(title &string, detail &string)
	open_url(url &string)
}
pub fn init(mut host FeedbackHost) { host.observe_workspaces() }
pub fn register_workspace(workspace u64, mut host FeedbackHost) {
	for action in [Action.copy_system_specs, .copy_installed_extensions, .request_feature, .file_bug_report, .email_zed, .open_zed_repo] {
		host.register_action(workspace, action)
	}
}
pub fn dispatch(action Action, mut host FeedbackHost) ! {
	match action {
		.copy_system_specs {
			specs := host.system_specs()!
			host.write_clipboard(specs.clone())
			title := 'Copied into clipboard'
			host.prompt_info(&title, &specs)
		}
		.copy_installed_extensions {
			entries := host.installed_extensions()
			text := format_installed_extensions_for_clipboard(&entries)
			host.write_clipboard(text.clone())
			title := 'Copied into clipboard'
			host.prompt_info(&title, &text)
		}
		.request_feature { url := request_feature_url; host.open_url(&url) }
		.file_bug_report {
			specs := host.system_specs()!
			url := file_bug_report_url(&specs)
			host.open_url(&url)
		}
		.email_zed {
			specs := host.system_specs()!
			url := email_zed_url(&specs)
			host.open_url(&url)
		}
		.open_zed_repo { url := zed_repo_url; host.open_url(&url) }
	}
}
