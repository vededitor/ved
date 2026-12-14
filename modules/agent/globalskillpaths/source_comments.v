module globalskillpaths

//! Decides which paths count as part of the global skills directory
//! (`~/.agents/skills`), and performs file operations on them. This runs on
//! the machine the skills are on: locally, or on the remote server for a
//! remote project.
/// Walks up ancestors of `path` to find the deepest one that exists on disk and
/// can be canonicalized, then reattaches the remaining suffix components.
///
/// This is needed for paths where the leaf (or intermediate directories) don't
/// exist yet but an ancestor may be a symlink. For example, when creating
/// `.zed/settings.json` where `.zed` is a symlink to an external directory.
///
/// Note: intermediate directories *can* be symlinks (not just leaf entries),
/// so we must walk the full ancestor chain. For example:
///   `ln -s /external/config /project/.zed`
/// makes `.zed` an intermediate symlink directory.
/// Returns the canonicalized global agent skills directory
/// (`~/.agents/skills`).
///
/// Recomputed on every call rather than cached: the underlying
/// `canonicalize_with_ancestors` is a few `stat` syscalls (which the OS
/// page cache already handles), and a process-wide cache would either go
/// stale if the user moved `~/.agents/skills`, or pollute across tests
/// using different `FakeFs` instances.
/// If `path` names `~/.agents/skills` or one of its descendants, return the
/// canonicalized absolute path. Returns `None` for any path that resolves
/// outside the global skills tree, for relative paths that don't start with
/// `~`, or if the skills directory itself can't be canonicalized (fail closed
/// — better to refuse access than to compare against a non-canonical path).
///
/// This is the gate that lets `read_file` / `list_directory` reach into the
/// global skills directory — which lives outside any worktree — without
/// also opening up arbitrary external paths.
// Canonicalize both sides so symlinks can't sneak the path out of the
// skills tree (and so different but equivalent path representations
// match). The lexical check above intentionally runs first, so a
// symlinked `~/.agents/skills` root can't broaden the allowlist to every
// path under the symlink target. A linked immediate skill directory is
// allowed separately, but only for paths that stay under that skill target.
/// If `path` names `~/.agents/skills` or one of its descendants, return a
/// canonical absolute path for it. Unlike [`resolve_global_skill_path`], the
/// target path may or may not exist on disk yet — the caller decides whether
/// to read, write, or create it. Returns `None` for any other path, including
/// siblings of the global skills tree or paths that would escape it with `..`
/// or symlinks.
/// A path [`locate_global_skill_path`] found to be part of the global skills
/// directory.
/// The canonical absolute path.
/// Whether this is `~/.agents/skills` itself, which destructive tools
/// refuse to act on.
/// Whether the path is in a skill directory that links elsewhere, so on
/// disk it's outside `~/.agents/skills`. Tools read these, but don't
/// copy, move, or delete them.
/// The path, if it's strictly inside `~/.agents/skills` on disk.
/// Resolves `path` with [`resolve_creatable_global_skill_path`] if it
/// `may_not_exist`, or with [`resolve_global_skill_path`] otherwise.
/// A change an agent tool makes to files in the global skills directory.
///
/// A path here is one the agent named. It is resolved again where the
/// operation is applied, so nothing outside the skills directory is created
/// or deleted. A copy or move can have its other end outside the skills
/// directory (in the project, say), and that end must be an absolute path.
/// Like [`locate_global_skill_path`], but only for a path strictly inside
/// `~/.agents/skills` on disk.
