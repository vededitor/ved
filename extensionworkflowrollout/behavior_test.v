module extensionworkflowrollout

fn dependencies() Dependencies {
	return Dependencies{linux_small: 'test-runner', repository_owner_guard: "github.repository_owner == 'zed-industries'", app_id: r'${{ vars.APP_ID }}', app_private_key: r'${{ secrets.APP_PRIVATE_KEY }}'}
}

fn test_workflow_topology_conditions_and_outputs() {
	deps := dependencies()
	workflow := extension_workflow_rollout(&deps) or { panic(err) }
	assert workflow.name == 'extension_workflow_rollout'
	assert workflow.minimal_permissions
	assert workflow.dispatch_inputs.len == 2
	assert workflow.dispatch_inputs[0].default_value == ''
	assert workflow.dispatch_inputs[1].name == 'change-description'
	assert workflow.env['CARGO_TERM_COLOR'] == 'always'
	assert workflow.jobs.len == 3
	fetch := &workflow.jobs[0]
	rollout := &workflow.jobs[1]
	tag := &workflow.jobs[2]
	assert fetch.condition == "github.repository_owner == 'zed-industries' && (github.ref == 'refs/tags/extension-workflows' || github.ref == 'refs/heads/main')"
	assert fetch.outputs['removed_ci'] == r'${{ steps.calc-changes.outputs.removed_ci }}'
	assert fetch.steps.len == 7
	assert fetch.steps[0].arguments['fetch-depth'] == '0'
	assert fetch.steps[3].env['FILTER_REPOS'] == r'${{ inputs.filter-repos }}'
	assert rollout.needs == ['fetch_extension_repos']
	assert rollout.condition == "needs.fetch_extension_repos.outputs.repos != '[]'"
	assert rollout.matrix['repo'] == r'${{ fromJson(needs.fetch_extension_repos.outputs.repos) }}'
	assert !rollout.fail_fast && rollout.max_parallel == 10
	assert rollout.steps.len == 7
	assert rollout.steps[0].arguments['permission-workflows'] == 'write'
	assert rollout.steps[3].env['REMOVED_SHARED'] == r'${{ needs.fetch_extension_repos.outputs.removed_shared }}'
	assert tag.needs == ['rollout_workflows_to_extension']
	assert tag.condition == "inputs.filter-repos == ''"
	assert tag.timeout_minutes == 1
	assert tag.steps[0].arguments.len == 3
	assert tag.steps[2].arguments['ref'] == 'refs/tags/extension-workflows'
	assert tag.steps[2].arguments['force'] == 'true'
	assert describe(&workflow).contains('create_rollout_tag')
}

fn test_script_text_and_pull_request_expressions() {
	assert repositories_script.contains('.filter(repo => !repo.archived)')
	assert repositories_script.contains("filterInput.split(',').map(s => s.trim()).filter(s => s.length > 0)")
	assert repositories_script.contains(r'${filteredRepos.length}')
	assert !repositories_script.contains('{{')
	assert previous_tag_script.contains('extension-workflows^{commit}')
	assert previous_tag_script.contains('exit 1')
	assert removed_files_script.contains("awk '/^D/ { print $2 } /^R/ { print $2 }'")
	assert sync_script.contains('REMOVED_FILES="$REMOVED_CI"')
	assert sync_script.contains('cp workflow-files/shared/*.yml extension/.github/workflows/')
	assert auto_merge_script.contains('if [ -n "$PR_NUMBER" ]; then')
	assert auto_merge_script.contains('gh pr merge "$PR_NUMBER" --auto --squash')
	token := Output{expression: 'token'}
	sha := Output{expression: 'abc1234'}
	context := WorkflowInput{name: 'change-description'}
	filter := WorkflowInput{name: 'filter-repos'}
	step := create_pull_request(&token, &sha, &context, &filter)
	assert step.arguments['title'] == 'Update CI workflows to `abc1234`'
	assert step.arguments['assignees'] == r"${{ inputs.filter-repos != '' && github.actor || '' }}"
	assert step.arguments['body'].contains(r'zed-industries/zed@${{ github.sha }}')
	assert step.arguments['body'].contains(r'${{ inputs.change-description }}')
}

struct TestAdapter {}
fn (mut _ TestAdapter) resolve_step(step &Step) !Step {
	return Step{...step, external: .none, uses: 'test/${step.external}@pinned'}
}

fn test_missing_dependencies_and_step_resolution() {
	empty := Dependencies{}
	if _ := extension_workflow_rollout(&empty) { assert false }
	deps := dependencies()
	w := extension_workflow_rollout(&deps) or { panic(err) }
	mut missing := MissingAdapter{}
	if _ := resolve_workflow(w, mut missing) { assert false } else { assert err.msg().contains('missing workflow step adapter') }
	w2 := extension_workflow_rollout(&deps) or { panic(err) }
	mut adapter := TestAdapter{}
	resolved := resolve_workflow(w2, mut adapter) or { panic(err) }
	assert resolved.jobs[0].steps[0].uses == 'test/checkout@pinned'
	assert resolved.jobs[0].steps[1].run == previous_tag_script
	assert resolved.jobs[2].steps[2].uses == 'test/update_ref@pinned'
}
