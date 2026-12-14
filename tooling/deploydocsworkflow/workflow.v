// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of tooling/xtask/src/tasks/workflows/deploy_docs.rs.
module deploydocsworkflow

import tooling.workflowsteps

pub const build_output_dir = 'target/deploy'

pub enum DocsChannel { nightly preview stable }

pub fn (channel DocsChannel) site_url() string {
	return match channel { .nightly { '/docs/nightly/' } .preview { '/docs/preview/' } .stable { '/docs/' } }
}

pub fn (channel DocsChannel) project_name() string {
	return match channel { .nightly { 'docs-nightly' } .preview { 'docs-preview' } .stable { 'docs' } }
}

pub fn (channel DocsChannel) channel_name() string {
	return match channel { .nightly { 'nightly' } .preview { 'preview' } .stable { 'stable' } }
}

// Runner and secret expressions come from the missing workflow vars/runners
// modules. The caller supplies the same expressions as its native generator.
pub struct Dependencies implements IClone {
pub:
	linux_xl string
	docs_amplitude_api_key string
	docs_consent_io_instance string
	cloudflare_api_token string
	cloudflare_account_id string
}

// The shared translated workflowsteps module owns all steps, helper action
// versions, job conditions, compiler configuration and dependency installation.
// These records add the gh_workflow fields that its narrower Job does not expose.
pub struct Job implements IClone {
pub mut:
	configuration workflowsteps.Job
	name string
	runner string
}

pub struct NamedJob implements IClone { pub: name string job Job }

pub struct NamedUsesJob implements IClone {
pub:
	name string
	condition string
	permissions map[string]string
	uses string
	inputs map[string]string
	secrets map[string]string
}

pub struct WorkflowInput implements IClone {
pub:
	name string
	default_value string
	description string
	input_type string = 'string'
}

pub fn (input &WorkflowInput) expr() string { return 'inputs.${input.name}' }
pub fn (input &WorkflowInput) str() string { return expression(input.expr()) }

pub struct CallSecret implements IClone { pub: name string description string required bool }
pub enum EventKind { workflow_dispatch workflow_call push }
pub struct Event implements IClone {
pub:
	kind EventKind
	inputs []WorkflowInput
	secrets []CallSecret
	branches []string
}

pub struct Workflow implements IClone {
pub:
	name string
	permissions map[string]string
	default_shell string = workflowsteps.bash_shell
	events []Event
	jobs []NamedJob
	reusable_jobs []NamedUsesJob
}

pub fn lychee_link_check(dir &string) workflowsteps.Step {
	mut step := workflowsteps.Step{name: 'deploy_docs::lychee_link_check',
		uses: 'lycheeverse/lychee-action@82202e5e9c2f4ef1a55a3d02563e1cb6041e5332'} // v2.4.1
	args := "--config .config/lychee.toml --no-progress --exclude '^http' '${*dir}'"
	step.inputs['args'] = workflowsteps.string_value(&args)
	step.inputs['fail'] = workflowsteps.bool_value(true)
	step.inputs['jobSummary'] = workflowsteps.bool_value(false)
	return step
}

pub fn install_mdbook() workflowsteps.Step {
	return workflowsteps.Step{name: 'deploy_docs::install_mdbook',
		uses: 'peaceiris/actions-mdbook@ee69d230fe19748b7abf22df32acaa93833fad08', // v2
		inputs: {'mdbook-version': workflowsteps.InputValue{kind: .string_value, text: '0.4.37'}}}
}

pub fn build_docs_book(docs_channel string, site_url string) workflowsteps.Step {
	return workflowsteps.Step{name: 'deploy_docs::build_docs_book',
		run: 'mkdir -p ${build_output_dir}\nmdbook build ./docs --dest-dir=../${build_output_dir}/docs/\n',
		env: {'DOCS_CHANNEL': docs_channel, 'MDBOOK_BOOK__SITE_URL': site_url}}
}

pub fn docs_build_steps(job Job, checkout_ref ?string, docs_channel string, site_url string, dependencies &Dependencies) Job {
	mut result := job
	result.configuration.env['DOCS_AMPLITUDE_API_KEY'] = dependencies.docs_amplitude_api_key.clone()
	result.configuration.env['DOCS_CONSENT_IO_INSTANCE'] = dependencies.docs_consent_io_instance.clone()
	mut checkout := workflowsteps.checkout_repo()
	if reference := checkout_ref { checkout = checkout.with_ref(&reference) }
	result.configuration.steps << checkout.into_step()
	result.runner = dependencies.linux_xl.clone()
	result.configuration.steps << workflowsteps.setup_cargo_config(.linux)
	result.configuration.steps << workflowsteps.cache_rust_dependencies_namespace()
	result.configuration = workflowsteps.install_linux_dependencies(result.configuration)
	script := './script/generate-action-metadata'
	result.configuration.steps << workflowsteps.script(&script)
	sources := './docs/src/**/*'
	result.configuration.steps << lychee_link_check(&sources)
	result.configuration.steps << install_mdbook()
	result.configuration.steps << build_docs_book(docs_channel, site_url)
	built := '${build_output_dir}/docs'
	result.configuration.steps << lychee_link_check(&built)
	result.configuration = workflowsteps.use_clang(result.configuration)
	return result
}

pub fn deploy_to_cf_pages(project_name &workflowsteps.StepOutput, dependencies &Dependencies) workflowsteps.Step {
	command := 'pages deploy ${build_output_dir} --project-name=${project_name.str()} --branch main'
	return cloudflare_step('deploy_docs::deploy_to_cf_pages', command, dependencies)
}

pub fn upload_install_script(dependencies &Dependencies) workflowsteps.Step {
	return cloudflare_step('deploy_docs::upload_install_script',
		'r2 object put -f script/install.sh zed-open-source-website-assets/install.sh', dependencies)
}

pub fn deploy_docs_worker(dependencies &Dependencies) workflowsteps.Step {
	return cloudflare_step('deploy_docs::deploy_docs_worker', 'deploy .cloudflare/docs-proxy/src/worker.js', dependencies)
}

fn cloudflare_step(name string, command string, dependencies &Dependencies) workflowsteps.Step {
	return workflowsteps.Step{name: name, uses: 'cloudflare/wrangler-action@da0e0dfe58b7a431659754fdf3f186c529afbe65',
		inputs: {'apiToken': workflowsteps.string_value(&dependencies.cloudflare_api_token),
			'accountId': workflowsteps.string_value(&dependencies.cloudflare_account_id),
			'command': workflowsteps.InputValue{kind: .string_value, text: command}}}
}

pub fn upload_wrangler_logs() workflowsteps.UploadArtifactStep {
	return workflowsteps.upload_artifact('wrangler_logs', '/home/runner/.config/.wrangler/logs/').if_condition('always()')
}

pub fn docs_deploy_steps(job Job, project_name &workflowsteps.StepOutput, dependencies &Dependencies) Job {
	mut result := job
	result.configuration.steps << deploy_to_cf_pages(project_name, dependencies)
	result.configuration.steps << upload_install_script(dependencies)
	result.configuration.steps << deploy_docs_worker(dependencies)
	result.configuration.steps << upload_wrangler_logs().into_step()
	return result
}

pub fn check_docs(dependencies &Dependencies) NamedJob {
	no_dependencies := []workflowsteps.NamedJob{}
	mut job := Job{configuration: workflowsteps.release_job(&no_dependencies)}
	job.configuration.steps << workflowsteps.harden_runner()
	return NamedJob{name: 'check_docs', job: docs_build_steps(job, none, DocsChannel.stable.channel_name(), DocsChannel.stable.site_url(), dependencies)}
}

pub fn resolve_channel_step(channel_expr string) (workflowsteps.Step, workflowsteps.StepOutput, workflowsteps.StepOutput, workflowsteps.StepOutput) {
	step := workflowsteps.Step{name: 'deploy_docs::resolve_channel_step', id: 'resolve-channel',
		run: resolve_channel_script, env: {'CHANNEL': channel_expr}}
	return step, workflowsteps.StepOutput{'resolve-channel', 'channel'},
		workflowsteps.StepOutput{'resolve-channel', 'site_url'}, workflowsteps.StepOutput{'resolve-channel', 'project_name'}
}

pub fn docs_job(channel_expr string, checkout_ref ?string, dependencies &Dependencies) NamedJob {
	resolve_step, channel, site_url, project_name := resolve_channel_step(channel_expr)
	no_dependencies := []workflowsteps.NamedJob{}
	mut job := Job{configuration: workflowsteps.release_job(&no_dependencies), name: 'Build and Deploy Docs'}
	job.configuration.condition = "github.repository_owner == 'zed-industries'"
	job.configuration.steps << resolve_step
	built := docs_build_steps(job, checkout_ref, channel.str(), site_url.str(), dependencies)
	return NamedJob{name: 'deploy_docs', job: docs_deploy_steps(built, &project_name, dependencies)}
}

pub fn deploy_docs_workflow_call(channel string, checkout_ref string, dependencies &Dependencies) NamedUsesJob {
	// Pinned to a commit rather than the mutable `main` ref (supply-chain hardening).
	// Same-repo reusable workflow; bump via Dependabot or alongside deploy_docs.yml changes.
	return NamedUsesJob{name: 'deploy_docs', condition: workflowsteps.repository_owner_guard_expression(false),
		permissions: {'contents': 'read'},
		uses: 'zed-industries/zed/.github/workflows/deploy_docs.yml@3f16f7b9082f8828e4d6ae207d2349b1ef932517',
		inputs: {'channel': channel, 'checkout_ref': checkout_ref},
		secrets: {'DOCS_AMPLITUDE_API_KEY': dependencies.docs_amplitude_api_key.clone(),
			'DOCS_CONSENT_IO_INSTANCE': dependencies.docs_consent_io_instance.clone(),
			'CLOUDFLARE_API_TOKEN': dependencies.cloudflare_api_token.clone(),
			'CLOUDFLARE_ACCOUNT_ID': dependencies.cloudflare_account_id.clone()}}
}

pub fn deploy_docs_job(channel_input &WorkflowInput, checkout_ref_input &WorkflowInput, dependencies &Dependencies) NamedJob {
	reference := expression("${checkout_ref_input.expr()} != '' && ${checkout_ref_input.expr()} || github.sha")
	return docs_job(channel_input.str(), reference, dependencies)
}

pub fn deploy_docs(dependencies &Dependencies) Workflow {
	channel := WorkflowInput{name: 'channel', description: 'Docs channel to deploy: nightly, preview, or stable'}
	checkout_ref := WorkflowInput{name: 'checkout_ref', description: 'Git ref to checkout and deploy. Defaults to event SHA when omitted.'}
	job := deploy_docs_job(&channel, &checkout_ref, dependencies)
	mut secrets := []CallSecret{}
	for name in ['DOCS_AMPLITUDE_API_KEY', 'DOCS_CONSENT_IO_INSTANCE', 'CLOUDFLARE_API_TOKEN', 'CLOUDFLARE_ACCOUNT_ID'] {
		secrets << CallSecret{name: name.clone(), description: name.clone(), required: true}
	}
	return Workflow{name: 'deploy_docs', permissions: {'contents': 'read'},
		events: [Event{kind: .workflow_dispatch, inputs: [channel.clone(), checkout_ref.clone()]},
			Event{kind: .workflow_call, inputs: [channel, checkout_ref], secrets: secrets}], jobs: [job]}
}

pub fn deploy_nightly_docs(dependencies &Dependencies) Workflow {
	job := deploy_docs_workflow_call('nightly', r'${{ github.sha }}', dependencies)
	return Workflow{name: 'deploy_nightly_docs', events: [Event{kind: .push, branches: ['main']}], reusable_jobs: [job]}
}

fn expression(body string) string { return '\${{ ${body} }}' }
