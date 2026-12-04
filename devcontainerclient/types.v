// SPDX-License-Identifier: GPL-3.0-or-later
module devcontainerclient

pub enum ToggleState {
	unselected
	selected
	indeterminate
}

pub struct OptionalBool {
pub:
	present bool
	value   bool
}

pub struct SettingsContent {
pub:
	use_podman   OptionalBool
	use_buildkit OptionalBool
}

pub struct DevContainerSettings {
pub:
	use_podman   bool
	use_buildkit OptionalBool
}

pub fn settings_from_content(content &SettingsContent) DevContainerSettings {
	return DevContainerSettings{ use_podman: content.use_podman.present && content.use_podman.value, use_buildkit: content.use_buildkit }
}

pub struct TemplateOptions implements Owned, IClone {
pub:
	option_type   string
	description   []string
	proposals     [][]string
	enum_values   [][]string
	default_value string
}

pub fn (option &TemplateOptions) clone() TemplateOptions {
	return TemplateOptions{ option_type: option.option_type.clone(), description: option.description.clone(), proposals: option.proposals.clone(), enum_values: option.enum_values.clone(), default_value: option.default_value.clone() }
}

pub fn (option &TemplateOptions) possible_values() []string {
	if option.option_type == 'string' {
		if option.enum_values.len > 0 { return option.enum_values[0].clone() }
		if option.proposals.len > 0 { return option.proposals[0].clone() }
		return [option.default_value.clone()]
	}
	if option.default_value == 'true' { return ['true'.clone(), 'false'.clone()] }
	return ['false'.clone(), 'true'.clone()]
}

pub enum ScalarKind {
	string
	boolean
	other
}

pub struct DeserializedScalar implements Owned {
pub:
	kind    ScalarKind
	text    string
	boolean bool
}

pub fn deserialize_string_or_bool(value DeserializedScalar) !string {
	return match value.kind {
		.string { value.text }
		.boolean { value.boolean.str() }
		.other { return error('data did not match any variant of untagged enum StringOrBool') }
	}
}

pub struct NamedOption implements Owned, IClone {
pub:
	name   string
	option TemplateOptions
}

pub fn (option &NamedOption) clone() NamedOption {
	return NamedOption{ name: option.name.clone(), option: option.option.clone() }
}

pub struct OptionMap implements Owned, IClone {
pub:
	entries []NamedOption
}

pub fn (options &OptionMap) clone() OptionMap {
	mut entries := []NamedOption{}
	for i in 0 .. options.entries.len { entries << options.entries[i].clone() }
	return OptionMap{ entries: entries }
}

pub struct DevContainerTemplate implements Owned, IClone {
pub:
	id      string
	name    string
	options []OptionMap
pub mut:
	source_repository []string
}

pub fn (template &DevContainerTemplate) clone() DevContainerTemplate {
	mut options := []OptionMap{}
	for i in 0 .. template.options.len { options << template.options[i].clone() }
	return DevContainerTemplate{ id: template.id.clone(), name: template.name.clone(), options: options, source_repository: template.source_repository.clone() }
}

pub fn (template &DevContainerTemplate) equals(other &DevContainerTemplate) bool {
	if template.id != other.id || template.name != other.name || template.source_repository != other.source_repository || template.options.len != other.options.len {
		return false
	}
	if template.options.len == 0 { return true }
	left := &template.options[0].entries
	right := &other.options[0].entries
	if left.len != right.len { return false }
	for i in 0 .. left.len {
		mut found := false
		for j in 0 .. right.len {
			if (*left)[i].name == (*right)[j].name && (*left)[i].option == (*right)[j].option {
				found = true
				break
			}
		}
		if !found { return false }
	}
	return true
}

pub struct DevContainerFeature implements Owned, IClone {
pub:
	id      string
	version string
	name    string
pub mut:
	source_repository []string
}

pub fn (feature &DevContainerFeature) clone() DevContainerFeature {
	return DevContainerFeature{ id: feature.id.clone(), version: feature.version.clone(), name: feature.name.clone(), source_repository: feature.source_repository.clone() }
}

pub fn (feature &DevContainerFeature) equals(other &DevContainerFeature) bool {
	return feature.id == other.id && feature.version == other.version && feature.name == other.name && feature.source_repository == other.source_repository
}

pub fn (feature &DevContainerFeature) major_version() string {
	if feature.version.len == 0 || feature.version[0] >= 0x80 { return ''.clone() }
	return feature.version[..1].clone()
}

pub struct NavigableOption implements Owned, IClone {
pub:
	value string
	focus Object
}

pub fn (option &NavigableOption) clone() NavigableOption {
	return NavigableOption{ value: option.value.clone(), focus: option.focus.clone() }
}

pub struct TemplateOptionSelection implements Owned, IClone {
pub:
	option_name       string
	description       string
	navigable_options []NavigableOption
}

pub fn (option &TemplateOptionSelection) clone() TemplateOptionSelection {
	mut entries := []NavigableOption{}
	for i in 0 .. option.navigable_options.len { entries << option.navigable_options[i].clone() }
	return TemplateOptionSelection{ option_name: option.option_name.clone(), description: option.description.clone(), navigable_options: entries }
}

pub struct TemplateEntry implements Owned, IClone {
pub:
	template DevContainerTemplate
pub mut:
	options_selected     map[string]string
	current_option_index int
	current_option       []TemplateOptionSelection
	features_selected    []DevContainerFeature
}

pub fn new_template_entry(template DevContainerTemplate) TemplateEntry {
	return TemplateEntry{ template: template }
}

pub fn (entry &TemplateEntry) clone() TemplateEntry {
	mut options := []TemplateOptionSelection{}
	for i in 0 .. entry.current_option.len { options << entry.current_option[i].clone() }
	mut features := []DevContainerFeature{}
	for i in 0 .. entry.features_selected.len { features << entry.features_selected[i].clone() }
	return TemplateEntry{ template: entry.template.clone(), options_selected: entry.options_selected.clone(), current_option_index: entry.current_option_index, current_option: options, features_selected: features }
}

pub fn (entry &TemplateEntry) equals(other &TemplateEntry) bool {
	return entry.template.equals(&other.template)
}

pub fn (entry &TemplateEntry) str() string {
	return 'TemplateEntry { template: ${entry.template} }'
}

pub struct FeatureEntry implements Owned, IClone {
pub:
	feature DevContainerFeature
pub mut:
	toggle_state ToggleState
}

pub fn (entry &FeatureEntry) clone() FeatureEntry {
	return FeatureEntry{ feature: entry.feature.clone(), toggle_state: entry.toggle_state }
}

pub fn (entry &FeatureEntry) equals(other &FeatureEntry) bool {
	return entry.feature.equals(&other.feature)
}

pub fn (entry &FeatureEntry) str() string { return 'FeatureEntry { feature: ${entry.feature} }' }

pub enum DevErrorKind {
	template_apply_failed
	external
}

pub struct DevContainerError implements Owned, IClone {
pub:
	kind   DevErrorKind
	detail string
}

pub fn (error_value &DevContainerError) clone() DevContainerError {
	return DevContainerError{ kind: error_value.kind, detail: error_value.detail.clone() }
}

pub fn (error_value &DevContainerError) str() string { return error_value.detail.clone() }

pub struct DevContainerTemplatesResponse implements Owned {
pub mut:
	templates []DevContainerTemplate
}

pub struct DevContainerFeaturesResponse implements Owned {
pub mut:
	features []DevContainerFeature
}

pub struct RawEnvironmentEntry implements Owned {
pub:
	name  string
	value string
}

pub struct OciManifest implements Owned {
pub:
	layers []string
}

pub struct WorktreeInfo implements Owned {
pub:
	object            Object
	root_present      bool
	root_is_directory bool
}

pub struct AppliedFiles implements Owned {
pub:
	project_files []string
}
