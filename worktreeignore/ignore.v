// Zed crates/worktree/src/ignore.rs, rank 1269.
module worktreeignore

import os
import sync.arc

pub enum MatchKind {
	no_match
	ignore
	whitelist
}

// Native Gitignore matcher is a missing sibling dependency. The matcher
// registry owns the compiled rules; the stack shares its immutable handle.
pub struct Gitignore {
pub:
	id u64
	path string
}

pub interface MatcherHost {
	matched(matcher u64, path &string, is_dir bool) MatchKind
}

pub enum EntryKind {
	no_rules
	global
	repo_exclude
	gitignore
	all
}

pub enum IgnoreKind {
	gitignore
	repo_exclude
}

// A one-element parent array holds the preceding Arc owner. The root has
// no parent. Arc clones preserve sharing across independently owned stacks.
pub struct IgnoreStackEntry {
pub:
	kind EntryKind
	abs_base_path string
	matchers []arc.Arc[Gitignore]
	parents []arc.Arc[IgnoreStackEntry]
}

pub struct IgnoreStack {
pub:
	repo_root ?string
	// The repository root, or the worktree root when no repository contains
	// the worktree. Global ignore patterns are matched relative to this path.
	global_ignore_root ?string
	top arc.Arc[IgnoreStackEntry]
}

pub fn none_stack() IgnoreStack {
	return IgnoreStack{top: arc.new(IgnoreStackEntry{kind: .no_rules})}
}

pub fn all_stack() IgnoreStack {
	return IgnoreStack{top: arc.new(IgnoreStackEntry{kind: .all})}
}

pub fn global_stack(ignore arc.Arc[Gitignore]) IgnoreStack {
	return IgnoreStack{top: arc.new(IgnoreStackEntry{kind: .global, matchers: [ignore]})}
}

pub fn (stack &IgnoreStack) clone() IgnoreStack {
	return IgnoreStack{
		repo_root: if root := stack.repo_root { ?string(root.clone()) } else { none }
		global_ignore_root: if root := stack.global_ignore_root { ?string(root.clone()) } else { none }
		top: stack.top.clone()
	}
}

pub fn (stack IgnoreStack) append(kind IgnoreKind, abs_base_path string, ignore arc.Arc[Gitignore]) IgnoreStack {
	if stack.top.get().kind == .all {
		return stack
	}
	entry_kind := if kind == .gitignore { EntryKind.gitignore } else { EntryKind.repo_exclude }
	top := arc.new(IgnoreStackEntry{
		kind: entry_kind
		abs_base_path: abs_base_path
		matchers: [ignore]
		parents: [stack.top.clone()]
	})
	return IgnoreStack{repo_root: stack.repo_root, global_ignore_root: stack.global_ignore_root, top: top}
}

// Strip a path component prefix, not an arbitrary string prefix.
fn relative_path(path &string, base &string) ?string {
	if *path == *base { return ''.clone() }
	if base.len == 0 { return none }
	separator := os.path_separator
	prefix := if base.ends_with(separator) { base.clone() } else { base.clone() + separator }
	if !path.starts_with(prefix) { return none }
	return path[prefix.len..].clone()
}

pub fn (stack &IgnoreStack) is_abs_path_ignored(abs_path &string, is_dir bool, host &MatcherHost) bool {
	if is_dir && os.file_name(*abs_path) == '.git' {
		return true
	}
	return match_entry(stack.top.get(), abs_path, is_dir, &stack.global_ignore_root, host)
}

fn match_entry(entry &IgnoreStackEntry, abs_path &string, is_dir bool, global_root &?string, host &MatcherHost) bool {
	match entry.kind {
		.no_rules { return false }
		.all { return true }
		else {}
	}
	matcher := entry.matchers[0].get()
	mut result := MatchKind.no_match
	match entry.kind {
		.global {
			if root := *global_root {
				relative := relative_path(abs_path, &root) or {
					// The provided absolute path is outside of the repository or
					// worktree and cannot be ignored by this global ignore.
					return false
				}
				combined := os.join_path(matcher.path, relative)
				result = host.matched(matcher.id, &combined, is_dir)
			} else {
				result = host.matched(matcher.id, abs_path, is_dir)
			}
		}
		.repo_exclude {
			// Ignore rules from a repository that does not contain this path.
			if relative_path(abs_path, &matcher.path) != none {
				result = host.matched(matcher.id, abs_path, is_dir)
			}
		}
		.gitignore {
			relative := relative_path(abs_path, &entry.abs_base_path) or {
				panic('ignore stack path is outside its base')
			}
			result = host.matched(matcher.id, &relative, is_dir)
		}
		else {}
	}
	match result {
		.ignore { return true }
		.whitelist { return false }
		.no_match {
			if entry.parents.len == 0 { return false }
			return match_entry(entry.parents[0].get(), abs_path, is_dir, global_root, host)
		}
	}
}
