module skilltool

import sync.arc

pub const name = 'skill'
pub enum ToolKind { other }
pub enum SkillSource { built_in global project_local }

// Sibling PathBuf adapters provide both lossless native bytes and the Rust
// to_string_lossy projection used by this tool's model-facing output.
pub struct NativePath implements IClone {
pub:
	native []u8
	display string
}
pub struct SkillLoadWarning implements IClone {
pub:
	message string
	native_payload []u8
}
pub struct Skill implements IClone {
pub:
	name string
	description string
	source SkillSource
	worktree_id u64
	worktree_root_name string
	directory_path NativePath
	skill_file_path NativePath
	load_warnings []SkillLoadWarning
	disable_model_invocation bool
	embedded_body ?string
}
pub struct SkillSnapshot { pub: skills []Skill }
pub struct SkillToolInput { pub: name string }
pub enum OutputKind { found error }
pub struct SkillToolOutput { pub: kind OutputKind text string }
pub struct ToolOutcome { pub: succeeded bool output SkillToolOutput }
pub struct LanguageModelToolResultContent { pub: text string }
pub struct AppContext { pub: id u64 native_payload []u8 }

pub struct PermissionContext {
pub:
	tool_name string
	paths []string
}
pub struct AuthorizationRequest {
pub:
	title string
	context PermissionContext
}

pub interface SkillsResolver { resolve(cx &AppContext) arc.Arc[SkillSnapshot] }
pub interface SkillBodyResolver { resolve(skill Skill, cx &AppContext) BodyTask }
pub interface ToolCallEventStream { authorize(request AuthorizationRequest, cx &AppContext) AuthorizationTask }
pub interface Scheduler { spawn(work RunWork) SkillTask }

pub struct Context {
pub:
	app arc.Arc[AppContext] @[required]
	scheduler Scheduler
}

pub struct SkillTool {
	skills arc.Arc[SkillsResolver] @[required]
	body_resolver arc.Arc[SkillBodyResolver] @[required]
}

pub fn with_body_resolver(skills SkillsResolver, body_resolver SkillBodyResolver) SkillTool {
	return SkillTool{skills: arc.new(skills), body_resolver: arc.new(body_resolver)}
}

pub fn kind() ToolKind { return .other }

pub fn initial_title(input ?SkillToolInput) string {
	if parsed := input { return '`${parsed.name}` Skill' }
	return 'Skill'.to_owned()
}

pub fn from(output SkillToolOutput) LanguageModelToolResultContent {
	return LanguageModelToolResultContent{text: output.text}
}

fn failed(message string) ToolOutcome {
	return ToolOutcome{output: SkillToolOutput{kind: .error, text: message}}
}

// Native adapters receive owning work objects and may schedule, await or cancel
// them. Their implementations must retain native handles until Drop; no V stack
// pointer or raw escaping closure capture is needed by these interfaces.
pub struct RunWork implements Owned {
	tool arc.Arc[SkillTool] @[required]
	events ToolCallEventStream
	app arc.Arc[AppContext] @[required]
mut:
	inputs []InputTask
}

pub fn run(tool arc.Arc[SkillTool], input InputTask, events ToolCallEventStream, cx &Context) SkillTask {
	return cx.scheduler.spawn(RunWork{tool: tool, inputs: [input], events: events, app: cx.app.clone()})
}

pub fn execute(work RunWork) ToolOutcome {
	mut owner := work
	pending_input := owner.inputs.pop()
	input := receive(pending_input) or { return failed(err.msg()) }
	snapshot := owner.tool.get().skills.get().resolve(owner.app.get())
	mut found := []Skill{}
	mut available := []string{}
	for skill in snapshot.get().skills {
		if !skill.disable_model_invocation {
			available << skill.name.clone()
			if skill.name == input.name && found.len == 0 { found << skill.clone() }
		}
	}
	if found.len == 0 { return failed("Skill '${input.name}' not found. Available skills: ${available.join(', ')}") }
	skill := found.pop()
	skill_file_path := skill.skill_file_path.display.clone()
	body := if embedded := skill.embedded_body {
		embedded.clone()
	} else {
		reading := owner.tool.get().body_resolver.get().resolve(skill.clone(), owner.app.get())
		read_body(reading) or { return failed(err.msg()) }
	}
	rendered := render_skill_envelope(&skill, &body)
	if skill.source != .built_in {
		authorization := owner.events.authorize(AuthorizationRequest{
			title: initial_title(SkillToolInput{name: input.name.clone()})
			context: PermissionContext{tool_name: name.to_owned(), paths: [skill_file_path]}
		}, owner.app.get())
		authorize(authorization) or { return failed(err.msg()) }
	}
	return ToolOutcome{succeeded: true, output: SkillToolOutput{kind: .found, text: rendered}}
}
