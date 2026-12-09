module xtaskbumpversion

const token_step_id = 'generate-token'
const token_output_name = 'token'
const main_sha_output = 'main_sha'
const commit_output_name = 'commit'
const stable_tag_output = 'stable_tag'
const branch_kind = 'branch'
const tag_kind = 'tag'

// Translation of tooling/xtask/src/tasks/workflows/bump_zed_version.rs.
// Workflow construction owns the final jobs and steps. Referenced inputs,
// producer jobs and output expressions are borrowed while building consumers.
pub enum StepKind {
	run
	helper
}

pub struct Step {
pub:
	kind   StepKind
	name   string
	id     string
	script string
	helper string
	inputs map[string]string
}

pub struct WorkflowInput {
pub:
	name          string
	default_value string
	description   string
	input_type    string = 'string'
}

pub fn (input &WorkflowInput) expr() string {
	return 'inputs.${input.name}'
}

pub struct Job {
pub:
	name        string
	condition   string
	runner      string
	permissions map[string]string
	needs       []string
	outputs     map[string]string
	steps       []Step
}

pub struct Workflow {
pub:
	name          string
	permissions   map[string]string
	default_shell string
	dispatch      WorkflowInput
	jobs          []Job
}

pub struct JobOutput {
pub:
	job  string
	name string
}

pub fn (output &JobOutput) str() string {
	return '\${{ needs.${output.job}.outputs.${output.name} }}'
}

pub struct ResolvedOutputs {
pub:
	next_version   JobOutput
	pr_branch      JobOutput
	preview_branch JobOutput
	preview_tag    JobOutput
	stable_branch  JobOutput
}

// Runner values and helper implementations belong to sibling Rust modules.
// Preserve helper calls and arguments explicitly instead of inventing action
// versions. An emitter binds these records to those dependencies.
pub struct Bindings {
pub:
	linux_xl      string = 'placeholder:runners::LINUX_XL'
	linux_default string = 'placeholder:runners::LINUX_DEFAULT'
	bash_shell    string = 'bash -euxo pipefail {0}'
}

fn step_output(id &string, name &string) string {
	return '\${{ steps.${*id}.outputs.${*name} }}'
}

fn authenticate(permissions map[string]string) Step {
	mut inputs := permissions.clone()
	inputs['repository'] = 'current'
	return Step{kind: .helper, name: 'steps::authenticate_as_zippy', id: 'generate-token',
		helper: 'steps.authenticate_as_zippy', inputs: inputs}
}

fn token_expression() string {
	return step_output(&token_step_id, &token_output_name)
}

fn checkout(reference string) Step {
	return Step{kind: .helper, name: 'steps::checkout_repo', helper: 'steps.checkout_repo',
		inputs: {'token': token_expression(), 'ref': reference}}
}

fn create_ref(kind &string, reference string, sha string) Step {
	return Step{kind: .helper, name: 'steps::create_${*kind}', helper: 'steps.create_ref',
		inputs: {'kind': kind.clone(), 'ref': reference, 'sha': sha, 'token': token_expression()}}
}

fn bot_commit(message string, branch string) Step {
	return Step{kind: .helper, name: 'steps::BotCommitStep', id: 'commit', helper: 'steps.BotCommitStep',
		inputs: {'message': message, 'branch': branch, 'token': token_expression(),
			'files': 'crates/zed/RELEASE_CHANNEL'}}
}

pub fn bump_zed_version(bindings &Bindings) Workflow {
	target := WorkflowInput{name: 'target', default_value: 'all',
		description: 'Which channels to bump: all, main, preview, or stable'}
	versions_job, outputs := resolve_versions(bindings)
	main_job := bump_main(&target, &versions_job, &outputs, bindings)
	preview_job := create_preview_branch(&target, &versions_job, &outputs, bindings)
	stable_job := promote_to_stable(&target, &versions_job, &outputs, bindings)
	return Workflow{name: 'bump_zed_version', permissions: {'contents': 'read'},
		default_shell: bindings.bash_shell.clone(), dispatch: target,
		jobs: [versions_job, main_job, preview_job, stable_job]}
}

pub fn extract_versions() Step {
	return Step{kind: .run, name: 'bump_zed_version::resolve_versions::extract_versions',
		id: 'versions', script: extract_versions_script.to_owned()}
}

pub fn resolve_versions(bindings &Bindings) (Job, ResolvedOutputs) {
	auth := authenticate({'contents': 'read'})
	versions_step := extract_versions()
	names := ['next_version', 'pr_branch', 'preview_branch', 'preview_tag', 'stable_branch']
	mut outputs := map[string]string{}
	for name in names {
		outputs[name.clone()] = step_output(&versions_step.id, &name)
	}
	job := Job{name: 'resolve_versions', condition: "github.repository_owner == 'zed-industries'",
		runner: bindings.linux_xl.clone(), outputs: outputs,
		steps: [auth, checkout('main'), versions_step]}
	resolved := ResolvedOutputs{
		next_version: JobOutput{job: job.name.clone(), name: 'next_version'}
		pr_branch: JobOutput{job: job.name.clone(), name: 'pr_branch'}
		preview_branch: JobOutput{job: job.name.clone(), name: 'preview_branch'}
		preview_tag: JobOutput{job: job.name.clone(), name: 'preview_tag'}
		stable_branch: JobOutput{job: job.name.clone(), name: 'stable_branch'}
	}
	return job, resolved
}

pub fn bump_version() Step {
	return Step{kind: .run, name: 'bump_zed_version::bump_main::bump_version',
		script: 'cargo set-version -p zed --bump minor'}
}

pub fn bump_main(target &WorkflowInput, versions_job &Job, outputs &ResolvedOutputs,
	bindings &Bindings) Job {
	auth := authenticate({'contents': 'write', 'issues': 'write', 'pull-requests': 'write'})
	return Job{name: 'bump_main',
		condition: "${target.expr()} == 'all' || ${target.expr()} == 'main'",
		permissions: {'contents': 'write', 'pull-requests': 'write'},
		needs: [versions_job.name.clone()], runner: bindings.linux_default.clone(),
		steps: [auth, checkout('main'), Step{kind: .helper,
			name: 'steps::install_cargo_edit', helper: 'steps.install_cargo_edit'},
			bump_version(), Step{kind: .helper, name: 'steps::CreatePrStep',
				helper: 'steps.CreatePrStep', inputs: {
					'title': 'Bump Zed to v${outputs.next_version.str()}'
					'branch': outputs.pr_branch.str()
					'token': token_expression()
				}}]}
}

pub fn promote_to_preview() Step {
	return Step{kind: .run, name: 'bump_zed_version::create_preview_branch::promote_to_preview',
		script: 'echo -n preview > crates/zed/RELEASE_CHANNEL'}
}

pub fn get_main_sha() Step {
	return Step{kind: .run, name: 'bump_zed_version::create_preview_branch::get_main_sha',
		id: 'main-sha', script: 'echo "main_sha=\$(git rev-parse HEAD)" >> "\$GITHUB_OUTPUT"'}
}

pub fn create_preview_branch(target &WorkflowInput, versions_job &Job, outputs &ResolvedOutputs,
	bindings &Bindings) Job {
	auth := authenticate({'contents': 'write', 'workflows': 'write'})
	main_sha_step := get_main_sha()
	main_sha := step_output(&main_sha_step.id, &main_sha_output)
	commit_step := bot_commit('${outputs.preview_branch.str()} preview for @\${{ github.actor }}',
		outputs.preview_branch.str())
	commit_sha := step_output(&commit_step.id, &commit_output_name)
	return Job{name: 'create_preview_branch',
		condition: "${target.expr()} == 'all' || ${target.expr()} == 'preview'",
		permissions: {'contents': 'write'}, needs: [versions_job.name.clone()],
		runner: bindings.linux_default.clone(),
		steps: [auth, checkout('main'), main_sha_step, promote_to_preview(),
			create_ref(&branch_kind, outputs.preview_branch.str(), main_sha), commit_step,
			create_ref(&tag_kind, outputs.preview_tag.str(), commit_sha)]}
}

pub fn promote_to_stable(target &WorkflowInput, versions_job &Job, outputs &ResolvedOutputs,
	bindings &Bindings) Job {
	auth := authenticate({'contents': 'write', 'workflows': 'write'})
	read_version_step := Step{kind: .run, name: 'bump_zed_version::promote_to_stable',
		id: 'stable-info', script: read_stable_version_script.to_owned()}
	stable_tag := step_output(&read_version_step.id, &stable_tag_output)
	write_channel := Step{kind: .run, name: 'bump_zed_version::promote_to_stable',
		script: 'echo -n stable > crates/zed/RELEASE_CHANNEL'}
	commit_step := bot_commit('${outputs.stable_branch.str()} stable for @\${{ github.actor }}',
		outputs.stable_branch.str())
	commit_sha := step_output(&commit_step.id, &commit_output_name)
	return Job{name: 'promote_to_stable',
		condition: "${target.expr()} == 'all' || ${target.expr()} == 'stable'",
		permissions: {'contents': 'write'}, needs: [versions_job.name.clone()],
		runner: bindings.linux_default.clone(),
		steps: [auth, checkout(outputs.stable_branch.str()), read_version_step, write_channel,
			commit_step, create_ref(&tag_kind, stable_tag, commit_sha)]}
}
