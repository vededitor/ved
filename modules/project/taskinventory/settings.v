// SPDX-License-Identifier: GPL-3.0-or-later
module taskinventory

pub fn new_inventory_for[T](kind ContentsKind) InventoryFor[T] { return InventoryFor[T]{ kind: kind } }
fn basename(path &string) string { return path.all_after_last('/') }
pub fn (settings &InventoryFor[T]) worktree_scenarios[T](id u64) []Sourced[T] {
	mut has_zed := false
	for entry in settings.entries { if entry.worktree == ?u64(id) && basename(&entry.directory) == '.zed' { has_zed = true; break } }
	mut values := []Sourced[T]{}
	label := if settings.kind == .tasks { 'tasks' } else { 'debug scenarios' }
	for entry in settings.entries {
		if entry.worktree != ?u64(id) || (has_zed && basename(&entry.directory) == '.vscode') { continue }
		for value in entry.contents {
			values << Sourced[T]{ kind: TaskSourceKind{ kind: .worktree, worktree_id: id, directory: entry.relative.clone(), id_base: 'local worktree ${label} from directory "${entry.directory}"' }, value: value.clone() }
		}
	}
	return values
}
pub fn (settings &InventoryFor[T]) global_scenarios[T]() []Sourced[T] {
	mut values := []Sourced[T]{}
	file := if settings.kind == .tasks { 'tasks.json' } else { 'debug.json' }
	for entry in settings.entries {
		if entry.worktree != none { continue }
		for value in entry.contents {
			values << Sourced[T]{ kind: TaskSourceKind{ kind: .abs_path, abs_path: entry.directory.clone(), path_native: entry.path_native.clone(), id_base: 'global ${file}' }, value: value.clone() }
		}
	}
	return values
}
fn (mut settings InventoryFor[T]) replace[T](location &SettingsLocation, values []T) {
	for i := settings.entries.len - 1; i >= 0; i-- {
		entry := &settings.entries[i]
		if entry.worktree == location.worktree && entry.directory == location.path && entry.path_native == location.path_native { settings.entries.delete(i) }
	}
	if location.worktree == none || values.len > 0 { settings.entries << SettingsEntry[T]{ worktree: location.worktree, directory: location.path.clone(), relative: relative_path(location.path.clone()), path_native: location.path_native.clone(), contents: values } }
}
pub fn (inventory &Inventory) global_templates_from_settings() []Sourced[TaskTemplate] { return inventory.templates_from_settings.global_scenarios() }
pub fn (inventory &Inventory) global_debug_scenarios_from_settings() []Sourced[DebugScenario] { return inventory.scenarios_from_settings.global_scenarios() }
pub fn (inventory &Inventory) worktree_scenarios_from_settings(id u64) []Sourced[DebugScenario] { return inventory.scenarios_from_settings.worktree_scenarios(id) }
pub fn (inventory &Inventory) worktree_templates_from_settings(id u64) []Sourced[TaskTemplate] { return inventory.templates_from_settings.worktree_scenarios(id) }
fn updated_source(kind &TaskSourceKind, location &SettingsLocation) bool {
	if id := location.worktree { return kind.kind == .worktree && kind.worktree_id == id && kind.directory.get().value == location.path }
	return kind.kind == .abs_path && kind.abs_path == location.path && kind.path_native == location.path_native
}
pub fn (mut inventory Inventory) retain_unchanged_tasks(location &SettingsLocation, templates &[]TaskTemplate, host &Host) {
	for i := inventory.last_scheduled_tasks.len - 1; i >= 0; i-- {
		item := &inventory.last_scheduled_tasks[i]
		if !updated_source(&item.kind, location) { continue }
		mut found := false
		for template in templates { if host.templates_equal(&item.value.original, template) { found = true; break } }
		if !found { inventory.last_scheduled_tasks.delete(i) }
	}
}
fn settings_error(kind ContentsKind, location &SettingsLocation, message string) IError {
	file := if kind == .tasks { 'tasks.json' } else { 'debug.json' }
	path := if location.worktree == none { location.path.clone() } else { '${location.path}/${file}' }
	return InvalidSettingsError{ kind: kind, path: path, detail: message }
}
/// Updates in-memory task metadata from the JSON string given.
/// Will fail if the JSON is not a valid array of objects, but will continue if any object will not parse into a [`TaskTemplate`].
///
/// Global tasks are updated for no worktree provided, otherwise the worktree metadata for a given path will be updated.
// Validate the variable names used in the `TaskTemplate`.
// Skip this template, since it uses unknown variable names, but
// continue processing others.
pub fn (mut inventory Inventory) update_file_based_tasks(location &SettingsLocation, raw ?string, host &Host) ! {
	text := raw or { '[]'.to_owned() }
	values := host.parse_json_array(&text) or { return settings_error(.tasks, location, 'Failed to parse tasks file content as a JSON array: ${err}') }
	mut errors := []string{}
	mut templates := []TaskTemplate{}
	for value in values {
		template := host.decode_template(&value) or { host.log_error(err.msg()); continue }
		unknown := host.unknown_variables(&template)
		if unknown.len > 0 {
			mut variables := []string{}
			for variable in unknown { variables << '\$${variable}' }
			errors << "Task '${template.label}' uses unknown variables: ${variables.join(', ')}"
			continue
		}
		templates << template
	}
	inventory.retain_unchanged_tasks(location, &templates, host)
	inventory.templates_from_settings.replace(location, templates)
	if errors.len > 0 { return settings_error(.tasks, location, errors.join('\n')) }
}
pub fn (mut inventory Inventory) update_file_based_scenarios(location &SettingsLocation, raw ?string, host &Host) ! {
	text := raw or { '[]'.to_owned() }
	values := host.parse_json_array(&text) or { return settings_error(.scenarios, location, 'Failed to parse tasks file content as a JSON array: ${err}') }
	mut templates := []DebugScenario{}
	for value in values { if scenario := host.decode_scenario(&value) { templates << scenario } else { host.log_error(err.msg()) } }
	previous := if id := location.worktree { inventory.scenarios_from_settings.worktree_scenarios(id) } else { inventory.scenarios_from_settings.global_scenarios() }
	mut previous_labels := map[string]bool{}
	for value in previous { previous_labels[value.value.label] = true }
	mut definitions := map[string]DebugScenario{}
	for template in templates { definitions[template.label] = template.clone() }
	inventory.scenarios_from_settings.replace(location, templates)
	mut retained := []ScheduledScenario{}
	for scheduled in inventory.last_scheduled_scenarios {
		label := scheduled.scenario.label.clone()
		if label !in previous_labels { retained << scheduled.clone(); continue }
		if label in definitions {
			replacement := definitions[label].clone()
			retained << ScheduledScenario{ scenario: replacement.clone(), context: scheduled.context.clone() }
			definitions.delete(label)
		}
	}
	inventory.last_scheduled_scenarios = retained
}
