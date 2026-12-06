// SPDX-License-Identifier: GPL-3.0-or-later
module gpuiactions

import json2
import sync.arc

struct ActionData implements Owned {
	build ActionBuilder = unavailable_action_builder
	json_schema ActionSchemaBuilder = absent_schema
}
pub struct ActionRegistry {
mut:
	by_name map[string]ActionData
	names_by_type_id map[string]string
	all_names []string // So we can return a static slice.
	aliases map[string]string // deprecated name -> preferred name
	deprecations map[string]string // action name -> deprecation message
	docs map[string]string // action name -> documentation
}
pub struct NamedActionSchema {
pub:
	name string
	schema ?string
}
pub struct ActionSchema {
pub:
	value ?string
}
// Current V does not reject every escaped aggregate reference. Returned
// metadata views retain immutable storage rather than exposing unchecked refs.
struct NameStorage { values []string }
struct MapStorage { values map[string]string }
pub struct ActionNames { storage arc.Arc[NameStorage] }
pub struct ActionMetadata { storage arc.Arc[MapStorage] }
pub fn (names &'a ActionNames) values['a]() &'a []string { return &names.storage.get().values }
pub fn (metadata &'a ActionMetadata) entries['a]() &'a map[string]string { return &metadata.storage.get().values }
pub fn (names &ActionNames) clone() ActionNames { return ActionNames{storage: names.storage.clone()} }
pub fn (metadata &ActionMetadata) clone() ActionMetadata { return ActionMetadata{storage: metadata.storage.clone()} }

pub fn default_action_registry() ActionRegistry { return new_action_registry([]MacroActionBuilder{}) }
pub fn new_action_registry(builders []MacroActionBuilder) ActionRegistry {
	mut registry := ActionRegistry{}
	builtins := builtin_action_builders()
	registry.load_actions(&builtins)
	registry.load_actions(&builders)
	return registry
}
/// Load all registered actions into the registry.
pub fn (mut registry ActionRegistry) load_actions(builders &[]MacroActionBuilder) {
	for builder in builders { registry.insert_action(builder.factory()) }
}
pub fn (mut registry ActionRegistry) insert_action(action MacroActionData) {
	name := action.name.clone()
	if name in registry.by_name {
		panic('Action with name `${name}` already registered (might be registered in `#[action(deprecated_aliases = [...])]`.')
	}
	registry.by_name[name.clone()] = ActionData{build: action.builder, json_schema: action.schema}
	for alias in action.aliases {
		if alias in registry.by_name {
			panic('Action with name `${alias}` already registered. `${alias}` is specified in `#[action(deprecated_aliases = [...])]` for action `${name}`.')
		}
		registry.by_name[alias.clone()] = ActionData{build: action.builder, json_schema: action.schema}
		registry.aliases[alias.clone()] = name.clone()
		registry.all_names << alias.clone()
	}
	registry.names_by_type_id[action.type_id.clone()] = name.clone()
	registry.all_names << name.clone()
	if message := action.deprecation { registry.deprecations[name.clone()] = message.clone() }
	if documentation := action.doc { registry.docs[name.clone()] = documentation.clone() }
}
/// Construct an action based on its name and optional JSON parameters sourced from the keymap.
pub fn (registry &ActionRegistry) build_action_type(type_id &string) !ActionHandle {
	name := registry.names_by_type_id[*type_id] or { return error('no action type registered for ${*type_id}') }
	return registry.build_action(&name, none)
}
pub fn (registry &ActionRegistry) try_resolve_action(type_id &string) ?string {
	name := registry.names_by_type_id[*type_id] or { return none }
	return name.clone()
}
/// Construct an action based on its name and optional JSON parameters sourced from the keymap.
pub fn (registry &ActionRegistry) build_action(name &string, params ?json2.Any) !ActionHandle {
	data := registry.by_name[*name] or { return ActionBuildError{kind: .not_found, action_name: name.clone()} }
	value := params or { json2.Any(map[string]json2.Any{}) }
	action := data.build(value) or {
		mut source_text := ?string(none)
		if err is ExternalActionError { if source := err.source_text { source_text = source.clone() } }
		return ActionBuildError{kind: .build_error, action_name: name.clone(), build_message: err.msg(), source_text: source_text}
	}
	return own_action(action)
}
pub fn (registry &ActionRegistry) all_action_names() ActionNames {
	return ActionNames{storage: arc.new(NameStorage{values: registry.all_names.clone()})}
}
pub fn (registry &ActionRegistry) action_schemas(mut generator SchemaGenerator) []NamedActionSchema {
	mut result := []NamedActionSchema{}
	// Use the order from all_names so that the resulting schema has sensible order.
	for name in registry.all_names {
		data := registry.by_name[name] or { panic('All actions in all_names should be registered') }
		result << NamedActionSchema{name: name.clone(), schema: data.json_schema(mut generator)}
	}
	return result
}
pub fn (registry &ActionRegistry) action_schema_by_name(name &string, mut generator SchemaGenerator) ?ActionSchema {
	data := registry.by_name[*name] or { return none }
	return ActionSchema{value: data.json_schema(mut generator)}
}
pub fn (registry &ActionRegistry) deprecated_aliases() ActionMetadata {
	return ActionMetadata{storage: arc.new(MapStorage{values: registry.aliases.clone()})}
}
pub fn (registry &ActionRegistry) deprecation_messages() ActionMetadata {
	return ActionMetadata{storage: arc.new(MapStorage{values: registry.deprecations.clone()})}
}
pub fn (registry &ActionRegistry) documentation() ActionMetadata {
	return ActionMetadata{storage: arc.new(MapStorage{values: registry.docs.clone()})}
}
/// Generate a list of all the registered actions.
/// Useful for transforming the list of available actions into a
/// format suited for static analysis such as in validating keymaps, or
/// generating documentation.
pub fn generate_list_of_all_registered_actions(builders &[]MacroActionBuilder) []MacroActionData {
	mut result := []MacroActionData{}
	builtins := builtin_action_builders()
	for builder in builtins { result << builder.factory() }
	for builder in builders { result << builder.factory() }
	return result
}
