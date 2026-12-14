// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/acp_thread/src/subagents.rs.
module acpthreadsubagents

import json2
import modules.foundation.utilpaths

pub enum PatchKind {
	undefined
	null_value
	value
}

// The ACP MaybeUndefined boundary keeps omission distinct from JSON null.
pub struct Patch[T] implements IClone {
pub:
	kind PatchKind
	value T
}

pub fn omitted[T]() Patch[T] { return Patch[T]{} }
pub fn cleared[T]() Patch[T] { return Patch[T]{kind: .null_value} }
pub fn reported[T](value T) Patch[T] { return Patch[T]{kind: .value, value: value} }

pub struct CancelCapabilities implements IClone {
pub:
	meta_json ?string
}

pub struct SessionCapabilities implements IClone {
pub:
	cancel ?CancelCapabilities
	meta_json ?string
}

// State wire JSON is retained without narrowing its state or stop-reason
// variants. Decoding validates its object shape while preserving numeric
// tokens and unknown extension fields exactly across the v1/v2 boundary.
pub struct StateV1 implements IClone {
pub:
	wire_json string
}

pub struct StateV2 implements IClone {
pub:
	wire_json string
}

pub struct UpdateV1 implements IClone {
pub:
	session_id string
	title Patch[string]
	description Patch[string]
	capabilities Patch[SessionCapabilities]
	state Patch[StateV1]
	cwd Patch[string]
	additional_directories Patch[[]string]
	meta_json ?string
}

pub struct UpdateV2 implements IClone {
pub:
	session_id string
	title Patch[string]
	description Patch[string]
	capabilities Patch[SessionCapabilities]
	state Patch[StateV2]
	cwd Patch[string]
	additional_directories Patch[[]string]
}

pub struct SubagentAssociation implements IClone {
pub mut:
	title ?string
	description ?string
	can_cancel bool
	cwd ?string
	additional_directories ?[]string
}

pub struct PathList implements IClone {
pub:
	ordered_paths []string
}

pub fn (mut association SubagentAssociation) apply(update &UpdateV2) {
	match update.title.kind {
		.undefined {}
		.null_value { association.title = none }
		.value { association.title = update.title.value.clone() }
	}
	match update.description.kind {
		.undefined {}
		.null_value { association.description = none }
		.value { association.description = update.description.value.clone() }
	}
	match update.capabilities.kind {
		.undefined {}
		.null_value { association.can_cancel = false }
		.value { association.can_cancel = update.capabilities.value.cancel != none }
	}
	match update.cwd.kind {
		.undefined {}
		.null_value { association.cwd = none }
		.value { association.cwd = update.cwd.value.clone() }
	}
	match update.additional_directories.kind {
		.undefined {}
		.null_value { association.additional_directories = none }
		.value { association.additional_directories = update.additional_directories.value.clone() }
	}
}

pub fn (association &SubagentAssociation) effective_work_dirs(parent ?&PathList) ?PathList {
	return effective_paths(association, parent)
}

fn effective_paths(association &SubagentAssociation, parent ?&PathList) ?PathList {
	mut paths := []string{}
	if cwd := association.cwd {
		paths << cwd.clone()
	} else if parent_paths := parent {
		if parent_paths.ordered_paths.len > 0 {
			paths << parent_paths.ordered_paths[0].clone()
		}
	}
	if paths.len == 0 { return none }
	if directories := association.additional_directories {
		for directory in directories {
			if !contains_native_path(&paths, &directory) { paths << directory.clone() }
		}
	} else if parent_paths := parent {
		for index in 1 .. parent_paths.ordered_paths.len {
			if !contains_native_path(&paths, &parent_paths.ordered_paths[index]) {
				paths << parent_paths.ordered_paths[index].clone()
			}
		}
	}
	return PathList{paths}
}

// PathBuf equality compares native components, not raw spelling. Keep the
// first spelling and order, ignore repeated separators/internal '.', and do
// not resolve '..' or follow links while deduplicating working directories.
fn contains_native_path(paths &[]string, candidate &string) bool {
	style := utilpaths.local_style()
	right := utilpaths.path(candidate.clone(), style)
	for path in *paths {
		left := utilpaths.path(path.clone(), style)
		if utilpaths.path_equal(&left, &right) { return true }
	}
	return false
}

pub fn update_from_v1(update UpdateV1) !UpdateV2 {
	state := convert_state_patch(&update.state)!
	cwd := convert_path_patch(&update.cwd)
	directories := convert_directories_patch(&update.additional_directories)
	return UpdateV2{
		session_id: update.session_id.clone()
		title: update.title.clone()
		description: update.description.clone()
		capabilities: update.capabilities.clone()
		state: state
		cwd: cwd
		additional_directories: directories
	}
}

fn convert_state_patch(state &Patch[StateV1]) !Patch[StateV2] {
	match state.kind {
		.undefined { return omitted[StateV2]() }
		.null_value { return cleared[StateV2]() }
		.value {
			converted := state_from_v1(state.value.clone())!
			return reported(converted)
		}
	}
}

fn convert_path_patch(path &Patch[string]) Patch[string] {
	match path.kind {
		.undefined { return omitted[string]() }
		.null_value { return cleared[string]() }
		.value {
			absolute := absolute_path_from_v1(path.value.clone()) or { return omitted[string]() }
			return reported(absolute)
		}
	}
}

fn convert_directories_patch(paths &Patch[[]string]) Patch[[]string] {
	if paths.kind == .undefined { return omitted[[]string]() }
	if paths.kind == .null_value { return cleared[[]string]() }
	mut directories := []string{}
	for path in paths.value {
		absolute := absolute_path_from_v1(path.clone()) or { return omitted[[]string]() }
		directories << absolute
	}
	return reported(directories)
}

pub fn absolute_path_from_v1(path string) ?string {
	parsed := utilpaths.path(path.clone(), utilpaths.local_style())
	if utilpaths.is_absolute(&parsed) { return path }
	eprintln('Ignoring relative subagent directory ${path}')
	return none
}

pub fn state_from_v1(state StateV1) !StateV2 {
	decoded := json2.decode[json2.Any](state.wire_json.clone(), strict: true)!
	if decoded !is map[string]json2.Any { return error('ACP state update must be a JSON object') }
	return StateV2{state.wire_json.clone()}
}
