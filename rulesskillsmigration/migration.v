// SPDX-License-Identifier: GPL-3.0-or-later
module rulesskillsmigration

import os
import sync.arc

pub enum Stage {
	store_wait
	scan_open_wait
	scan_next_wait
	scan_file_wait
	skill_next
	skill_body_wait
	skill_pick_wait
	skill_create_wait
	skill_write_wait
	builtin_next
	builtin_body_wait
	default_next
	default_body_wait
	agents_load_wait
	agents_write_wait
	result_start
	result_write_wait
	done_write_wait
	complete
	failed
}

struct Work implements Owned, Drop {
mut:
	process          arc.Arc[ProcessState] @[required]
	stage            Stage
	jobs             []IoJob
	stores           []NativeHandle
	streams          []NativeHandle
	defaults         []Rule
	rules            []Rule
	builtins         []BuiltinPrompt
	entries          []MigrationEntry
	appended_indices []int
	existing         ExistingSkillContents
	result           MigrationResult
	index            int
	builtin_index    int
	default_index    int
	suffix           int
	current_title    string
	current_body     string
	current_slug     string
	current_name     string
	current_dir      string
	current_content  string
	failure          string
	dropped          bool
}

fn (mut work Work) drop() {
	if work.dropped { return }
	work.dropped = true
	for work.jobs.len > 0 {
		mut job := work.jobs.pop()
		job.drop()
	}
	for work.streams.len > 0 {
		mut stream := work.streams.pop()
		stream.drop()
	}
	for work.stores.len > 0 {
		mut store := work.stores.pop()
		store.drop()
	}
	work.defaults = []Rule{}
	work.rules = []Rule{}
	work.builtins = []BuiltinPrompt{}
	work.entries = []MigrationEntry{}
	work.existing.files.clear()
	work.existing.bodies.clear()
	work.existing.files = map[string]bool{}
	work.existing.bodies = map[string]bool{}
	work.result = MigrationResult{}
	work.jobs = []IoJob{}
	work.streams = []NativeHandle{}
	work.stores = []NativeHandle{}
	work.appended_indices = []int{}
	work.current_title = ''
	work.current_body = ''
	work.current_slug = ''
	work.current_name = ''
	work.current_dir = ''
	work.current_content = ''
	work.failure = ''
	work.process.drop()
}

fn (work &Work) services() &Services { return &work.process.get().services }

fn (mut work Work) begin(request IoRequest, stage Stage) {
	assert work.jobs.len == 0
	s := work.services()
	work.jobs << s.api().begin_io(&s.runtime, request)
	work.stage = stage
}

fn (mut work Work) poll() PollState {
	for {
		if work.stage == .complete { return .ready }
		if work.stage == .failed { return .failed }
		if work.jobs.len > 0 {
			s := work.services()
			reply := s.api().poll_io(&s.runtime, &work.jobs[0].native, work.jobs[0].kind)
			if reply.state == .pending {
				drop_owned(reply)
				return .pending
			}
			mut job := work.jobs.pop()
			job.drop()
			work.accept(reply)
			continue
		}
		match work.stage {
			.skill_next { work.next_skill() }
			.builtin_next { work.next_builtin() }
			.default_next { work.next_default() }
			.result_start { work.write_migration_result() }
			else { panic('migration continuation is missing its native I/O owner') }
		}
	}
	return .failed
}

fn (mut work Work) accept(reply IoReply) {
	mut owned := reply
	defer { owned.drop() }
	ok := owned.state == .ready
	match work.stage {
		.store_wait {
			if !ok {
				work.failure = 'loading prompt store: ${owned.failure}'
				work.stage = .failed
				return
			}
			assert owned.handles.len == 1
			work.stores << owned.handles.pop()
			work.run_rules_to_skills_migration()
		}
		.scan_open_wait {
			if !ok {
				work.stage = .skill_next
				return
			}
			assert owned.handles.len == 1
			work.streams << owned.handles.pop()
			work.next_directory_entry()
		}
		.scan_next_wait {
			if !ok {
				work.next_directory_entry()
				return
			}
			if owned.end {
				for work.streams.len > 0 {
					mut stream := work.streams.pop()
					stream.drop()
				}
				work.stage = .skill_next
				return
			}
			s := work.services()
			path := os.join_path(owned.text, 'SKILL.md')
			work.begin(IoRequest{
				kind:   .load_file
				path:   path
				owners: [s.fs.clone(), s.runtime.clone()]
			}, .scan_file_wait)
		}
		.scan_file_wait {
			if ok {
				s := work.services()
				work.existing.files[rust_trim(&owned.text)] = true
				if body := s.api().parse_skill_body(&s.runtime, &owned.text) {
					work.existing.bodies[rust_trim(&body)] = true
				}
			}
			work.next_directory_entry()
		}
		.skill_body_wait {
			if !ok {
				work.skip_body(&owned.failure)
				work.index++
				work.stage = .skill_next
				return
			}
			work.current_body = owned.text.clone()
			slug := slugify_skill_name(&work.current_title) or {
				emit_log(work.services(), .warning, 'Skipping rule ${debug_title(&work.current_title)}: title contains no characters valid for a skill name')
				work.index++
				work.stage = .skill_next
				return
			}
			work.current_slug = slug
			work.write_migrated_skill()
		}
		.skill_pick_wait {
			if !ok {
				work.failure = 'native Fs.is_dir must produce its infallible boolean result: ${owned.failure}'
				work.stage = .failed
				return
			}
			if owned.boolean {
				work.suffix++
				if work.suffix > max_slug_suffix {
					work.skill_failed('no free skill directory found under ${work.services().paths.skills_dir} for slug ${debug_title(&work.current_slug)} after ${max_slug_suffix} attempts')
					return
				}
				work.pick_available_skill_dir()
				return
			}
			work.current_content = format_skill_file(&work.current_name, &work.current_body)
			if rust_trim(&work.current_content) in work.existing.files {
				work.skill_succeeded()
				return
			}
			s := work.services()
			work.begin(IoRequest{
				kind:   .create_dir
				path:   work.current_dir.clone()
				owners: [
					s.fs.clone(),
					s.runtime.clone(),
				]
			}, .skill_create_wait)
		}
		.skill_create_wait {
			if !ok {
				work.skill_failed(owned.failure.clone())
				return
			}
			s := work.services()
			path := os.join_path(work.current_dir, 'SKILL.md')
			work.begin(IoRequest{
				kind:   .write_file
				path:   path
				text:   work.current_content.clone()
				owners: [
					s.fs.clone(),
					s.runtime.clone(),
				]
			}, .skill_write_wait)
		}
		.skill_write_wait {
			if !ok {
				work.skill_failed(owned.failure.clone())
				return
			}
			work.existing.files[rust_trim(&work.current_content)] = true
			work.existing.bodies[rust_trim(&work.current_body)] = true
			work.skill_succeeded()
		}
		.builtin_body_wait {
			if !ok {
				work.skip_body(&owned.failure)
			} else {
				builtin := &work.builtins[work.builtin_index]
				if is_customized_builtin_body(builtin, &owned.text) {
					work.entries << MigrationEntry{ kind: .customized_builtin, title: work.current_title.clone(), body: owned.text.clone() }
				}
			}
			work.builtin_index++
			work.stage = .builtin_next
		}
		.default_body_wait {
			if !ok {
				work.skip_body(&owned.failure)
			} else {
				work.entries << MigrationEntry{ kind: .default_user_rule, title: work.current_title.clone(), body: owned.text.clone() }
			}
			work.default_index++
			work.stage = .default_next
		}
		.agents_load_wait { work.prepare_agents_append(if ok { owned.text.clone() } else { '' }) }
		.agents_write_wait {
			if !ok {
				emit_log(work.services(), .warning, 'Failed to append default rules to AGENTS.md: ${owned.failure}')
			} else {
				for index in work.appended_indices {
					entry := &work.entries[index]
					if entry.kind == .customized_builtin {
						work.result.customized_builtins << entry.title.clone()
					} else {
						work.result.agents_md_names << entry.title.clone()
					}
				}
			}
			work.stage = .result_start
		}
		.result_write_wait {
			if !ok { emit_log(work.services(), .error, owned.failure.clone()) }
			work.mark_migration_done()
		}
		.done_write_wait {
			if !ok { emit_log(work.services(), .error, owned.failure.clone()) }
			emit_log(work.services(), .info, 'Finished rules-to-skills migration; skill_names=${work.result.skill_names.len}, agents_md_names=${work.result.agents_md_names.len}, customized_builtins=${work.result.customized_builtins.len}')
			work.stage = .complete
		}
		else { panic('unexpected migration I/O completion') }
	}
}

fn metadata_title(metadata &PromptMetadata) ?string {
	if title := metadata.title { return title.clone() }
	return none
}

fn (mut work Work) run_rules_to_skills_migration() {
	s := work.services()
	emit_log(s, .info, 'Starting rules-to-skills migration; skills_dir=${s.paths.skills_dir}, agents_md=${s.paths.agents_md_path}, prompts_dir=${s.paths.prompts_dir}')
	metadata := s.api().metadata(&s.runtime, &work.stores[0])
	for i in 0 .. metadata.len {
		item := &metadata[i]
		if item.id.kind != .user { continue }
		title := metadata_title(item) or { continue }
		rule := Rule{ id: item.id.clone(), title: title }
		if item.is_default { work.defaults << rule } else { work.rules << rule }
	}
	emit_log(s, .info, 'Rules-to-skills migration found ${work.rules.len} non-default rules and ${work.defaults.len} default rules')
	work.migrate_non_default_rules_to_skills()
}

fn (mut work Work) migrate_non_default_rules_to_skills() {
	if work.rules.len == 0 {
		work.migrate_default_rules_to_agents_md()
		return
	}
	work.existing_skill_contents()
}

fn (mut work Work) existing_skill_contents() {
	s := work.services()
	work.begin(IoRequest{
		kind:   .read_dir
		path:   s.paths.skills_dir.clone()
		owners: [
			s.fs.clone(),
			s.runtime.clone(),
		]
	}, .scan_open_wait)
}

fn (mut work Work) next_directory_entry() {
	s := work.services()
	work.begin(IoRequest{ kind: .next_entry, owners: [work.streams[0].clone(), s.runtime.clone()] }, .scan_next_wait)
}

fn (mut work Work) next_skill() {
	if work.index >= work.rules.len {
		work.migrate_default_rules_to_agents_md()
		return
	}
	work.current_title = work.rules[work.index].title.clone()
	id := work.rules[work.index].id.clone()
	work.load_rule_body(&id, .skill_body_wait)
}

fn (mut work Work) load_rule_body(id &PromptId, stage Stage) {
	s := work.services()
	work.begin(IoRequest{
		kind:   .load_prompt
		prompt: id.clone()
		owners: [
			work.stores[0].clone(),
			s.application.clone(),
			s.runtime.clone(),
		]
	}, stage)
}

fn (work &Work) skip_body(failure &string) {
	emit_log(work.services(), .warning, 'Skipping rule ${debug_title(&work.current_title)}: failed to load body: ${*failure}')
}

pub fn is_customized_builtin_body(builtin &BuiltinPrompt, body &string) bool {
	return rust_trim(body) != rust_trim(&builtin.default_content)
}

fn (mut work Work) write_migrated_skill() {
	if rust_trim(&work.current_body) in work.existing.bodies {
		work.skill_succeeded()
		return
	}
	work.suffix = 1
	work.pick_available_skill_dir()
}

fn (mut work Work) pick_available_skill_dir() {
	s := work.services()
	work.current_name = if work.suffix == 1 {
		work.current_slug.clone()
	} else {
		'${work.current_slug}-${work.suffix}'
	}
	work.current_dir = os.join_path(s.paths.skills_dir, work.current_name)
	work.begin(IoRequest{
		kind:   .is_dir
		path:   work.current_dir.clone()
		owners: [
			s.fs.clone(),
			s.runtime.clone(),
		]
	}, .skill_pick_wait)
}

fn (mut work Work) skill_succeeded() {
	work.result.skill_names << work.current_title.clone()
	work.index++
	work.stage = .skill_next
}

fn (mut work Work) skill_failed(message string) {
	mut owned_message := message
	emit_log(work.services(), .warning, 'Failed to write skill for rule ${debug_title(&work.current_title)}: ${owned_message}')
	owned_message = ''
	work.index++
	work.stage = .skill_next
}

fn (mut work Work) migrate_default_rules_to_agents_md() {
	s := work.services()
	work.builtins = s.api().builtins(&s.runtime)
	work.stage = .builtin_next
}

fn (mut work Work) next_builtin() {
	if work.builtin_index >= work.builtins.len {
		work.stage = .default_next
		return
	}
	work.current_title = work.builtins[work.builtin_index].title.clone()
	id := PromptId{ kind: .builtin, builtin_id: work.builtins[work.builtin_index].id }
	work.load_rule_body(&id, .builtin_body_wait)
}

fn (mut work Work) next_default() {
	if work.default_index >= work.defaults.len {
		work.append_default_rules_to_agents_md()
		return
	}
	work.current_title = work.defaults[work.default_index].title.clone()
	id := work.defaults[work.default_index].id.clone()
	work.load_rule_body(&id, .default_body_wait)
}

fn (mut work Work) append_default_rules_to_agents_md() {
	if work.entries.len == 0 {
		work.stage = .result_start
		return
	}
	s := work.services()
	work.begin(IoRequest{
		kind:   .load_file
		path:   s.paths.agents_md_path.clone()
		owners: [
			s.fs.clone(),
			s.runtime.clone(),
		]
	}, .agents_load_wait)
}

fn (mut work Work) prepare_agents_append(existing_text string) {
	mut owned_text := existing_text
	mut existing := rust_trim(&owned_text)
	mut appended := ''
	defer {
		owned_text = ''
		existing = ''
		appended = ''
	}
	work.appended_indices = []int{}
	for index in 0 .. work.entries.len {
		entry := &work.entries[index]
		mut rules := [RuleText{ title: entry.title.clone(), body: entry.body.clone() }]
		mut section := format_default_rules_section(&rules)
		rules = []RuleText{}
		mut trimmed_section := rust_trim(&section)
		already_present := existing.contains(trimmed_section)
		trimmed_section = ''
		if already_present {
			emit_log(work.services(), .info, 'Skipping AGENTS.md migration entry ${debug_title(&entry.title)}: matching section already exists')
			section = ''
			continue
		}
		if appended.len > 0 { appended += '\n\n' }
		appended += section
		section = ''
		work.appended_indices << index
	}
	if work.appended_indices.len == 0 {
		work.stage = .result_start
		return
	}
	content := if existing.len > 0 { existing + '\n\n' + appended + '\n' } else { appended + '\n' }
	s := work.services()
	work.begin(IoRequest{
		kind:   .write_file
		path:   s.paths.agents_md_path.clone()
		text:   content
		owners: [
			s.fs.clone(),
			s.runtime.clone(),
		]
	}, .agents_write_wait)
}

fn (mut work Work) write_migration_result() {
	s := work.services()
	encoded := s.api().encode_result(&s.runtime, &work.result) or {
		emit_log(s, .warning, 'Failed to serialize rules-to-skills migration result: ${err.msg()}')
		work.mark_migration_done()
		return
	}
	work.begin(IoRequest{
		kind:   .write_kvp
		key:    migration_result_key
		text:   encoded
		owners: [
			s.kvp.clone(),
			s.runtime.clone(),
		]
	}, .result_write_wait)
}

fn (mut work Work) mark_migration_done() {
	s := work.services()
	work.begin(IoRequest{
		kind:   .write_kvp
		key:    migration_done_key
		text:   '1'
		owners: [
			s.kvp.clone(),
			s.runtime.clone(),
		]
	}, .done_write_wait)
}

fn debug_title(text &string) string { return rust_debug_string(text) }
