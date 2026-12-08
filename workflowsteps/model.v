module workflowsteps

// Typed data adapters for gh_workflow, runners::Platform and vars::StepOutput.
// They build workflow descriptions; invoking GitHub actions remains the caller's job.
pub enum Platform { linux mac windows }
pub enum ValueKind { string_value bool_value integer_value }
pub struct InputValue implements IClone {
pub:
 kind ValueKind
 text string
}
pub fn string_value(text &string) InputValue { return InputValue{.string_value, text.clone()} }
pub fn bool_value(value bool) InputValue { return InputValue{.bool_value, value.str()} }
pub fn integer_value(value int) InputValue { return InputValue{.integer_value, value.str()} }
pub struct Step implements IClone {
pub mut:
 name string
 uses string
 run string
 shell string
 id string
 condition string
 inputs map[string]InputValue
 env map[string]string
}
pub fn new_step(name &string) Step { return Step{name:name.clone()} }
pub fn (mut step Step) input(key &string, value InputValue) { step.inputs[key.clone()] = value }
pub fn (mut step Step) environment(key &string, value &string) { step.env[key.clone()] = value.clone() }
pub struct Job implements IClone {
pub mut:
 env map[string]string
 steps []Step
 needs []string
 condition string
 timeout_minutes int
}
pub struct NamedJob implements IClone { pub: name string job Job }
pub struct Workflow implements IClone { pub mut: name string permissions map[string]string default_shell string }
pub struct StepOutput implements IClone { pub: step_id string output string }
pub fn (output &StepOutput) str() string { return '$' + '{{ steps.' + output.step_id + '.outputs.' + output.output + ' }}' }

pub const bash_shell = 'bash -euxo pipefail {0}'
pub const pwsh_shell = 'pwsh'
pub const default_repository_owner_guard = "(github.repository_owner == 'zed-industries' || github.repository_owner == 'zed-extensions')"
pub const github_script_sha = 'f28e40c7f34bde8b3046d885e986cb6290c5673b'
pub const upload_artifact_sha = '043fb46d1a93c77aae656e7c1c64a875d1fc6a0a'
pub const download_artifact_sha = '3e5f45b2cfb9172054b4087a40e8e0b5a5461e7c'
pub const zippy_name = 'zed-zippy[bot]'
pub const zippy_email = '234243425+zed-zippy[bot]@users.noreply.github.com'
pub const zippy_committer = 'zed-zippy[bot] <234243425+zed-zippy[bot]@users.noreply.github.com>'

// Call-site names are explicit adapters for Rust's debug-only backtrace resolver.
// Frames are supplied nearest first, including the three internal resolver frames.
pub fn function_name(frames &[]string, caller int) string {
 raw := if caller + 3 < frames.len { frames[caller + 3].clone() } else { '<unknown>'.to_owned() }
 parts := raw.split(literal_0)
 mut found := false
 mut result := []string{}
 for part in parts {
  if found { result << part.clone() } else if part == 'workflows' { found = true }
 }
 return result.join(literal_1)
}
pub fn named_uses(name &string, owner &string, repo &string, revision &string) Step {
 return Step{name: name.clone(), uses: *owner + '/' + *repo + '@' + *revision}
}
pub fn named_bash(name &string, command &string) Step { return Step{name:name.clone(),run:command.clone()} }
pub fn named_pwsh(name &string, command &string) Step { return Step{name:name.clone(),run:command.clone(),shell:pwsh_shell} }
pub fn named_run(name &string, platform Platform, command &string) Step {
 return if platform == .windows { named_pwsh(name,command) } else { named_bash(name,command) }
}
pub fn named_workflow(caller_name &string) Workflow {
 parts := caller_name.split(literal_2)
 name := if parts.len > 0 { parts[..parts.len-1].join(literal_3) } else { ''.to_owned() }
 return Workflow{name:name,default_shell:bash_shell}
}
pub fn named_job(caller_name &string, job Job) NamedJob {
 parts := caller_name.split(literal_4)
 name := if parts.len > 0 { parts[parts.len-1].clone() } else { ''.to_owned() }
 return NamedJob{name:name,job:job}
}

// FluentBuilder consumes the old owner and returns the transformed owner.
pub fn builder_map[T,U](value T, transform fn (T) U) U { return transform(value) }
pub fn builder_when[T](value T, condition bool, then fn (T) T) T {
 if condition { return then(value) }
 return value
}
pub fn builder_when_else[T](value T, condition bool, then fn (T) T, otherwise fn (T) T) T {
 return if condition { then(value) } else { otherwise(value) }
}
pub fn builder_when_some[T,U](value T, option ?U, then fn (T,U) T) T {
 if payload := option { return then(value,payload) }
 return value
}
pub struct OptionalValue[T] { pub: value ?T }
pub fn builder_when_none[T,U](value T, option &OptionalValue[U], then fn (T) T) T {
 if _ := option.value { return value }
 return then(value)
}
