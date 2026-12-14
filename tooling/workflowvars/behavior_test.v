module workflowvars

fn serialize_text(text &string) !string { return text.clone() }

fn test_environments_concurrency_and_assets() {
	linux := bundle_envs(.linux)
	mac := bundle_envs(.mac)
	windows := bundle_envs(.windows)
	assert linux.values.len == 3
	assert mac.values.len == 8
	assert windows.values.len == 12
	assert windows.values['FILE_DIGEST'] == 'SHA256'
	assert mac.values['APPLE_NOTARIZATION_KEY'] == '\${{ secrets.APPLE_NOTARIZATION_KEY }}'
	token := '-build'
	concurrency := one_workflow_per_non_main_branch_and_token(&token)
	assert concurrency.cancel_in_progress
	assert concurrency.group.ends_with("|| 'anysha' }}-build")
	assert one_workflow_per_non_main_branch().group.ends_with("|| 'anysha' }}")
	assert all_assets().len == 14
}

fn test_conditions_outputs_and_inputs() {
	name := 'rust'
	pattern := '**/*.rs'
	mut path := new_path_condition(&name, &pattern)
	path.set_by_step = 'changes'.to_owned()
	context := path.and_not_in_merge_queue()
	job := context.then(NamedJob{name: 'tests', job: Job{needs: ['build']}})
	assert job.job.needs == ['build', 'changes']
	assert job.job.condition == "needs.changes.outputs.rust == 'true' && github.event_name != 'merge_group'"
	always := path.and_always().then(NamedJob{name: 'all'})
	assert always.job.condition == "needs.changes.outputs.rust == 'true'"
	assert inverted_path_condition(&name, &pattern).invert
	step := Step{id: 'prepare', run: 'echo rust=true'}
	output := new_step_output(&step, &name)
	assert output.expr() == 'steps.prepare.outputs.rust'
	assert output.serialize(serialize_text) or { panic(err) } == '\${{ steps.prepare.outputs.rust }}'
	job_output := output.as_job_output(&job)
	assert job_output.expr() == 'needs.tests.outputs.rust'
	assert job_output.serialize(serialize_text) or { panic(err) } == '\${{ needs.tests.outputs.rust }}'
	unchecked := new_step_output_unchecked(&Step{id: 'use'}, &name)
	assert unchecked.step_id == 'use'
	description := 'Build Rust'
	input := bool_input(&name, false).description(&description)
	assert input.input().description == 'Build Rust'
	assert input.call_input().description == 'rust'
	assert !input.input().required
	assert input.input().default_value or { 'missing' } == 'false'
	assert input.serialize(serialize_text) or { panic(err) } == '\${{ inputs.rust }}'
	assert string_input(&name, none).input().required
	secret := new_workflow_secret(&name, &description)
	assert secret.secret_configuration().required
	assert secret.serialize(serialize_text) or { panic(err) } == '\${{ secrets.rust }}'
}
