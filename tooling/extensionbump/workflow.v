module extensionbump

// A typed translation of gh_workflow's builders. Missing sibling helpers are
// explicit helper steps, with their arguments retained for a future emitter.
pub enum StepKind {
	run
	uses
	helper
}

pub struct Step implements IClone {
pub:
	kind   StepKind
	id     string
	name   string
	shell  string
	run    string
	uses   string
	helper string
	env    map[string]string
	inputs map[string]string
}

pub struct StepOutput implements IClone {
pub:
	step string
	name string
}

pub fn (output &StepOutput) str() string {
	return '\${{ steps.${output.step}.outputs.${output.name} }}'
}

pub fn (output &StepOutput) as_job_output(job &Job) JobOutput {
	return JobOutput{ job: job.name.clone(), name: output.name.clone() }
}

pub struct JobOutput implements IClone {
pub:
	job  string
	name string
}

pub fn (output &JobOutput) expr() string { return 'needs.${output.job}.outputs.${output.name}' }

pub fn (output &JobOutput) str() string { return '\${{ ${output.expr()} }}' }

pub struct WorkflowInput implements IClone {
pub:
	name          string
	kind          string
	default_value ?string
}

pub fn (input &WorkflowInput) expr() string { return 'inputs.${input.name}' }

pub fn (input &WorkflowInput) str() string { return '\${{ ${input.expr()} }}' }

pub struct WorkflowSecret implements IClone {
pub:
	name        string
	description string
	required    bool = true
}

pub fn (secret &WorkflowSecret) str() string { return '\${{ secrets.${secret.name} }}' }

pub struct Defaults implements IClone {
pub:
	shell             string
	working_directory string
}

pub struct Job implements Owned {
pub:
	name            string
	needs           []string
	defaults        Defaults
	condition       string
	runs_on         string
	timeout_minutes ?u32
	outputs         map[string]string
	steps           []Step
}

pub struct Workflow implements Owned {
pub:
	name        string
	permissions map[string]string
	inputs      []WorkflowInput
	secrets     []WorkflowSecret
	concurrency string
	env         map[string]string
	jobs        []Job
}

// These values are defined in sibling workflow modules, not in this Rust file.
// Empty bindings remain visible placeholders instead of guessed action revisions.
pub struct WorkflowBindings {
pub:
	linux_small       string = 'placeholder:runners::LINUX_SMALL'
	bash_shell        string = 'bash -euxo pipefail {0}'
	owner_guard       string = "(github.repository_owner == 'zed-industries' || github.repository_owner == 'zed-extensions')"
	extension_cli_sha string = 'placeholder:extension_tests::ZED_EXTENSION_CLI_SHA'
	concurrency       string = 'placeholder:one_workflow_per_non_main_branch_and_token(extension-bump)'
}

// This is used by various extensions repos in the zed-extensions org to bump extension versions.
pub fn extension_bump(bindings &WorkflowBindings) Workflow {
	bump_type := WorkflowInput{ name: 'bump-type', kind: 'string', default_value: 'patch' }
	// TODO: Ideally, this would have a default of `false`, but this is currently not
	// supported in gh-workflows
	force_bump := WorkflowInput{ name: 'force-bump', kind: 'boolean' }
	working_directory := WorkflowInput{ name: 'working-directory', kind: 'string', default_value: '.' }
	app_id, app_secret := extension_workflow_secrets()
	check, changed_step, current_step := check_version_changed(bindings)
	changed := changed_step.as_job_output(&check)
	current := current_step.as_job_output(&check)
	dependencies := [check.name.clone()]
	bump := bump_extension_version(&dependencies, &current, &bump_type, &changed, &force_bump, &app_id, &app_secret, bindings)
	label, tag_step := create_version_label(&dependencies, &changed, &current, &app_id, &app_secret, bindings)
	tag := tag_step.as_job_output(&label)
	release_dependencies := [check.name.clone(), label.name.clone()]
	release := trigger_release(&release_dependencies, tag, &app_id, &app_secret, bindings)
	return Workflow{
		name:        'extension-bump'
		permissions: {
			'contents': 'read'
		}
		inputs:      [bump_type, force_bump, working_directory]
		secrets:     [app_id, app_secret]
		concurrency: bindings.concurrency.clone()
		env:         {
			'CARGO_TERM_COLOR':      'always'
			'RUST_BACKTRACE':        '1'
			'CARGO_INCREMENTAL':     '0'
			'ZED_EXTENSION_CLI_SHA': bindings.extension_cli_sha.clone()
		}
		jobs:        [check, bump, label, release]
	}
}

pub fn extension_job_defaults(bindings &WorkflowBindings) Defaults {
	return Defaults{ shell: bindings.bash_shell.clone(), working_directory: r'${{ inputs.working-directory }}' }
}

pub fn check_version_changed(bindings &WorkflowBindings) (Job, StepOutput, StepOutput) {
	compare, changed, current := compare_versions()
	job := Job{
		name:            'check_version_changed'
		defaults:        extension_job_defaults(bindings)
		condition:       bindings.owner_guard.clone()
		runs_on:         bindings.linux_small.clone()
		timeout_minutes: u32(1)
		outputs:         {
			changed.name.clone(): changed.str()
			current.name.clone(): current.str()
		}
		steps:           [checkout_repo(true), compare]
	}
	return job, changed, current
}

pub fn create_version_label(dependencies &[]string, changed &JobOutput, current &JobOutput, app_id &WorkflowSecret, app_secret &WorkflowSecret, bindings &WorkflowBindings) (Job, StepOutput) {
	generate, token := generate_token(app_id, app_secret, 'current', {
		'contents': 'write'
	})
	determine, tag := determine_tag(current)
	tag_ref := create_version_tag(&tag, token)
	job := Job{
		name:            'create_version_label'
		needs:           dependencies.clone()
		defaults:        extension_job_defaults(bindings)
		condition:       "${bindings.owner_guard} && github.event_name == 'push' && github.ref == 'refs/heads/main' && ${changed.expr()} == 'true'"
		outputs:         {
			tag.name.clone(): tag.str()
		}
		runs_on:         bindings.linux_small.clone()
		timeout_minutes: u32(1)
		steps:           [generate, checkout_repo(false), determine, tag_ref]
	}
	return job, tag
}

pub fn create_version_tag(tag &StepOutput, generated_token StepOutput) Step {
	return Step{
		kind:   .helper
		helper: 'steps.create_ref'
		inputs: {
			'ref-kind': 'tag'
			'ref':      tag.str()
			'sha':      'context'
			'token':    generated_token.str()
		}
	}
}

pub fn determine_tag(current &JobOutput) (Step, StepOutput) {
	step := Step{
		kind:  .run
		id:    'determine-tag'
		shell: 'bash'
		run:   determine_tag_script()
		env:   {
			'CURRENT_VERSION': current.str()
			'WORKING_DIR':     r'${{ inputs.working-directory }}'
		}
	}
	return step, StepOutput{ step: 'determine-tag', name: 'tag' }
}

/// Compares the current and previous commit and checks whether versions changed inbetween.
pub fn compare_versions() (Step, StepOutput, StepOutput) {
	step := Step{ kind: .run, id: 'compare-versions-check', shell: 'bash', run: compare_versions_script() }
	return step, StepOutput{ step: 'compare-versions-check', name: 'version_changed' }, StepOutput{ step: 'compare-versions-check', name: 'current_version' }
}

pub fn bump_extension_version(dependencies &[]string, current &JobOutput, bump_type &WorkflowInput, changed &JobOutput, force_bump &WorkflowInput, app_id &WorkflowSecret, app_secret &WorkflowSecret, bindings &WorkflowBindings) Job {
	generate, token := generate_token(app_id, app_secret, 'current', {
		'contents':      'write'
		'issues':        'write'
		'pull-requests': 'write'
	})
	bump, _, title, body, branch := bump_version(current, bump_type)
	return Job{
		name:            'bump_extension_version'
		needs:           dependencies.clone()
		defaults:        extension_job_defaults(bindings)
		condition:       "${bindings.owner_guard} &&\n(${force_bump.expr()} == true || ${changed.expr()} == 'false')"
		runs_on:         bindings.linux_small.clone()
		timeout_minutes: u32(5)
		steps:           [generate, checkout_repo(false),
			Step{ kind: .helper, helper: 'steps.cache_rust_dependencies_namespace' },
			install_bump_2_version(), bump, create_pull_request(title, body, token, branch)]
	}
}

pub fn install_bump_2_version() Step {
	return Step{ kind: .run, shell: 'bash', run: 'pip install bump2version --break-system-packages' }
}

pub fn bump_version(current &JobOutput, bump_type &WorkflowInput) (Step, StepOutput, StepOutput, StepOutput, StepOutput) {
	step := Step{
		kind:  .run
		id:    'bump-version'
		shell: 'bash'
		run:   bump_version_script()
		env:   {
			'OLD_VERSION': current.str()
			'BUMP_TYPE':   bump_type.str()
			'WORKING_DIR': r'${{ inputs.working-directory }}'
		}
	}
	return step, StepOutput{ step: 'bump-version', name: 'new_version' }, StepOutput{ step: 'bump-version', name: 'title' }, StepOutput{ step: 'bump-version', name: 'body' }, StepOutput{ step: 'bump-version', name: 'branch_name' }
}

pub fn create_pull_request(title StepOutput, body StepOutput, token StepOutput, branch StepOutput) Step {
	return Step{
		kind:   .helper
		helper: 'steps.CreatePrStep'
		inputs: {
			'title':  title.str()
			'body':   body.str()
			'token':  token.str()
			'branch': branch.str()
		}
	}
}

pub fn trigger_release(dependencies &[]string, tag JobOutput, app_id &WorkflowSecret, app_secret &WorkflowSecret, bindings &WorkflowBindings) Job {
	generate, token := generate_token(app_id, app_secret, 'zed-industries/extensions', {
		'contents':      'write'
		'issues':        'write'
		'members':       'read'
		'pull-requests': 'write'
	})
	get_id, extension_id := get_extension_id()
	release, pr_number := release_action(extension_id, tag, &token)
	return Job{
		name:      'trigger_release'
		needs:     dependencies.clone()
		defaults:  extension_job_defaults(bindings)
		condition: bindings.owner_guard.clone()
		runs_on:   bindings.linux_small.clone()
		steps:     [generate, checkout_repo(false), get_id, release,
			enable_automerge_if_staff(pr_number, token)]
	}
}

pub fn get_extension_id() (Step, StepOutput) {
	return Step{ kind: .run, id: 'get-extension-id', shell: 'bash', run: get_extension_id_script() }, StepOutput{ step: 'get-extension-id', name: 'extension_id' }
}

pub fn release_action(extension_id StepOutput, tag JobOutput, token &StepOutput) (Step, StepOutput) {
	step := Step{
		kind:   .uses
		id:     'extension-update'
		uses:   'huacnlee/zed-extension-action@82920ff0876879f65ffbcfa3403589114a8919c6'
		inputs: {
			'extension-name': extension_id.str()
			'push-to':        'zed-industries/extensions'
			'tag':            tag.str()
		}
		env:    {
			'COMMITTER_TOKEN': token.str()
		}
	}
	return step, StepOutput{ step: 'extension-update', name: 'pull-request-number' }
}

pub fn enable_automerge_if_staff(pr_number StepOutput, token StepOutput) Step {
	return Step{
		kind:   .helper
		name:   'enable_automerge_if_staff'
		helper: 'steps.github_script'
		run:    enable_automerge_if_staff_script()
		env:    {
			'PR_NUMBER': pr_number.str()
		}
		inputs: {
			'token': token.str()
		}
	}
}

pub fn extension_workflow_secrets() (WorkflowSecret, WorkflowSecret) {
	return WorkflowSecret{ name: 'app-id', description: 'The app ID used to create the PR' }, WorkflowSecret{ name: 'app-secret', description: 'The app secret for the corresponding app ID' }
}

fn checkout_repo(full_history bool) Step {
	return Step{
		kind:   .helper
		helper: 'steps.checkout_repo'
		inputs: {
			'full-history': full_history.str()
		}
	}
}

fn generate_token(app_id &WorkflowSecret, app_secret &WorkflowSecret, repository string, permissions map[string]string) (Step, StepOutput) {
	mut inputs := permissions.clone()
	inputs['app-id'] = app_id.str()
	inputs['app-secret'] = app_secret.str()
	inputs['repository'] = repository
	return Step{ kind: .helper, id: 'generate-token', helper: 'steps.generate_token', inputs: inputs }, StepOutput{ step: 'generate-token', name: 'token' }
}
