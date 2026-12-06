// SPDX-License-Identifier: GPL-3.0-or-later
module createdirectorytool

// Complete production comment archive.
/// Creates a new directory at the specified path, and all necessary parent directories. Returns confirmation that the directory was created.
///
/// Use this whenever you need to create new directories. Paths inside the project are created directly.
///
/// The path of the new directory.
///
/// <example>
/// If the project has the following structure:
///
/// - directory1/
/// - directory2/
///
/// You can create a new directory by providing a path of "directory1/new_directory"
/// </example>
///
/// <example>
/// To create a global agent skill directory, you may provide a path under `~/.agents/skills`, such as `~/.agents/skills/my-skill`.
/// </example>
// Resolve where this directory lives. The global agent-skills dir is a
// special case allowed outside the project; anything else outside the
// project is handled as a narrow sandbox write grant below.
// A path outside the project (and not the global skills dir) can only
// be created as a narrow sandbox write grant: create the directory and
// grant sandboxed terminal commands write access to exactly it. The
// sandbox approval prompt — which shows the real, canonicalized target
// — fully replaces the normal permission and symlink-escape prompts
// here.
// Symlink escape authorization replaces (rather than supplements)
// the normal tool-permission prompt. The symlink prompt already
// requires explicit user approval with the canonical target shown,
// which is strictly more security-relevant than a generic confirm.
/// Create a directory that lives **outside** the project by granting sandboxed
/// terminal commands write access to exactly it.
///
/// The directory is created (Linux and Windows: eagerly; macOS: after
/// approval) and the user is shown the real, canonicalized target in the sandbox
/// approval prompt — which is what defends against a concurrent symlink swap: the
/// grant is always against the inode/path the user actually saw. On denial, only
/// the directories we created are removed.
// Narrowing a grant to a brand-new directory only makes sense when the
// project's terminal commands are sandboxed, and only on platforms that can
// grant a not-yet-existing directory. Otherwise keep the historical
// "outside the project" rejection.
// The directory was just created and its inode pinned, so persist the
// resolved canonical alongside the raw request: enforcement rebuilds the
// grant from the vetted canonical via a verifying reopen.
// Roll back exactly what we created; leave the user no litter.
/// Resolve a model-provided path to an absolute, lexically-normalized path.
/// Relative paths are joined onto the first worktree root.

// Original platform-conditioned schema documentation attributes:
// #[cfg_attr(
//     any(target_os = "linux", target_os = "macos"),
//     doc = "This tool can also create a directory **outside** the project. When agent terminal \
//     commands are sandboxed, doing so grants those commands write access to exactly that new \
//     directory — so, rather than requesting write access to a broad existing parent (e.g. your \
//     home directory) just to create something inside it, create the specific directory here \
//     first and then write into it. The only other supported path outside the project is \
//     `~/.agents/skills` or a descendant, for global agent skills."
// )]
// #[cfg_attr(
//     not(any(target_os = "linux", target_os = "macos")),
//     doc = "The only supported path outside the project is `~/.agents/skills` or a descendant, \
//     for global agent skills."
// )]
// #[cfg_attr(
//         any(target_os = "linux", target_os = "macos"),
//         doc = "Justification for creating a directory **outside** the project, shown to the \
//         user (attributed to you) in the approval prompt that grants sandboxed terminal \
//         commands write access to it. Required only for out-of-project paths; ignored for \
//         paths inside the project or the global skills dir."
//     )]
// #[cfg_attr(
//         not(any(target_os = "linux", target_os = "macos")),
//         doc = "Unused on this platform."
//     )]
