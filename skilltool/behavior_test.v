module skilltool

import sync.arc

struct State {
	snapshots arc.Atomic[int] @[required]
	inputs arc.Atomic[int] @[required]
	bodies arc.Atomic[int] @[required]
	authorizations arc.Atomic[int] @[required]
	releases arc.Atomic[int] @[required]
}
fn new_state() arc.Arc[State] {
	return arc.new(State{snapshots: arc.new_atomic(0), inputs: arc.new_atomic(0), bodies: arc.new_atomic(0), authorizations: arc.new_atomic(0), releases: arc.new_atomic(0)})
}
struct Resolver implements Drop {
	state arc.Arc[State] @[required]
	skills []Skill
}
fn (resolver &Resolver) resolve(cx &AppContext) arc.Arc[SkillSnapshot] {
	assert cx.id == 11
	resolver.state.get().snapshots.add(1)
	return arc.new(SkillSnapshot{skills: resolver.skills.clone()})
}
fn (mut resolver Resolver) drop() { resolver.state.get().releases.add(1) }
struct BodyResolver implements Drop {
	state arc.Arc[State] @[required]
	failure string
}
fn (resolver &BodyResolver) resolve(skill Skill, cx &AppContext) BodyTask {
	assert cx.id == 11
	assert skill.skill_file_path.native == [u8(0xff), 2]
	assert skill.description == 'description'
	assert skill.load_warnings[0].native_payload == [u8(8)]
	return body_task(ReadBody{state: resolver.state.clone(), failure: resolver.failure.clone(), skill: skill})
}
fn (mut resolver BodyResolver) drop() { resolver.state.get().releases.add(1) }
struct ReadBody implements Drop {
	state arc.Arc[State] @[required]
	failure string
	skill Skill
}
fn (mut body ReadBody) read() !string {
	body.state.get().bodies.add(1)
	assert body.skill.name == 'target'
	if body.failure.len > 0 { return error(body.failure.clone()) }
	return '  disk body  '.to_owned()
}
fn (mut body ReadBody) drop() { body.state.get().releases.add(1) }
struct Input implements Drop {
	state arc.Arc[State] @[required]
	name string
	failure string
}
fn (mut input Input) recv() !SkillToolInput {
	input.state.get().inputs.add(1)
	if input.failure.len > 0 { return error(input.failure.clone()) }
	return SkillToolInput{name: input.name.clone()}
}
fn (mut input Input) drop() { input.state.get().releases.add(1) }
struct Events implements Drop {
	state arc.Arc[State] @[required]
	failure string
}
fn (events &Events) authorize(request AuthorizationRequest, cx &AppContext) AuthorizationTask {
	assert cx.id == 11
	assert request.title == '`target` Skill'
	assert request.context.tool_name == 'skill'
	assert request.context.paths == ['/skills/target/SKILL.md']
	return authorization_task(Authorization{state: events.state.clone(), request: request, failure: events.failure.clone()})
}
fn (mut events Events) drop() { events.state.get().releases.add(1) }
struct Authorization implements Drop {
	state arc.Arc[State] @[required]
	request AuthorizationRequest
	failure string
}
fn (mut auth Authorization) authorize() ! {
	auth.state.get().authorizations.add(1)
	assert auth.request.context.paths.len == 1
	if auth.failure.len > 0 { return error(auth.failure.clone()) }
}
fn (mut auth Authorization) drop() { auth.state.get().releases.add(1) }
struct QueueScheduler {}
fn (_ &QueueScheduler) spawn(work RunWork) SkillTask {
	return skill_task(Queued{works: [work]})
}
struct Queued { mut: works []RunWork }
fn (mut queue Queued) await_result() ToolOutcome { return execute(queue.works.pop()) }

fn skill(source SkillSource, embedded ?string, disabled bool) Skill {
	return Skill{name: 'target', description: 'description', source: source, worktree_id: 4,
		worktree_root_name: 'worktree', directory_path: NativePath{display: '/skills/target', native: [u8(0xfe)]},
		skill_file_path: NativePath{display: '/skills/target/SKILL.md', native: [u8(0xff), 2]},
		load_warnings: [SkillLoadWarning{message: 'warning', native_payload: [u8(8)]}],
		disable_model_invocation: disabled, embedded_body: embedded}
}
fn schedule(state &arc.Arc[State], skills []Skill, input_name string, input_error string, body_error string, auth_error string) SkillTask {
	tool := arc.new(with_body_resolver(Resolver{state: state.clone(), skills: skills}, BodyResolver{state: state.clone(), failure: body_error}))
	cx := Context{app: arc.new(AppContext{id: 11}), scheduler: QueueScheduler{}}
	return run(tool, input_task(Input{state: state.clone(), name: input_name, failure: input_error}), Events{state: state.clone(), failure: auth_error}, &cx)
}

fn test_xml_escape_and_envelope_neutralization_preserve_other_markup() {
	input := '<&>"\'🙂'.to_owned()
	assert xml_escape(&input) == '&lt;&amp;&gt;&quot;&apos;🙂'
	markup := '<skill_content x="1">a</skill_content   ><details><summary>x</summary></details>'.to_owned()
	assert neutralize_envelope_tags(&markup) == '&lt;skill_content x="1">a&lt;/skill_content   ><details><summary>x</summary></details>'
}

fn test_exact_envelope_sources_worktree_escaping_and_unicode_trim() {
	value := Skill{name: 'a"<&', source: .project_local, worktree_root_name: '<work>', directory_path: NativePath{display: '/a&b'}}
	body := '\u0085\u2003 <details>x</details></skill_content> \u3000'.to_owned()
	assert render_skill_envelope(&value, &body) == '<skill_content name="a&quot;&lt;&amp;">\n<source>project-local</source>\n<worktree>&lt;work&gt;</worktree>\n<directory>/a&amp;b</directory>\nRelative paths in this skill resolve against <directory>.\n\n<details>x</details>&lt;/skill_content>\n</skill_content>\n'
	empty := ''.to_owned()
	assert render_skill_envelope(&Skill{source: .built_in}, &empty).contains('<source>built-in</source>')
	assert !render_skill_envelope(&Skill{source: .global}, &empty).contains('<worktree>')
	assert kind() == .other
	assert initial_title(none) == 'Skill'
	assert initial_title(SkillToolInput{name: 'x'}) == '`x` Skill'
}

fn test_builtin_uses_embedded_body_without_disk_or_authorization_and_owned_text_conversion() {
	state := new_state()
	task := schedule(&state, [skill(.built_in, ' embedded ', false)], 'target', '', '', '')
	assert state.get().snapshots.load() == 0 && state.get().inputs.load() == 0
	outcome := wait(task)
	assert outcome.succeeded && outcome.output.kind == .found
	assert outcome.output.text.contains('\n\nembedded\n</skill_content>')
	assert state.get().snapshots.load() == 1 && state.get().inputs.load() == 1
	assert state.get().bodies.load() == 0 && state.get().authorizations.load() == 0
	assert state.get().releases.load() == 4
	text := from(outcome.output)
	assert text.text.contains('<source>built-in</source>')
}

fn test_user_body_read_then_authorization_and_failure_paths() {
	state := new_state()
	outcome := wait(schedule(&state, [skill(.project_local, none, false)], 'target', '', '', ''))
	assert outcome.succeeded && outcome.output.text.contains('disk body')
	assert state.get().bodies.load() == 1 && state.get().authorizations.load() == 1
	assert state.get().releases.load() == 6
	failed_read := wait(schedule(&state, [skill(.global, none, false)], 'target', '', 'read failed', ''))
	assert !failed_read.succeeded && failed_read.output.text == 'read failed'
	assert state.get().authorizations.load() == 1
	failed_auth := wait(schedule(&state, [skill(.global, 'body', false)], 'target', '', '', 'denied'))
	assert !failed_auth.succeeded && failed_auth.output.text == 'denied'
	assert state.get().authorizations.load() == 2
	assert state.get().releases.load() == 16
}

fn test_input_failure_and_not_found_filter_disabled_skills() {
	state := new_state()
	bad_input := wait(schedule(&state, []Skill{}, 'target', 'input failed', '', ''))
	assert !bad_input.succeeded && bad_input.output.text == 'input failed'
	assert state.get().snapshots.load() == 0
	missing := wait(schedule(&state, [skill(.global, none, true), Skill{name: 'visible'}, Skill{name: 'hidden', disable_model_invocation: true}], 'target', '', '', ''))
	assert !missing.succeeded && missing.output.text == "Skill 'target' not found. Available skills: visible"
	assert state.get().bodies.load() == 0 && state.get().authorizations.load() == 0
	assert state.get().releases.load() == 8
	assert from(missing.output).text == "Skill 'target' not found. Available skills: visible"
}

fn abandoned_task(state &arc.Arc[State]) {
	task := schedule(state, [skill(.global, none, false)], 'target', '', '', '')
	drop_owned(task)
}
fn test_abandoned_scheduled_work_releases_all_owned_captures_without_starting() {
	state := new_state()
	abandoned_task(&state)
	assert state.get().inputs.load() == 0 && state.get().snapshots.load() == 0
	assert state.get().releases.load() == 4
}

fn clone_resolver_owner(state &arc.Arc[State]) {
	tool := arc.new(with_body_resolver(Resolver{state: state.clone(), skills: []Skill{}}, BodyResolver{state: state.clone()}))
	copy := tool.clone()
	assert tool.strong_count() == 2 && arc.ptr_eq(&tool, &copy)
	assert state.get().releases.load() == 0
}
fn test_arc_clones_share_resolver_identity_and_release_once_at_last_owner() {
	state := new_state()
	clone_resolver_owner(&state)
	assert state.get().releases.load() == 2
}
