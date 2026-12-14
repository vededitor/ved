module releasetasks

fn test_release_graph_has_build_gates_and_twenty_two_jobs() {
	input := ExternalJobs{assets: ['zed.tar.gz', 'zed.zip']}
	workflow := release(&input)
	assert workflow.jobs.len == 22
	assert workflow.tags == ['v*']
	mut upload_found := false
	mut validate_found := false
	for job in workflow.jobs {
		if job.name == 'upload_release_assets' {
			upload_found = true
			assert job.needs.len == 9
			assert 'create_draft_release' in job.needs
			assert 'windows_x86_64' in job.needs
		}
		if job.name == 'validate_release_assets' {
			validate_found = true
			assert job.permissions['contents'] == 'write'
			assert job.steps[0].run.contains('zed.tar.gz')
		}
	}
	assert upload_found && validate_found
}

fn test_compliance_contexts_and_outputs() {
	mut scheduled := Job{name: 'scheduled'}
	add_compliance_steps(mut scheduled, ComplianceContext{kind: .scheduled, scheduled_tag: 'v1.2.3'})
	assert scheduled.steps.len == 3
	assert scheduled.steps[0].continue_on_error
	assert scheduled.steps[0].env['LATEST_TAG'] == 'v1.2.3'
	assert scheduled.steps[0].run.contains('--branch main')
	assert scheduled.steps[2].run.contains('⚠️ Scheduled compliance check failed')
	mut blocking := Job{name: 'blocking'}
	add_compliance_steps(mut blocking, ComplianceContext{kind: .release, non_blocking_outcome: 'needs.preliminary.outputs.outcome'})
	assert !blocking.steps[0].continue_on_error
	assert blocking.steps[1].with['overwrite'] == 'true'
	assert blocking.steps[2].condition.contains("!= 'success'")
	preliminary := compliance_check()
	assert preliminary.outputs['outcome'] == '\${{ steps.run-compliance-check.outcome }}'
}

fn test_preview_preserves_version_gate_and_publish_output() {
	job := auto_release_preview(['assets', 'compliance'])
	assert job.steps[2].run.contains('BASH_REMATCH[1]')
	assert job.steps[2].run.contains('first preview release')
	assert job.steps[2].run.contains('--draft=false')
	assert job.outputs['release_published'].contains('auto-release-preview.outputs')
	assert job.needs == ['assets', 'compliance']
}

fn test_slack_static_and_evaluated_are_data_not_execution() {
	static_steps := notify_slack(MessageType{text: 'hello'})
	assert static_steps.len == 1
	assert static_steps[0].env['SLACK_MESSAGE'] == 'hello'
	assert static_steps[0].condition == ''
	evaluated := notify_slack(MessageType{evaluated: true, script: 'echo hello', env: {'TAG': 'v1'}})
	assert evaluated.len == 2
	assert evaluated[0].run.contains('MESSAGE=$(echo hello)')
	assert evaluated[0].env['TAG'] == 'v1'
	assert evaluated[1].condition.contains("!= ''")
}

fn test_artifact_move_paths_and_draft_fetch_depth() {
	step := prep_release_artifacts(['one', 'two'])
	assert step.run.contains('mv ./artifacts/two/two release-artifacts/two')
	job := create_draft_release()
	assert job.steps[1].with['fetch-depth'] == '25'
	assert create_sentry_release().with['environment'] == 'production'
	assert setup_snapcraft().with['channel'] == 'latest/edge'
}
