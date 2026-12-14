// SPDX-License-Identifier: GPL-3.0-or-later
// Exact source comments from the rank-26 inventory.
// Adapted comments also accompany the executable V logic.
module worktree

// worktree.rs:L86:C001
// /// How often the background scanner verifies that the worktree root still

// worktree.rs:L87:C002
// /// exists at its recorded path. Native watchers report the root itself being

// worktree.rs:L88:C003
// /// renamed or deleted, but not a rename of one of its ancestors, which leaves

// worktree.rs:L89:C004
// /// the watcher silently attached to a path that no longer exists.

// worktree.rs:L92:C005
// /// A set of local or remote files that are being opened as part of a project.

// worktree.rs:L93:C006
// /// Responsible for tracking related FS (for local)/collab (for remote) events and corresponding updates.

// worktree.rs:L94:C007
// /// Stores git repositories data and the diagnostics for the file(s).

// worktree.rs:L95:C008
// ///

// worktree.rs:L96:C009
// /// Has an absolute path, and may be set to be visible in Zed UI or not.

// worktree.rs:L97:C010
// /// May correspond to a directory or a single file.

// worktree.rs:L98:C011
// /// Possible examples:

// worktree.rs:L99:C012
// /// * a drag and dropped file — may be added as an invisible, "ephemeral" entry to the current worktree

// worktree.rs:L100:C013
// /// * a directory opened in Zed — may be added as a visible entry to the current worktree

// worktree.rs:L101:C014
// ///

// worktree.rs:L102:C015
// /// Uses [`Entry`] to track the state of each file/directory, can look up absolute paths for entries.

// worktree.rs:L108:C016
// /// An entry, created in the worktree.

// worktree.rs:L111:C017
// /// Got created and indexed by the worktree, receiving a corresponding entry.

// worktree.rs:L113:C018
// /// Got created, but not indexed due to falling under exclusion filters.

// worktree.rs:L187:C019
// /// The absolute path of the worktree root.

// worktree.rs:L199:C020
// /// A number that increases every time the worktree begins scanning

// worktree.rs:L200:C021
// /// a set of paths from the filesystem. This scanning could be caused

// worktree.rs:L201:C022
// /// by some operation performed on the worktree, such as reading or

// worktree.rs:L202:C023
// /// writing a file, or by an event reported by the filesystem.

// worktree.rs:L205:C024
// /// The latest scan id that has completed, and whose preceding scans

// worktree.rs:L206:C025
// /// have all completed. The current `scan_id` could be more than one

// worktree.rs:L207:C026
// /// greater than the `completed_scan_id` if operations are performed

// worktree.rs:L208:C027
// /// on the worktree while it is processing a file-system event.

// worktree.rs:L212:C028
// /// This path corresponds to the 'content path' of a repository in relation

// worktree.rs:L213:C029
// /// to Zed's project root.

// worktree.rs:L214:C030
// /// In the majority of the cases, this is the folder that contains the .git folder.

// worktree.rs:L215:C031
// /// But if a sub-folder of a git repository is opened, this corresponds to the

// worktree.rs:L216:C032
// /// project root and the .git folder is located in a parent directory.

// worktree.rs:L236:C033
// /// Returns true if the given path is a child of the work directory.

// worktree.rs:L237:C034
// ///

// worktree.rs:L238:C035
// /// Note that the path may not be a member of this repository, if there

// worktree.rs:L239:C036
// /// is a repository in a directory between these two paths

// worktree.rs:L240:C037
// /// external .git folder in a parent folder of the project root.

// worktree.rs:L262:C038
// /// Exclude files for all git repositories in the worktree, indexed by their absolute path.

// worktree.rs:L263:C039
// /// The boolean indicates whether the gitignore needs to be updated.

// worktree.rs:L265:C040
// /// All of the gitignore files in the worktree, indexed by their absolute path.

// worktree.rs:L266:C041
// /// The boolean indicates whether the gitignore needs to be updated.

// worktree.rs:L268:C042
// /// All of the git repositories in the worktree, indexed by the project entry

// worktree.rs:L269:C043
// /// id of their parent directory.

// worktree.rs:L271:C044
// /// The file handle of the worktree root

// worktree.rs:L272:C045
// /// (so we can find it after it's been moved)

// worktree.rs:L274:C046
// /// Maps canonical absolute paths of externally watched symlinked directories

// worktree.rs:L275:C047
// /// to their relative paths within the worktree, used to translate FSEvents

// worktree.rs:L276:C048
// /// canonical-path events back to worktree-relative paths.

// worktree.rs:L293:C049
// /// The entries that were removed from the snapshot as part of the current

// worktree.rs:L294:C050
// /// update. Their entry ids may be re-used if the same inode is discovered

// worktree.rs:L295:C051
// /// at a new path, or if the given path is re-created after being deleted.

// worktree.rs:L296:C052
// ///

// worktree.rs:L297:C053
// /// Symlink aliases inside the worktree share their inode (and usually mtime)

// worktree.rs:L298:C054
// /// with the symlink target, so an inode may correspond to several entries.

// worktree.rs:L299:C055
// /// The path index allows an exact match to take precedence over the

// worktree.rs:L300:C056
// /// inode-based rename heuristics in that case.

// worktree.rs:L398:C057
// /// Absolute path to the original .git entry that caused us to create this repository.

// worktree.rs:L399:C058
// ///

// worktree.rs:L400:C059
// /// This is normally a directory, but may be a "gitfile" that points to a directory elsewhere

// worktree.rs:L401:C060
// /// (whose path we then store in `repository_dir_abs_path`).

// worktree.rs:L403:C061
// /// Absolute path to the "commondir" for this repository.

// worktree.rs:L404:C062
// ///

// worktree.rs:L405:C063
// /// This is always a directory. For a normal repository, this is the same as

// worktree.rs:L406:C064
// /// `dot_git_abs_path`. For a linked worktree, this is the main repo's `.git`

// worktree.rs:L407:C065
// /// directory (resolved from the worktree's `commondir` file). For a submodule,

// worktree.rs:L408:C066
// /// this equals `repository_dir_abs_path` (submodules don't have a `commondir`

// worktree.rs:L409:C067
// /// file).

// worktree.rs:L411:C068
// /// Absolute path to the directory holding the repository's state.

// worktree.rs:L412:C069
// ///

// worktree.rs:L413:C070
// /// For a normal repository, this is a directory and coincides with `dot_git_abs_path` and

// worktree.rs:L414:C071
// /// `common_dir_abs_path`. For a submodule or worktree, this is some subdirectory of the

// worktree.rs:L415:C072
// /// commondir like `/project/.git/modules/foo`.

// worktree.rs:L489:C073
// /// The worktree root itself has been deleted (for single-file worktrees)

// worktree.rs:L680:C074
// // Apply updates to a separate snapshot in a background task, then

// worktree.rs:L681:C075
// // send them to a foreground task which updates the model.

// worktree.rs:L697:C076
// // On the foreground task, update to the latest snapshot and notify

// worktree.rs:L698:C077
// // any update observer of all updates that led to that snapshot.

// worktree.rs:L704:C078
// // The watch channel delivers an initial signal before

// worktree.rs:L705:C079
// // any real updates arrive. Skip these spurious wakeups.

// worktree.rs:L721:C080
// // Replace the snapshot, keeping the previous one around so we can

// worktree.rs:L722:C081
// // resolve the paths of removed entries (the new snapshot no longer

// worktree.rs:L723:C082
// // contains them, and the wire format only carries their ids).

// worktree.rs:L737:C083
// // Remote updates don't distinguish creation from

// worktree.rs:L738:C084
// // modification, so report `AddedOrUpdated`.

// worktree.rs:L1215:C085
// // While the `use_trash` field is deprecated but not removed, we

// worktree.rs:L1216:C086
// // still need to support either trashing or deleting the file.

// worktree.rs:L1217:C087
// // Otherwise, if an older client sends the `DeleteProjectEntry {

// worktree.rs:L1218:C088
// // use_trash: true }` rather than the newer `TrashProjectEntry`, and

// worktree.rs:L1219:C089
// // the flag was ignored, we'd permanently delete a file that was

// worktree.rs:L1220:C090
// // actually meant to be trashed.

// worktree.rs:L1295:C091
// /// For visible worktrees, returns the path with the worktree name as the first component.

// worktree.rs:L1296:C092
// /// Otherwise, returns an absolute path.

// worktree.rs:L1358:C093
// // Cleans up old always included entries to ensure they get updated properly. Otherwise,

// worktree.rs:L1359:C094
// // nested always included entries may not get updated and will result in out-of-date info.

// worktree.rs:L1562:C095
// // A change to a repository's git state is signaled by bumping

// worktree.rs:L1563:C096
// // `git_dir_scan_id`, and the diff below detects it via `!=`. If the

// worktree.rs:L1564:C097
// // value ever regresses (e.g. a rescan re-inserting the repository

// worktree.rs:L1565:C098
// // with a fresh scan id of 0), a bump from the same cycle is wiped

// worktree.rs:L1566:C099
// // out and the corresponding git update is silently lost.

// worktree.rs:L1742:C100
// // WARN: Temporary workaround for #27283.

// worktree.rs:L1743:C101
// //       We are not efficient with our memory usage per file, and use in excess of 64GB for a 10GB file

// worktree.rs:L1744:C102
// //       Therefore, as a temporary workaround to prevent system freezes, we just bail before opening a file

// worktree.rs:L1745:C103
// //       if it is too large

// worktree.rs:L1746:C104
// //       5GB seems to be more reasonable, peaking at ~16GB, while 6GB jumps up to >24GB which seems like a

// worktree.rs:L1747:C105
// //       reasonable limit

// worktree.rs:L1748:C106
// // 6GB

// worktree.rs:L1797:C107
// /// Find the lowest path in the worktree's datastructures that is an ancestor

// worktree.rs:L1888:C108
// // For UTF-8, use the optimized `fs.save` which writes Rope chunks directly to disk

// worktree.rs:L1889:C109
// // without allocating a contiguous string.

// worktree.rs:L1894:C110
// // For legacy encodings (e.g. Shift-JIS), we fall back to converting the entire Rope

// worktree.rs:L1895:C111
// // to a String/Bytes in memory before writing.

// worktree.rs:L1896:C112
// //

// worktree.rs:L1897:C113
// // Note: This is inefficient for very large files compared to the streaming approach above,

// worktree.rs:L1898:C114
// // but supporting streaming writes for arbitrary encodings would require a significant

// worktree.rs:L1899:C115
// // refactor of the `fs` crate to expose a Writer interface.

// worktree.rs:L2051:C116
// // Do not allow copying the same file to itself.

// worktree.rs:L2193:C117
// // todo(lw): Hot foreground spawn

// worktree.rs:L2332:C118
// // SSH projects use a special project ID of 0, and we need to

// worktree.rs:L2333:C119
// // remap it to the correct one here.

// worktree.rs:L2438:C120
// // The `use_trash` field is being deprecated but it's still required

// worktree.rs:L2439:C121
// // in the message, hence the `#[allow(deprecated)]` attribute.

// worktree.rs:L2586:C122
// // TODO:

// worktree.rs:L2587:C123
// // Consider the following:

// worktree.rs:L2588:C124
// //

// worktree.rs:L2589:C125
// // ```rust

// worktree.rs:L2590:C126
// // let abs_path: Arc<Path> = snapshot.abs_path(); // e.g. "C:\Users\user\Desktop\project"

// worktree.rs:L2591:C127
// // let some_non_trimmed_path = Path::new("\\\\?\\C:\\Users\\user\\Desktop\\project\\main.rs");

// worktree.rs:L2592:C128
// // // The caller perform some actions here:

// worktree.rs:L2593:C129
// // some_non_trimmed_path.strip_prefix(abs_path);  // This fails

// worktree.rs:L2594:C130
// // some_non_trimmed_path.starts_with(abs_path);   // This fails too

// worktree.rs:L2595:C131
// // ```

// worktree.rs:L2596:C132
// //

// worktree.rs:L2597:C133
// // This is definitely a bug, but it's not clear if we should handle it here or not.

// worktree.rs:L2645:C134
// // Sent in separate messages.

// worktree.rs:L2784:C135
// // A `None` from a completed scan is a real repo removal, whereas a `None`

// worktree.rs:L2785:C136
// // mid-scan may just mean the sender hasn't registered the root repo yet.

// worktree.rs:L2925:C137
// /// Returns `None` for a single file worktree, or `Some(self.abs_path())` if

// worktree.rs:L2926:C138
// /// it is a directory.

// worktree.rs:L2950:C139
// /// Whether `path` is gitignored, or lies inside a gitignored directory.

// worktree.rs:L2951:C140
// ///

// worktree.rs:L2952:C141
// /// The contents of ignored directories aren't scanned until explicitly

// worktree.rs:L2953:C142
// /// expanded, so when `path` has no entry this falls back to the ignore

// worktree.rs:L2954:C143
// /// status of its nearest scanned ancestor.

// worktree.rs:L2961:C144
// /// Resolves a path to an executable using the following heuristics:

// worktree.rs:L2962:C145
// ///

// worktree.rs:L2963:C146
// /// 1. If the path starts with `~`, it is expanded to the user's home directory.

// worktree.rs:L2964:C147
// /// 2. If the path is relative and contains more than one component,

// worktree.rs:L2965:C148
// ///    it is joined to the worktree root path.

// worktree.rs:L2966:C149
// /// 3. If the path is relative and exists in the worktree

// worktree.rs:L2967:C150
// ///    (even if falls under an exclusion filter),

// worktree.rs:L2968:C151
// ///    it is joined to the worktree root path.

// worktree.rs:L2969:C152
// /// 4. Otherwise the path is returned unmodified.

// worktree.rs:L2970:C153
// ///

// worktree.rs:L2971:C154
// /// Relative paths that do not exist in the worktree may

// worktree.rs:L2972:C155
// /// still be found using the `PATH` environment variable.

// worktree.rs:L3002:C156
// /// Maps an absolute path inside a scanned external (symlinked) directory,

// worktree.rs:L3003:C157
// /// given by its canonical form, to its path within this worktree.

// worktree.rs:L3015:C158
// // Keys are nested, so the nearest smaller key can be under a sibling

// worktree.rs:L3016:C159
// // directory. No key lies between it and `query`, so no ancestor of

// worktree.rs:L3017:C160
// // `query` below their common ancestor is a key. Retry from there.

// worktree.rs:L3051:C161
// // TODO - optimize, knowing that removed_entries are sorted.

// worktree.rs:L3067:C162
// // Sent in separate messages.

// worktree.rs:L3145:C163
// // Collect the `info/exclude` rules of every containing repository, not just

// worktree.rs:L3146:C164
// // the innermost one: a nested repository's files are still governed by the

// worktree.rs:L3147:C165
// // exclude rules of the outer repository that contains it.

// worktree.rs:L3161:C166
// // Stop at the repository containing the worktree root, but not at

// worktree.rs:L3162:C167
// // ones nested below it, where its rules still apply.

// worktree.rs:L3375:C168
// // An excluded symlink can share this inode without representing a rename

// worktree.rs:L3382:C169
// // If an entry with the same inode was removed from the worktree during this scan,

// worktree.rs:L3383:C170
// // then it *might* represent the same file or directory. But the OS might also have

// worktree.rs:L3384:C171
// // re-used the inode for a completely different file or directory.

// worktree.rs:L3385:C172
// //

// worktree.rs:L3386:C173
// // Conditionally reuse the old entry's id:

// worktree.rs:L3387:C174
// // * if the mtime is the same, the file was probably been renamed.

// worktree.rs:L3388:C175
// // * if the path is the same, the file may just have been updated

// worktree.rs:L3481:C176
// // When the caller preserves repository watches, the removal must not

// worktree.rs:L3482:C177
// // prune git repositories: either the subtree is about to be re-scanned,

// worktree.rs:L3483:C178
// // or its entries are being unloaded by depth deferral while the

// worktree.rs:L3484:C179
// // repositories stay active. Pruning here would transiently drop and

// worktree.rs:L3485:C180
// // then re-create them with fresh `RepositoryId`s.

// worktree.rs:L3585:C181
// // Only prune git repositories when the entries are being genuinely

// worktree.rs:L3586:C182
// // removed. During a recursive refresh (e.g. a watcher-forced rescan),

// worktree.rs:L3587:C183
// // the subtree is removed and immediately re-scanned; dropping the

// worktree.rs:L3588:C184
// // repositories here would make them flap, causing the GitStore to

// worktree.rs:L3589:C185
// // tear them down and re-create them with fresh `RepositoryId`s. Stale

// worktree.rs:L3590:C186
// // repositories are instead reaped authoritatively (against the actual

// worktree.rs:L3591:C187
// // filesystem) in `update_git_repositories`.

// worktree.rs:L3612:C188
// // Guard against repositories inside the repository metadata

// worktree.rs:L3626:C189
// // `dot_git_path.parent().is_none()` means `.git` directory is the opened worktree itself,

// worktree.rs:L3627:C190
// // no files inside that directory are tracked by git, so no need to build the repo around it

// worktree.rs:L3723:C191
// // A repository can be re-inserted when its `.git` entry is re-discovered, e.g.

// worktree.rs:L3724:C192
// // during a watcher-forced rescan. Carry the existing `git_dir_scan_id` forward

// worktree.rs:L3725:C193
// // in that case: the snapshot diff detects git changes by comparing scan ids, so

// worktree.rs:L3726:C194
// // resetting the id would wipe out a bump made earlier in the same scan cycle,

// worktree.rs:L3727:C195
// // silently dropping the corresponding git update. Deliberately don't bump the

// worktree.rs:L3728:C196
// // id here either: re-insertion is snapshot bookkeeping, not evidence that git

// worktree.rs:L3729:C197
// // state changed. It also happens on non-lossy paths (explicit refreshes,

// worktree.rs:L3730:C198
// // path-prefix scans) where we know nothing in `.git` changed, and a bump would

// worktree.rs:L3731:C199
// // trigger a spurious full reload of the repository's git state. Only

// worktree.rs:L3732:C200
// // `update_git_repositories` claims that git state changed, by stamping the

// worktree.rs:L3733:C201
// // current scan id.

// worktree.rs:L3760:C202
// /// Watches the directories inside a git directory that git writes ref updates to.

// worktree.rs:L3761:C203
// ///

// worktree.rs:L3762:C204
// /// On Linux and FreeBSD the native file watcher is non-recursive, so a watch on the git

// worktree.rs:L3763:C205
// /// directory itself does not report changes to files nested below it, such as the loose

// worktree.rs:L3764:C206
// /// refs that git updates on commit, fetch, and branch operations. Watch the `refs` tree

// worktree.rs:L3765:C207
// /// (its directories are watched individually because branch names may contain slashes)

// worktree.rs:L3766:C208
// /// and, for repositories using the reftable backend, the `reftable` directory. On

// worktree.rs:L3767:C209
// /// platforms with recursive watchers these calls are deduplicated against the existing

// worktree.rs:L3768:C210
// /// recursive registration, making them effectively free.

// worktree.rs:L3811:C211
// /// Watches a directory and all of its descendant directories.

// worktree.rs:L3812:C212
// ///

// worktree.rs:L3813:C213
// /// Each directory is watched before its children are enumerated, so that a child

// worktree.rs:L3814:C214
// /// created concurrently is either seen by the enumeration or reported by the watch.

// worktree.rs:L3846:C215
// // If we're in a bare repository, we are not inside a `.git` folder. In a

// worktree.rs:L3847:C216
// // bare repository, the root folder contains what would normally be in the

// worktree.rs:L3848:C217
// // `.git` folder, so `HEAD` and `config` must be files: source directories

// worktree.rs:L3849:C218
// // can contain entries with those names (`head` matches `HEAD` on

// worktree.rs:L3850:C219
// // case-insensitive filesystems).

// worktree.rs:L3851:C220
// //

// worktree.rs:L3852:C221
// // `HEAD` may be a symlink (`core.preferSymlinkRefs`) that dangles once its

// worktree.rs:L3853:C222
// // ref only lives in `packed-refs`; Git resolves it by name, so a broken

// worktree.rs:L3854:C223
// // link still counts.

// worktree.rs:L3858:C224
// /// Whether the path is a file or a symlink, without resolving the link.

// worktree.rs:L3973:C225
// /// Returns the last component of this handle's absolute path. If this handle refers to the root

// worktree.rs:L3974:C226
// /// of its worktree, then this method will return the name of the worktree itself.

// worktree.rs:L4114:C227
// /// Whether this entry is ignored by Git.

// worktree.rs:L4115:C228
// ///

// worktree.rs:L4116:C229
// /// We only scan ignored entries once the directory is expanded and

// worktree.rs:L4117:C230
// /// exclude them from searches.

// worktree.rs:L4120:C231
// /// Whether this entry is hidden or inside hidden directory.

// worktree.rs:L4121:C232
// ///

// worktree.rs:L4122:C233
// /// We only scan hidden entries once the directory is expanded.

// worktree.rs:L4125:C234
// /// Whether this entry is always included in searches.

// worktree.rs:L4126:C235
// ///

// worktree.rs:L4127:C236
// /// This is used for entries that are always included in searches, even

// worktree.rs:L4128:C237
// /// if they are ignored by git. Overridden by file_scan_exclusions.

// worktree.rs:L4131:C238
// /// Whether this entry's canonical path is outside of the worktree.

// worktree.rs:L4132:C239
// /// This means the entry is only accessible from the worktree root via a

// worktree.rs:L4133:C240
// /// symlink.

// worktree.rs:L4134:C241
// ///

// worktree.rs:L4135:C242
// /// We only scan entries outside of the worktree once the symlinked

// worktree.rs:L4136:C243
// /// directory is expanded.

// worktree.rs:L4139:C244
// /// Whether this entry is considered to be a `.env` file.

// worktree.rs:L4141:C245
// /// The entry's size on disk, in bytes.

// worktree.rs:L4157:C246
// /// A filesystem entry was was created.

// worktree.rs:L4159:C247
// /// A filesystem entry was removed.

// worktree.rs:L4161:C248
// /// A filesystem entry was updated.

// worktree.rs:L4163:C249
// /// A filesystem entry was either updated or added. We don't know

// worktree.rs:L4164:C250
// /// whether or not it already existed, because the path had not

// worktree.rs:L4165:C251
// /// been loaded before the event.

// worktree.rs:L4167:C252
// /// A filesystem entry was found during the initial scan of the worktree.

// worktree.rs:L4173:C253
// /// ID of the repository's working directory.

// worktree.rs:L4174:C254
// ///

// worktree.rs:L4175:C255
// /// For a repo that's above the worktree root, this is the ID of the worktree root, and hence not unique.

// worktree.rs:L4176:C256
// /// It's included here to aid the GitStore in detecting when a repository's working directory is renamed.

// worktree.rs:L4180:C257
// /// For a normal git repository checkout, the absolute path to the .git directory.

// worktree.rs:L4181:C258
// /// For a worktree, the absolute path to the worktree's subdirectory inside the .git directory.

// worktree.rs:L4499:C259
// /// Whether this is a single-file worktree (root is a file, not a directory).

// worktree.rs:L4500:C260
// /// Used to determine if we should give up after repeated canonicalization failures.

// worktree.rs:L4522:C261
// // If the worktree root does not contain a git repository, then find

// worktree.rs:L4523:C262
// // the git repository in an ancestor directory. Find any gitignore files

// worktree.rs:L4524:C263
// // in ancestor directories.

// worktree.rs:L4634:C264
// // Perform an initial scan of the directory.

// worktree.rs:L4686:C265
// // Process any any FS events that occurred while performing the initial scan.

// worktree.rs:L4687:C266
// // For these events, update events cannot be as precise, because we didn't

// worktree.rs:L4688:C267
// // have the previous state loaded yet.

// worktree.rs:L4710:C268
// // With a deferred watch the initial scan ran with `NullWatcher`, so the Delta source inputs were not watched.

// worktree.rs:L4711:C269
// // Watch them now and read them again, as they may have changed in between.

// worktree.rs:L4716:C270
// // Continue processing events until the worktree is dropped.

// worktree.rs:L4725:C271
// // Process any path refresh requests from the worktree. Prioritize

// worktree.rs:L4726:C272
// // these before handling changes reported by the filesystem.

// worktree.rs:L4897:C273
// // If the symlink's real target is outside this worktree, the original path

// worktree.rs:L4898:C274
// // isn't visible to the worktree. Keep only the remapped symlink events.

// worktree.rs:L4925:C275
// /// Called when the worktree root can no longer be canonicalized. Uses the

// worktree.rs:L4926:C276
// /// open handle on the root to find where it moved to, and reports the new

// worktree.rs:L4927:C277
// /// location (or, for single-file worktrees, the deletion) to the worktree.

// worktree.rs:L4962:C278
// // For single-file worktrees, if we can't canonicalize and the file handle

// worktree.rs:L4963:C279
// // fallback also failed, the file is gone - close the worktree

// worktree.rs:L5003:C280
// // Check for events inside .git directories, so that we know which repositories need their git state reloaded.

// worktree.rs:L5004:C281
// //

// worktree.rs:L5005:C282
// // Certain directories may have FS changes, but do not lead to git data changes that Zed cares about.

// worktree.rs:L5006:C283
// // Ignore these, to avoid Zed unnecessarily rescanning git metadata.

// worktree.rs:L5026:C284
// // On Windows, creating or deleting a file directly inside `.git`

// worktree.rs:L5027:C285
// // updates the directory's last-write time, so the watcher reports a

// worktree.rs:L5028:C286
// // bare `.git` Changed event alongside the file's own event. When the

// worktree.rs:L5029:C287
// // file event is filtered out (e.g. git's transient `index.lock`), the

// worktree.rs:L5030:C288
// // bare event carries no information either, so acting on it would

// worktree.rs:L5031:C289
// // turn every ignored lock file into a git rescan. Since a rescan's

// worktree.rs:L5032:C290
// // own `git diff` can take `index.lock`, that feeds back into an

// worktree.rs:L5033:C291
// // infinite loop of rescans. So bare `.git` events are deferred here

// worktree.rs:L5034:C292
// // and only rescanned when nothing in the batch explains them; a

// worktree.rs:L5035:C293
// // standalone bare event (macOS coalescing) still triggers a rescan.

// worktree.rs:L5114:C294
// // New directories can appear under the `refs` tree at any time, e.g. when a

// worktree.rs:L5115:C295
// // remote is added or a branch name contains slashes. On platforms where the

// worktree.rs:L5116:C296
// // native watcher is non-recursive they need their own watches, or subsequent

// worktree.rs:L5117:C297
// // ref updates inside them would go unnoticed. The subtree is walked because

// worktree.rs:L5118:C298
// // nested directories may have been created before this watch took effect.

// worktree.rs:L5133:C299
// // A rescan event means the watcher lost sync and events under the

// worktree.rs:L5134:C300
// // rescanned path were dropped, possibly including events inside `.git`

// worktree.rs:L5135:C301
// // directories. Reload the git state of every repository with a git

// worktree.rs:L5136:C302
// // directory under the rescanned path, since changes there may have

// worktree.rs:L5137:C303
// // gone unseen.

// worktree.rs:L5216:C304
// // TODO: this strips the root case-sensitively, so on a case-insensitive

// worktree.rs:L5217:C305
// // volume an event whose casing differs from the canonical root is

// worktree.rs:L5218:C306
// // dropped. Once `fs` exposes per-volume case-sensitivity (e.g. on the

// worktree.rs:L5219:C307
// // `Fs` trait, with a per-volume cache + `FakeFs` support), fold this

// worktree.rs:L5220:C308
// // comparison on case-insensitive volumes.

// worktree.rs:L5444:C309
// // Process any path refresh requests before moving on to process

// worktree.rs:L5445:C310
// // the scan queue, so that user operations are prioritized.

// worktree.rs:L5453:C311
// // Send periodic progress updates to the worktree. Use an atomic counter

// worktree.rs:L5454:C312
// // to ensure that only one of the workers sends a progress update after

// worktree.rs:L5455:C313
// // the update interval elapses.

// worktree.rs:L5475:C314
// // Recursively load directories from the file system.

// worktree.rs:L5546:C315
// // Watch before reading so a child created after enumeration still

// worktree.rs:L5547:C316
// // produces an event.

// worktree.rs:L5548:C317
// //

// worktree.rs:L5549:C318
// // For external entries, watch the canonical (resolved) path so OS-level

// worktree.rs:L5550:C319
// // FS events on the real filesystem location are observed. The same

// worktree.rs:L5551:C320
// // canonical path is stored in both `external_canonical_to_relative`

// worktree.rs:L5552:C321
// // (for translating canonical-path FS events back to worktree-relative

// worktree.rs:L5553:C322
// // paths) and `watched_dir_abs_paths_by_entry_id` (used by `remove_path`

// worktree.rs:L5554:C323
// // to know which abs path to unwatch), so both cleanup paths agree on

// worktree.rs:L5555:C324
// // the path the watcher was actually registered on.

// worktree.rs:L5572:C325
// // Deletion cleanup needs the canonical path even if enumeration fails.

// worktree.rs:L5607:C326
// // Siblings sorted by name are in `RelPath` order, which leaves little

// worktree.rs:L5608:C327
// // sorting for `populate_dir` to do while it holds the lock.

// worktree.rs:L5610:C328
// // Ensure that .git and .gitignore are processed first.

// worktree.rs:L5621:C329
// // Other workers take ids at the same time, so taking one per child as

// worktree.rs:L5622:C330
// // it's read would interleave this directory's ids with theirs.

// worktree.rs:L5623:C331
// // Contiguous ids let `populate_dir` insert into `entries_by_id` in

// worktree.rs:L5624:C332
// // one place.

// worktree.rs:L5668:C333
// // `job.path` was checked above, so only the child can match.

// worktree.rs:L5711:C334
// // lazily canonicalize the root path in order to determine if

// worktree.rs:L5712:C335
// // symlinks point outside of the worktree.

// worktree.rs:L5747:C336
// // Avoid recursing until crash in the case of a recursive symlink

// worktree.rs:L5789:C337
// // Ids are only reused from removed entries and from children loaded

// worktree.rs:L5790:C338
// // earlier. The initial scan has neither, so it skips the lookups.

// worktree.rs:L5793:C339
// // Identify any subdirectories that should not be scanned.

// worktree.rs:L5830:C340
// /// All list arguments should be sorted before calling this function

// worktree.rs:L5839:C341
// // grab metadata for all requested paths

// worktree.rs:L5848:C342
// // If we're on a case-insensitive filesystem (default on macOS), we want

// worktree.rs:L5849:C343
// // to only ignore metadata for non-symlink files if their absolute-path matches

// worktree.rs:L5850:C344
// // the canonical-path.

// worktree.rs:L5851:C345
// // Because if not, this might be a case-only-renaming (`mv test.txt TEST.TXT`)

// worktree.rs:L5852:C346
// // and we want to ignore the metadata for the old path (`test.txt`) so it's

// worktree.rs:L5853:C347
// // treated as removed.

// worktree.rs:L5881:C348
// // Remove any entries for paths that no longer exist or are being recursively

// worktree.rs:L5882:C349
// // refreshed. Do this before adding any new entries, so that renames can be

// worktree.rs:L5883:C350
// // detected regardless of the order of the paths.

// worktree.rs:L6047:C351
// // Process any path refresh requests before moving on to process

// worktree.rs:L6048:C352
// // the queue of ignore statuses.

// worktree.rs:L6056:C353
// // Recursively process directories whose ignores have changed.

// worktree.rs:L6073:C354
// // First pass: collect updates and drop stale entries without awaiting.

// worktree.rs:L6134:C355
// // Load gitignores asynchronously (outside the lock)

// worktree.rs:L6145:C356
// // Second pass: apply updates.

// worktree.rs:L6249:C357
// // Scan any unloaded directories that became scannable: no longer

// worktree.rs:L6250:C358
// // ignored, or newly inside a repository that exempts them from

// worktree.rs:L6251:C359
// // the scan depth limit.

// worktree.rs:L6362:C360
// // Several repositories can share a git directory: a linked worktree's

// worktree.rs:L6363:C361
// // commondir is the main checkout's `.git`, so a ref update there must

// worktree.rs:L6364:C362
// // refresh every repository that reads from it.

// worktree.rs:L6384:C363
// // A `.git` path outside the worktree root is not

// worktree.rs:L6385:C364
// // ours to register. This happens legitimately when

// worktree.rs:L6386:C365
// // `.git` is a gitfile pointing outside the worktree

// worktree.rs:L6387:C366
// // (linked worktrees and submodules), and also when

// worktree.rs:L6388:C367
// // a rescan of a linked worktree's commondir arrives

// worktree.rs:L6389:C368
// // after the worktree's repository has already been

// worktree.rs:L6390:C369
// // unregistered.

// worktree.rs:L6443:C370
// // Remove any git repositories whose .git entry no longer exists.

// worktree.rs:L6458:C371
// // Only drop a repository when we can positively confirm that its git

// worktree.rs:L6459:C372
// // directory is gone. `metadata` returns `Ok(None)` for a confirmed

// worktree.rs:L6460:C373
// // absence, but `Err(_)` for a transient failure (which can happen

// worktree.rs:L6461:C374
// // under heavy filesystem churn). Treating an error as a deletion

// worktree.rs:L6462:C375
// // makes the repository flap out of and back into the snapshot,

// worktree.rs:L6463:C376
// // causing the GitStore to repeatedly tear it down and re-create it

// worktree.rs:L6464:C377
// // with a fresh `RepositoryId`. So preserve the repository unless the

// worktree.rs:L6465:C378
// // `.git` entry is confirmed absent.

// worktree.rs:L6524:C379
// // If we've ever scanned it, keep scanning

// worktree.rs:L6558:C380
// // Unless $HOME is itself the worktree root, don't consider it as a

// worktree.rs:L6559:C381
// // containing git repository---expensive and likely unwanted.

// worktree.rs:L6569:C382
// // Check whether the directory or file called `.git` exists (in the

// worktree.rs:L6570:C383
// // case of worktrees it's a file.)

// worktree.rs:L6577:C384
// // We canonicalize, since the FS events use the canonicalized path.

// worktree.rs:L6602:C385
// // We associate the external git repo with our root folder and

// worktree.rs:L6603:C386
// // also mark where in the git repo the root folder is located.

// worktree.rs:L6662:C387
// // Identify which paths have changed. Use the known set of changed

// worktree.rs:L6663:C388
// // parent paths to optimize the search.

// worktree.rs:L6700:C389
// // If the worktree was not fully initialized when this event was generated,

// worktree.rs:L6701:C390
// // we can't know whether this entry was added during the scan or whether

// worktree.rs:L6702:C391
// // it was merely updated.

// worktree.rs:L6814:C392
// // When the worktree's FS event stream sometimes delivers "redundant" events for FS changes that

// worktree.rs:L6815:C393
// // occurred before the worktree was constructed. These events can cause the worktree to perform

// worktree.rs:L6816:C394
// // extra directory scans, and emit extra scan-state notifications.

// worktree.rs:L6817:C395
// //

// worktree.rs:L6818:C396
// // This function mutates the worktree's directory and waits for those mutations to be picked up,

// worktree.rs:L6819:C397
// // to ensure that all redundant FS events have already been processed.

// worktree.rs:L6834:C398
// // Subscribe to events BEFORE creating the file to avoid race condition

// worktree.rs:L6835:C399
// // where events fire before subscription is set up

// worktree.rs:L6842:C400
// // Check if condition is already met before waiting for events

// worktree.rs:L6850:C401
// // Use select to avoid blocking indefinitely if events are delayed

// worktree.rs:L6868:C402
// // Check if condition is already met before waiting for events

// worktree.rs:L6876:C403
// // Use select to avoid blocking indefinitely if events are delayed

// worktree.rs:L6896:C404
// // This function is similar to flush_fs_events, except that it waits for events to be flushed in

// worktree.rs:L6897:C405
// // the .git folder of the root repository.

// worktree.rs:L6898:C406
// // The reason for its existence is that a repository's .git folder might live *outside* of the

// worktree.rs:L6899:C407
// // worktree and thus its FS events might go through a different path.

// worktree.rs:L6900:C408
// // In order to flush those, we need to create artificial events in the .git folder and wait

// worktree.rs:L6901:C409
// // for the repository to be reloaded.

// worktree.rs:L6926:C410
// // let repository = tree.repositories.first().unwrap();

// worktree.rs:L6942:C411
// // Subscribe to events BEFORE creating the file to avoid race condition

// worktree.rs:L6943:C412
// // where events fire before subscription is set up

// worktree.rs:L6950:C413
// // Use select to avoid blocking indefinitely if events are delayed

// worktree.rs:L6968:C414
// // Use select to avoid blocking indefinitely if events are delayed

// worktree.rs:L6992:C415
// // On macOS an FS event can rarely be dropped while notify's shared FSEventStream

// worktree.rs:L6993:C416
// // is being swapped out by a concurrent watch/unwatch: events already queued for

// worktree.rs:L6994:C417
// // the old stream's callback are discarded when it is stopped. A dropped sentinel

// worktree.rs:L6995:C418
// // event would park the test forever, so touch the sentinel again to emit a fresh

// worktree.rs:L6996:C419
// // event on the current stream.

// worktree.rs:L7420:C420
// /// Returns true if `git_dir` is a Git submodule's git directory.

// worktree.rs:L7421:C421
// ///

// worktree.rs:L7422:C422
// /// Submodules store their git directory inside the superproject at

// worktree.rs:L7423:C423
// /// `<superproject>/.git/modules/<name>`. Unlike a linked worktree, a submodule

// worktree.rs:L7424:C424
// /// is an independent project whose identity is its own working directory, so its

// worktree.rs:L7425:C425
// /// path must not be resolved to the superproject's `.git/modules/...` directory

// worktree.rs:L7426:C426
// /// (from which the working directory cannot be derived).

// worktree.rs:L7755:C427
// /// Reads and decodes a file straight into a [`Rope`].

// worktree.rs:L7756:C428
// /// The returned rope has already had its line endings normalized, the

// worktree.rs:L7757:C429
// /// [`LineEnding`] detected before normalizing is returned alongside it.

// worktree.rs:L7800:C430
// /// Streams a presumed-UTF-8 file into a [`Rope`], normalizing line endings as it

// worktree.rs:L7801:C431
// /// goes.

// worktree.rs:L7802:C432
// ///

// worktree.rs:L7803:C433
// /// Returns `None` if the file turns out not to be plain UTF-8, in which case the

// worktree.rs:L7804:C434
// /// caller re-reads it and decodes it the slow way. `prefix` is the portion of

// worktree.rs:L7805:C435
// /// the file already consumed from `file` for encoding detection.

// worktree.rs:L7821:C436
// // Fill a whole block before decoding, so that each `Rope::push` gets a

// worktree.rs:L7822:C437
// // slice large enough to build its chunks in parallel.

// worktree.rs:L7834:C438
// // Decode as much of `pending` as forms complete UTF-8.

// worktree.rs:L7837:C439
// // A multi-byte character straddling the block boundary; the rest of

// worktree.rs:L7838:C440
// // it arrives with the next block.

// worktree.rs:L7840:C441
// // Genuinely not UTF-8, or truncated at EOF: fall back.

// worktree.rs:L7844:C442
// // Hold back a trailing carriage return until we know what follows it.

// worktree.rs:L7854:C443
// // ISO-2022-JP and friends are valid UTF-8 but carry escape sequences, so

// worktree.rs:L7855:C444
// // they need the full-file encoding detector rather than this fast path.

// worktree.rs:L7860:C445
// // `LineEnding::detect` only inspects the first 1000 bytes, so the first

// worktree.rs:L7861:C446
// // block gives the same answer the whole file would.

// worktree.rs:L7876:C447
// // At EOF everything should have been consumed. Anything left over is a

// worktree.rs:L7877:C448
// // truncated multi-byte sequence, which means this is not valid UTF-8.

// worktree.rs:L7885:C449
// /// Appends `text` to `rope`, rewriting CRLF and lone CR as LF, matching

// worktree.rs:L7886:C450
// /// [`LineEnding::normalize`]. `scratch` is reused across calls.
