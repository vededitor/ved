// SPDX-License-Identifier: GPL-3.0-or-later
module fakegitrepo

// Preserved pinned Rust logic/documentation comments. Adapted algorithms are
// implemented in the production files named by the source map.

// Rust source line 65
// everything in commit contents is in oids

// Rust source line 74
/// List of remotes, keys are names and values are URLs

// Rust source line 78
/// Revisions that fail any `load_revisions` call that includes them.

// Rust source line 80
/// The revisions passed to each `load_revisions` call.

// Rust source line 253
/// Scans `.git/worktrees/*/gitdir` to find the admin entry directory for a

// Rust source line 254
/// worktree at the given checkout path. Used when the working tree directory

// Rust source line 255
/// has already been deleted and we can't read its `.git` pointer file.

// Rust source line 392
// Like `git cat-file --batch`, which reads one revision per line.

// Rust source line 429
// Real git fails to show an unresolvable revision (e.g. HEAD on an

// Rust source line 430
// unborn branch), so only fall back to treating the input as a sha.

// Rust source line 561
// Load gitignores

// Rust source line 576
// Load working copy files.

// Rust source line 582
// TODO better simulate git status output in the case of submodules and worktrees

// Rust source line 715
// compute snapshot expects these to be sorted by ref_name

// Rust source line 716
// because that's what git itself does

// Rust source line 832
// FakeFs assigns directories a monotonically increasing mtime at

// Rust source line 833
// creation and never updates it afterwards, so a directory's

// Rust source line 834
// mtime doubles as its creation time.

// Rust source line 855
// Check for simulated error and validate branch state before any side effects.

// Rust source line 911
// Create the worktree checkout directory.

// Rust source line 914
// Create .git/worktrees/<name>/ directory with HEAD, commondir, gitdir.

// Rust source line 946
// Create .git file in the worktree checkout.

// Rust source line 953
// Update git state for newly created branches.

// Rust source line 993
// Try to read the worktree's .git file to find its entry

// Rust source line 994
// directory. If the working tree is already gone (e.g. the

// Rust source line 995
// caller deleted it before asking git to clean up), fall back

// Rust source line 996
// to scanning `.git/worktrees/*/gitdir` for a matching path,

// Rust source line 997
// mirroring real git's behavior with `--force`.

// Rust source line 1011
// Remove the worktree checkout directory if it still exists.

// Rust source line 1021
// Remove the .git/worktrees/<name>/ directory.

// Rust source line 1031
// Emit a git event on the main .git directory so the scanner

// Rust source line 1032
// notices the change.

// Rust source line 1050
// Read the worktree's .git file to find its entry directory.

// Rust source line 1062
// Move the worktree checkout directory.

// Rust source line 1074
// Update the gitdir file in .git/worktrees/<name>/ to point to the

// Rust source line 1075
// new location.

// Rust source line 1083
// Update the .git file in the moved worktree checkout.

// Rust source line 1090
// Emit a git event on the main .git directory so the scanner

// Rust source line 1091
// notices the change.

// Rust source line 1532
// The fake filesystem doesn't model a separate index, so only the

// Rust source line 1533
// unstaged (full working directory) snapshot is restored.
