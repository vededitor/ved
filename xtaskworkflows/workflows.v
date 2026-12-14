// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from tooling/xtask/src/tasks/workflows.rs at 1ee5d079.
module xtaskworkflows

import encoding.utf8
import os

pub struct GitSha implements IClone {
	value string @[required]
}

pub fn (sha &'a GitSha) as_ref['a]() &'a string {
	return &sha.value
}

pub fn from_str(value &string) !GitSha {
	if value.len != 40 {
		return error('Git SHA has wrong length! Only SHAs with a full length of 40 are supported, found ${value.len} characters.')
	}
	for byte in *value {
		if !byte.is_hex_digit() { return error('Not a valid Git SHA') }
	}
	return GitSha{value: value.clone()}
}

pub fn parse_ref(value &string) !GitSha {
	sha := from_str(value)!
	git := os.find_abs_path_of_executable('git') or {
		return error('Failed to spawn Git command to verify SHA')
	}
	result := os.exec([git, 'rev-parse', '--quiet', '--verify', sha.value + '^{commit}'])
	if result.exit_code < 0 { return error('Failed to spawn Git command to verify SHA') }
	if result.exit_code != 0 {
		return error('SHA ${sha.value} is not a valid Git SHA within this repository!')
	}
	return sha
}

pub struct GenerateWorkflowArgs implements Owned {
pub:
	/// The Git SHA to use when invoking this
	sha ?GitSha
}

pub fn parse_args(args &[]string) !GenerateWorkflowArgs {
	if args.len == 0 { return GenerateWorkflowArgs{} }
	if args.len != 1 { return error('expected at most one Git SHA') }
	return GenerateWorkflowArgs{sha: parse_ref(&(*args)[0])!}
}

pub enum WorkflowType {
	/// Workflows living in the Zed repository
	zed
	/// Workflows living in the `zed-extensions/workflows` repository that are
	/// required workflows for PRs to the extension organization
	extension_ci
	/// Workflows living in each of the extensions to perform checks and version
	/// bumps until a better, more centralized system for that is in place.
	extensions_shared
}

const preamble = '# Generated from xtask::workflows::'

fn (kind WorkflowType) disclaimer(workflow_name &string) string {
	suffix := if kind == .zed { '' } else { ' within the Zed repository.' }
	return preamble + *workflow_name + suffix + '\n# Rebuild with `cargo xtask workflows`.'
}

pub fn (kind WorkflowType) folder_path() string {
	return match kind {
		.zed { '.github/workflows' }
		.extension_ci { 'extensions/workflows' }
		.extensions_shared { 'extensions/workflows/shared' }
	}
}

struct WorkflowFile {
	source string
	kind WorkflowType
}

fn zed(source string) WorkflowFile { return WorkflowFile{source, .zed} }
fn extension(source string) WorkflowFile { return WorkflowFile{source, .extension_ci} }
fn extension_shared(source string) WorkflowFile { return WorkflowFile{source, .extensions_shared} }

// The builder path selects the factory. Only the returned name determines the filename.
pub struct Workflow {
pub:
	name string @[required]
	yaml string @[required]
}

pub interface Host {
mut:
	build_zed(source &string) !Workflow
	build_extension(source &string, args &GenerateWorkflowArgs) !Workflow
	validate() !
}

fn (file &WorkflowFile) generate_file(args &GenerateWorkflowArgs, mut host Host) ! {
	workflow := if file.kind == .zed {
		host.build_zed(&file.source)!
	} else {
		host.build_extension(&file.source, args)!
	}
	folder := file.kind.folder_path()
	os.mkdir_all(folder) or { return error('Failed to create directory: ${folder}: ${err.msg()}') }
	name := workflow.name.all_after_last('::')
	if name.contains_any('/\\') { return error('invalid workflow filename: ${name}') }
	path := os.join_path(folder, name + '.yml')
	if os.is_link(path) { return error('refusing to write through symlink: ${path}') }
	content := file.kind.disclaimer(&workflow.name) + '\n' + workflow.yaml
	os.write_file(path, content)!
}

fn remove_generated_workflows() ! {
	for kind in [WorkflowType.zed, .extension_ci, .extensions_shared] {
		folder := kind.folder_path()
		for entry in os.ls(folder)! {
			path := os.join_path(folder, entry)
			info := os.lstat(path) or { continue }
			if info.get_filetype() != .regular { continue }
			content := os.read_file(path) or { continue }
			if content.starts_with(preamble) && utf8.validate_str(content) {
				os.rm(path)!
			}
		}
	}
}

pub fn run_workflows(args GenerateWorkflowArgs, mut host Host) ! {
	if !os.is_dir('crates/zed/') {
		return error('xtask workflows must be ran from the project root')
	}

	// Remove all previously generated workflows to ensure these do not become stale.
	remove_generated_workflows()!
	workflows := [
		zed('after_release::after_release'),
		zed('autofix_pr::autofix_pr'),
		zed('bump_patch_version::bump_patch_version'),
		zed('bump_zed_version::bump_zed_version'),
		zed('cherry_pick::cherry_pick'),
		zed('compliance_check::compliance_check'),
		zed('danger::danger'),
		zed('deploy_collab::deploy_collab'),
		zed('deploy_docs::deploy_docs'),
		zed('deploy_docs::deploy_nightly_docs'),
		zed('extension_bump::extension_bump'),
		zed('extension_auto_bump::extension_auto_bump'),
		zed('extension_tests::extension_tests'),
		zed('extension_workflow_rollout::extension_workflow_rollout'),
		zed('nix_build::nix_build'),
		zed('publish_extension_cli::publish_extension_cli'),
		zed('release::release'),
		zed('release_nightly::release_nightly'),
		zed('run_bundling::run_bundling'),
		zed('run_tests::run_tests'),
		/* workflows used for CI/CD in extension repositories */
		extension('extensions::run_tests::run_tests'),
		extension_shared('extensions::bump_version::bump_version'),
	]
	for file in workflows {
		file.generate_file(&args, mut host)!
	}
	host.validate()!
}
