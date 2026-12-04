// vtest vflags: -ownership -enable-globals
// SPDX-License-Identifier: GPL-3.0-or-later
module rulesskillsmigration

import sync.arc
import sync.stdatomic

__global (
	fs_files          map[string]string
	fs_dirs           map[string]bool
	kv_values         map[string]string
	trace             []string
	fail_fs_write     bool
	fail_result_write bool
	store_loads       u64
)

fn fixture_reset() {
	fs_files = map[string]string{}
	fs_dirs = map[string]bool{}
	kv_values = map[string]string{}
	trace = []string{}
	fail_fs_write = false
	fail_result_write = false
	stdatomic.store_u64(&store_loads, 0)
	stdatomic.store_u64(&migration_task_spawned, 0)
}

fn fixture_load(path &string) !string {
	if *path in fs_files {
		return fs_files[*path].clone()
	}
	return error('missing file: ${*path}')
}

fn fixture_write(path &string, bytes &[]u8) ! {
	trace << 'write:' + *path
	if fail_fs_write {
		return error('write failed')
	}
	fs_files[path.clone()] = bytes.bytestr().clone()
}

fn fixture_create(path &string) ! {
	trace << 'mkdir:' + *path
	fs_dirs[path.clone()] = true
}

fn fixture_is_dir(path &string) bool {
	return *path in fs_dirs
}

fn fixture_read_dir(_ &string) ![]DirectoryEntry {
	mut result := []DirectoryEntry{}
	for path, _ in fs_dirs {
		result << DirectoryEntry{ path: path.clone() }
	}
	result << DirectoryEntry{}
	return result
}

fn fixture_read_kvp(key &string) !KvpValue {
	if *key in kv_values {
		return KvpValue{ found: true, value: kv_values[*key].clone() }
	}
	return KvpValue{}
}

fn fixture_write_kvp(key &string, value &string) ! {
	trace << 'kv:' + *key
	if *key == migration_result_key && fail_result_write {
		return error('result KVP write failed')
	}
	kv_values[key.clone()] = value.clone()
}

fn fixture_parse_skill(content &string) !string {
	if !content.starts_with('---\n') {
		return error('invalid fixture skill')
	}
	closing := content.index('\n---\n') or { return error('missing fixture frontmatter') }
	return content[closing + 5..].clone()
}

fn fixture_log(_ &string) {}

fn fixture_metadata() ![]PromptMetadata {
	return [
		PromptMetadata{ id: PromptId{ user_id: 's'.to_owned() }, title: 'Rock & Roll'.to_owned() },
		PromptMetadata{ id: PromptId{ user_id: 'dup'.to_owned() }, title: 'Duplicate Body'.to_owned() },
		PromptMetadata{ id: PromptId{ user_id: 'bad'.to_owned() }, title: '!!!'.to_owned() },
		PromptMetadata{ id: PromptId{ user_id: 'missing'.to_owned() }, title: 'Missing'.to_owned() },
		PromptMetadata{ id: PromptId{ user_id: 'd'.to_owned() }, title: 'Default'.to_owned(), is_default: true },
		PromptMetadata{ id: PromptId{ kind: .builtin, builtin_id: 1 }, title: 'not a user rule'.to_owned() },
		PromptMetadata{ id: PromptId{ user_id: 'untitled'.to_owned() } },
	]
}

fn fixture_builtins() ![]BuiltinPrompt {
	return [
		BuiltinPrompt{ id: 1, title: 'Unchanged builtin'.to_owned(), default_content: 'stock'.to_owned() },
		BuiltinPrompt{ id: 2, title: 'Custom builtin'.to_owned(), default_content: 'stock'.to_owned() },
	]
}

fn fixture_load_prompt(id &PromptId) !string {
	if id.kind == .builtin {
		return if id.builtin_id == 1 { ' stock \n'.to_owned() } else { ' custom '.to_owned() }
	}
	return match id.user_id {
		's', 'dup' { ' skill instructions '.to_owned() }
		'd' { ' user instructions '.to_owned() }
		'bad' { 'unused'.to_owned() }
		else { return error('prompt unavailable') }
	}
}

fn fixture_store() PromptStoreServices {
	return PromptStoreServices{
		metadata: fixture_metadata
		load:     fixture_load_prompt
		builtins: fixture_builtins
	}
}

fn fixture_load_store() !arc.Arc[PromptStoreServices] {
	stdatomic.add_u64(&store_loads, 1)
	return arc.new(fixture_store())
}

fn fixture_services() MigrationServices {
	return MigrationServices{
		fs:                arc.new(FsServices{
			load:       fixture_load
			write:      fixture_write
			create_dir: fixture_create
			read_dir:   fixture_read_dir
			is_dir:     fixture_is_dir
		})
		kvp:               arc.new(KvpServices{ read: fixture_read_kvp, write: fixture_write_kvp })
		load_prompt_store: fixture_load_store
		skills_dir:        '/skills'.to_owned()
		agents_md_path:    '/AGENTS.md'.to_owned()
		prompts_dir:       '/prompts'.to_owned()
		parse_skill_body:  fixture_parse_skill
		log:               fixture_log
	}
}

fn test_sections_skill_format_unicode_whitespace_and_exact_slug_rules() {
	rules := [RuleText{ title: 'Example'.to_owned(), body: '\u00a0body\u3000'.to_owned() }]
	assert format_default_rules_section(&rules) == '## Example\n\nbody'
	name := 'example'
	body := ' \nbody\n '
	assert format_skill_file(&name, &body) == '---\nname: example\ndescription: (no description)\ndisable-model-invocation: true\n---\n\nbody\n'
	empty := ' '
	assert format_skill_file(&name, &empty).ends_with('true\n---\n')
	title := '  Rock & Roll! foo!bar  '
	assert (slugify_skill_name(&title) or { '' }) == 'rock-and-roll-foobar'
	invalid := 'é!!!'
	assert slugify_skill_name(&invalid) == none
	long := 'a'.repeat(63) + '-zz'
	assert (slugify_skill_name(&long) or { '' }) == 'a'.repeat(63)
}

fn test_append_preserves_existing_and_is_idempotent() {
	fixture_reset()
	fs_files['/AGENTS.md'] = ' Existing \n'.to_owned()
	services := fixture_services()
	path := '/AGENTS.md'
	rules := [
		RuleText{ title: 'One'.to_owned(), body: ' first '.to_owned() },
		RuleText{ title: 'Two'.to_owned(), body: ' second '.to_owned() },
	]
	indices := append_default_rules_to_agents_md(services.fs.get(), &path, &rules) or { panic(err) }
	assert indices == [0, 1]
	assert fs_files[path] == 'Existing\n\n## One\n\nfirst\n\n## Two\n\nsecond\n'
	again := append_default_rules_to_agents_md(services.fs.get(), &path, &rules) or { panic(err) }
	assert again.len == 0
	assert trace == ['write:/AGENTS.md']
}

fn test_unreadable_file_is_recreated_and_write_failure_propagates() {
	fixture_reset()
	services := fixture_services()
	path := '/AGENTS.md'
	rules := [RuleText{ title: 'One'.to_owned(), body: 'body'.to_owned() }]
	fail_fs_write = true
	if _ := append_default_rules_to_agents_md(services.fs.get(), &path, &rules) {
		assert false
	} else {
		assert err.msg() == 'write failed'
	}
	fail_fs_write = false
	append_default_rules_to_agents_md(services.fs.get(), &path, &rules) or { panic(err) }
	assert fs_files[path] == '## One\n\nbody\n'
}

fn test_skill_deduplication_and_first_free_suffix() {
	fixture_reset()
	services := fixture_services()
	fs_dirs['/skills/rule'] = true
	fs_dirs['/skills/rule-2'] = true
	skills := '/skills'
	slug := 'rule'
	body := 'new instructions'
	mut existing := ExistingSkillContents{}
	write_migrated_skill(&services, &skills, &slug, &body, mut existing) or { panic(err) }
	assert '/skills/rule-3/SKILL.md' in fs_files
	assert fs_files['/skills/rule-3/SKILL.md'].contains('name: rule-3\n')
	before := trace.len
	other_slug := 'different-title'
	write_migrated_skill(&services, &skills, &other_slug, &body, mut existing) or { panic(err) }
	assert trace.len == before
	collected := existing_skill_contents(&services, &skills)
	assert 'new instructions' in collected.bodies
	assert collected.files.len == 1
}

fn all_directories_exist(_ &string) bool {
	return true
}

fn test_suffix_limit_and_customization_comparison() {
	fs := FsServices{ is_dir: all_directories_exist }
	dir := '/skills'
	slug := 'full'
	if _, _ := pick_available_skill_dir(&fs, &dir, &slug) {
		assert false
	} else {
		assert err.msg().contains('after 1000 attempts')
	}
	builtin := BuiltinPrompt{ default_content: 'stock'.to_owned() }
	same := '\u2003stock\n'
	assert !is_customized_builtin_body(&builtin, &same)
	changed := 'custom'
	assert is_customized_builtin_body(&builtin, &changed)
}

fn test_full_migration_order_result_and_persistence_sequence() {
	fixture_reset()
	fs_files['/AGENTS.md'] = 'Existing'.to_owned()
	services := fixture_services()
	store := fixture_store()
	result := run_rules_to_skills_migration(&services, &store) or { panic(err) }
	assert result.skill_names == ['Rock & Roll', 'Duplicate Body']
	assert result.agents_md_names == ['Default']
	assert result.customized_builtins == ['Custom builtin']
	assert fs_files['/AGENTS.md'] == 'Existing\n\n## Custom builtin\n\ncustom\n\n## Default\n\nuser instructions\n'
	assert '/skills/rock-and-roll/SKILL.md' in fs_files
	assert !('/skills/duplicate-body/SKILL.md' in fs_files)
	assert trace[trace.len - 2..] == ['kv:' + migration_result_key, 'kv:' + migration_done_key]
	assert migration_done(&services)
	stored := migration_result(&services) or { panic('missing saved migration result') }
	assert stored.skill_names == result.skill_names
}

fn test_result_write_failure_still_marks_done_and_presence_is_enough() {
	fixture_reset()
	fail_result_write = true
	services := fixture_services()
	store := fixture_store()
	run_rules_to_skills_migration(&services, &store) or { panic(err) }
	assert !(migration_result_key in kv_values)
	assert migration_done_key in kv_values
	kv_values[migration_done_key] = ''.to_owned()
	assert migration_done(&services)
	assert migration_result(&services) == none
	kv_values[migration_result_key] = 'not JSON'.to_owned()
	assert migration_result(&services) == none
}

fn test_startup_guards_and_forced_rerun_owned_thread() {
	fixture_reset()
	kv_values[migration_done_key] = '1'.to_owned()
	migrate_rules_to_skills_if_needed(arc.new(fixture_services()))
	assert stdatomic.load_u64(&store_loads) == 0
	kv_values.delete(migration_done_key)
	stdatomic.store_u64(&migration_task_spawned, 1)
	migrate_rules_to_skills_if_needed(arc.new(fixture_services()))
	assert stdatomic.load_u64(&store_loads) == 0
	// Explicit reruns bypass both startup guards and move their Arc to a thread.
	task := rerun_rules_to_skills_migration(arc.new(fixture_services()))
	result := task.wait() or { panic(err) }
	assert !result.is_empty()
	assert stdatomic.load_u64(&store_loads) == 1
}
