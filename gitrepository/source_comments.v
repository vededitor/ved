// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright Zed Industries, Inc. Original repository.rs comments retained verbatim.
module gitrepository

// repository.rs:L49:C001
// /// Format string used in graph log to get initial data for the git graph

// repository.rs:L50:C002
// /// %H - Full commit hash

// repository.rs:L51:C003
// /// %P - Parent hashes

// repository.rs:L52:C004
// /// %D - Ref names

// repository.rs:L53:C005
// /// %x00 - Null byte separator, used to split up commit data

// repository.rs:L56:C006
// /// Used to get commits that match with a search

// repository.rs:L57:C007
// /// %H - Full commit hash

// repository.rs:L60:C008
// /// Number of commits to load per chunk for the git graph.

// repository.rs:L63:C009
// /// Default value for the `git.worktree_directory` setting.

// repository.rs:L66:C010
// /// Given the git common directory (from `commondir()`), derive the original

// repository.rs:L67:C011
// /// repository's working directory.

// repository.rs:L68:C012
// ///

// repository.rs:L69:C013
// /// For a standard checkout, `common_dir` is `<work_dir>/.git`, so the parent

// repository.rs:L70:C014
// /// is the working directory. For a git worktree, `common_dir` is the **main**

// repository.rs:L71:C015
// /// repo's `.git` directory, so the parent is the original repo's working directory.

// repository.rs:L72:C016
// ///

// repository.rs:L73:C017
// /// Returns `None` if `common_dir` doesn't end with `.git` (e.g. bare repos),

// repository.rs:L74:C018
// /// because there is no working-tree root to resolve to in that case.

// repository.rs:L100:C019
// /// Commit data needed for the git graph visualization.

// repository.rs:L104:C020
// /// Most commits have a single parent, so we use a SmallVec to avoid allocations.

// repository.rs:L273:C021
// // todo(git_worktree) This type should be a Oid

// repository.rs:L279:C022
// /// Describes how a new worktree should choose or create its checked-out HEAD.

// repository.rs:L282:C023
// /// Check out an existing local branch in the new worktree.

// repository.rs:L284:C024
// /// The existing local branch to check out.

// repository.rs:L287:C025
// /// Create a new local branch for the new worktree.

// repository.rs:L289:C026
// /// The new local branch to create and check out.

// repository.rs:L291:C027
// /// The commit or ref to create the branch from. Uses `HEAD` when `None`.

// repository.rs:L294:C028
// /// Check out a commit or ref in detached HEAD state.

// repository.rs:L296:C029
// /// The commit or ref to check out. Uses `HEAD` when `None`.

// repository.rs:L313:C030
// /// Returns the branch name if the worktree is attached to a branch.

// repository.rs:L323:C031
// /// Returns a display name for the worktree, suitable for use in the UI.

// repository.rs:L324:C032
// ///

// repository.rs:L325:C033
// /// If the worktree is attached to a branch, returns the branch name.

// repository.rs:L326:C034
// /// Otherwise, returns the short SHA of the worktree's HEAD commit.

// repository.rs:L389:C035
// // Ignore other lines: detached, locked, prunable, etc.

// repository.rs:L462:C036
// /// Remote ref not present in local repository.

// repository.rs:L464:C037
// /// Remote ref present in local repository (fetched from remote).

// repository.rs:L505:C038
// /// This is a unix timestamp

// repository.rs:L647:C039
// /// Reset the branch pointer, leave index and worktree unchanged (this will make it look like things that were

// repository.rs:L648:C040
// /// committed are now staged).

// repository.rs:L650:C041
// /// Reset the branch pointer and index, leave worktree unchanged (this makes it look as though things that were

// repository.rs:L651:C042
// /// committed are now unstaged).

// repository.rs:L732:C043
// // needed in case of unborn HEAD

// repository.rs:L746:C044
// // Without a terminator git cannot tell a branch named `docs/rewrite` from a

// repository.rs:L747:C045
// // `docs/rewrite` directory in the working tree, and refuses the argument as

// repository.rs:L748:C046
// // ambiguous. `Path` states its own separator before the path it passes.

// repository.rs:L779:C047
// /// Returns the contents of an entry in the repository's index, or None if there is no entry for the given path.

// repository.rs:L780:C048
// ///

// repository.rs:L781:C049
// /// Also returns `None` for symlinks.

// repository.rs:L787:C050
// /// Returns the contents of an entry in the repository's HEAD, or None if HEAD does not exist or has no entry for the given path.

// repository.rs:L788:C051
// ///

// repository.rs:L789:C052
// /// Also returns `None` for symlinks.

// repository.rs:L804:C053
// /// Returns the URL of the remote with the given name.

// repository.rs:L811:C054
// /// Returns the URL of all remotes.

// repository.rs:L814:C055
// /// Resolve a list of refs to SHAs.

// repository.rs:L859:C056
// /// Returns the creation time of a linked worktree's git metadata

// repository.rs:L860:C057
// /// directory (`.git/worktrees/<name>/`), resolved via the worktree's

// repository.rs:L861:C058
// /// `.git` file.

// repository.rs:L862:C059
// ///

// repository.rs:L863:C060
// /// The metadata directory is created by `git worktree add` and removed

// repository.rs:L864:C061
// /// by `git worktree remove`, so its creation time identifies a

// repository.rs:L865:C062
// /// particular incarnation of the worktree: if the worktree is removed

// repository.rs:L866:C063
// /// and recreated at the same path, the creation time changes.

// repository.rs:L867:C064
// ///

// repository.rs:L868:C065
// /// Returns `Ok(None)` when the worktree directory does not exist at

// repository.rs:L869:C066
// /// all, and an error when the directory exists but the time cannot be

// repository.rs:L870:C067
// /// determined (e.g. on filesystems without birthtime support); callers

// repository.rs:L871:C068
// /// should fail safe in the error case.

// repository.rs:L901:C069
// /// Restores `paths` in the working tree.

// repository.rs:L902:C070
// ///

// repository.rs:L903:C071
// /// With `Some(commit)`, both the index and the working tree are reset to the

// repository.rs:L904:C072
// /// commit's version, discarding staged and unstaged changes. With `None`, only

// repository.rs:L905:C073
// /// the working tree is restored from the index, so staged changes are kept.

// repository.rs:L934:C074
// /// Returns the absolute path to the repository. For worktrees, this will be the path to the

// repository.rs:L935:C075
// /// worktree's gitdir within the main repository (typically `.git/worktrees/<name>`).

// repository.rs:L940:C076
// /// Updates the index to match the worktree at the given paths.

// repository.rs:L941:C077
// ///

// repository.rs:L942:C078
// /// If any of the paths have been deleted from the worktree, they will be removed from the index if found there.

// repository.rs:L948:C079
// /// Updates the index to match HEAD at the given paths.

// repository.rs:L949:C080
// ///

// repository.rs:L950:C081
// /// If any of the paths were previously staged but do not exist in HEAD, they will be removed from the index.

// repository.rs:L957:C082
// /// Only used to serve `proto::RunGitHook` requests from older remote clients;

// repository.rs:L958:C083
// /// new code lets `git commit` run hooks itself.

// repository.rs:L959:C084
// ///

// repository.rs:L960:C085
// /// TODO: remove together with `proto::RunGitHook` (see the deprecation note in git.proto).

// repository.rs:L1015:C086
// // This method takes an AsyncApp to ensure it's invoked on the main thread,

// repository.rs:L1016:C087
// // otherwise git-credentials-manager won't work.

// repository.rs:L1027:C088
// // This method takes an AsyncApp to ensure it's invoked on the main thread,

// repository.rs:L1028:C089
// // otherwise git-credentials-manager won't work.

// repository.rs:L1037:C090
// // This method takes an AsyncApp to ensure it's invoked on the main thread,

// repository.rs:L1038:C091
// // otherwise git-credentials-manager won't work.

// repository.rs:L1052:C092
// /// returns a list of remote branches that contain HEAD

// repository.rs:L1055:C093
// /// Run git diff

// repository.rs:L1064:C094
// /// Creates two detached commits capturing the current staged and unstaged

// repository.rs:L1065:C095
// /// state without moving any branch. Returns (staged_sha, unstaged_sha).

// repository.rs:L1068:C096
// /// Restores the working directory and index from archive checkpoint SHAs.

// repository.rs:L1069:C097
// /// Assumes HEAD is already at the correct commit (original_commit_hash).

// repository.rs:L1070:C098
// /// Restores the index to match staged_sha's tree, and the working

// repository.rs:L1071:C099
// /// directory to match unstaged_sha's tree.

// repository.rs:L1085:C100
// /// Runs `git rev-list --parents` to get the commit graph structure.

// repository.rs:L1086:C101
// /// Returns commit SHAs and their parent SHAs for building the graph visualization.

// repository.rs:L1152:C102
// /// `None` only for bare repositories, which do not have a working directory.

// repository.rs:L1404:C103
// // `commit` reaches here as whatever the user typed, so it can name

// repository.rs:L1405:C104
// // a branch that also names a path in the working tree.

// repository.rs:L1500:C105
// // git-show outputs `/`-delimited paths even on Windows.

// repository.rs:L1799:C106
// // In an octopus merge, git cat-file still only outputs the first sha from MERGE_HEAD.

// repository.rs:L1824:C107
// // `git` blocks once an unread stderr pipe fills, for example with one ambiguity

// repository.rs:L1825:C108
// // warning per `HEAD` lookup when `refs/tags/HEAD` exists.

// repository.rs:L1999:C109
// // Files the diff reports as deleted but that exist on disk

// repository.rs:L2000:C110
// // (deleted from the index or from a commit, then recreated).

// repository.rs:L2001:C111
// // `git diff` compares them against the index, so compare their

// repository.rs:L2002:C112
// // disk contents against the merge base ourselves.

// repository.rs:L2125:C113
// // Use `%gs` (reflog subject), not `%s` (commit subject). See

// repository.rs:L2126:C114
// // https://github.com/zed-industries/zed/issues/55234 for further

// repository.rs:L2127:C115
// // context.

// repository.rs:L2128:C116
// //

// repository.rs:L2129:C117
// // A stash is a regular commit object whose tree records the working

// repository.rs:L2130:C118
// // directory state. The list of stashes is not an array — it's the

// repository.rs:L2131:C119
// // reflog of `refs/stash`, where each reflog entry points at a stash

// repository.rs:L2132:C120
// // commit. From git-stash(1):

// repository.rs:L2133:C121
// //

// repository.rs:L2134:C122
// //     "The latest stash you created is stored in `refs/stash`; older

// repository.rs:L2135:C123
// //      stashes are found in the reflog of this reference and can be

// repository.rs:L2136:C124
// //      named using the usual reflog syntax."

// repository.rs:L2137:C125
// //     -- https://git-scm.com/docs/git-stash (DESCRIPTION)

// repository.rs:L2138:C126
// //

// repository.rs:L2139:C127
// // `git stash store` is documented as: "Store a given stash created via

// repository.rs:L2140:C128
// // `git stash create` ... in the stash ref, updating the stash reflog."

// repository.rs:L2141:C129
// // Crucially, it does not rewrite the underlying commit object — it

// repository.rs:L2142:C130
// // only adds a reflog entry pointing at the existing commit.

// repository.rs:L2143:C131
// //

// repository.rs:L2144:C132
// // From git's pretty-format docs:

// repository.rs:L2145:C133
// //

// repository.rs:L2146:C134
// //     %s    subject

// repository.rs:L2147:C135
// //     %gs   reflog subject

// repository.rs:L2148:C136
// //

// repository.rs:L2149:C137
// //     -- https://git-scm.com/docs/pretty-formats

// repository.rs:L2150:C138
// //

// repository.rs:L2151:C139
// // So `%s` would return the ORIGINAL message forever, regardless of how

// repository.rs:L2152:C140
// // many times the stash gets renamed externally — no amount of cache

// repository.rs:L2153:C141
// // invalidation or fs-watching can fix that, because the data we asked

// repository.rs:L2154:C142
// // git for genuinely never changes. `%gs` reads the reflog message that

// repository.rs:L2155:C143
// // `store -m` actually updates, and matches what `git stash list` shows

// repository.rs:L2156:C144
// // by default.

// repository.rs:L2214:C145
// // git symbolic-ref returns a non-0 exit code if HEAD points

// repository.rs:L2215:C146
// // to something other than a branch

// repository.rs:L2253:C147
// // When the common directory is not `<checkout>/.git`, `git worktree list` prints the Git directory itself as the main worktree.

// repository.rs:L2709:C148
// // `--staged` cannot be expressed as a pathspec: a partially staged

// repository.rs:L2710:C149
// // file would otherwise have its unstaged hunks stashed too.

// repository.rs:L2811:C150
// // Note: Do not spawn this command on the background thread, it might pop open the credential helper

// repository.rs:L2812:C151
// // which we want to block on.

// repository.rs:L2886:C152
// // Note: Do not spawn this command on the background thread, it might pop open the credential helper

// repository.rs:L2887:C153
// // which we want to block on.

// repository.rs:L2928:C154
// // Note: Do not spawn this command on the background thread, it might pop open the credential helper

// repository.rs:L2929:C155
// // which we want to block on.

// repository.rs:L2968:C156
// // Note: Do not spawn this command on the background thread, it might pop open the credential helper

// repository.rs:L2969:C157
// // which we want to block on.

// repository.rs:L3085:C158
// // This command outputs a list of remote tracking refs, e.g.:

// repository.rs:L3086:C159
// // refs/remotes/origin/HEAD

// repository.rs:L3087:C160
// // refs/remotes/origin/main

// repository.rs:L3122:C161
// // Capture the staged state: write-tree reads the current index

// repository.rs:L3139:C162
// // Capture the full state (staged + unstaged + untracked) using

// repository.rs:L3140:C163
// // a temporary index so we don't disturb the real one.

// repository.rs:L3174:C164
// // First, set the index AND working tree to match the unstaged

// repository.rs:L3175:C165
// // tree. --reset -u computes a tree-level diff between the

// repository.rs:L3176:C166
// // current index and unstaged_sha's tree and applies additions,

// repository.rs:L3177:C167
// // modifications, and deletions to the working directory.

// repository.rs:L3182:C168
// // Then replace just the index with the staged tree. Without -u

// repository.rs:L3183:C169
// // this doesn't touch the working directory, so the result is:

// repository.rs:L3184:C170
// // working tree = unstaged state, index = staged state.

// repository.rs:L3251:C171
// // Note: Do not spawn these commands on the background thread, as this causes some git hooks to hang.

// repository.rs:L3645:C172
// // Format: "SHA\x00PARENT1 PARENT2...\x00REF1, REF2, ..."

// repository.rs:L3762:C173
// // Copy the default index file so that Git doesn't have to rebuild the

// repository.rs:L3763:C174
// // whole index from scratch. This might fail if this is an empty repository.

// repository.rs:L3794:C175
// /// Returns the result of the command without trimming the trailing newline.

// repository.rs:L3830:C176
// // Disabled to stop malicious actors from running arbitrary commands via fsmonitor hooks

// repository.rs:L3832:C177
// // Prepended signature lines would corrupt our --format parsers.

// repository.rs:L3835:C178
// // Internal commands must be non-interactive so background tasks never block on user input.

// repository.rs:L3848:C179
// // If the `diff` command is being used, we'll want to add the

// repository.rs:L3849:C180
// // `--no-ext-diff` flag when working on an untrusted repository,

// repository.rs:L3850:C181
// // preventing any external diff programs from being invoked. It goes

// repository.rs:L3851:C182
// // directly after the subcommand: callers end their revisions with `--`,

// repository.rs:L3852:C183
// // and anything after that separator is read as a pathspec rather than as

// repository.rs:L3853:C184
// // an option.

// repository.rs:L3871:C185
// /// Git, credential helpers, and SSH have separate prompting mechanisms, so

// repository.rs:L3872:C186
// /// omitting an askpass delegate must configure more than Zed's prompt path.

// repository.rs:L3885:C187
// // Narrower than clearing `credential.helper`, which would also disable

// repository.rs:L3886:C188
// // helpers that answer from a keychain without prompting — exactly what

// repository.rs:L3887:C189
// // makes an unattended fetch useful. Only prompting is forbidden, and

// repository.rs:L3888:C190
// // this covers git's own prompt as well as helpers that honor it.

// repository.rs:L3890:C191
// // Auto-maintenance can repack the entire repository, far outweighing

// repository.rs:L3891:C192
// // the fetch that triggered it. A background caller should not start

// repository.rs:L3892:C193
// // that work on the user's behalf.

// repository.rs:L3904:C194
// // These are set after the project environment has been applied

// repository.rs:L3905:C195
// // above, so that environment cannot override them.

// repository.rs:L3907:C196
// // `credential.interactive` says nothing about ssh, which prompts

// repository.rs:L3908:C197
// // for key passphrases and host key confirmation on its own. Batch

// repository.rs:L3909:C198
// // mode is composed onto the ssh command git would use anyway

// repository.rs:L3910:C199
// // rather than replacing it, so a custom `core.sshCommand` keeps

// repository.rs:L3911:C200
// // working.

// repository.rs:L3915:C201
// // Neither of these should be able to route back to a prompt via a

// repository.rs:L3916:C202
// // value inherited from the environment Zed was launched with.

// repository.rs:L3924:C203
// /// The ssh command git should use for background work, if one can be

// repository.rs:L3925:C204
// /// composed. See [`compose_batch_mode_ssh_command`].

// repository.rs:L3927:C205
// // Same precedence the spawned command ends up with: the project

// repository.rs:L3928:C206
// // environment is applied over `self.envs`, and both over the environment

// repository.rs:L3929:C207
// // Zed itself was launched with, which the child inherits.

// repository.rs:L3940:C208
// // Absent from config, git exits non-zero rather than printing nothing.

// repository.rs:L3943:C209
// // Pinned by `build_command`. Reading the repository's own value back

// repository.rs:L3944:C210
// // here would hand it to git through an environment variable that

// repository.rs:L3945:C211
// // outranks the pin.

// repository.rs:L3989:C212
// /// Composes batch mode onto the ssh command git would otherwise pick, or returns

// repository.rs:L3990:C213
// /// `None` when the only thing configured is the deprecated `GIT_SSH`.

// repository.rs:L3991:C214
// ///

// repository.rs:L3992:C215
// /// git resolves its ssh command as `GIT_SSH_COMMAND`, then `core.sshCommand`,

// repository.rs:L3993:C216
// /// then `GIT_SSH`, then plain `ssh`. Setting `GIT_SSH_COMMAND` therefore silently

// repository.rs:L3994:C217
// /// replaces a `GIT_SSH` program (e.g. plink on Windows), and since `GIT_SSH` names

// repository.rs:L3995:C218
// /// a bare program rather than a shell command there is nothing to compose onto.

// repository.rs:L3996:C219
// /// Those setups are left alone and keep whatever prompting behavior they have.

// repository.rs:L4039:C220
// // Git can legitimately run long without prompting (e.g. large fetches,

// repository.rs:L4040:C221
// // hooks), so completion is determined by the process itself.

// repository.rs:L4047:C222
// // Unreachable since no timeout is passed to run()
