module xtaskbumpversion

fn test_workflow_dependency_graph_and_dispatch() {
	bindings := Bindings{linux_xl: 'large', linux_default: 'normal'}
	workflow := bump_zed_version(&bindings)
	assert workflow.permissions == {'contents': 'read'}
	assert workflow.dispatch.name == 'target' && workflow.dispatch.default_value == 'all'
	assert workflow.jobs.len == 4
	assert workflow.jobs[0].name == 'resolve_versions'
	assert workflow.jobs[0].runner == 'large'
	assert workflow.jobs[0].condition == "github.repository_owner == 'zed-industries'"
	for job in workflow.jobs[1..] {
		assert job.needs == ['resolve_versions']
		assert job.runner == 'normal'
	}
	for name, expression in workflow.jobs[0].outputs {
		assert expression == '\${{ steps.versions.outputs.${name} }}'
		assert workflow.jobs[0].steps[2].script.contains('echo "${name}=')
	}
	assert workflow.jobs[1].condition == "inputs.target == 'all' || inputs.target == 'main'"
	assert workflow.jobs[2].condition == "inputs.target == 'all' || inputs.target == 'preview'"
	assert workflow.jobs[3].condition == "inputs.target == 'all' || inputs.target == 'stable'"
}

fn test_preview_branch_precedes_commit_and_tag_uses_commit_output() {
	workflow := bump_zed_version(&Bindings{})
	steps := &workflow.jobs[2].steps
	assert (*steps)[0].inputs['contents'] == 'write'
	assert (*steps)[0].inputs['workflows'] == 'write'
	assert (*steps)[1].inputs['ref'] == 'main'
	assert (*steps)[2].id == 'main-sha'
	assert (*steps)[3].script == 'echo -n preview > crates/zed/RELEASE_CHANNEL'
	assert (*steps)[4].helper == 'steps.create_ref'
	assert (*steps)[4].inputs['kind'] == 'branch'
	assert (*steps)[4].inputs['sha'] == '\${{ steps.main-sha.outputs.main_sha }}'
	assert (*steps)[5].id == 'commit'
	assert (*steps)[5].inputs['files'] == 'crates/zed/RELEASE_CHANNEL'
	assert (*steps)[6].inputs['kind'] == 'tag'
	assert (*steps)[6].inputs['sha'] == '\${{ steps.commit.outputs.commit }}'
	assert (*steps)[6].inputs['ref'] == '\${{ needs.resolve_versions.outputs.preview_tag }}'
}

fn test_stable_uses_released_branch_and_main_opens_pr() {
	workflow := bump_zed_version(&Bindings{})
	main_steps := &workflow.jobs[1].steps
	assert (*main_steps)[0].inputs['issues'] == 'write'
	assert (*main_steps)[3].script == 'cargo set-version -p zed --bump minor'
	assert (*main_steps)[4].inputs['title'] == 'Bump Zed to v\${{ needs.resolve_versions.outputs.next_version }}'
	stable_steps := &workflow.jobs[3].steps
	assert (*stable_steps)[1].inputs['ref'] == '\${{ needs.resolve_versions.outputs.stable_branch }}'
	assert (*stable_steps)[2].script.contains('stable_version=\$(script/get-crate-version zed)')
	assert (*stable_steps)[3].script == 'echo -n stable > crates/zed/RELEASE_CHANNEL'
	assert (*stable_steps)[5].inputs['ref'] == '\${{ steps.stable-info.outputs.stable_tag }}'
	assert (*stable_steps)[5].inputs['sha'] == '\${{ steps.commit.outputs.commit }}'
}

fn test_version_script_keeps_validation_and_minor_arithmetic() {
	step := extract_versions()
	assert step.script.contains('"\$channel" != "dev" && "\$channel" != "nightly"')
	assert step.script.contains('next_version="\${major}.\$((minor + 1)).0"')
	assert step.script.contains('released_preview=\$(script/get-released-version preview)')
	assert step.script.contains('if [[ -z "\${!var}" ]]')
	assert step.script.contains('>> "\$GITHUB_OUTPUT"')
}
