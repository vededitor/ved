module extensionworkflowrollout

import json2

pub const rollout_tag_name = 'extension-workflows'
pub const workflow_artifact_name = 'extension-workflow-files'

pub struct WorkflowInput implements IClone { pub: name string description string default_value string }
pub fn (input &WorkflowInput) expr() string { return 'inputs.${input.name}' }
pub fn (input &WorkflowInput) reference() string { return expression(input.expr()) }
pub struct Output implements IClone { pub: expression string }
pub fn (output &Output) reference() string { return output.expression.clone() }

pub enum ExternalStepKind { none github_script checkout cache_rust_dependencies generate_token upload_artifact download_artifact create_pull_request update_ref }

pub struct Step implements IClone {
pub:
	name string
	id string
	run string
	working_directory string
	env map[string]string
	arguments map[string]string
	external ExternalStepKind
	uses string
}

pub struct Job implements IClone {
pub:
	name string
	condition string
	runner string
	timeout_minutes u32
	needs []string
	outputs map[string]string
	steps []Step
	matrix map[string]string
	fail_fast bool = true
	max_parallel u32
}

pub struct Workflow {
pub:
	name string
	minimal_permissions bool
	dispatch_inputs []WorkflowInput
	env map[string]string
	jobs []Job
}

// Constants imported from the missing workflow modules must be supplied by the
// native generator. Empty values fail; they do not become runnable placeholders.
pub struct Dependencies {
pub:
	linux_small string
	repository_owner_guard string
	app_id string
	app_private_key string
}

pub fn extension_workflow_rollout(dependencies &Dependencies) !Workflow {
	if dependencies.linux_small == '' || dependencies.repository_owner_guard == ''
		|| dependencies.app_id == '' || dependencies.app_private_key == '' {
		return error('missing workflow dependencies: runner, owner guard, or Zed Zippy application expressions')
	}
	filter := WorkflowInput{name: 'filter-repos', description: 'Comma-separated list of repository names to rollout to. Leave empty for all repos.'}
	context := WorkflowInput{name: 'change-description', description: 'Description for the changes to be expected with this rollout'}
	fetched, removed_ci, removed_shared := fetch_extension_repos(&filter, dependencies)
	rollout := rollout_workflows_to_extension(&fetched, removed_ci, removed_shared, &context, &filter, dependencies)
	tag := create_rollout_tag(&rollout, &filter, dependencies)
	return Workflow{name: 'extension_workflow_rollout', minimal_permissions: true,
		dispatch_inputs: [filter, context], env: {'CARGO_TERM_COLOR': 'always'}, jobs: [fetched, rollout, tag]}
}

pub fn get_repositories(filter &WorkflowInput) (Step, Output) {
	step := Step{name: 'get_repositories', id: 'list-repos', external: .github_script,
		arguments: {'script': repositories_script, 'result-encoding': 'json'}, env: {'FILTER_REPOS': filter.reference()}}
	return step, step_output('list-repos', 'result')
}

pub fn checkout_zed_repo() Step {
	return Step{name: 'checkout_zed_repo', external: .checkout, arguments: {'fetch-depth': '0'}}
}

pub fn get_previous_tag_commit() (Step, Output) {
	return Step{name: 'get_previous_tag_commit', id: 'prev-tag', run: previous_tag_script}, step_output('prev-tag', 'prev_commit')
}

pub fn get_removed_files(previous &Output) (Step, Output, Output) {
	step := Step{name: 'get_removed_files', id: 'calc-changes', run: removed_files_script, env: {'PREV_COMMIT': previous.reference()}}
	// These are created in the for-loop above and thus do exist
	return step, step_output('calc-changes', 'removed_ci'), step_output('calc-changes', 'removed_shared')
}

pub fn generate_workflow_files() Step {
	return Step{name: 'generate_workflow_files', run: generate_script, env: {'COMMIT_SHA': r'${{ github.sha }}'}}
}

pub fn upload_workflow_files() Step {
	return Step{name: 'upload_workflow_files', external: .upload_artifact,
		arguments: {'name': workflow_artifact_name, 'path': 'extensions/workflows/**/*.yml', 'if-no-files-found': 'error'}}
}

pub fn fetch_extension_repos(filter &WorkflowInput, dependencies &Dependencies) (Job, Output, Output) {
	repositories, listed := get_repositories(filter)
	previous_step, previous := get_previous_tag_commit()
	changes, removed_ci, removed_shared := get_removed_files(&previous)
	job := Job{name: 'fetch_extension_repos',
		condition: "${dependencies.repository_owner_guard} && (github.ref == 'refs/tags/${rollout_tag_name}' || github.ref == 'refs/heads/main')",
		runner: dependencies.linux_small.clone(), timeout_minutes: 10,
		outputs: {'repos': listed.reference(), 'prev_commit': previous.reference(), 'removed_ci': removed_ci.reference(), 'removed_shared': removed_shared.reference()},
		steps: [checkout_zed_repo(), previous_step, changes, repositories,
			Step{name: 'cache_rust_dependencies_namespace', external: .cache_rust_dependencies}, generate_workflow_files(), upload_workflow_files()]}
	return job, job_output('fetch_extension_repos', 'removed_ci'), job_output('fetch_extension_repos', 'removed_shared')
}

pub fn checkout_extension_repo(token &Output) Step {
	return Step{name: 'checkout_extension_repo', external: .checkout,
		arguments: {'token': token.reference(), 'repository': r'zed-extensions/${{ matrix.repo }}', 'path': 'extension'}}
}

pub fn download_workflow_files() Step {
	return Step{name: 'download_workflow_files', external: .download_artifact, arguments: {'name': workflow_artifact_name, 'path': 'workflow-files'}}
}

pub fn sync_workflow_files(removed_ci Output, removed_shared Output) Step {
	return Step{name: 'sync_workflow_files', run: sync_script,
		env: {'REMOVED_CI': removed_ci.expression, 'REMOVED_SHARED': removed_shared.expression, 'MATRIX_REPO': r'${{ matrix.repo }}'}}
}

pub fn get_short_sha() (Step, Output) {
	return Step{name: 'get_short_sha', id: 'short-sha', run: short_sha_script}, step_output('short-sha', 'sha_short')
}

pub fn create_pull_request(token &Output, short_sha &Output, context &WorkflowInput, filter &WorkflowInput) Step {
	// Save my inbox from exploding on rollout
	assignee := expression("${filter.expr()} != '' && github.actor || ''")
	return Step{name: 'create_pull_request', id: 'create-pr', external: .create_pull_request,
		arguments: {'title': 'Update CI workflows to `${short_sha.reference()}`', 'branch': 'update-workflows',
			'token': token.reference(), 'body': pr_body_template.replace('{context_input}', context.reference()),
			'path': 'extension', 'assignees': assignee}}
}

pub fn enable_auto_merge(token &Output) Step {
	return Step{name: 'enable_auto_merge', run: auto_merge_script, working_directory: 'extension',
		env: {'GH_TOKEN': token.reference(), 'PR_NUMBER': r'${{ steps.create-pr.outputs.pull-request-number }}'}}
}

pub fn rollout_workflows_to_extension(fetch_repos_job &Job, removed_ci Output, removed_shared Output,
	context &WorkflowInput, filter &WorkflowInput, dependencies &Dependencies) Job {
	authentication, token := generate_token(false, dependencies)
	short_step, short_sha := get_short_sha()
	return Job{name: 'rollout_workflows_to_extension', needs: [fetch_repos_job.name.clone()],
		condition: "needs.${fetch_repos_job.name}.outputs.repos != '[]'", runner: dependencies.linux_small.clone(),
		timeout_minutes: 10, fail_fast: false, max_parallel: 10,
		matrix: {'repo': expression('fromJson(needs.${fetch_repos_job.name}.outputs.repos)')},
		steps: [authentication, checkout_extension_repo(&token), download_workflow_files(), sync_workflow_files(removed_ci, removed_shared), short_step,
			create_pull_request(&token, &short_sha, context, filter), enable_auto_merge(&token)]}
}

pub fn checkout_zed_repo_for_tag(token &Output) Step {
	return Step{name: 'checkout_zed_repo', external: .checkout, arguments: {'fetch-depth': '0', 'token': token.reference()}}
}

pub fn create_rollout_tag(rollout &Job, filter &WorkflowInput, dependencies &Dependencies) Job {
	authentication, token := generate_token(true, dependencies)
	return Job{name: 'create_rollout_tag', needs: [rollout.name.clone()], condition: "${filter.expr()} == ''",
		runner: dependencies.linux_small.clone(), timeout_minutes: 1,
		steps: [authentication, checkout_zed_repo_for_tag(&token), Step{name: 'update_ref', external: .update_ref,
			arguments: {'ref': 'refs/tags/${rollout_tag_name}', 'sha': r'${{ github.sha }}', 'token': token.reference(), 'force': 'true'}}]}
}

fn generate_token(current_repository bool, dependencies &Dependencies) (Step, Output) {
	mut token_args := {'app-id': dependencies.app_id.clone(), 'private-key': dependencies.app_private_key.clone(), 'permission-contents': 'write'}
	if !current_repository {
		token_args['owner'] = 'zed-extensions'
		token_args['repositories'] = r'${{ matrix.repo }}'
		token_args['permission-issues'] = 'write'
		token_args['permission-pull-requests'] = 'write'
		token_args['permission-workflows'] = 'write'
	}
	return Step{name: 'generate_token', id: 'authenticate', external: .generate_token, arguments: token_args}, step_output('authenticate', 'token')
}

fn expression(body string) string { return '\${{ ${body} }}' }
fn step_output(step string, name string) Output { return Output{expression: expression('steps.${step}.outputs.${name}')} }
fn job_output(job string, name string) Output { return Output{expression: expression('needs.${job}.outputs.${name}')} }

// The typed model retains missing gh_workflow/steps helpers instead of inventing
// action versions. Native generators resolve these specifications before export.
pub interface StepAdapter {
mut:
	resolve_step(step &Step) !Step
}
pub struct MissingAdapter {}
pub fn (mut _ MissingAdapter) resolve_step(step &Step) !Step {
	return error('missing workflow step adapter: ${step.external}')
}

pub fn resolve_workflow(workflow Workflow, mut adapter StepAdapter) !Workflow {
	mut jobs := []Job{}
	for job in workflow.jobs {
		mut steps := []Step{}
		for step in job.steps {
			if step.external == .none { steps << step.clone() }
			else { steps << adapter.resolve_step(&step)! }
		}
		jobs << Job{...job, steps: steps}
	}
	return Workflow{...workflow, jobs: jobs}
}

// A diagnostic AST is available even before native step attachment. It is not
// a GitHub Actions document and is never submitted or run by this module.
pub fn describe(workflow &Workflow) string { return json2.encode(workflow) }
