// SPDX-License-Identifier: GPL-3.0-or-later
// Imported-module boundaries for skill_creator.rs lines 957–1230.
module skillcreatorpage

import modules.extensions.wasmhostv080 as api

pub struct ImportedSkill implements Owned, IClone {
pub:
	name string
	description string
	body string
	disable_model_invocation bool
}

// Native URL parsing retains WHATWG url::Url semantics and its canonical form.
// The caller makes the GitHub-specific scheme, host and pathname decisions.
pub struct SkillUrl implements Owned, IClone {
pub:
	canonical string
	scheme string
	host ?string
	hierarchical bool
	path_segments []string
	native api.Handle @[required]
}

pub enum SkillRedirectPolicy { no_follow follow_all }

pub struct SkillHttpResponse implements Owned {
pub:
	status u16
	native api.Handle @[required]
}

pub struct SkillHttpBody implements Owned {
pub:
	status u16
	bytes []u8
}

// Every operation below belongs to std, url, http_client, agent_skills, or util
// in the Rust source. There are deliberately no successful placeholder bodies.
pub interface ImportHost {
mut:
	env_var(name &string) ?string
	parse_url(input &string) !SkillUrl
	max_skill_file_size() int
	max_skill_description_len() int
	build_get(url &string, redirects SkillRedirectPolicy, authorization ?string) !api.Handle
	send_skill_request(http api.Handle, request api.Handle) api.Job[SkillHttpResponse]
	read_skill_body(response SkillHttpResponse, maximum u64) api.Job[[]u8]
	decode_skill_utf8(bytes []u8) !string
	skill_utf8_lossy(bytes &[]u8) string
	parse_skill_file(content &string) !ImportedSkill
	slugify_skill_name(stem &string) ?string
	truncate_skill_description(description &string, maximum int) string
}

pub struct ImportedSkillPath implements Owned, IClone {
pub:
	display string
	native api.Handle @[required]
}

pub struct SkillPathExistence implements Copy {
pub:
	present bool
	is_directory bool
}

// Path values retain real native RelPath/PathBuf owners, including non-UTF-8
// platform paths. Display strings are used only in the source error messages.
pub interface WorktreeHost {
mut:
	project_skills_relative_path() string
	skill_file_name() string
	skill_relative_path(value &string) !api.Handle
	join_skill_relative_path(parent &api.Handle, child &api.Handle) api.Handle
	absolutize_skill_path(worktree &api.Handle, relative &api.Handle) ImportedSkillPath
	host_skill_path_is_dir(project api.Handle, absolute ImportedSkillPath) ?api.Job[SkillPathExistence]
	existing_skill_path_error(name &string, absolute &ImportedSkillPath, is_directory bool) api.Failure
	format_skill_file(name &string, description &string, body &string, disable_model_invocation bool) !string
	create_skill_entry(worktree api.Handle, relative api.Handle, is_directory bool, content []u8) api.Job[api.Unit]
}

fn import_context(message string, cause api.Failure) api.Failure {
	debug := '${message}: ${cause.debug}'
	return api.Failure{display: message, debug: debug, native_errors: cause.native_errors}
}
