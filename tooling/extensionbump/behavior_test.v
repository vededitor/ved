// vtest vflags: -ownership
module extensionbump

fn test_workflow_dependency_graph_and_conditions() {
	bindings := WorkflowBindings{ linux_small: 'linux-small', bash_shell: 'bash', owner_guard: "github.repository_owner == 'zed-industries'", extension_cli_sha: 'sha', concurrency: 'group' }
	workflow := extension_bump(&bindings)
	assert workflow.jobs.len == 4
	assert workflow.permissions == {
		'contents': 'read'
	}
	assert workflow.inputs[0].default_value or { '' } == 'patch'
	assert workflow.inputs[1].default_value == none
	assert workflow.jobs[0].steps[0].inputs['full-history'] == 'true'
	assert workflow.jobs[1].needs == ['check_version_changed']
	assert workflow.jobs[1].condition.contains("inputs.force-bump == true || needs.check_version_changed.outputs.version_changed == 'false'")
	assert workflow.jobs[2].condition.contains("github.ref == 'refs/heads/main'")
	assert workflow.jobs[2].timeout_minutes or { 0 } == 1
	assert workflow.jobs[3].needs == ['check_version_changed', 'create_version_label']
	assert workflow.jobs[3].steps[0].inputs['members'] == 'read'
	assert workflow.jobs[3].steps[3].uses.ends_with('@82920ff0876879f65ffbcfa3403589114a8919c6')
	assert workflow.jobs[3].steps[3].env['COMMITTER_TOKEN'] == r'${{ steps.generate-token.outputs.token }}'
}

fn test_script_logic_and_output_wiring() {
	step, changed, current := compare_versions()
	assert step.run.contains('git merge-base origin/main HEAD')
	assert step.run.contains('git checkout "$(git log -1 --format=%H)"~1')
	assert step.run.contains('version_changed=false')
	assert changed.str() == r'${{ steps.compare-versions-check.outputs.version_changed }}'
	assert current.name == 'current_version'
	job_output := JobOutput{ job: 'check', name: 'current' }
	input := WorkflowInput{ name: 'bump-type', kind: 'string' }
	bump, version, title, body, branch := bump_version(&job_output, &input)
	assert bump.run.contains('BUMP_FILES+=("Cargo.toml")')
	assert bump.run.contains('cargo +stable update --workspace')
	assert bump.run.contains(r'zed-zippy-${EXTENSION_ID}-autobump')
	assert version.name == 'new_version' && title.name == 'title' && body.name == 'body' && branch.name == 'branch_name'
	assert bump.env['BUMP_TYPE'] == r'${{ inputs.bump-type }}'
	assert enable_automerge_if_staff_script().contains('if (error.status !== 404)')
	assert enable_automerge_if_staff_script().contains("team_slug: 'staff'")
	assert enable_automerge_if_staff_script().contains('mergeMethod: SQUASH')
	assert determine_tag_script().contains(r'TAG="${EXTENSION_ID}-v${CURRENT_VERSION}"')
}
