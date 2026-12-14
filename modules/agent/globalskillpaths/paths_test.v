module globalskillpaths

struct TestFs {
mut:
	canonical map[string]string
	files map[string]bool
	dirs map[string]bool
	operations []string
}

fn (mut fs TestFs) canonicalize(path &string) !string {
	return (fs.canonical[*path] or { return error('missing') }).clone()
}
fn (mut fs TestFs) is_file(path &string) bool { return fs.files[*path] }
fn (mut fs TestFs) metadata(path &string) !Metadata {
	return Metadata{exists: *path in fs.files || *path in fs.dirs, is_dir: fs.dirs[*path]}
}
fn (mut fs TestFs) create_dir(path &string) ! { fs.operations << 'mkdir ${*path}' }
fn (mut fs TestFs) remove_dir(path &string, recursive bool) ! { fs.operations << 'rmdir ${*path} ${recursive}' }
fn (mut fs TestFs) remove_file(path &string) ! { fs.operations << 'unlink ${*path}' }
fn (mut fs TestFs) copy_recursive(source &string, destination &string) ! { fs.operations << 'copy ${*source} ${*destination}' }
fn (mut fs TestFs) rename(source &string, destination &string, parents bool) ! { fs.operations << 'rename ${*source} ${*destination} ${parents}' }

fn test_lexical_scope_and_missing_ancestor_suffix() {
	scope := Scope{home: '/home/test'}
	input_0 := '~/.agents/skills/one/../two'
	assert scope.resolve_lexical_global_skill_path(&input_0)? == '/home/test/.agents/skills/two'
	input_1 := '~/.agents/skills/../private'
	assert scope.resolve_lexical_global_skill_path(&input_1) == none
	input_2 := '/home/test/.agents/skills-other/a'
	assert scope.resolve_lexical_global_skill_path(&input_2) == none
	input_3 := 'relative/path'
	assert scope.expand_home_prefix(&input_3) == none
	mut fs := TestFs{canonical: {'/home/test': '/real/home'}}
	input_4 := '/home/test/new/deep/file'
	assert canonicalize_with_ancestors(&input_4, mut fs)? == '/real/home/new/deep/file'
	input_5 := '/missing/file'
	assert canonicalize_with_ancestors(&input_5, mut fs) == none
}

fn test_symlink_scope_reads_and_creates_differ() {
	scope := Scope{home: '/home/test'}
	mut fs := TestFs{
		canonical: {
			'/home/test/.agents/skills': '/skills'
			'/home/test/.agents/skills/linked': '/external/linked'
			'/home/test/.agents/skills/linked/guide': '/external/linked/guide'
			'/home/test/.agents/skills/linked/escape': '/private/secret'
			'/home/test/.agents/skills/local': '/skills/local'
		}
		files: {'/home/test/.agents/skills/linked/SKILL.md': true}
	}
	input_6 := '~/.agents/skills/linked/guide'
	linked := scope.locate_global_skill_path(&input_6, mut fs, false)?
	assert linked.is_linked
	assert linked.path == '/external/linked/guide'
	assert into_descendant(linked) == none
	input_7 := '~/.agents/skills/linked/escape'
	assert scope.resolve_global_skill_path(&input_7, mut fs) == none
	input_8 := '/external/linked/guide'
	assert scope.resolve_global_skill_path(&input_8, mut fs) == none
	input_9 := '~/.agents/skills/linked/new'
	assert scope.resolve_creatable_global_skill_path(&input_9, mut fs) == none
	input_10 := '~/.agents/skills/local/new'
	assert scope.resolve_creatable_global_skill_path(&input_10, mut fs)? == '/skills/local/new'
	input_11 := '~/.agents/skills'
	root := scope.locate_global_skill_path(&input_11, mut fs, false)?
	assert root.is_skills_dir
	assert into_descendant(root) == none
}

fn test_operation_dispatch_root_rejection_and_external_endpoints() {
	scope := Scope{home: '/home/test'}
	mut fs := TestFs{
		canonical: {
			'/home/test/.agents/skills': '/skills'
			'/home/test/.agents/skills/a': '/skills/a'
			'/home/test/.agents/skills/file': '/skills/file'
		}
		dirs: {'/skills/a': true}
		files: {'/skills/file': true}
	}
	scope.apply_global_skill_file_operation(mut fs, CreateDirectory{'~/.agents/skills/new'})!
	scope.apply_global_skill_file_operation(mut fs, Delete{'~/.agents/skills/a'})!
	scope.apply_global_skill_file_operation(mut fs, Delete{'~/.agents/skills/file'})!
	scope.apply_global_skill_file_operation(mut fs, Copy{'/outside/source', '~/.agents/skills/new'})!
	scope.apply_global_skill_file_operation(mut fs, Move{'~/.agents/skills/a', '/outside/destination'})!
	assert fs.operations == ['mkdir /skills/new', 'rmdir /skills/a true', 'unlink /skills/file', 'copy /outside/source /skills/new', 'rename /skills/a /outside/destination true']
	input_12 := 'relative'
	input_13 := '~/.agents/skills/new'
	if _ := scope.locate_copy_or_move(&input_12, &input_13, mut fs) {
		assert false
	}
	if _ := scope.apply_global_skill_file_operation(mut fs, Delete{'~/.agents/skills'}) {
		assert false
	}
	assert fs.operations.len == 5
}

fn test_proto_roundtrip_owns_payloads() {
	operation := GlobalSkillFileOperation(Copy{source: '/a'.to_owned(), destination: '/b'.to_owned()})
	proto := to_proto(&operation)
	assert proto.kind == .copy
	roundtrip := from_proto(proto)
	match roundtrip {
		Copy { assert roundtrip.source == '/a'; assert roundtrip.destination == '/b' }
		else { assert false }
	}
	assert to_proto(&operation).source == '/a'
}
