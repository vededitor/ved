// vtest vflags: -ownership
module agentskills

import os
import sync.arc

// A deliberately limited YAML fixture for these host-contract tests. Production
// requires the full stream decoder; unsupported fixture syntax is an error.
fn fixture_decode(prefix &string) !SkillMetadata {
	if prefix.count('"') % 2 != 0 { return error('unfinished quoted scalar') }
	mut name := ''
	mut description := ''
	mut has_name := false
	mut has_description := false
	mut disabled := false
	for line in prefix.split_into_lines() {
		if line.starts_with('name: ') {
			name = line[6..].trim('"')
			has_name = true
		}
		if line.starts_with('description: ') {
			description = line[13..].trim('"')
			has_description = true
		}
		if line == 'disable-model-invocation: true' { disabled = true }
	}
	if prefix.contains('description: "first\n---\nsecond"') {
		description = 'first --- second'
	}
	if !has_name || !has_description { return error('missing metadata field') }
	return SkillMetadata{ name: name, description: description, disable_model_invocation: disabled }
}

fn fixture_encode(metadata &SkillMetadata) !string {
	return 'name: ${metadata.name}\ndescription: ${metadata.description}\ndisable-model-invocation: ${metadata.disable_model_invocation}\n'
}

fn fixture_codec() YamlCodec {
	return YamlCodec{ decode_first_document: fixture_decode, encode_metadata: fixture_encode }
}

fn test_slug_and_name_rules() {
	cases := {
		'Rock & Roll': 'rock-and-roll'
		'AT&T':        'at-and-t'
		'foo!bar':     'foobar'
		' &foo&& ':    'and-foo-and-and'
		'foo\tbar':    'foobar'
		'FOO -- bar':  'foo-bar'
	}
	for input, expected in cases {
		slug := slugify_skill_name(&input) or { panic(input) }
		assert slug == expected
		validate_name(&slug) or { panic(err) }
	}
	unusable := '☃💡'
	assert slugify_skill_name(&unusable) == none
	long := 'a'.repeat(63) + '-b'
	slug := slugify_skill_name(&long) or { panic('missing slug') }
	assert slug == 'a'.repeat(63)
	for bad in ['', '-a', 'a-', 'A', 'a_b', 'é', 'a'.repeat(65)] {
		validate_name(&bad) or { continue }
		assert false, 'accepted invalid name ${bad}'
	}
	consecutive := 'a--b'
	validate_name(&consecutive) or { panic(err) } // The source validator permits this.
}

fn test_unicode_description_limits_and_loading_warning() {
	exact := 'é'.repeat(1024)
	validate_description(&exact) or { panic(err) }
	too_long := 'é'.repeat(1025)
	validate_description(&too_long) or {
		assert err.msg() == 'Skill description must be at most 1024 characters'
	}
	warnings := validate_description_for_loading(&too_long) or { panic(err) }
	assert warnings.len == 1
	assert warnings[0].actual_len == 1025
	assert warnings[0].max_len == 1024
	space := '\u00a0\u2003\u3000'
	validate_description_for_loading(&space) or {
		assert err.msg() == 'Skill description cannot be empty'
		return
	}
	assert false
}

fn test_frontmatter_candidate_scanning_and_borrowed_body() {
	codec := fixture_codec()
	content := '\u2003---\r\nname: sample\r\ndescription: fixture\r\n---\r\n body \n'.to_owned()
	parsed := parse_skill_file_content(&content, &codec) or { panic(err) }
	assert parsed.metadata.name == 'sample'
	assert *parsed.body() == ' body \n'
	assert content.ends_with(' body \n')
	quoted := '---\nname: sample\ndescription: "first\n---\nsecond"\n---\nbody'.to_owned()
	quoted_result := parse_skill_file_content(&quoted, &codec) or { panic(err) }
	assert quoted_result.metadata.description == 'first --- second'
	assert *quoted_result.body() == 'body'
	for bad in ['name: sample', '---\nname: sample\ndescription: fixture\n----\nbody',
		'---\nname: sample\ndescription: fixture\n---trailing\nbody'] {
		extract_skill_frontmatter(&bad, &codec) or { continue }
		assert false
	}
	oversized := 'x'.repeat(max_skill_file_size + 1)
	extract_skill_frontmatter(&oversized, &codec) or {
		assert err.msg() == 'SKILL.md file exceeds maximum size of 100KB'
		return
	}
	assert false
}

fn test_skill_loading_protocol_and_shared_source_names() {
	codec := fixture_codec()
	path := '/project/.agents/skills/sample/SKILL.md'.to_owned()
	description := 'x'.repeat(1025)
	content := '---\nname: sample\ndescription: ${description}\ndisable-model-invocation: true\n---\n content '
	skill := parse_skill_frontmatter(&path, &content, global_source(), &codec) or { panic(err) }
	assert skill.directory_path == '/project/.agents/skills/sample'
	assert skill.load_warnings.len == 1
	assert skill.disable_model_invocation
	assert skill.embedded_body == none
	body := read_skill_body_from_content(&path, &content, &codec) or { panic(err) }
	assert body == 'content'
	wire := skill.to_proto()
	roundtrip := skill_from_proto(wire)
	assert roundtrip.name == skill.name
	assert roundtrip.load_warnings == skill.load_warnings
	assert warning_from_proto(ProtoWarning{}) == none
	summary := skill_summary(&skill)
	assert summary.location == path
	project := project_source(SkillScopeId{ value: 17 }, 'global'.to_owned())
	another := project.clone()
	assert arc.ptr_eq(&project.root_name, &another.root_name)
	assert project.root_name.strong_count() == 2
	scope := 'global'
	empty := ''
	assert project.matches_scope(&scope)
	assert !project.matches_scope(&empty)
	assert *project.display_label() == 'global'
	assert *project.scope_prefix() == 'global'
	global := global_source()
	builtin := builtin_source()
	assert global.matches_scope(&empty)
	assert !global.matches_scope(&scope)
	assert project.precedence() > global.precedence()
	assert global.precedence() > builtin.precedence()
}

fn test_skill_formatting_builtins_and_paths() {
	codec := fixture_codec()
	name := 'sample'
	description := 'A sample'
	body := '\u2003 body \n'
	formatted := format_skill_file(&name, &description, &body, true, &codec) or { panic(err) }
	assert formatted == '---\nname: sample\ndescription: A sample\ndisable-model-invocation: true\n---\n\nbody\n'
	synthetic_name := '/absolute'
	synthetic := parse_builtin_skill(&synthetic_name, &formatted, &codec) or { panic(err) }
	expected_directory := '<built-in>//absolute'
	assert synthetic.directory_path == expected_directory
	assert synthetic.skill_file_path == join_path(&expected_directory, &skill_file_name)
	skills := builtin_skills(&codec)
	assert skills.len == 1
	assert skills[0].source.kind == .built_in
	assert skills[0].embedded_body or { '' } != ''
	embedded := builtin_skill_content(&skills[0].skill_file_path) or { panic('missing builtin') }
	assert embedded.contains('# Creating a Zed Agent Skill')
	for path in ['.agents/skills/x', '/project/.AGENTS/SKILLS/x', 'worktree/.agents/./skills',
		'vendor/x/.agents//skills/child'] {
		assert is_agents_skills_path(&path)
	}
	for path in ['.agents/other/skills', '.agents/../skills', '.agents/skills-other', 'skills/.agents'] {
		assert !is_agents_skills_path(&path)
	}
	assert project_skills_relative_path() == '.agents/skills'
}

fn test_share_links_strict_payload_rules() {
	content := 'name: café\n\u0000body'.to_owned()
	link := encode_skill_share_link(&content)
	assert !link.contains('=' + '=')
	assert decode_skill_share_link(&link) or { panic(err) } == content
	first := 'zed://skill?data=YQ&data=Yg'
	assert decode_skill_share_link(&first) or { panic(err) } == 'a'
	escaped := 'zed://skill/path?d%61ta=YQ#fragment'
	assert decode_skill_share_link(&escaped) or { panic(err) } == 'a'
	for bad in ['invalid', 'https://skill?data=YQ', 'zed://other?data=YQ', 'zed://skill',
		'zed://skill?data=YQ==', 'zed://skill?data=Y', 'zed://skill?data=YR', 'zed://skill?data=_w',
		'zed://skill?data=%%', 'zed://skill?data=Y+'] {
		decode_skill_share_link(&bad) or { continue }
		assert false, 'accepted invalid share link ${bad}'
	}
	oversized := 'x'.repeat(max_skill_file_size + 1)
	too_large := encode_skill_share_link(&oversized)
	decode_skill_share_link(&too_large) or {
		assert err.msg() == 'shared skill exceeds the maximum size of 102400 bytes'
		return
	}
	assert false
}

fn fixture_is_dir(_ &FsResource, path &string) bool { return os.is_dir(*path) }

fn fixture_is_file(_ &FsResource, path &string) bool { return os.is_file(*path) }

fn fixture_read_dir(_ &FsResource, path &string) ![]DirectoryEntry {
	names := os.ls(*path)!
	mut entries := []DirectoryEntry{}
	for name in names { entries << DirectoryEntry{ path: os.join_path(*path, name) } }
	return entries
}

fn fixture_metadata(_ &FsResource, path &string) !MetadataLookup {
	if path.contains('metadata-error') { return error('denied') }
	if !os.exists(*path) { return MetadataLookup{} }
	return MetadataLookup{ value: FileMetadata{ is_dir: os.is_dir(*path), len: os.file_size(*path) } }
}

fn fixture_load(_ &FsResource, path &string) !string { return os.read_file(*path) }

fn fixture_mkdir(_ &FsResource, path &string) ! { os.mkdir_all(*path)! }

fn fixture_write(_ &FsResource, path &string, content &string) ! { os.write_file(*path, *content)! }

fn fixture_fs() FsHandle {
	return FsHandle{
		resource: arc.new(FsResource{})
		api:      FsApi{
			is_dir:     fixture_is_dir
			is_file:    fixture_is_file
			read_dir:   fixture_read_dir
			metadata:   fixture_metadata
			load:       fixture_load
			create_dir: fixture_mkdir
			write:      fixture_write
		}
	}
}

fn test_discovery_loading_sorting_and_write_refusal() {
	root := os.join_path(os.temp_dir(), 'zed-v-agentskills-${os.getpid()}')
	os.mkdir_all(root.clone()) or { panic(err) }
	defer { os.rmdir_all(root.clone()) or {} }
	fs := fixture_fs()
	codec := fixture_codec()
	description := 'fixture'
	body := 'hello'
	// More than the I/O bound exercises a second bounded worker batch.
	for i in 0 .. 19 {
		name := 'skill-${19 - i:02}'
		write_skill_to_disk(&fs, &root, &name, &description, &body, false, &codec) or { panic(err) }
	}
	results := load_skills_from_directory(&fs, &root, global_source(), &codec)
	assert results.len == 19
	first := results[0].skill or { panic('loading failed') }
	last := results[18].skill or { panic('loading failed') }
	assert first.name == 'skill-01'
	assert last.name == 'skill-19'
	assert read_skill_body(&fs, &first.skill_file_path, &codec) or { panic(err) } == 'hello'
	name := 'skill-01'
	write_skill_to_disk(&fs, &root, &name, &description, &body, false, &codec) or {
		assert err.msg().contains('already exists')
		return
	}
	assert false
}

fn test_load_failure_paths_and_missing_adapters() {
	codec := fixture_codec()
	fs := fixture_fs()
	path := '/metadata-error/SKILL.md'
	result := load_skill_frontmatter(fs.clone(), path, global_source(), codec)
	failure := result.failure or { panic('expected metadata failure') }
	assert failure.path == path
	assert failure.message == 'Failed to read SKILL.md metadata: denied'
	missing := YamlCodec{}
	content := '---\nname: sample\ndescription: fixture\n---\nbody'
	extract_skill_frontmatter(&content, &missing) or {
		assert err.msg().contains('connect serde_yaml_ng')
		return
	}
	assert false
}

fn watch_entries(_ &FsResource, _ &string) ![]DirectoryEntry {
	return [DirectoryEntry{ path: '/skills/existing' },
		DirectoryEntry{ path: '/skills/failure', failed: true }]
}

fn watch_metadata(_ &FsResource, _ &string) !MetadataLookup {
	return MetadataLookup{ value: FileMetadata{ is_dir: true } }
}

fn watch_is_dir(_ &FsResource, path &string) bool { return *path == '/skills/new' }

fn watch_add(_ &WatchResource, path &string) ! {
	assert *path in ['/skills/existing', '/skills/new']
}

fn watch_batch(_ &WatchResource) ?[]PathEvent {
	return [PathEvent{ path: '/skills/new', kind: .created },
		PathEvent{ path: '/skills/new/nested', kind: .created },
		PathEvent{ path: '/skills', kind: .removed }]
}

fn fixture_watch(_ &FsResource, root &string, latency u64) Watcher {
	assert *root == '/skills'
	assert latency == 500
	return Watcher{ resource: WatchResource{}, add: watch_add, next_batch: watch_batch }
}

fn keep_watching(_ &HookResource) bool { return true }

fn stop_watching(_ &HookResource) bool { return false }

fn test_watch_batch_root_removal_and_callback_precedence() {
	fs := FsHandle{
		resource: arc.new(FsResource{})
		api:      FsApi{
			read_dir: watch_entries
			metadata: watch_metadata
			is_dir:   watch_is_dir
			watch:    fixture_watch
		}
	}
	assert watch_skills_dir(fs.clone(), '/skills',
		ChangeCallback{ context: HookResource{}, call: keep_watching })
	assert !watch_skills_dir(fs.clone(), '/skills',
		ChangeCallback{ context: HookResource{}, call: stop_watching })
}

struct PathComparisonCase implements IClone {
	left    string
	right   string
	order   int
	windows bool
}

fn test_path_components_ordering_parents_and_native_join_rules() {
	cases := [
		PathComparisonCase{ left: '/skills/a/SKILL.md', right: '/skills/a-/SKILL.md', order: -1 },
		PathComparisonCase{ left: '/skills//a/./SKILL.md/', right: '/skills/a/SKILL.md' },
		PathComparisonCase{ left: './a', right: 'a', order: -1 },
		PathComparisonCase{ left: 'a/../b', right: 'b', order: -1 },
		PathComparisonCase{ left: r'a\b', right: 'a/b', order: 1 },
		PathComparisonCase{ left: r'c:\skills\\a\.\SKILL.md', right: 'C:/skills/a/SKILL.md', windows: true },
		PathComparisonCase{ left: r'C:\Skills', right: r'C:\skills', order: -1, windows: true },
		PathComparisonCase{ left: r'\\server\share\a', right: '//server/share/a/', windows: true },
		PathComparisonCase{ left: r'\\server\share', right: r'\\server\share\', windows: true },
		PathComparisonCase{ left: r'\\.\pipe\name', right: '//./pipe/name', windows: true },
		PathComparisonCase{ left: r'\\?\c:\a', right: r'\\?\C:\a', windows: true },
		PathComparisonCase{ left: r'\\?\C:\a\.\b', right: r'\\?\C:\a\b', order: -1, windows: true },
		PathComparisonCase{ left: r'\\?\C:\a/b', right: r'\\?\C:\a\b', order: 1, windows: true },
		PathComparisonCase{ left: r'\\?\UNC\server\share\a', right: r'\\?\UNC\server\share\a\', windows: true },
	]
	for sample in cases {
		assert path_compare_for_platform(&sample.left, &sample.right, sample.windows) == sample.order, '${sample.left} versus ${sample.right}'
	}
	for child, expected in {
		'SKILL.md':       ''
		'./SKILL.md':     '.'
		'/SKILL.md':      '/'
		'a//./SKILL.md/': 'a'
		'a/.':            ''
		'a/../SKILL.md':  'a/..'
		r'a\b':           ''
	} {
		assert parent_path_for_platform(&child, false) or { panic(child) } == expected
	}
	for child in ['', '/', '////'] {
		assert parent_path_for_platform(&child, false) == none
	}
	for child, expected in {
		r'C:\SKILL.md':             r'C:\'
		r'C:SKILL.md':              'C:'
		r'C:.\SKILL.md':            'C:.'
		r'\\server\share\SKILL.md': r'\\server\share\'
		r'\\?\C:\a\.\SKILL.md':     r'\\?\C:\a\.'
	} {
		assert parent_path_for_platform(&child, true) or { panic(child) } == expected
	}
	unix_base := r'/skills/with\backslash'
	filename := 'SKILL.md'
	assert join_path_for_platform(&unix_base, &filename, false) == r'/skills/with\backslash/SKILL.md'
	absolute := '/elsewhere'
	assert join_path_for_platform(&unix_base, &absolute, false) == absolute
	parent := '../other'
	assert join_path_for_platform(&unix_base, &parent, false) == r'/skills/with\backslash/../other'
	drive := 'C:'
	assert join_path_for_platform(&drive, &filename, true) == 'C:SKILL.md'
	rooted := r'\root'
	assert join_path_for_platform(&drive, &rooted, true) == r'C:\root'
	verbatim := r'\\?\C:\skills\old'
	assert join_path_for_platform(&verbatim, &parent, true) == r'\\?\C:\skills\other'
	builtin := '<built-in>//create-skill/./SKILL.md/'
	assert builtin_skill_content(&builtin) != none
}

fn test_loading_collision_order_uses_path_components() {
	root := os.join_path(os.temp_dir(), 'zed-v-skills-paths-${os.getpid()}')
	os.mkdir_all(root.clone()) or { panic(err) }
	defer { os.rmdir_all(root.clone()) or {} }
	for name in ['a-', 'a'] {
		directory := join_path(&root, &name)
		os.mkdir_all(directory.clone()) or { panic(err) }
		file := join_path(&directory, &skill_file_name)
		os.write_file(file, '---\nname: collision\ndescription: fixture\n---\nbody') or { panic(err) }
	}
	codec := fixture_codec()
	fs := fixture_fs()
	results := load_skills_from_directory(&fs, &root, global_source(), &codec)
	assert results.len == 2
	first_name := 'a'
	second_name := 'a-'
	first_dir := join_path(&root, &first_name)
	second_dir := join_path(&root, &second_name)
	expected_first := join_path(&first_dir, &skill_file_name)
	expected_second := join_path(&second_dir, &skill_file_name)
	actual_first := results[0].path()
	actual_second := results[1].path()
	assert path_equal(&actual_first, &expected_first)
	assert path_equal(&actual_second, &expected_second)
}

fn test_unix_backslash_discovery_path() {
	$if windows {
		return
	}
	backslash_fs := FsHandle{
		resource: arc.new(FsResource{})
		api:      FsApi{
			read_dir: fn (_ &FsResource, _ &string) ![]DirectoryEntry {
				return [DirectoryEntry{ path: r'/skills/with\backslash' }]
			}
			metadata: fn (_ &FsResource, path &string) !MetadataLookup {
				assert *path == r'/skills/with\backslash'
				return MetadataLookup{ value: FileMetadata{ is_dir: true } }
			}
			is_file:  fn (_ &FsResource, path &string) bool {
				assert *path == r'/skills/with\backslash/SKILL.md'
				return true
			}
		}
	}
	skills_root := '/skills'
	files := find_skill_files(&backslash_fs, &skills_root)
	assert files == [r'/skills/with\backslash/SKILL.md']
}

fn path_watch_trace(suffix string) string {
	return os.join_path(os.temp_dir(), 'zed-v-skills-watch-${os.getpid()}-${suffix}')
}

fn path_watch_batch(_ &WatchResource) ?[]PathEvent {
	marker := path_watch_trace('batch')
	if os.exists(marker.clone()) { return none }
	os.write_file(marker, 'delivered') or { panic(err) }
	return [PathEvent{ path: '/skills/new', kind: .created },
		PathEvent{ path: '/skills', kind: .removed }]
}

fn path_watch_add(_ &WatchResource, path &string) ! {
	assert *path == '/skills/new'
	os.write_file(path_watch_trace('add'), *path)!
}

fn test_watch_paths_compare_normalized_components() {
	batch_trace := path_watch_trace('batch')
	add_trace := path_watch_trace('add')
	os.rm(batch_trace.clone()) or {}
	os.rm(add_trace.clone()) or {}
	defer {
		os.rm(batch_trace.clone()) or {}
		os.rm(add_trace.clone()) or {}
	}
	fs := FsHandle{
		resource: arc.new(FsResource{})
		api:      FsApi{
			read_dir: fn (_ &FsResource, _ &string) ![]DirectoryEntry { return []DirectoryEntry{} }
			is_dir:   watch_is_dir
			watch:    fn (_ &FsResource, root &string, latency u64) Watcher {
				assert *root == '/skills//./'
				assert latency == 500
				return Watcher{ resource: WatchResource{}, add: path_watch_add, next_batch: path_watch_batch }
			}
		}
	}
	assert watch_skills_dir(fs, '/skills//./', ChangeCallback{ context: HookResource{}, call: keep_watching })
	assert os.read_file(path_watch_trace('add')) or { panic(err) } == '/skills/new'
}

struct RetainedResultOwners {
	skills   []Skill
	failures []SkillLoadError
}

fn clone_result_payloads(source &SkillSource) RetainedResultOwners {
	results := [
		SkillResult{
			skill: Skill{
				name:            'retained'.to_owned()
				description:     'independent payload'.to_owned()
				source:          source.clone()
				directory_path:  '/skills/retained'.to_owned()
				skill_file_path: '/skills/retained/SKILL.md'.to_owned()
			}
		},
		SkillResult{ failure: SkillLoadError{ path: '/skills/missing/SKILL.md'.to_owned(), message: 'unavailable'.to_owned() } },
	]
	mut skills := []Skill{}
	mut failures := []SkillLoadError{}
	// Repeated reads borrow the array-loop binding. The returned clones retain
	// independent payload owners and can outlive this local results array.
	for _ in 0 .. 2 {
		for result in results {
			if skill := result.skill_clone() {
				assert result.failure_clone() == none
				assert result.path() == '/skills/retained/SKILL.md'
				assert arc.ptr_eq(&skill.source.root_name, &source.root_name)
				skills << skill
			} else if failure := result.failure_clone() {
				assert result.skill_clone() == none
				assert result.path() == '/skills/missing/SKILL.md'
				failures << failure
			} else {
				assert false
			}
		}
	}
	return RetainedResultOwners{ skills: skills, failures: failures }
}

fn verify_result_owner_scope(source &SkillSource) {
	retained := clone_result_payloads(source)
	assert retained.skills.len == 2
	assert retained.failures.len == 2
	assert source.root_name.strong_count() == 3
	for skill in retained.skills {
		assert skill.name == 'retained'
		assert skill.description == 'independent payload'
	}
	for failure in retained.failures {
		assert failure.path == '/skills/missing/SKILL.md'
		assert failure.message == 'unavailable'
	}
}

fn test_skill_result_clone_accessors_retain_and_release_payload_owners() {
	source := project_source(SkillScopeId{ value: 1 }, 'shared root'.to_owned())
	assert source.root_name.strong_count() == 1
	verify_result_owner_scope(&source)
	assert source.root_name.strong_count() == 1
}
