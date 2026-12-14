// SPDX-License-Identifier: GPL-3.0-or-later
// Low-level translation of crates/deepseek/src/deepseek.rs.
module deepseekclient

pub const deepseek_api_url = 'https://api.deepseek.com/v1'

pub enum Role {
	user
	assistant
	system
	tool
}

pub fn role_from_string(value string) !Role {
	return match value {
		'user' { Role.user }
		'assistant' { Role.assistant }
		'system' { Role.system }
		'tool' { Role.tool }
		else { return error("invalid role '${value}'") }
	}
}

pub fn (role Role) wire_name() string {
	return match role {
		.user { 'user' }
		.assistant { 'assistant' }
		.system { 'system' }
		.tool { 'tool' }
	}
}

pub enum ModelKind { v4_1_flash v4_pro custom }
pub struct Model implements IClone {
pub:
	kind ModelKind = .v4_pro
	name string
	// The name displayed in the UI, such as in the agent panel model dropdown menu.
	custom_display_name ?string
	max_tokens u64
	custom_max_output_tokens ?u64
}

pub fn default_fast() Model { return Model{kind: .v4_1_flash} }

pub fn model_from_id(id &string) !Model {
	return match *id {
		'deepseek-flash' { Model{kind: .v4_1_flash} }
		'deepseek-v4-pro' { Model{kind: .v4_pro} }
		else { return error('invalid model id ${*id}') }
	}
}

// Rust borrows the model's name. This boundary returns an independent owned
// string, so a caller may safely keep it after dropping a custom model.
pub fn (model &Model) id() string {
	return match model.kind {
		.v4_1_flash { 'deepseek-flash' }
		.v4_pro { 'deepseek-v4-pro' }
		.custom { model.name.clone() }
	}
}
pub fn (model &Model) display_name() string {
	return match model.kind {
		.v4_1_flash { 'DeepSeek V4.1 Flash' }
		.v4_pro { 'DeepSeek V4 Pro' }
		.custom {
			if name := model.custom_display_name { name.clone() } else { model.name.clone() }
		}
	}
}
pub fn (model &Model) supports_images() bool { return model.kind == .v4_1_flash }
pub fn (model &Model) max_token_count() u64 {
	return if model.kind == .custom { model.max_tokens } else { u64(1000000) }
}
pub fn (model &Model) max_output_tokens() ?u64 {
	return if model.kind == .custom { model.custom_max_output_tokens } else { ?u64(384000) }
}
