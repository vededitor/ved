// SPDX-License-Identifier: GPL-3.0-or-later
// Port of crates/sandbox_linux/src/resolve.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module sandboxresolve

import sync.arc

#include "@VMODROOT/modules/sandbox/sandboxresolve/native.h"
fn C.zsr_errno() int
fn C.zsr_open(&char, int) int
fn C.zsr_openat(int, &char, int) int
fn C.zsr_openat2(int, &char, u64, u64) int
fn C.zsr_stat(int, &u64, &u64, &u32) int
fn C.zsr_statfs(int, &i64) int
fn C.zsr_readlinkat(int, &char, &u8, int) int
fn C.zsr_close(int) int
fn C.zsr_duplicate(int) int

const max_symlinks = 40
const proc_super_magic = i64(0x9fa0)
const o_path = 0x200000
const o_cloexec = 0x80000
const o_directory = 0x10000
const o_nofollow = 0x20000
const resolve_no_magiclinks = u64(0x02)
const resolve_in_root = u64(0x10)
const path_max = 4096

// OwnedFd is unique, non-cloneable and closes on every return/error path.
pub struct OwnedFd implements Owned, Drop {
mut:
	descriptor int = -1
}
pub fn (fd &OwnedFd) raw() int { return fd.descriptor }
pub fn (fd &OwnedFd) duplicate() !OwnedFd { return own_fd(C.zsr_duplicate(fd.raw())) }
pub fn (fd &'a OwnedFd) borrowed['a]() &'a OwnedFd { return fd }
pub fn (mut fd OwnedFd) drop() {
	if fd.descriptor >= 0 { C.zsr_close(fd.descriptor); fd.descriptor = -1 }
}

fn syscall_error() IError { return error_with_code('path resolution syscall failed', C.zsr_errno()) }
fn checked_path(path &string) ! { if path.contains('\x00') { return error_with_code('path contains NUL', 22) } }
fn own_fd(fd int) !OwnedFd {
	if fd < 0 { return syscall_error() }
	return OwnedFd{descriptor: fd}
}
pub fn open_root(path &string) !OwnedFd {
	checked_path(path)!
	return own_fd(unsafe { C.zsr_open(path.str, o_path | o_cloexec | o_directory) })
}

pub enum ResolvedKind { entry object }
pub struct Resolved implements Owned {
	descriptor OwnedFd
pub:
	kind ResolvedKind
	name string
}
pub fn (resolved &'a Resolved) fd['a]() &'a OwnedFd { return &resolved.descriptor }
fn entry(parent OwnedFd, name string) Resolved { return Resolved{descriptor: parent, kind: .entry, name: name} }
fn object(fd OwnedFd) Resolved { return Resolved{descriptor: fd, kind: .object} }

pub enum ModeKind { entry object }
pub struct Mode { pub: kind ModeKind; follow bool }
pub fn entry_mode() Mode { return Mode{kind: .entry} }
pub fn object_mode(follow bool) Mode { return Mode{kind: .object, follow: follow} }

// These are the two process-module operations. ProcessTree implementations
// must answer current membership; a snapshot is not silently substituted here.
pub interface ProcessTree { contains(pid int) bool }
pub interface TgidProvider { tgid() !int }
pub struct Resolver implements Owned, Drop {
	root OwnedFd
	tgid arc.Arc[TgidProvider]
	tree arc.Arc[ProcessTree]
pub:
	tid int
mut:
	disposed bool
}
pub fn new_resolver(root OwnedFd, tid int, tgid TgidProvider, tree ProcessTree) Resolver {
	// Retain ownership: current V accepts an escaping raw borrow through a factory.
	// Call root.duplicate() when the original descriptor must remain available.
	return Resolver{root: root, tid: tid, tgid: arc.new(tgid), tree: arc.new(tree)}
}
pub fn (mut resolver Resolver) drop() {
	if resolver.disposed { return }
	resolver.disposed = true
	resolver.root.drop()
	resolver.tgid.drop()
	resolver.tree.drop()
}

pub fn (resolver &Resolver) resolve(path &string, mode Mode) !Resolved {
	if resolved := resolver.resolve_fast(path, mode) { return resolved }
	return resolver.resolve_walk(path, mode)
}

fn (resolver &Resolver) resolve_fast(path &string, mode Mode) ?Resolved {
	if mode.kind == .object {
		flags := if mode.follow { 0 } else { o_nofollow }
		fd := resolver.open_in_root(path, flags) or { return none }
		if is_procfs(&fd) or { return none } { return none }
		return object(fd)
	}
	parts := components(path)
	if parts.len == 0 || parts.last() == '..' { return none }
	// Reconstruct Path::parent after Rust's separator/dot normalization. The
	// openat2 root confinement supplies identical relative/absolute semantics.
	name := parts.last().clone()
	parent_path := if parts.len > 1 { parts[..parts.len - 1].join('/') } else if path.starts_with('/') { '/'.to_owned() } else { ''.to_owned() }
	parent := resolver.open_in_root(&parent_path, o_directory) or { return none }
	if is_procfs(&parent) or { return none } { return none }
	checked_path(&name) or { return none }
	return entry(parent, name)
}

fn (resolver &Resolver) open_in_root(path &string, flags int) !OwnedFd {
	checked_path(path)!
	// SAFETY: a NUL-terminated path and a correctly sized open_how ABI object.
	return own_fd(unsafe { C.zsr_openat2(resolver.root.raw(), path.str,
		u64(o_path | o_cloexec | flags), resolve_in_root | resolve_no_magiclinks) })
}

pub fn (resolver &Resolver) resolve_walk(path &string, mode Mode) !Resolved {
	mut pending := components(path)
	mut current := resolver.reopen_root()!
	mut symlinks := 0
	for {
		if pending.len == 0 {
			// The path ended on a directory: `/`, `a/.`, `a/..`.
			if mode.kind == .entry { return error_with_code('path is a directory', 16) }
			return object(current)
		}
		component := pending[0].clone()
		pending.delete(0)
		if component == '.' { continue }
		if component == '..' {
			if !resolver.is_root(&current)! {
				parent_name := '..'
				current = open_path(&current, &parent_name, o_directory)!
			}
			continue
		}
		last := pending.len == 0
		checked_path(&component)!
		if last && mode.kind == .entry { return entry(current, component) }
		next := open_path(&current, &component, o_nofollow) or {
			if last && err.code() == 2 { return entry(current, component) }
			return err
		}
		follow := !last || (mode.kind == .object && mode.follow)
		stat := fstat(&next)!
		is_symlink := stat.mode & 0xf000 == 0xa000
		if !(is_symlink && follow) {
			if last { return object(next) }
			current = next
			continue
		}
		symlinks++
		if symlinks > max_symlinks { return error_with_code('too many symbolic links', 40) }
		if is_procfs(&current)! {
			directory := fd_path(&current)!
			if directory == '/proc' {
				// /proc/self and /proc/thread-self name the target, never the supervisor.
				mut target := ''
				if component == 'self' {
					pid := resolver.tgid.get().tgid()!
					target = pid.str()
				} else if component == 'thread-self' {
					pid := resolver.tgid.get().tgid()!
					target = '${pid}/task/${resolver.tid}'
				} else { target = readlink(&next)! }
				prepend(mut pending, &target)
				continue
			}
			pid := proc_path_pid(&directory) or { return error_with_code('proc magic link denied', 13) }
			if !resolver.tree.get().contains(pid) { return error_with_code('proc magic link denied', 13) }
			target := open_path(&current, &component, 0)!
			if last { return object(target) }
			current = target
			continue
		}
		target := readlink(&next)!
		if target.starts_with('/') { current = resolver.reopen_root()! }
		prepend(mut pending, &target)
	}
	return error('unreachable resolver state')
}

fn (resolver &Resolver) reopen_root() !OwnedFd {
	dot := '.'
	return open_path(&resolver.root, &dot, o_directory)
}
fn (resolver &Resolver) is_root(directory &OwnedFd) !bool {
	stat := fstat(directory)!
	root := fstat(&resolver.root)!
	return stat.device == root.device && stat.inode == root.inode
}

pub fn components(path &string) []string {
	mut pending := []string{}
	prepend(mut pending, path)
	return pending
}
fn prepend(mut pending []string, path &string) {
	mut names := []string{}
	for name in path.split('/') { if name.len > 0 && name != '.' { names << name.clone() } }
	mut index := names.len
	for index > 0 { index--; pending.insert(0, names[index].clone()) }
}
fn open_path(directory &OwnedFd, name &string, flags int) !OwnedFd {
	checked_path(name)!
	return own_fd(unsafe { C.zsr_openat(directory.raw(), name.str, o_path | flags) })
}
fn readlink(link &OwnedFd) !string {
	mut buffer := []u8{len: path_max}
	empty := ''
	// SAFETY: an empty name addresses the held symlink, and the buffer is sized.
	length := unsafe { C.zsr_readlinkat(link.raw(), empty.str, buffer.data, buffer.len) }
	if length < 0 { return syscall_error() }
	return buffer[..length].bytestr()
}
fn is_procfs(directory &OwnedFd) !bool {
	mut kind := i64(0)
	if C.zsr_statfs(directory.raw(), &kind) < 0 { return syscall_error() }
	return kind == proc_super_magic
}

struct Stat { device u64; inode u64; mode u32 }
fn fstat(fd &OwnedFd) !Stat {
	mut device := u64(0)
	mut inode := u64(0)
	mut mode := u32(0)
	if C.zsr_stat(fd.raw(), &device, &inode, &mode) < 0 { return syscall_error() }
	return Stat{device: device, inode: inode, mode: mode}
}
pub fn fd_path(fd &OwnedFd) !string {
	mut buffer := []u8{len: path_max}
	path := '/proc/self/fd/${fd.raw()}'
	length := unsafe { C.zsr_readlinkat(-100, path.str, buffer.data, buffer.len) }
	if length < 0 { return syscall_error() }
	return buffer[..length].bytestr()
}
// Typed local equivalent of the sibling process module's lexical /proc PID lookup.
fn proc_path_pid(path &string) ?int {
	if !path.starts_with('/') { return none }
	parts := components(path)
	if parts.len < 2 || parts[0] != 'proc' { return none }
	text := parts[1].clone()
	if text.len == 0 { return none }
	mut index := 0
	mut negative := false
	if text[0] == `+` || text[0] == `-` { negative = text[0] == `-`; index++ }
	if index == text.len { return none }
	limit := if negative { u64(2147483648) } else { u64(2147483647) }
	mut value := u64(0)
	for index < text.len {
		digit := text[index]
		if digit < `0` || digit > `9` { return none }
		value = value * 10 + u64(digit - `0`)
		if value > limit { return none }
		index++
	}
	return if negative { int(-i64(value)) } else { int(value) }
}
