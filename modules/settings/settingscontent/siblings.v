// SPDX-License-Identifier: GPL-3.0-or-later
module settingscontent

import modules.settings.languagecontent
import modules.settings.settingsoverrides
import modules.settings.themecontent

// Required typed codec contracts for untranslated siblings. Project's language
// settings use the real port; its external payload excludes those owned fields.
pub struct ExternalValue implements IClone {
pub:
	kind              ExternalKind
	raw               string = '{}'
	default_requested bool   = true
}

pub struct ExternalDecoded implements IClone {
pub:
	value  ExternalValue
	issues []string
}

pub interface SiblingCodecs {
	decode(kind ExternalKind, source &string, recover bool) !ExternalDecoded
	encode(value &ExternalValue) string
	merge(value &ExternalValue, other &ExternalValue) ExternalValue
	schema(kind ExternalKind) string
}

pub fn external_default(kind ExternalKind) ExternalValue { return ExternalValue{ kind: kind } }

pub struct ProjectSettingsContent implements IClone {
pub mut:
	all_languages languagecontent.AllLanguageSettingsContent
	external      ExternalValue = external_default(.project_settings_content)
}

fn decode_project_settings_content(source &string, host &SiblingCodecs, mut context DecodeContext) !ProjectSettingsContent {
	decoded := host.decode(.project_settings_content, source, context.recover)!
	context.issues << decoded.issues.clone()
	return ProjectSettingsContent{ all_languages: decode_all_language_settings_content(source, mut context)!, external: decoded.value.clone() }
}

pub fn (value &ProjectSettingsContent) to_json(host &SiblingCodecs) string {
	first := host.encode(&value.external)
	second := value.all_languages.to_json()
	return combine_objects(&first, &second)
}

pub fn (mut value ProjectSettingsContent) merge_from(other &ProjectSettingsContent, host &SiblingCodecs) {
	value.external = host.merge(&value.external, &other.external)
	value.all_languages.merge_from(&other.all_languages)
}

pub fn (mut value SettingsContent) languages_mut() &map[string]languagecontent.LanguageSettingsContent {
	return &value.project.all_languages.languages.values
}

fn decode_all_language_settings_content(source &string, mut context DecodeContext) !languagecontent.AllLanguageSettingsContent {
	if !context.recover { return languagecontent.all_language_settings_content_from_json(source) }
	result := languagecontent.parse_all_language_settings_content(source)
	context.issues << result.issues.clone()
	return result.clone_value() or { return error(result.issues.join('\n')) }
}

fn decode_copilot_settings_content(source &string, mut context DecodeContext) !languagecontent.CopilotSettingsContent {
	if !context.recover { return languagecontent.copilot_settings_content_from_json(source) }
	result := languagecontent.parse_copilot_settings_content(source)
	context.issues << result.issues.clone()
	return result.clone_value() or { return error(result.issues.join('\n')) }
}

fn decode_theme_settings_content(source &string, mut context DecodeContext) !themecontent.ThemeSettingsContent {
	if !context.recover { return themecontent.theme_settings_content_from_json(source) }
	result := themecontent.theme_settings_content_from_json_recover(source)!
	context.issues << result.issues.clone()
	return result.value.clone()
}

fn decode_box_settings_content(source &string, host &SiblingCodecs, mut context DecodeContext) !Box[SettingsContent] {
	return boxed(decode_settings_content(source, host, mut context)!)
}

fn decode_box_theme_settings_content(source &string, _ &SiblingCodecs, mut context DecodeContext) !Box[themecontent.ThemeSettingsContent] {
	return boxed(decode_theme_settings_content(source, mut context)!)
}

pub const release_channel_override_keys = settingsoverrides.release_channel_override_keys
pub const platform_override_keys = settingsoverrides.platform_override_keys

pub fn (value &'a ReleaseChannelOverrides) get_by_key['a](key &string) ?&'a SettingsContent {
	match *key {
		'dev' { return value.dev?.as_ref() }
		'nightly' { return value.nightly?.as_ref() }
		'preview' { return value.preview?.as_ref() }
		'stable' { return value.stable?.as_ref() }
		else {}
	}
	return none
}

pub fn (value &'a PlatformOverrides) get_by_key['a](key &string) ?&'a SettingsContent {
	match *key {
		'macos' { return value.macos?.as_ref() }
		'linux' { return value.linux?.as_ref() }
		'windows' { return value.windows?.as_ref() }
		else {}
	}
	return none
}

pub struct ProfileEntry implements IClone {
pub mut:
	name     string
	settings SettingsProfile
}

pub struct Profiles implements IClone {
pub mut:
	entries []ProfileEntry
}

pub fn (mut profiles Profiles) insert(name string, settings SettingsProfile) {
	for index in 0 .. profiles.entries.len {
		if profiles.entries[index].name == name {
			profiles.entries[index] = ProfileEntry{ name: name, settings: settings }
			return
		}
	}
	profiles.entries << ProfileEntry{ name: name, settings: settings }
}

fn decode_profiles(source &string, host &SiblingCodecs, mut context DecodeContext) !Profiles {
	mut result := Profiles{}
	for member in json_members(source, json_root_span(source)!)! {
		raw := (*source)[member.value.start..member.value.end]
		result.insert(member.name.clone(), decode_settings_profile(&raw, host, mut context)!)
	}
	return result
}

pub fn (value &Profiles) to_json(host &SiblingCodecs) string {
	mut result := []string{}
	for entry in &value.entries {
		result << quote_text(&entry.name) + ':' + entry.settings.to_json(host)
	}
	return '{' + result.join(',') + '}'
}

pub fn (mut value Profiles) merge_from(other &Profiles, host &SiblingCodecs) {
	for entry in &other.entries {
		mut found := false
		for index in 0 .. value.entries.len {
			if value.entries[index].name == entry.name {
				value.entries[index].settings.merge_from(&entry.settings, host)
				found = true
				break
			}
		}
		if !found { value.entries << entry.clone() }
	}
}

pub struct RemoteProjectSet implements IClone {
pub mut:
	values []RemoteProject
}

fn compare_projects(left &RemoteProject, right &RemoteProject) int {
	limit := if left.paths.len < right.paths.len { left.paths.len } else { right.paths.len }
	for index in 0 .. limit {
		if left.paths[index] < right.paths[index] { return -1 }
		if left.paths[index] > right.paths[index] { return 1 }
	}
	return if left.paths.len < right.paths.len {
		-1
	} else if left.paths.len > right.paths.len {
		1
	} else {
		0
	}
}

pub fn (left &RemoteProject) < (right &RemoteProject) bool {
	return compare_projects(left, right) < 0
}

pub fn (mut value RemoteProjectSet) insert(project RemoteProject) {
	for index in 0 .. value.values.len {
		order := compare_projects(&project, &value.values[index])
		if order == 0 { return }
		if order < 0 {
			value.values.insert(index, project)
			return
		}
	}
	value.values << project
}

fn decode_remote_project_set(source &string, host &SiblingCodecs, mut context DecodeContext) !RemoteProjectSet {
	mut result := RemoteProjectSet{}
	for span in json_array_spans(source, json_root_span(source)!)! {
		raw := (*source)[span.start..span.end]
		result.insert(decode_remote_project(&raw, host, mut context)!)
	}
	return result
}

pub fn (value &RemoteProjectSet) to_json(host &SiblingCodecs) string {
	mut result := []string{}
	for project in &value.values { result << project.to_json(host) }
	return '[' + result.join(',') + ']'
}

pub fn (mut value RemoteProjectSet) merge_from(other &RemoteProjectSet, _ &SiblingCodecs) {
	for project in &other.values { value.insert(project.clone()) }
}
