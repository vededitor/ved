// SPDX-License-Identifier: GPL-3.0-or-later
module gpuiactions

import json2

pub type ActionBuilder = fn (json2.Any) !Action
pub type ActionSchemaBuilder = fn (mut SchemaGenerator) ?string
// Typed schemars boundary; host callbacks may register shared definitions.
pub struct SchemaGenerator {
pub mut:
	definitions map[string]string
}
// Host factories replace the macro-generated linker inventory.
pub struct MacroActionBuilder implements Owned {
pub:
	factory fn () MacroActionData = unavailable_macro_factory
}
pub struct MacroActionData {
pub:
	name string
	type_id string
	builder ActionBuilder = unavailable_action_builder
	schema ActionSchemaBuilder = absent_schema
	aliases []string
	deprecation ?string
	doc ?string
}
fn unavailable_macro_factory() MacroActionData { panic('GPUI action inventory factory is not connected') }
fn unavailable_action_builder(value json2.Any) !Action { _ = value; return error('GPUI action builder is not connected') }
fn absent_schema(mut generator SchemaGenerator) ?string { _ = generator; return none }
pub fn (data &MacroActionData) name_for_type() string { return data.name.clone() }
pub fn (data &MacroActionData) build(value json2.Any) !Action { return data.builder(value) }
pub fn (data &MacroActionData) action_json_schema(mut generator SchemaGenerator) ?string { return data.schema(mut generator) }
pub fn (data &MacroActionData) deprecated_aliases() []string { return data.aliases.clone() }
pub fn (data &MacroActionData) deprecation_message() ?string { if text := data.deprecation { return text.clone() }; return none }
pub fn (data &MacroActionData) documentation() ?string { if text := data.doc { return text.clone() }; return none }

pub enum ActionBuildErrorKind { not_found build_error }
// Typed external anyhow source-chain boundary. Plain V errors have no source.
pub struct ExternalActionError implements IError {
pub:
	message string
	source_text ?string
}
pub fn (failure &ExternalActionError) msg() string { return failure.message.clone() }
pub fn (failure &ExternalActionError) code() int { return 0 }
pub struct ActionBuildError implements IError {
pub:
	kind ActionBuildErrorKind
	action_name string
	build_message string
	source_text ?string
}
pub fn (failure &ActionBuildError) source() ?string {
	if failure.kind == .not_found { return none }
	if text := failure.source_text { return text.clone() }; return none
}
pub fn (failure &ActionBuildError) msg() string {
	return match failure.kind {
		.not_found { 'Didn\'t find an action named "${failure.action_name}"' }
		.build_error { 'Error while building action "${failure.action_name}": ${failure.build_message}' }
	}
}
pub fn (failure &ActionBuildError) str() string { return failure.msg() }
pub fn (failure &ActionBuildError) code() int { return if failure.kind == .not_found { 1 } else { 2 } }
