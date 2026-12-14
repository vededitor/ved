// SPDX-License-Identifier: GPL-3.0-or-later
module xtaskworkflows

import os
import rand

fn test_sha_and_arguments() {
	full := 'aB01234567'.repeat(4)
	sha := from_str(&full)!
	assert *sha.as_ref() == full
	short := 'abc'
	if _ := from_str(&short) { assert false } else {
		assert err.msg() == 'Git SHA has wrong length! Only SHAs with a full length of 40 are supported, found 3 characters.'
	}
	bad := 'g'.repeat(40)
	if _ := from_str(&bad) { assert false } else { assert err.msg() == 'Not a valid Git SHA' }
	assert parse_args(&[]string{})!.sha == none
	if _ := parse_args(&['one', 'two']) { assert false }
}

fn test_real_git_commit_verification() {
	head := os.exec(['git', 'rev-parse', 'HEAD']).output.trim_space()
	args := parse_args(&[head.clone()])!
	sha := args.sha or { panic('missing SHA') }
	assert *sha.as_ref() == head
	tree := os.exec(['git', 'rev-parse', 'HEAD^{tree}']).output.trim_space()
	assert tree.len == 40
	for value in [tree, '0'.repeat(40)] {
		if _ := parse_ref(&value) { assert false } else {
			assert err.msg() == 'SHA ${value} is not a valid Git SHA within this repository!'
		}
	}
}

struct Fixture {
mut:
	calls []string
	refs []string
	validated bool
	fail_at string
}

fn (mut fixture Fixture) build_zed(source &string) !Workflow {
	fixture.calls << source.clone()
	if fixture.fail_at == *source { return error('cannot serialize') }
	return Workflow{name: source.clone(), yaml: 'name: zed\n'}
}

fn (mut fixture Fixture) build_extension(source &string, args &GenerateWorkflowArgs) !Workflow {
	fixture.calls << source.clone()
	if sha := args.sha { fixture.refs << sha.as_ref().clone() }
	return Workflow{name: source.clone(), yaml: 'name: extension\n'}
}

fn (mut fixture Fixture) validate() ! {
	assert os.is_file('extensions/workflows/shared/bump_version.yml')
	fixture.validated = true
	if fixture.fail_at == 'validate' { return error('validation failed') }
}

fn enter_fixture() !string {
	previous := os.getwd()
	root := os.join_path(os.temp_dir(), 'xtask-workflows-' + rand.uuid_v4())
	os.mkdir(root)!
	os.chdir(root)!
	return previous
}

fn leave_fixture(previous string) {
	root := os.getwd()
	os.chdir(previous) or { panic(err) }
	assert os.base(root).starts_with('xtask-workflows-')
	os.rmdir_all(root) or { panic(err) }
}

fn test_registry_cleanup_and_disclaimers() {
	previous := enter_fixture()!
	defer { leave_fixture(previous) }
	os.mkdir_all('crates/zed')!
	for dir in ['.github/workflows', 'extensions/workflows', 'extensions/workflows/shared'] {
		os.mkdir_all(dir)!
		os.write_file(os.join_path(dir, 'stale.yaml'), preamble + 'stale')!
		os.write_file(os.join_path(dir, 'manual.yml'), '# maintained\n' + preamble)!
	}
	os.write_file('.github/workflows/binary', preamble + [u8(255)].bytestr())!
	os.write_file('target', preamble)!
	os.symlink('../../target', '.github/workflows/link')!
	os.mkdir_all('.github/workflows/nested')!
	os.write_file('.github/workflows/nested/job.yml', preamble)!
	full := 'f'.repeat(40)
	mut fixture := Fixture{}
	run_workflows(GenerateWorkflowArgs{sha: from_str(&full)!}, mut fixture)!
	assert fixture.validated
	assert fixture.calls.len == 22
	for job in ['after_release', 'autofix_pr', 'bump_patch_version', 'bump_zed_version',
		'cherry_pick', 'compliance_check', 'danger', 'deploy_collab', 'deploy_docs',
		'deploy_nightly_docs', 'extension_bump', 'extension_auto_bump', 'extension_tests',
		'extension_workflow_rollout', 'nix_build', 'publish_extension_cli', 'release',
		'release_nightly', 'run_bundling', 'run_tests'] {
		assert os.is_file('.github/workflows/' + job + '.yml')
	}
	assert fixture.calls[0] == 'after_release::after_release'
	assert fixture.calls[9] == 'deploy_docs::deploy_nightly_docs'
	assert fixture.calls[19] == 'run_tests::run_tests'
	assert fixture.calls[20] == 'extensions::run_tests::run_tests'
	assert fixture.calls[21] == 'extensions::bump_version::bump_version'
	assert fixture.refs == [full.clone(), full.clone()]
	for dir in ['.github/workflows', 'extensions/workflows', 'extensions/workflows/shared'] {
		assert !os.exists(os.join_path(dir, 'stale.yaml'))
		assert os.is_file(os.join_path(dir, 'manual.yml'))
	}
	assert os.is_file('.github/workflows/binary')
	assert os.is_link('.github/workflows/link') && os.is_file('target')
	assert os.is_file('.github/workflows/nested/job.yml')
	assert os.read_file('.github/workflows/run_tests.yml')! == '# Generated from xtask::workflows::run_tests::run_tests\n# Rebuild with `cargo xtask workflows`.\nname: zed\n'
	assert os.read_file('extensions/workflows/run_tests.yml')! == '# Generated from xtask::workflows::extensions::run_tests::run_tests within the Zed repository.\n# Rebuild with `cargo xtask workflows`.\nname: extension\n'
}

fn test_root_and_error_propagation() {
	previous := enter_fixture()!
	defer { leave_fixture(previous) }
	mut fixture := Fixture{fail_at: 'autofix_pr::autofix_pr'}
	run_workflows(GenerateWorkflowArgs{}, mut fixture) or {
		assert err.msg() == 'xtask workflows must be ran from the project root'
	}
	assert fixture.calls.len == 0
	os.mkdir_all('crates/zed')!
	os.mkdir_all('.github/workflows')!
	os.mkdir_all('extensions/workflows/shared')!
	run_workflows(GenerateWorkflowArgs{}, mut fixture) or {
		assert err.msg() == 'cannot serialize'
	}
	assert fixture.calls.len == 2 && !fixture.validated
	fixture.fail_at = 'validate'
	run_workflows(GenerateWorkflowArgs{}, mut fixture) or {
		assert fixture.validated && fixture.refs.len == 0
		assert err.msg() == 'validation failed'
		return
	}
	assert false
}
