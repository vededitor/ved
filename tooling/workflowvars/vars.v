// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of tooling/xtask/src/tasks/workflows/vars.rs.
module workflowvars

// Typed gh_workflow/runners/steps adapters. Values own their strings and
// collections. Builder calls consume the value, just as the Rust builders do.
pub enum Platform { linux mac windows }

pub struct Env {
pub mut:
	values map[string]string
}

pub struct Concurrency {
pub:
	group string
	cancel_in_progress bool
}

pub struct Job {
pub mut:
	needs []string
	condition string
}

pub struct NamedJob {
pub:
	name string
pub mut:
	job Job
}

pub struct Step {
pub:
	id ?string
	run ?string
}

pub struct WorkflowDispatchInput {
pub mut:
	description string
	required bool
	input_type string
	default_value ?string
}

pub struct WorkflowCallInput {
pub mut:
	description string
	required bool
	input_type string
	default_value ?string
}

pub struct WorkflowCallSecret {
pub:
	description string
	required bool
}

pub type Serializer = fn (text &string) !string

pub fn bundle_envs(platform Platform) Env {
	mut env := Env{values: {
		'CARGO_INCREMENTAL': '0'
		'ZED_CLIENT_CHECKSUM_SEED': zed_client_checksum_seed
		'ZED_MINIDUMP_ENDPOINT': zed_sentry_minidump_endpoint
	}}
	match platform {
		.linux {}
		.mac {
			env.values['MACOS_CERTIFICATE'] = macos_certificate
			env.values['MACOS_CERTIFICATE_PASSWORD'] = macos_certificate_password
			env.values['APPLE_NOTARIZATION_KEY'] = apple_notarization_key
			env.values['APPLE_NOTARIZATION_KEY_ID'] = apple_notarization_key_id
			env.values['APPLE_NOTARIZATION_ISSUER_ID'] = apple_notarization_issuer_id
		}
		.windows {
			env.values['AZURE_TENANT_ID'] = azure_signing_tenant_id
			env.values['AZURE_CLIENT_ID'] = azure_signing_client_id
			env.values['AZURE_CLIENT_SECRET'] = azure_signing_client_secret
			env.values['ACCOUNT_NAME'] = azure_signing_account_name
			env.values['CERT_PROFILE_NAME'] = azure_signing_cert_profile_name
			env.values['ENDPOINT'] = azure_signing_endpoint
			env.values['FILE_DIGEST'] = 'SHA256'
			env.values['TIMESTAMP_DIGEST'] = 'SHA256'
			env.values['TIMESTAMP_SERVER'] = 'http://timestamp.acs.microsoft.com'
		}
	}
	return env
}

pub fn one_workflow_per_non_main_branch() Concurrency {
	token := ''
	return one_workflow_per_non_main_branch_and_token(&token)
}

pub fn one_workflow_per_non_main_branch_and_token(token &string) Concurrency {
	return Concurrency{
		group: '\${{ github.workflow }}-\${{ github.ref_name }}-\${{ github.ref_name == \'main\' && github.sha || \'anysha\' }}${*token}'
		cancel_in_progress: true
	}
}

// Represents a pattern to check for changed files and corresponding output variable.
pub struct PathCondition {
pub:
	name string
	pattern string
	invert bool
pub mut:
	set_by_step ?string
}

pub fn new_path_condition(name &string, pattern &string) PathCondition {
	return PathCondition{name: name.clone(), pattern: pattern.clone()}
}

pub fn inverted_path_condition(name &string, pattern &string) PathCondition {
	return PathCondition{name: name.clone(), pattern: pattern.clone(), invert: true}
}

pub struct PathContextCondition['a] {
	condition &'a PathCondition
	run_in_merge_queue bool
}

pub fn (condition &'a PathCondition) and_always['a]() PathContextCondition['a] {
	return PathContextCondition['a]{condition: condition, run_in_merge_queue: true}
}

pub fn (condition &'a PathCondition) and_not_in_merge_queue['a]() PathContextCondition['a] {
	return PathContextCondition['a]{condition: condition, run_in_merge_queue: false}
}

pub fn (context &PathContextCondition['a]) then['a](job NamedJob) NamedJob {
	step := context.condition.set_by_step or { panic('condition ${context.condition.name},is never set') }
	mut result := job
	result.job.needs << step.clone()
	suffix := if context.run_in_merge_queue { '' } else { "&& github.event_name != 'merge_group'" }
	result.job.condition = "needs.${step}.outputs.${context.condition.name} == 'true' ${suffix}".trim_space()
	return result
}

pub struct StepOutput {
pub:
	name string
	step_id string
}

pub fn new_step_output(step &Step, name &string) StepOutput {
	id := step.id or { panic('Steps that produce outputs must have an ID') }
	if command := step.run {
		assert command.contains(*name), "Step output with name '${*name}' must occur at least once in run command with ID ${id}!"
	}
	return StepOutput{name: name.clone(), step_id: id.clone()}
}

pub fn new_step_output_unchecked(step &Step, name &string) StepOutput {
	id := step.id or { panic('Steps that produce outputs must have an ID') }
	return StepOutput{name: name.clone(), step_id: id.clone()}
}

pub fn (output &StepOutput) expr() string { return 'steps.${output.step_id}.outputs.${output.name}' }
pub fn (output &StepOutput) str() string { return '\${{ ${output.expr()} }}' }
pub fn (output &StepOutput) serialize(serializer Serializer) !string {
	text := output.str()
	return serializer(&text)
}
pub fn (output StepOutput) as_job_output(job &NamedJob) JobOutput {
	return JobOutput{job_name: job.name.clone(), name: output.name.clone()}
}

pub struct JobOutput {
pub:
	job_name string
	name string
}

pub fn (output &JobOutput) expr() string { return 'needs.${output.job_name}.outputs.${output.name}' }
pub fn (output &JobOutput) str() string { return '\${{ ${output.expr()} }}' }
pub fn (output &JobOutput) serialize(serializer Serializer) !string {
	text := output.str()
	return serializer(&text)
}

pub struct WorkflowInput {
pub:
	input_type string
	name string
pub mut:
	default_value ?string
	description_value ?string
}

pub fn string_input(name &string, default_value ?string) WorkflowInput {
	return WorkflowInput{input_type: 'string', name: name.clone(), default_value: default_value}
}

pub fn bool_input(name &string, default_value ?bool) WorkflowInput {
	mut result := WorkflowInput{input_type: 'boolean', name: name.clone()}
	if value := default_value { result.default_value = value.str() }
	return result
}

pub fn (input WorkflowInput) description(text &string) WorkflowInput {
	mut result := input
	result.description_value = text.clone()
	return result
}

pub fn (input &WorkflowInput) input() WorkflowDispatchInput {
	description := if value := input.description_value { value.clone() } else { input.name.clone() }
	mut result := WorkflowDispatchInput{description: description, required: input.default_value == none, input_type: input.input_type.clone()}
	if value := input.default_value { result.default_value = value.clone() }
	return result
}

pub fn (input &WorkflowInput) call_input() WorkflowCallInput {
	mut result := WorkflowCallInput{description: input.name.clone(), required: input.default_value == none, input_type: input.input_type.clone()}
	if value := input.default_value { result.default_value = value.clone() }
	return result
}

pub fn (input &WorkflowInput) expr() string { return 'inputs.${input.name}' }
pub fn (input &WorkflowInput) str() string { return '\${{ ${input.expr()} }}' }
pub fn (input &WorkflowInput) serialize(serializer Serializer) !string {
	text := input.str()
	return serializer(&text)
}

pub struct WorkflowSecret {
pub:
	name string
	description string
	required bool = true
}

pub fn new_workflow_secret(name &string, description &string) WorkflowSecret {
	return WorkflowSecret{name: name.clone(), description: description.clone(), required: true}
}

pub fn (secret &WorkflowSecret) secret_configuration() WorkflowCallSecret {
	return WorkflowCallSecret{description: secret.description.clone(), required: secret.required}
}

pub fn (secret &WorkflowSecret) str() string { return '\${{ secrets.${secret.name} }}' }
pub fn (secret &WorkflowSecret) serialize(serializer Serializer) !string {
	text := secret.str()
	return serializer(&text)
}

// NOTE: these asset names also exist in the zed.dev codebase.
pub fn all_assets() []string {
	return [asset_mac_aarch64, asset_mac_x86_64, asset_linux_aarch64, asset_linux_x86_64,
		asset_bwrap_linux_aarch64, asset_bwrap_linux_x86_64, asset_windows_x86_64,
		asset_windows_aarch64, asset_remote_server_mac_aarch64, asset_remote_server_mac_x86_64,
		asset_remote_server_linux_aarch64, asset_remote_server_linux_x86_64,
		asset_remote_server_windows_aarch64, asset_remote_server_windows_x86_64]
}
