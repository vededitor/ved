module releasetasks

import json2

// Translation of tooling/xtask/src/tasks/workflows/release.rs.
// gh_workflow is represented as owned workflow data. External build/test job
// factories supply Jobs through ExternalJobs, preserving the dependency graph.
pub const current_action_run_url = '\${{ github.server_url }}/\${{ github.repository }}/actions/runs/\${{ github.run_id }}'
pub const compliance_report_path = 'compliance-report-\${GITHUB_REF_NAME}.md'
pub const compliance_report_artifact_path = 'compliance-report-\${{ github.ref_name }}.md'
pub const compliance_step_id = 'run-compliance-check'
const needs_review_pulls_url = 'https://github.com/zed-industries/zed/pulls?q=is%3Apr+is%3Aclosed+label%3A%22PR+state%3Aneeds+review%22'

pub struct Step implements IClone {
pub mut:
	id string
	run string
	uses string
	condition string
	env map[string]string
	with map[string]string
	continue_on_error bool
}

pub struct Job implements IClone {
pub mut:
	name string
	runner string
	needs []string
	steps []Step
	condition string
	permissions map[string]string
	outputs map[string]string
	external_task string
}

pub struct Workflow {
pub:
	tags []string
	concurrency string
	permissions map[string]string
	env map[string]string
	jobs []Job
}

pub struct ExternalJobs {
pub:
	jobs map[string]Job
	assets []string
	concurrency string = '\${{ github.workflow }}-\${{ github.ref }}'
}

fn external_job(inputs &ExternalJobs, name string, deps []string) Job {
	if job := inputs.jobs[name] {
		mut result := job.clone()
		result.name = name.clone()
		result.needs = deps
		return result
	}
	return Job{name: name.clone(), needs: deps, external_task: name}
}

pub struct ReleaseBundleJobs {
pub:
	linux_aarch64 Job
	linux_x86_64 Job
	bwrap_linux_aarch64 Job
	bwrap_linux_x86_64 Job
	mac_aarch64 Job
	mac_x86_64 Job
	windows_aarch64 Job
	windows_x86_64 Job
}

pub fn (bundle &ReleaseBundleJobs) jobs() []&Job {
	return [&bundle.linux_aarch64, &bundle.linux_x86_64, &bundle.bwrap_linux_aarch64,
		&bundle.bwrap_linux_x86_64, &bundle.mac_aarch64, &bundle.mac_x86_64,
		&bundle.windows_aarch64, &bundle.windows_x86_64]
}

pub fn (bundle ReleaseBundleJobs) into_jobs() []Job {
	return [bundle.linux_aarch64, bundle.linux_x86_64, bundle.bwrap_linux_aarch64,
		bundle.bwrap_linux_x86_64, bundle.mac_aarch64, bundle.mac_x86_64,
		bundle.windows_aarch64, bundle.windows_x86_64]
}

pub fn release(inputs &ExternalJobs) Workflow {
	mut result := []Job{}
	mut test_names := []string{}
	for name in ['macos_tests', 'linux_tests', 'windows_tests', 'macos_clippy', 'linux_clippy', 'windows_clippy', 'check_scripts'] {
		test_names << name.clone()
		result << external_job(inputs, name, [])
	}
	bundle := ReleaseBundleJobs{
		linux_aarch64: external_job(inputs, 'linux_aarch64', ['linux_tests', 'linux_clippy', 'check_scripts'])
		linux_x86_64: external_job(inputs, 'linux_x86_64', ['linux_tests', 'linux_clippy', 'check_scripts'])
		bwrap_linux_aarch64: external_job(inputs, 'bwrap_linux_aarch64', ['linux_tests', 'linux_clippy', 'check_scripts'])
		bwrap_linux_x86_64: external_job(inputs, 'bwrap_linux_x86_64', ['linux_tests', 'linux_clippy', 'check_scripts'])
		mac_aarch64: external_job(inputs, 'mac_aarch64', ['macos_tests', 'macos_clippy', 'check_scripts'])
		mac_x86_64: external_job(inputs, 'mac_x86_64', ['macos_tests', 'macos_clippy', 'check_scripts'])
		windows_aarch64: external_job(inputs, 'windows_aarch64', ['windows_tests', 'windows_clippy', 'check_scripts'])
		windows_x86_64: external_job(inputs, 'windows_x86_64', ['windows_tests', 'windows_clippy', 'check_scripts'])
	}
	result << create_draft_release()
	result << compliance_check()
	result << upload_release_assets(['create_draft_release'], &bundle, inputs.assets)
	result << validate_release_assets(['upload_release_assets'], inputs.assets)
	result << release_compliance_check(['upload_release_assets', 'compliance_check'], '\${{ needs.compliance_check.outputs.outcome }}')
	result << auto_release_preview(['validate_release_assets', 'release_compliance_check'])
	result << push_release_update_notification(test_names, &bundle)
	result << bundle.into_jobs()
	return Workflow{tags: ['v*'], concurrency: inputs.concurrency.clone(),
		permissions: {'contents': 'read'}, env: {'CARGO_TERM_COLOR': 'always', 'RUST_BACKTRACE': '1'}, jobs: result}
}

pub fn create_sentry_release() Step {
	return Step{uses: 'getsentry/action-release@526942b68292201ac6bbb99b9a0747d4abee354c',
		env: {'SENTRY_ORG': 'zed-dev', 'SENTRY_PROJECT': 'zed', 'SENTRY_AUTH_TOKEN': '\${{ secrets.SENTRY_AUTH_TOKEN }}'},
		with: {'environment': 'production'}}
}

pub fn setup_snapcraft() Step {
	// Temporary: Use latest/edge until the next stable snapcraft release
	// ships a fix for snapcraft#6410
	return Step{uses: 'canonical/craft-actions/snapcraft/setup@d2add174925f9bca7b0a826010c8e1ce2a4bbc3d', with: {'channel': 'latest/edge'}}
}

pub fn publish_snap(arch string, deps []string, fetch_tarball_steps []Step) Job {
	mut steps := fetch_tarball_steps.clone()
	steps << setup_snapcraft()
	steps << Step{run: './script/snap-build --publish', env: {'SNAPCRAFT_STORE_CREDENTIALS': '\${{ secrets.SNAPCRAFT_STORE_CREDENTIALS }}'}}
	return Job{name: 'publish_snap_${arch}', runner: 'linux-snap-${arch}', needs: deps, steps: steps}
}

pub enum ComplianceKind { release non_blocking scheduled }

pub struct ComplianceContext {
pub:
	kind ComplianceKind
	non_blocking_outcome string
	scheduled_tag string
}

pub fn (context &ComplianceContext) tag_source() ?string {
	if context.kind == .scheduled { return context.scheduled_tag.clone() }
	return none
}

pub fn run_compliance_check(context &ComplianceContext) Step {
	target := if context.kind == .scheduled { '"\$LATEST_TAG" --branch main' } else { '"\$GITHUB_REF_NAME"' }
	mut step := Step{id: compliance_step_id, run: compliance_command_template.replace('{target}', target).replace('{COMPLIANCE_REPORT_PATH}', compliance_report_path),
		env: {'GITHUB_APP_ID': '\${{ vars.ZED_ZIPPY_APP_ID }}', 'GITHUB_APP_KEY': '\${{ secrets.ZED_ZIPPY_APP_PRIVATE_KEY }}'}, continue_on_error: context.kind != .release}
	if tag := context.tag_source() { step.env['LATEST_TAG'] = tag }
	return step
}

pub fn add_compliance_steps(mut job Job, context ComplianceContext) {
	job.steps << run_compliance_check(&context)
	job.steps << Step{uses: 'actions/upload-artifact', condition: 'always()',
		with: {'path': compliance_report_artifact_path, 'overwrite': (context.kind == .release).str()}}
	mut success := '✅ Compliance check passed'
	mut failure := '❌ Compliance check failed'
	mut condition := '\${{ always() }}'
	mut tag := '\${{ github.ref_name }}'
	match context.kind {
		.release { condition = '\${{ failure() || ${context.non_blocking_outcome} != \'success\' }}' }
		.non_blocking { failure = '❌ Preliminary compliance check failed (but this can still be fixed while the builds are running!)' }
		.scheduled { success = '✅ Scheduled compliance check passed'; failure = '⚠️ Scheduled compliance check failed'; tag = context.scheduled_tag.clone() }
	}
	job.steps << Step{id: 'send_compliance_slack_notification',
		run: compliance_notification_template.replace('{success_prefix}', success).replace('{failure_prefix}', failure).replace('{NEEDS_REVIEW_PULLS_URL}', needs_review_pulls_url), condition: condition,
		env: {'SLACK_WEBHOOK': '\${{ secrets.SLACK_WEBHOOK_WORKFLOW_FAILURES }}', 'COMPLIANCE_OUTCOME': '\${{ steps.run-compliance-check.outcome }}', 'COMPLIANCE_TAG': tag, 'ARTIFACT_URL': '${current_action_run_url}#artifacts'}}
	if context.kind == .non_blocking { job.outputs['outcome'] = '\${{ steps.run-compliance-check.outcome }}' }
}

fn checkout(history int, token string) Step {
	return Step{uses: 'actions/checkout', with: {'fetch-depth': history.str(), 'ref': '\${{ github.ref }}', 'token': token}}
}

pub fn compliance_check() Job {
	mut job := Job{name: 'compliance_check', runner: 'linux-small', steps: [checkout(0, ''), Step{uses: 'cache-rust-dependencies-namespace'}]}
	add_compliance_steps(mut job, ComplianceContext{kind: .non_blocking})
	return job
}

pub fn validate_release_assets(deps []string, assets []string) Job {
	// The release is still a draft at this point, and draft releases are
	// only visible to tokens with write access to repository contents.
	return Job{name: 'validate_release_assets', runner: 'linux-small', needs: deps, permissions: {'contents': 'write'},
		steps: [Step{run: asset_validation_template.replace('{expected_assets_json}', json2.encode(assets)), env: {'GITHUB_TOKEN': '\${{ secrets.GITHUB_TOKEN }}'}}]}
}

pub fn release_compliance_check(deps []string, outcome string) Job {
	mut job := Job{name: 'release_compliance_check', runner: 'linux-large', needs: deps,
		steps: [checkout(0, ''), Step{uses: 'cache-rust-dependencies-namespace'}]}
	add_compliance_steps(mut job, ComplianceContext{kind: .release, non_blocking_outcome: outcome})
	return job
}

fn authenticate() Step {
	return Step{id: 'authenticate-zippy', uses: 'authenticate-as-zippy', with: {'repository': '\${{ github.repository }}', 'contents': 'write'}}
}

pub fn auto_release_preview_step(token string) Step {
	return Step{id: 'auto-release-preview', run: preview_script, env: {'GITHUB_TOKEN': token}}
}

pub fn auto_release_preview(deps []string) Job {
	return Job{name: 'auto_release_preview', needs: deps, runner: 'linux-small', condition: preview_condition,
		steps: [authenticate(), checkout(1, '\${{ steps.authenticate-zippy.outputs.token }}'), auto_release_preview_step('\${{ steps.authenticate-zippy.outputs.token }}')],
		outputs: {'release_published': '\${{ steps.auto-release-preview.outputs.release_published }}'}}
}

pub fn download_workflow_artifacts() Step {
	return Step{uses: 'actions/download-artifact', with: {'path': './artifacts/'}}
}

pub fn prep_release_artifacts(assets []string) Step {
	mut lines := ['mkdir -p release-artifacts/\n']
	for asset in assets { lines << 'mv ./artifacts/${asset}/${asset} release-artifacts/${asset}' }
	return Step{run: lines.join('\n')}
}

pub fn upload_release_assets(deps []string, bundle &ReleaseBundleJobs, assets []string) Job {
	mut needs := deps.clone()
	for job in bundle.jobs() { needs << job.name.clone() }
	return Job{name: 'upload_release_assets', needs: needs, runner: 'linux-medium', permissions: {'contents': 'write'},
		steps: [download_workflow_artifacts(), Step{run: 'ls -lR ./artifacts'}, prep_release_artifacts(assets),
		Step{run: 'gh release upload "\$GITHUB_REF_NAME" --repo=zed-industries/zed release-artifacts/*', env: {'GITHUB_TOKEN': '\${{ secrets.GITHUB_TOKEN }}'}}]}
}

pub fn generate_release_notes() Step { return Step{run: release_notes_script} }

pub fn create_release(token string) Step {
	return Step{run: 'script/create-draft-release target/release-notes.md', env: {'GITHUB_TOKEN': token}}
}

pub fn create_draft_release() Job {
	// We need to fetch more than one commit so that `script/draft-release-notes`
	// is able to diff between the current and previous tag.
	// 25 was chosen arbitrarily.
	return Job{name: 'create_draft_release', runner: 'linux-small', steps: [authenticate(), checkout(25, ''),
		Step{run: 'script/determine-release-channel'}, Step{run: 'mkdir -p target/'}, generate_release_notes(), create_release('\${{ steps.authenticate-zippy.outputs.token }}')]}
}

pub fn env_name(name string) string { return 'RESULT_${name.to_upper()}' }

pub fn push_release_update_notification(test_jobs []string, bundle &ReleaseBundleJobs) Job {
	mut all_names := test_jobs.clone()
	for job in bundle.jobs() { all_names << job.name.clone() }
	mut env := {'DRAFT_RESULT': '\${{ needs.create_draft_release.result }}', 'UPLOAD_RESULT': '\${{ needs.upload_release_assets.result }}',
		'VALIDATE_RESULT': '\${{ needs.validate_release_assets.result }}', 'COMPLIANCE_RESULT': '\${{ needs.release_compliance_check.result }}',
		'AUTO_RELEASE_RESULT': '\${{ needs.auto_release_preview.result }}', 'AUTO_RELEASE_PUBLISHED': '\${{ needs.auto_release_preview.outputs.release_published }}', 'RUN_URL': current_action_run_url, 'TAG': '\${{ github.ref_name }}'}
	mut checks := []string{}
	for name in all_names {
		env[env_name(name.clone())] = '\${{ needs.${name}.result }}'
		checks << 'if [ "\$${env_name(name.clone())}" == "failure" ];then FAILED_JOBS="\$FAILED_JOBS ${name}"; fi'
	}
	mut needs := ['create_draft_release', 'upload_release_assets', 'validate_release_assets', 'release_compliance_check', 'auto_release_preview']
	needs << all_names
	return Job{name: 'push_release_update_notification', runner: 'linux-small', needs: needs, condition: 'always()',
		steps: notify_slack(MessageType{evaluated: true, script: release_notification_template.replace('{failure_checks}', checks.join('\n        ')), env: env})}
}

pub fn notify_on_failure(deps []string) Job {
	return Job{name: 'notify_on_failure', runner: 'linux-small', needs: deps, condition: 'failure()',
		steps: notify_slack(MessageType{text: '❌ \${{ github.workflow }} failed: ${current_action_run_url}'})}
}

pub struct MessageType {
pub:
	evaluated bool
	text string
	script string
	env map[string]string
}

pub struct MessageSource {
pub:
	step_output bool
	value string
}

pub fn (source MessageSource) message() string { return source.value }

pub fn notify_slack(message MessageType) []Step {
	if !message.evaluated { return [send_slack_message(MessageSource{value: message.text})] }
	step := generate_slack_message(message.script, message.env)
	return [step, send_slack_message(MessageSource{step_output: true, value: '\${{ steps.generate-webhook-message.outputs.message }}'})]
}

pub fn generate_slack_message(expression string, env map[string]string) Step {
	mut values := env.clone()
	values['GH_TOKEN'] = '\${{ github.token }}'
	return Step{id: 'generate-webhook-message', run: message_template.replace('{expression}', expression), env: values}
}

pub fn send_slack_message(source MessageSource) Step {
	condition := if source.step_output { '${source.value} != \'\'' } else { '' }
	return Step{run: send_message_script, condition: condition,
		env: {'SLACK_WEBHOOK': '\${{ secrets.SLACK_WEBHOOK_WORKFLOW_FAILURES }}', 'SLACK_MESSAGE': source.message()}}
}
