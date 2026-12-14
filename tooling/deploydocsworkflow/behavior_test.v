module deploydocsworkflow

import os
import tooling.workflowsteps

fn dependencies() Dependencies {
	return Dependencies{linux_xl: 'linux-xl',
		docs_amplitude_api_key: r'${{ secrets.DOCS_AMPLITUDE_API_KEY }}',
		docs_consent_io_instance: r'${{ secrets.DOCS_CONSENT_IO_INSTANCE }}',
		cloudflare_api_token: r'${{ secrets.CLOUDFLARE_API_TOKEN }}',
		cloudflare_account_id: r'${{ secrets.CLOUDFLARE_ACCOUNT_ID }}'}
}

fn test_channel_paths_and_pinned_build_actions() {
	assert DocsChannel.nightly.site_url() == '/docs/nightly/'
	assert DocsChannel.preview.project_name() == 'docs-preview'
	assert DocsChannel.stable.channel_name() == 'stable'
	dir := './docs/src/**/*'
	lychee := lychee_link_check(&dir)
	assert lychee.uses == 'lycheeverse/lychee-action@82202e5e9c2f4ef1a55a3d02563e1cb6041e5332'
	assert lychee.inputs['args'].text == "--config .config/lychee.toml --no-progress --exclude '^http' './docs/src/**/*'"
	assert lychee.inputs['fail'].kind == .bool_value && lychee.inputs['fail'].text == 'true'
	assert lychee.inputs['jobSummary'].text == 'false'
	mdbook := install_mdbook()
	assert mdbook.uses.ends_with('@ee69d230fe19748b7abf22df32acaa93833fad08')
	assert mdbook.inputs['mdbook-version'].text == '0.4.37'
	book := build_docs_book('preview', '/docs/preview/')
	assert book.run == 'mkdir -p target/deploy\nmdbook build ./docs --dest-dir=../target/deploy/docs/\n'
	assert book.env['DOCS_CHANNEL'] == 'preview' && book.env['MDBOOK_BOOK__SITE_URL'] == '/docs/preview/'
}

fn test_release_build_order_and_shared_helpers() {
	deps := dependencies()
	job := check_docs(&deps)
	assert job.name == 'check_docs' && job.job.runner == 'linux-xl'
	assert job.job.configuration.timeout_minutes == 60
	assert job.job.configuration.condition.contains("github.repository_owner == 'zed-industries'")
	assert job.job.configuration.env['CC'] == 'clang' && job.job.configuration.env['CXX'] == 'clang++'
	assert job.job.configuration.env['DOCS_AMPLITUDE_API_KEY'] == deps.docs_amplitude_api_key
	steps := job.job.configuration.steps.clone()
	assert steps[0].name == 'steps::harden_runner'
	assert steps[1].name == 'steps::checkout_repo'
	assert 'ref' !in steps[1].inputs
	assert steps[2].run.contains('ci-config.toml')
	assert steps[3].uses.contains('namespace')
	assert steps[steps.len - 5].run == './script/generate-action-metadata'
	// The final sequence is source check, mdbook install, book build, output check.
	assert steps[steps.len - 4].uses.contains('lychee-action')
	assert steps[steps.len - 3].uses.contains('actions-mdbook')
	assert steps[steps.len - 2].run.contains('mdbook build')
	assert steps[steps.len - 1].inputs['args'].text.contains('target/deploy/docs')
}

fn test_dispatch_call_and_deploy_contract() {
	deps := dependencies()
	workflow := deploy_docs(&deps)
	assert workflow.name == 'deploy_docs' && workflow.permissions['contents'] == 'read'
	assert workflow.events.len == 2 && workflow.events[0].kind == .workflow_dispatch && workflow.events[1].kind == .workflow_call
	assert workflow.events[0].inputs[0].name == 'channel' && workflow.events[0].inputs[0].default_value == ''
	assert workflow.events[1].secrets.len == 4
	for secret in workflow.events[1].secrets { assert secret.required && secret.description == secret.name }
	job := workflow.jobs[0].clone()
	assert job.name == 'deploy_docs' && job.job.name == 'Build and Deploy Docs'
	assert job.job.configuration.condition == "github.repository_owner == 'zed-industries'"
	steps := job.job.configuration.steps.clone()
	assert steps[0].id == 'resolve-channel' && steps[0].env['CHANNEL'] == r'${{ inputs.channel }}'
	assert steps[1].inputs['ref'].text == r"${{ inputs.checkout_ref != '' && inputs.checkout_ref || github.sha }}"
	assert steps[steps.len - 4].inputs['command'].text == r'pages deploy target/deploy --project-name=${{ steps.resolve-channel.outputs.project_name }} --branch main'
	assert steps[steps.len - 3].inputs['command'].text.contains('r2 object put -f script/install.sh')
	assert steps[steps.len - 2].inputs['command'].text == 'deploy .cloudflare/docs-proxy/src/worker.js'
	assert steps[steps.len - 1].condition == 'always()'
	assert steps[steps.len - 1].inputs['name'].text == 'wrangler_logs'
}

fn test_nightly_reuses_pinned_workflow_with_exact_secrets_and_permissions() {
	deps := dependencies()
	workflow := deploy_nightly_docs(&deps)
	assert workflow.name == 'deploy_nightly_docs' && workflow.permissions.len == 0
	assert workflow.events[0].kind == .push && workflow.events[0].branches == ['main']
	job := workflow.reusable_jobs[0].clone()
	assert job.uses == 'zed-industries/zed/.github/workflows/deploy_docs.yml@3f16f7b9082f8828e4d6ae207d2349b1ef932517'
	assert job.permissions['contents'] == 'read' && job.inputs['channel'] == 'nightly'
	assert job.inputs['checkout_ref'] == r'${{ github.sha }}'
	assert job.secrets.len == 4 && job.secrets['CLOUDFLARE_API_TOKEN'] == deps.cloudflare_api_token
}

fn test_actual_channel_script_selects_channels_and_rejects_bad_input() {
	main_ref := 'refs/heads/main'
	for channel in ['nightly', 'preview', 'stable', ''] {
		code, output := run_channel_script(&channel, &main_ref)
		assert code == 0
		expected := if channel == '' { 'nightly' } else { channel.clone() }
		assert output.contains('channel=${expected}\n')
		assert output.contains('project_name=docs' + if expected == 'stable' { '\n' } else { '-${expected}\n' })
	}
	bad := 'bad-channel'
	code, output := run_channel_script(&bad, &main_ref)
	assert code == 1 && output == ''
	empty := ''
	tag_ref := 'refs/tags/v1'
	missing, missing_output := run_channel_script(&empty, &tag_ref)
	assert missing == 1 && missing_output == ''
}

fn run_channel_script(channel &string, reference &string) (int, string) {
	file := os.join_path(os.getwd(), 'build', 'deploydocsworkflow-test-${os.getpid()}')
	os.write_file(file, '') or { panic(err) }
	defer { os.rm(file) or {} }
	mut process := os.new_process('/bin/bash')
	process.set_args(['-c', resolve_channel_script])
	process.set_environment({'CHANNEL': channel.clone(), 'GITHUB_REF': reference.clone(), 'GITHUB_OUTPUT': file.clone()})
	process.set_redirect_stdio()
	process.run()
	process.wait()
	code := process.code
	process.close()
	output := os.read_file(file) or { panic(err) }
	return code, output
}

fn test_consuming_job_builder_preserves_existing_steps() {
	deps := dependencies()
	job := Job{configuration: workflowsteps.Job{steps: [workflowsteps.Step{name: 'existing'}]}}
	output := workflowsteps.StepOutput{'resolve', 'project'}
	result := docs_deploy_steps(job, &output, &deps)
	assert result.configuration.steps.len == 5 && result.configuration.steps[0].name == 'existing'
	assert output.step_id == 'resolve'
}
