// SPDX-License-Identifier: GPL-3.0-or-later
// Modified V translation of Zed rules_to_skills_migration.rs at
// 1ee5d079e0c70319134f3579db345be210b808bb. Copyright Zed contributors.
module rulesskillsmigration

import json2
import os
import sync.arc
import sync.stdatomic

pub const migration_done_key = 'rules_to_skills_migration_done'
pub const migration_result_key = 'rules_to_skills_migration_result'
pub const placeholder_description = '(no description)'
pub const max_slug_suffix = 1000

// A single process-wide atomic guard is shared by all startup invocations.
// Sequential consistency is stronger than Rust's AcqRel/Acquire ordering.
__global migration_task_spawned u64

pub struct MigrationResult implements IClone {
pub mut:
	skill_names         []string
	agents_md_names     []string
	customized_builtins []string
}

pub fn (result &MigrationResult) is_empty() bool {
	return result.skill_names.len == 0 && result.agents_md_names.len == 0
		&& result.customized_builtins.len == 0
}

pub enum PromptKind {
	user
	builtin
}

pub struct PromptId implements IClone {
pub:
	kind       PromptKind
	user_id    string
	builtin_id int
}

pub struct PromptMetadata {
pub:
	id         PromptId
	title      ?string
	is_default bool
}

pub struct BuiltinPrompt {
pub:
	id              int
	title           string
	default_content string
}

pub struct Rule {
pub:
	id    PromptId
	title string
}

pub struct RuleText {
pub:
	title string
	body  string
}

enum EntryKind {
	customized_builtin
	default_user_rule
}

struct MigrationEntry {
	title string
	body  string
	kind  EntryKind
}

pub struct KvpValue {
pub:
	found bool
	value string
}

pub struct DirectoryEntry {
pub:
	// None represents a failed individual directory-stream entry.
	path ?string
}

// Native filesystem placeholders preserve the source operation boundaries.
pub struct FsServices {
pub:
	load       fn (&string) !string           = missing_load
	write      fn (&string, &[]u8) !          = missing_write
	create_dir fn (&string) !                 = missing_create_dir
	read_dir   fn (&string) ![]DirectoryEntry = missing_read_dir
	is_dir     fn (&string) bool              = unconnected_is_dir
}

pub struct KvpServices {
pub:
	read  fn (&string) !KvpValue  = missing_read_kvp
	write fn (&string, &string) ! = missing_write_kvp
}

pub struct PromptStoreServices {
pub:
	metadata fn () ![]PromptMetadata = missing_metadata
	load     fn (&PromptId) !string  = missing_prompt
	builtins fn () ![]BuiltinPrompt  = missing_builtins
}

pub struct MigrationServices {
pub:
	fs                arc.Arc[FsServices]
	kvp               arc.Arc[KvpServices]
	load_prompt_store fn () !arc.Arc[PromptStoreServices] = missing_prompt_store
	skills_dir        string
	agents_md_path    string
	prompts_dir       string
	parse_skill_body  fn (&string) !string          = missing_parse_skill
	log               fn (&string)                  = migration_log
	encode_result     fn (&MigrationResult) !string = encode_result
}

pub struct ExistingSkillContents {
pub mut:
	files  map[string]bool
	bodies map[string]bool
}

pub fn migration_result(services &MigrationServices) ?MigrationResult {
	stored := services.kvp.get().read(&migration_result_key) or {
		message := err.msg()
		services.log(&message)
		return none
	}
	if !stored.found {
		return none
	}
	return json2.decode[MigrationResult](stored.value) or {
		message := err.msg()
		services.log(&message)
		return none
	}
}

pub fn migration_done(services &MigrationServices) bool {
	stored := services.kvp.get().read(&migration_done_key) or {
		message := err.msg()
		services.log(&message)
		return false
	}
	// Presence is sufficient, regardless of the stored value.
	return stored.found
}

// Startup retains the persistent guard and an atomic process guard. The latter
// stays claimed even if loading the prompt store or the migration task fails.
pub fn migrate_rules_to_skills_if_needed(services arc.Arc[MigrationServices]) {
	if migration_done(services.get()) {
		emit_log(services.get(), 'Rules-to-skills migration already marked done; skipping startup migration')
		return
	}
	if !stdatomic.compare_and_swap_u64(&migration_task_spawned, 0, 1) {
		emit_log(services.get(), 'Rules-to-skills migration already running; skipping duplicate startup request')
		return
	}
	task := spawn_rules_to_skills_migration(services.clone())
	spawn detach_and_log(task, services)
}

pub fn rerun_rules_to_skills_migration(services arc.Arc[MigrationServices]) thread !MigrationResult {
	emit_log(services.get(), 'Forcing rules-to-skills migration rerun from command')
	return spawn_rules_to_skills_migration(services)
}

pub fn spawn_rules_to_skills_migration(services arc.Arc[MigrationServices]) thread !MigrationResult {
	return spawn load_and_run(services)
}

fn detach_and_log(task thread !MigrationResult, services arc.Arc[MigrationServices]) {
	task.wait() or {
		message := err.msg()
		services.get().log(&message)
		return
	}
}

fn load_and_run(services arc.Arc[MigrationServices]) !MigrationResult {
	store := services.get().load_prompt_store() or {
		return error('loading prompt store: ${err.msg()}')
	}
	return run_rules_to_skills_migration(services.get(), store.get())
}

pub fn run_rules_to_skills_migration(services &MigrationServices, store &PromptStoreServices) !MigrationResult {
	starting := 'Starting rules-to-skills migration; skills_dir=${services.skills_dir}, agents_md=${services.agents_md_path}, prompts_dir=${services.prompts_dir}'
	services.log(&starting)
	// Snapshot user rules, preserving metadata iteration order, split by Default.
	// Built-ins and untitled rules are not user-facing Rules.
	metadata := store.metadata()!
	mut default_rules := []Rule{}
	mut non_default_rules := []Rule{}
	for item in metadata {
		if item.id.kind != .user {
			continue
		}
		if title := item.title {
			rule := Rule{ id: item.id.clone(), title: title.clone() }
			if item.is_default {
				default_rules << rule
			} else {
				non_default_rules << rule
			}
		}
	}
	found := 'Rules-to-skills migration found ${non_default_rules.len} non-default rules and ${default_rules.len} default rules'
	services.log(&found)
	skills := migrate_non_default_rules_to_skills(services, store, non_default_rules)
	defaults, builtins := migrate_default_rules_to_agents_md(services, &services.agents_md_path,
		store, default_rules)
	result := MigrationResult{
		skill_names:         skills
		agents_md_names:     defaults
		customized_builtins: builtins
	}
	// Persist result BEFORE done. A crash between these writes allows a retry;
	// existing AGENTS.md sections and skill bodies prevent duplicate writes.
	write_migration_result(services, &result)
	mark_migration_done(services)
	finished := 'Finished rules-to-skills migration; skill_names=${result.skill_names.len}, agents_md_names=${result.agents_md_names.len}, customized_builtins=${result.customized_builtins.len}'
	services.log(&finished)
	return result
}

pub fn is_customized_builtin_body(builtin &BuiltinPrompt, body &string) bool {
	return rust_trim(body) != rust_trim(&builtin.default_content)
}

pub fn migrate_non_default_rules_to_skills(services &MigrationServices, store &PromptStoreServices, rules []Rule) []string {
	if rules.len == 0 {
		return []string{}
	}
	mut existing := existing_skill_contents(services, &services.skills_dir)
	mut migrated := []string{cap: rules.len}
	for rule in rules {
		body := load_rule_body(services, store, &rule.id, &rule.title) or { continue }
		slug := slugify_skill_name(&rule.title) or {
			message := 'Skipping rule "${rule.title}": title contains no characters valid for a skill name'
			services.log(&message)
			continue
		}
		write_migrated_skill(services, &services.skills_dir, &slug, &body, mut existing) or {
			message := 'Failed to write skill for rule "${rule.title}": ${err.msg()}'
			services.log(&message)
			continue
		}
		migrated << rule.title.clone()
	}
	return migrated
}

pub fn migrate_default_rules_to_agents_md(services &MigrationServices, agents_md_path &string, store &PromptStoreServices, default_user_rules []Rule) ([]string, []string) {
	mut entries := []MigrationEntry{}
	// Customized built-ins precede all user Default Rules.
	builtins := store.builtins() or {
		message := 'Failed to enumerate built-in prompts: ${err.msg()}'
		services.log(&message)
		return []string{}, []string{}
	}
	for builtin in builtins {
		id := PromptId{ kind: .builtin, builtin_id: builtin.id }
		body := load_rule_body(services, store, &id, &builtin.title) or { continue }
		if !is_customized_builtin_body(&builtin, &body) {
			continue
		}
		entries << MigrationEntry{ title: builtin.title.clone(), body: body, kind: .customized_builtin }
	}
	// Then user Default Rules in their original order.
	for rule in default_user_rules {
		body := load_rule_body(services, store, &rule.id, &rule.title) or { continue }
		entries << MigrationEntry{ title: rule.title.clone(), body: body, kind: .default_user_rule }
	}
	if entries.len == 0 {
		return []string{}, []string{}
	}
	mut rules := []RuleText{cap: entries.len}
	for entry in entries {
		rules << RuleText{ title: entry.title.clone(), body: entry.body.clone() }
	}
	appended := append_default_rules_to_agents_md(services.fs.get(), agents_md_path, &rules) or {
		message := 'Failed to append default rules to AGENTS.md: ${err.msg()}'
		services.log(&message)
		// A failed write migrated nothing, so announcement text must not claim it did.
		return []string{}, []string{}
	}
	mut default_titles := []string{}
	mut builtin_titles := []string{}
	for index in appended {
		if entries[index].kind == .customized_builtin {
			builtin_titles << entries[index].title.clone()
		} else {
			default_titles << entries[index].title.clone()
		}
	}
	return default_titles, builtin_titles
}

pub fn load_rule_body(services &MigrationServices, store &PromptStoreServices, id &PromptId, title &string) ?string {
	return store.load(id) or {
		message := 'Skipping rule "${*title}": failed to load body: ${err.msg()}'
		services.log(&message)
		return none
	}
}

pub fn append_default_rules_to_agents_md(fs &FsServices, agents_md_path &string, rules &[]RuleText) ![]int {
	if rules.len == 0 {
		return []int{}
	}
	// Missing AND unreadable files are treated as having no existing content,
	// matching the source's fs.load(...).ok() behavior.
	existing_text := fs.load(agents_md_path) or { '' }
	existing := rust_trim(&existing_text)
	mut appended := ''
	mut indices := []int{}
	for index, rule in rules {
		section := format_default_rules_section(&[RuleText{
			title: rule.title.clone()
			body:  rule.body.clone()
		}])
		trimmed_section := rust_trim(&section)
		if existing.contains(trimmed_section) {
			message := 'Skipping AGENTS.md migration entry "${rule.title}": matching section already exists'
			migration_log(&message)
			continue
		}
		if appended.len > 0 {
			appended += '\n\n'
		}
		appended += section
		indices << index
	}
	if indices.len == 0 {
		return []int{}
	}
	contents := if existing.len > 0 { existing + '\n\n' + appended + '\n' } else { appended + '\n' }
	bytes := contents.bytes()
	fs.write(agents_md_path, &bytes)!
	return indices
}

pub fn format_default_rules_section(rules &[]RuleText) string {
	mut out := ''
	for rule in rules {
		if out.len > 0 {
			out += '\n\n'
		}
		out += '## ' + rule.title + '\n\n' + rust_trim(&rule.body)
	}
	return out
}

pub fn mark_migration_done(services &MigrationServices) {
	value := '1'
	services.kvp.get().write(&migration_done_key, &value) or {
		message := err.msg()
		services.log(&message)
	}
}

pub fn write_migration_result(services &MigrationServices, result &MigrationResult) {
	encoded := services.encode_result(result) or {
		message := 'Failed to serialize rules-to-skills migration result: ${err.msg()}'
		services.log(&message)
		return
	}
	services.kvp.get().write(&migration_result_key, &encoded) or {
		message := err.msg()
		services.log(&message)
	}
}

pub fn write_migrated_skill(services &MigrationServices, skills_dir &string, slug &string, body &string, mut existing ExistingSkillContents) ! {
	trimmed_body := rust_trim(body)
	if trimmed_body in existing.bodies {
		return
	}
	// Pick the primary directory or first free numeric suffix. Existing
	// differing content is never overwritten.
	name, dir := pick_available_skill_dir(services.fs.get(), skills_dir, slug)!
	content := format_skill_file(&name, body)
	trimmed_content := rust_trim(&content)
	if trimmed_content in existing.files {
		return
	}
	services.fs.get().create_dir(&dir)!
	path := os.join_path(dir, 'SKILL.md')
	bytes := content.bytes()
	services.fs.get().write(&path, &bytes)!
	// Update both deduplication sets only after a successful write.
	existing.files[trimmed_content] = true
	existing.bodies[trimmed_body] = true
}

pub fn existing_skill_contents(services &MigrationServices, skills_dir &string) ExistingSkillContents {
	mut contents := ExistingSkillContents{}
	entries := services.fs.get().read_dir(skills_dir) or { return contents }
	for entry in entries {
		dir := entry.path or { continue }
		path := os.join_path(dir, 'SKILL.md')
		file_content := services.fs.get().load(&path) or { continue }
		contents.files[rust_trim(&file_content)] = true
		body := services.parse_skill_body(&file_content) or { continue }
		contents.bodies[rust_trim(&body)] = true
	}
	return contents
}

pub fn format_skill_file(name &string, body &string) string {
	mut output := '---\nname: ${*name}\ndescription: ${placeholder_description}\ndisable-model-invocation: true\n---\n'
	trimmed := rust_trim(body)
	if trimmed.len > 0 {
		output += '\n' + trimmed + '\n'
	}
	return output
}

pub fn pick_available_skill_dir(fs &FsServices, skills_dir &string, slug &string) !(string, string) {
	primary := os.join_path(*skills_dir, *slug)
	if !fs.is_dir(&primary) {
		return slug.clone(), primary
	}
	for i in 2 .. max_slug_suffix + 1 {
		candidate_name := '${*slug}-${i}'
		candidate_dir := os.join_path(*skills_dir, candidate_name)
		if !fs.is_dir(&candidate_dir) {
			return candidate_name, candidate_dir
		}
	}
	return error('no free skill directory found under ${*skills_dir} for slug "${*slug}" after ${max_slug_suffix} attempts')
}

// Exact pure sibling helper from agent_skills.rs: ASCII slugification,
// ampersand expansion, separator collapsing, and 64-byte trailing-dash trim.
pub fn slugify_skill_name(input &string) ?string {
	replaced := input.replace('&', '-and-')
	mut slug := []u8{}
	mut last_was_dash := true
	for ch in replaced.bytes() {
		mut mapped := ch
		if ch >= `A` && ch <= `Z` {
			mapped = ch + 32
		} else if !((ch >= `a` && ch <= `z`) || (ch >= `0` && ch <= `9`)) {
			if ch == ` ` || ch == `-` {
				mapped = `-`
			} else {
				continue
			}
		}
		if mapped == `-` {
			if last_was_dash {
				continue
			}
			last_was_dash = true
		} else {
			last_was_dash = false
		}
		slug << mapped
	}
	if slug.len > 0 && slug.last() == `-` {
		slug.delete_last()
	}
	if slug.len > 64 {
		slug.trim(64)
		for slug.len > 0 && slug.last() == `-` {
			slug.delete_last()
		}
	}
	if slug.len == 0 {
		return none
	}
	return slug.bytestr().clone()
}

// Rust str::trim uses Unicode White_Space, including non-ASCII separators.
fn rust_trim(text &string) string {
	chars := text.runes()
	mut first := 0
	mut last := chars.len
	for first < last && rust_whitespace(chars[first]) {
		first++
	}
	for last > first && rust_whitespace(chars[last - 1]) {
		last--
	}
	return chars[first..last].string()
}

fn rust_whitespace(ch rune) bool {
	return ch in [rune(0x09), 0x0a, 0x0b, 0x0c, 0x0d, 0x20, 0x85, 0xa0, 0x1680, 0x2000, 0x2001,
		0x2002, 0x2003, 0x2004, 0x2005, 0x2006, 0x2007, 0x2008, 0x2009, 0x200a, 0x2028, 0x2029,
		0x202f, 0x205f, 0x3000]
}

fn encode_result(result &MigrationResult) !string {
	return json2.encode(result, escape_unicode: true, time_as_unix: true)
}

fn migration_log(message &string) {
	eprintln(*message)
}

fn missing_load(_ &string) !string {
	return error('Fs.load is not connected')
}

fn missing_write(_ &string, _ &[]u8) ! {
	return error('Fs.write is not connected')
}

fn missing_create_dir(_ &string) ! {
	return error('Fs.create_dir is not connected')
}

fn missing_read_dir(_ &string) ![]DirectoryEntry {
	return error('Fs.read_dir is not connected')
}

fn unconnected_is_dir(_ &string) bool {
	return false
}

fn missing_read_kvp(_ &string) !KvpValue {
	return error('GlobalKeyValueStore.read_kvp is not connected')
}

fn missing_write_kvp(_ &string, _ &string) ! {
	return error('GlobalKeyValueStore.write_kvp is not connected')
}

fn missing_metadata() ![]PromptMetadata {
	return error('PromptStore.all_prompt_metadata is not connected')
}

fn missing_prompt(_ &PromptId) !string {
	return error('PromptStore.load is not connected')
}

fn missing_builtins() ![]BuiltinPrompt {
	return error('BuiltInPrompt enumeration is not connected')
}

fn missing_prompt_store() !arc.Arc[PromptStoreServices] {
	return error('PromptStore.global is not connected')
}

fn missing_parse_skill(_ &string) !string {
	return error('agent_skills.parse_skill_file_content is not connected')
}

fn emit_log(services &MigrationServices, message string) {
	services.log(&message)
}
