// SPDX-License-Identifier: GPL-3.0-or-later
module settingscontent

// The three zero-size parser types replace Rust's associated trait functions;
// their distinct result types preserve Some(None) for Option<SettingsContent>.
pub interface RootUserSettings[T] {
	parse_json(source &string, host &SiblingCodecs) Parsed[T]
	parse_json_with_comments(source &string, host &SiblingCodecs) !T
}

pub fn parse_json[T](parser RootUserSettings[T], source &string, host &SiblingCodecs) Parsed[T] {
	return parser.parse_json(source, host)
}

pub fn parse_json_with_comments[T](parser RootUserSettings[T], source &string, host &SiblingCodecs) !T {
	return parser.parse_json_with_comments(source, host)
}

pub struct SettingsParser {}

pub struct OptionalSettingsParser {}

pub struct UserSettingsParser {}

pub struct OptionalSettingsContent implements IClone {
pub mut:
	values []SettingsContent
}

pub fn (parser SettingsParser) parse_json(source &string, host &SiblingCodecs) Parsed[SettingsContent] {
	clean := clean_jsonc(source, true) or { return Parsed[SettingsContent]{ status: ParseStatus{ kind: .failed, error: err.msg() } } }
	mut context := DecodeContext{ recover: true }
	value := decode_settings_content(&clean, host, mut context) or { return Parsed[SettingsContent]{ status: ParseStatus{ kind: .failed, error: err.msg() } } }
	return Parsed[SettingsContent]{ payload: [value], status: status_from_issues(&context.issues) }
}

pub fn (_ SettingsParser) parse_json_with_comments(source &string, host &SiblingCodecs) !SettingsContent {
	clean := clean_jsonc(source, false)!
	return settings_content_from_json(&clean, host)
}

pub fn (_ OptionalSettingsParser) parse_json(source &string, host &SiblingCodecs) Parsed[OptionalSettingsContent] {
	clean := clean_jsonc(source, true) or { return Parsed[OptionalSettingsContent]{ status: ParseStatus{ kind: .failed, error: err.msg() } } }
	if clean == 'null' {
		return Parsed[OptionalSettingsContent]{ payload: [OptionalSettingsContent{}] }
	}
	mut context := DecodeContext{ recover: true }
	value := decode_settings_content(&clean, host, mut context) or { return Parsed[OptionalSettingsContent]{ status: ParseStatus{ kind: .failed, error: err.msg() } } }
	return Parsed[OptionalSettingsContent]{ payload: [OptionalSettingsContent{ values: [value] }], status: status_from_issues(&context.issues) }
}

pub fn (_ OptionalSettingsParser) parse_json_with_comments(source &string, host &SiblingCodecs) !OptionalSettingsContent {
	clean := clean_jsonc(source, false)!
	if clean == 'null' { return OptionalSettingsContent{} }
	return OptionalSettingsContent{ values: [settings_content_from_json(&clean, host)!] }
}

pub fn (_ UserSettingsParser) parse_json(source &string, host &SiblingCodecs) Parsed[UserSettingsContent] {
	clean := clean_jsonc(source, true) or { return Parsed[UserSettingsContent]{ status: ParseStatus{ kind: .failed, error: err.msg() } } }
	mut context := DecodeContext{ recover: true }
	value := decode_user_settings_content(&clean, host, mut context) or { return Parsed[UserSettingsContent]{ status: ParseStatus{ kind: .failed, error: err.msg() } } }
	return Parsed[UserSettingsContent]{ payload: [value], status: status_from_issues(&context.issues) }
}

pub fn (_ UserSettingsParser) parse_json_with_comments(source &string, host &SiblingCodecs) !UserSettingsContent {
	clean := clean_jsonc(source, false)!
	return user_settings_content_from_json(&clean, host)
}

fn status_from_issues(issues &[]string) ParseStatus {
	return if issues.len == 0 {
		ParseStatus{}
	} else {
		ParseStatus{ kind: .failed, error: issues.join('\n') }
	}
}
