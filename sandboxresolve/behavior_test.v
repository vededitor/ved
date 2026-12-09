// vtest vflags: -ownership
module sandboxresolve

import os

struct TestTgid { pid int }
fn (provider &TestTgid) tgid() !int { return provider.pid }
struct TestTree { allowed []int }
fn (tree &TestTree) contains(pid int) bool { return pid in tree.allowed }
fn copy_root(root &OwnedFd) OwnedFd { return root.duplicate() or { panic(err) } }
fn fixture_root(label string) string {
	root := os.join_path(os.temp_dir(), 'zed_v_resolve_${os.getpid()}_${label}')
	os.mkdir_all(root) or { panic(err) }
	return root
}

fn test_components_and_parent_clamping() {
	path := '//a/./b/../c//'
	assert components(&path) == ['a', 'b', '..', 'c']
	dir := fixture_root('clamping')
	defer { os.rmdir_all(dir) or {} }
	os.mkdir_all('${dir}/a') or { panic(err) }
	root := open_root(&dir) or { panic(err) }
	tgid := TestTgid{pid: os.getpid()}
	tree := TestTree{}
	resolver := new_resolver(copy_root(&root), os.getpid(), tgid, tree)
	for text in ['/', '/..', '../../..', '/a/..'] {
		resolved := resolver.resolve_walk(&text, object_mode(true)) or { panic(err) }
		assert fd_path(resolved.fd()) or { panic(err) } == dir
	}
	busy := '/'
	mut rejected := false
	resolver.resolve_walk(&busy, entry_mode()) or { rejected = true; assert err.code() == 16 }
	assert rejected
}

fn test_entries_missing_files_and_symlink_follow_modes() {
	dir := fixture_root('entries')
	defer { os.rmdir_all(dir) or {} }
	os.mkdir_all('${dir}/folder') or { panic(err) }
	os.write_file('${dir}/folder/file', 'data') or { panic(err) }
	os.symlink('folder/file', '${dir}/relative') or { panic(err) }
	os.symlink('/folder/file', '${dir}/absolute') or { panic(err) }
	root := open_root(&dir) or { panic(err) }
	tgid := TestTgid{pid: os.getpid()}
	tree := TestTree{}
	resolver := new_resolver(copy_root(&root), os.getpid(), tgid, tree)
	for text in ['relative', 'absolute'] {
		resolved := resolver.resolve(&text, object_mode(true)) or { panic(err) }
		assert resolved.kind == .object
		assert fd_path(resolved.fd()) or { panic(err) } == '${dir}/folder/file'
	}
	link := 'relative'
	unfollowed := resolver.resolve_walk(&link, object_mode(false)) or { panic(err) }
	info := fstat(unfollowed.fd()) or { panic(err) }
	assert info.mode & 0xf000 == 0xa000
	unopened := resolver.resolve_walk(&link, entry_mode()) or { panic(err) }
	assert unopened.kind == .entry && unopened.name == 'relative'
	missing := 'folder/missing'
	missing_entry := resolver.resolve(&missing, object_mode(true)) or { panic(err) }
	assert missing_entry.kind == .entry && missing_entry.name == 'missing'
	assert fd_path(missing_entry.fd()) or { panic(err) } == '${dir}/folder'
}

fn test_symlink_limit_and_intermediate_errors() {
	dir := fixture_root('errors')
	defer { os.rmdir_all(dir) or {} }
	os.symlink('loop', '${dir}/loop') or { panic(err) }
	root := open_root(&dir) or { panic(err) }
	tgid := TestTgid{pid: os.getpid()}
	tree := TestTree{}
	resolver := new_resolver(copy_root(&root), os.getpid(), tgid, tree)
	mut loop_rejected := false
	loop_path := 'loop'
	resolver.resolve(&loop_path, object_mode(true)) or { loop_rejected = true; assert err.code() == 40 }
	assert loop_rejected
	mut missing_rejected := false
	missing := 'missing/leaf'
	resolver.resolve_walk(&missing, object_mode(true)) or { missing_rejected = true; assert err.code() == 2 }
	assert missing_rejected
	mut nul_rejected := false
	with_nul := 'bad\x00name'
	resolver.resolve_walk(&with_nul, object_mode(true)) or { nul_rejected = true; assert err.code() == 22 }
	assert nul_rejected
}

fn test_proc_self_rewrite_and_foreign_magic_link_denial() {
	slash := '/'
	root := open_root(&slash) or { panic(err) }
	tgid := TestTgid{pid: 1}
	tree := TestTree{}
	resolver := new_resolver(copy_root(&root), 1, tgid, tree)
	self_path := '/proc/self'
	resolved := resolver.resolve(&self_path, object_mode(true)) or { panic(err) }
	assert fd_path(resolved.fd()) or { panic(err) } == '/proc/1'
	magic := '/proc/1/root'
	mut denied := false
	resolver.resolve_walk(&magic, object_mode(true)) or { denied = true; assert err.code() == 13 }
	assert denied
}

fn consume_result(value Resolved) int { return value.fd().raw() }
fn test_descriptor_is_closed_when_owner_is_consumed() {
	dir := fixture_root('drop')
	defer { os.rmdir_all(dir) or {} }
	root := open_root(&dir) or { panic(err) }
	tgid := TestTgid{pid: os.getpid()}
	tree := TestTree{}
	resolver := new_resolver(copy_root(&root), os.getpid(), tgid, tree)
	dot := '.'
	resolved := resolver.resolve_walk(&dot, object_mode(true)) or { panic(err) }
	fd := consume_result(resolved)
	mut dev := u64(0)
	mut ino := u64(0)
	mut mode := u32(0)
	assert C.zsr_stat(fd, &dev, &ino, &mode) == -1
	assert C.zsr_errno() == 9
}

fn retained_resolver(path &string) !Resolver {
	root := open_root(path)!
	return new_resolver(root.duplicate()!, 1, TestTgid{pid: 1}, TestTree{})
}
fn test_retained_root_and_process_parser() {
	path := '/'
	resolver := retained_resolver(&path) or { panic(err) }
	dot := '.'
	resolved := resolver.resolve(&dot, object_mode(true)) or { panic(err) }
	assert fd_path(resolved.fd()) or { panic(err) } == '/'
	for text, expected in {'/proc/0': 0, '//proc//+12/fd': 12, '/proc/-1': -1, '/proc/2147483647': 2147483647, '/proc/-2147483648': int(-2147483647 - 1)} {
		assert proc_path_pid(&text) or { panic(text) } == expected
	}
	for text in ['proc/1', '/proc/2147483648', '/proc/-2147483649', '/proc/+', '/proc/self'] {
		assert proc_path_pid(&text) == none
	}
}

fn test_resolver_releases_actual_descriptor_and_service_owners() {
	path := '/'
	mut resolver := retained_resolver(&path) or { panic(err) }
	fd := resolver.root.raw()
	tgid := resolver.tgid.clone()
	tree := resolver.tree.clone()
	assert tgid.strong_count() == 2 && tree.strong_count() == 2
	resolver.drop()
	assert tgid.strong_count() == 1 && tree.strong_count() == 1
	resolver.drop()
	mut dev := u64(0)
	mut ino := u64(0)
	mut mode := u32(0)
	assert C.zsr_stat(fd, &dev, &ino, &mode) == -1
	assert C.zsr_errno() == 9
}
