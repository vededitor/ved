module globalskillpaths

import os

// The Fs adapter is the sibling fs::Fs boundary. Implementations perform the
// actual local/remote I/O. A mutable borrow models Fs's interior mutation.
pub interface Fs {
mut:
	canonicalize(path &string) !string
	is_file(path &string) bool
	metadata(path &string) !Metadata
	create_dir(path &string) !
	remove_dir(path &string, recursive bool) !
	remove_file(path &string) !
	copy_recursive(source &string, destination &string) !
	rename(source &string, destination &string, create_parents bool) !
}

pub struct Metadata {
pub:
	exists bool = true
	is_dir bool
}

// The home directory is supplied by the missing paths::home_dir service.
pub struct Scope {
pub:
	home string
}

pub fn (scope &Scope) global_skills_dir() string {
	return os.join_path(scope.home, '.agents', 'skills')
}

pub fn canonicalize_with_ancestors(path &string, mut fs Fs) ?string {
	mut current := path.clone()
	mut suffix := []string{}
	for {
		if canonical := fs.canonicalize(&current) {
			mut result := canonical
			for i := suffix.len - 1; i >= 0; i-- {
				result = os.join_path(result, suffix[i])
			}
			return result
		}
		if current == '' || current == os.path_separator {
			return none
		}
		name := os.file_name(current.clone())
		if name != '.' && name != '..' && name != '' {
			suffix << name
		}
		parent := os.dir(current.clone())
		if parent == current {
			return none
		}
		current = if parent == '.' && !os.is_abs_path(current) { '' } else { parent }
	}
	return none
}

pub fn (scope &Scope) canonical_global_skills_dir(mut fs Fs) ?string {
	path := scope.global_skills_dir()
	return canonicalize_with_ancestors(&path, mut fs)
}

fn path_is_within(path &string, root &string) bool {
	if *path == *root {
		return true
	}
	prefix := if root.ends_with(os.path_separator) { root.clone() } else { *root + os.path_separator }
	return path.starts_with(prefix)
}

pub fn (scope &Scope) expand_home_prefix(path &string) ?string {
	if os.is_abs_path(*path) {
		return path.clone()
	}
	components := path.split(os.path_separator)
	if components.len == 0 || components[0] != '~' {
		return none
	}
	mut expanded := scope.home.clone()
	for component in components[1..] {
		if component != '.' && component != '' {
			expanded = os.join_path(expanded, component)
		}
	}
	return expanded
}

pub fn (scope &Scope) expand_and_normalize_absolute_path(path &string) ?string {
	expanded := scope.expand_home_prefix(path)?
	normalized := os.norm_path(expanded)
	if !os.is_abs_path(normalized) {
		return none
	}
	return normalized
}

pub fn (scope &Scope) resolve_lexical_global_skill_path(path &string) ?string {
	normalized := scope.expand_and_normalize_absolute_path(path)?
	skills_dir := os.norm_path(scope.global_skills_dir())
	if !path_is_within(&normalized, &skills_dir) {
		return none
	}
	return normalized
}

pub fn (scope &Scope) is_in_linked_global_skill_dir(path &string, canonical_path &string,
	canonical_skills_dir &string, mut fs Fs) bool {
	skills_dir := os.norm_path(scope.global_skills_dir())
	if !path_is_within(path, &skills_dir) || *path == skills_dir {
		return false
	}
	relative := path[skills_dir.len + 1..]
	name := relative.all_before(os.path_separator)
	if name == '' || name == '.' || name == '..' {
		return false
	}
	skill_dir := os.join_path(skills_dir, name)
	canonical_skill_dir := fs.canonicalize(&skill_dir) or { return false }
	skill_file := os.join_path(skill_dir, 'SKILL.md')
	return !path_is_within(&canonical_skill_dir, canonical_skills_dir)
		&& path_is_within(canonical_path, &canonical_skill_dir) && fs.is_file(&skill_file)
}

pub fn (scope &Scope) resolve_global_skill_path(path &string, mut fs Fs) ?string {
	normalized := scope.resolve_lexical_global_skill_path(path)?
	canonical := fs.canonicalize(&normalized) or { return none }
	skills_dir := scope.canonical_global_skills_dir(mut fs)?
	if path_is_within(&canonical, &skills_dir)
		|| scope.is_in_linked_global_skill_dir(&normalized, &canonical, &skills_dir, mut fs) {
		return canonical
	}
	return none
}

pub fn (scope &Scope) resolve_creatable_global_skill_path(path &string, mut fs Fs) ?string {
	normalized := scope.resolve_lexical_global_skill_path(path)?
	canonical := canonicalize_with_ancestors(&normalized, mut fs)?
	skills_dir := scope.canonical_global_skills_dir(mut fs)?
	if path_is_within(&canonical, &skills_dir) {
		return canonical
	}
	return none
}

pub struct GlobalSkillPath implements IClone {
pub:
	path string
	is_skills_dir bool
	is_linked bool
}

// Consuming free function expresses Rust self ownership even on compilers with
// incomplete move inference for by-value receivers.
pub fn into_descendant(path GlobalSkillPath) ?string {
	if path.is_skills_dir || path.is_linked {
		return none
	}
	return path.path
}

pub fn (scope &Scope) locate_global_skill_path(path &string, mut fs Fs, may_not_exist bool) ?GlobalSkillPath {
	resolved := if may_not_exist {
		scope.resolve_creatable_global_skill_path(path, mut fs)?
	} else {
		scope.resolve_global_skill_path(path, mut fs)?
	}
	skills_dir := scope.canonical_global_skills_dir(mut fs)?
	is_root := resolved == skills_dir
	is_linked := !path_is_within(&resolved, &skills_dir)
	return GlobalSkillPath{resolved, is_root, is_linked}
}

pub struct CreateDirectory {
pub:
	path string
}

pub struct Delete {
pub:
	path string
}

pub struct Copy {
pub:
	source string
	destination string
}

pub struct Move {
pub:
	source string
	destination string
}

pub type GlobalSkillFileOperation = Copy | CreateDirectory | Delete | Move

pub enum OperationKind {
	create_directory
	delete
	copy
	move
}

// Generated protobuf messages are an external sibling boundary.
pub struct ProtoOperation {
pub:
	kind OperationKind
	path string
	source string
	destination string
}

pub fn to_proto(operation &GlobalSkillFileOperation) ProtoOperation {
	return match operation {
		CreateDirectory { ProtoOperation{kind: .create_directory, path: operation.path.clone()} }
		Delete { ProtoOperation{kind: .delete, path: operation.path.clone()} }
		Copy { ProtoOperation{kind: .copy, source: operation.source.clone(), destination: operation.destination.clone()} }
		Move { ProtoOperation{kind: .move, source: operation.source.clone(), destination: operation.destination.clone()} }
	}
}

pub fn from_proto(operation ProtoOperation) GlobalSkillFileOperation {
	return match operation.kind {
		.create_directory { CreateDirectory{operation.path} }
		.delete { Delete{operation.path} }
		.copy { Copy{operation.source, operation.destination} }
		.move { Move{operation.source, operation.destination} }
	}
}

pub fn not_a_global_skill_path(path &string) string {
	return '${*path} is not inside a global skill'
}

pub fn (scope &Scope) locate_skill_descendant(path &string, mut fs Fs, may_not_exist bool) ?string {
	resolved := scope.locate_global_skill_path(path, mut fs, may_not_exist)?
	return into_descendant(resolved)
}

pub struct CopyOrMovePaths {
pub:
	source string
	destination string
}

fn outside_path(path &string) !string {
	if !os.is_abs_path(*path) {
		return error('${*path} is not an absolute path')
	}
	return path.clone()
}

pub fn (scope &Scope) locate_copy_or_move(source &string, destination &string, mut fs Fs) !CopyOrMovePaths {
	skill_source := scope.locate_skill_descendant(source, mut fs, false)
	skill_destination := scope.locate_skill_descendant(destination, mut fs, true)
	if skill_source == none && skill_destination == none {
		return error('neither ${*source} nor ${*destination} is inside a global skill')
	}
	resolved_source := skill_source or { outside_path(source)! }
	resolved_destination := skill_destination or { outside_path(destination)! }
	return CopyOrMovePaths{resolved_source, resolved_destination}
}

pub fn (scope &Scope) apply_global_skill_file_operation(mut fs Fs, operation GlobalSkillFileOperation) ! {
	match operation {
		CreateDirectory {
			resolved := scope.locate_global_skill_path(&operation.path, mut fs, true) or {
				return error(not_a_global_skill_path(&operation.path))
			}
			fs.create_dir(&resolved.path)!
		}
		Delete {
			path := scope.locate_skill_descendant(&operation.path, mut fs, false) or {
				return error(not_a_global_skill_path(&operation.path))
			}
			entry := fs.metadata(&path)!
			if !entry.exists { return error('path not found') }
			if entry.is_dir {
				fs.remove_dir(&path, true)!
			} else {
				fs.remove_file(&path)!
			}
		}
		Copy {
			paths := scope.locate_copy_or_move(&operation.source, &operation.destination, mut fs)!
			fs.copy_recursive(&paths.source, &paths.destination)!
		}
		Move {
			paths := scope.locate_copy_or_move(&operation.source, &operation.destination, mut fs)!
			fs.rename(&paths.source, &paths.destination, true)!
		}
	}
}
