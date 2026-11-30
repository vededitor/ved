// SPDX-License-Identifier: GPL-3.0-or-later
// Exact pinned source comments, including comments in explicitly excluded test-support code.
module zedfs

// fs.rs:L121:C0001
// /// Removes a directory from the filesystem.

// fs.rs:L122:C0002
// /// There is no expectation that the directory will be preserved in the

// fs.rs:L123:C0003
// /// system trash.

// fs.rs:L126:C0004
// /// Moves a file or directory to the system trash.

// fs.rs:L127:C0005
// /// Returns a [`TrashedEntry`] that can be used to keep track of the

// fs.rs:L128:C0006
// /// location of the trashed item in the system's trash.

// fs.rs:L131:C0007
// /// Removes a file from the filesystem.

// fs.rs:L132:C0008
// /// There is no expectation that the file will be preserved in the system

// fs.rs:L133:C0009
// /// trash.

// fs.rs:L136:C0010
// /// Takes an advisory lock on the file at `path`, creating the file if it doesn't

// fs.rs:L137:C0011
// /// exist, and waits for conflicting locks to be released first.

// fs.rs:L138:C0012
// ///

// fs.rs:L139:C0013
// /// The lock is honored by every process that locks the same file, and is released

// fs.rs:L140:C0014
// /// when the returned [`FileLock`] is dropped or this process exits. Dropping the

// fs.rs:L141:C0015
// /// returned future stops waiting for the lock.

// fs.rs:L142:C0016
// ///

// fs.rs:L143:C0017
// /// The lock is on the file that is at `path` when this is called, even if that file

// fs.rs:L144:C0018
// /// is removed or replaced while waiting.

// fs.rs:L147:C0019
// /// Like [`Fs::lock_file`], but returns `None` instead of waiting when a conflicting

// fs.rs:L148:C0020
// /// lock is held.

// fs.rs:L164:C0021
// /// Whether `path` is a symlink, without following it or needing read access to it.

// fs.rs:L165:C0022
// /// On Windows, junctions and other name surrogate reparse points (e.g. mount points) count too.

// fs.rs:L166:C0023
// /// Errors when `path` does not exist.

// fs.rs:L174:C0024
// /// Creates the native file watcher now rather than on the first `watch`, so a

// fs.rs:L175:C0025
// /// failure to start it (e.g. inotify instance limits) can be reported at startup.

// fs.rs:L180:C0026
// /// Records raw local watcher notifications until the returned recording is dropped.

// fs.rs:L185:C0027
// /// Whether `path` exists, without following a final symlink. Synchronous

// fs.rs:L186:C0028
// /// because watches are registered synchronously by the worktree scanner.

// fs.rs:L188:C0029
// /// Whether the volume holding `path` compares file names case-sensitively.

// fs.rs:L190:C0030
// /// Whether `path` sits on a filesystem where native file watching does not

// fs.rs:L191:C0031
// /// deliver events (network mounts, some FUSE and WSL mounts), so it must be polled.

// fs.rs:L222:C0032
// /// Returns the original absolute path of the item identified by `trash_id`.

// fs.rs:L225:C0033
// /// Restores the item identified by `trash_id`, moving it from the system's

// fs.rs:L226:C0034
// /// trash back to its original path.

// fs.rs:L235:C0035
// // We use our own type rather than `trash::TrashItem` directly to avoid carrying

// fs.rs:L236:C0036
// // over fields we don't need (e.g. `time_deleted`) and to insulate callers and

// fs.rs:L237:C0037
// // tests from changes to that crate's API surface.

// fs.rs:L238:C0038
// /// Represents a file or directory that has been moved to the system trash,

// fs.rs:L239:C0039
// /// retaining enough information to restore it to its original location.

// fs.rs:L242:C0040
// /// Platform-specific identifier for the file/directory in the trash.

// fs.rs:L243:C0041
// ///

// fs.rs:L244:C0042
// /// * Freedesktop – Path to the `.trashinfo` file.

// fs.rs:L245:C0043
// /// * macOS & Windows – Full path to the file/directory in the system's

// fs.rs:L246:C0044
// /// trash.

// fs.rs:L248:C0045
// /// Name of the file/directory at the time of trashing, including extension.

// fs.rs:L250:C0046
// /// Absolute path to the parent directory at the time of trashing.

// fs.rs:L270:C0047
// // `TrashedEntry` doesn't preserve `time_deleted` as we don't

// fs.rs:L271:C0048
// // currently need it for restore, so we default it to 0 here.

// fs.rs:L283:C0049
// // This should never occur, the only way to get a TrashId is to undo

// fs.rs:L284:C0050
// // consumes the Change::Trashed. We worry about remoting duplicate messages

// fs.rs:L285:C0051
// // we do not want to crash the app then which is why this error is there.

// fs.rs:L309:C0052
// /// Returns the global [`Fs`].

// fs.rs:L314:C0053
// /// Sets the global [`Fs`].

// fs.rs:L336:C0054
// /// Whether to create parent directories if they do not exist.

// fs.rs:L346:C0055
// /// Whether a lock taken with [`Fs::lock_file`] can be held at the same time as others.

// fs.rs:L349:C0056
// /// Can be held together with other shared locks on the same file.

// fs.rs:L351:C0057
// /// Can't be held together with any other lock on the same file.

// fs.rs:L355:C0058
// /// An advisory lock on a file, taken with [`Fs::lock_file`] or [`Fs::try_lock_file`]

// fs.rs:L356:C0059
// /// and released when dropped.

// fs.rs:L387:C0060
// /// Filesystem modification time. The purpose of this newtype is to discourage use of operations

// fs.rs:L388:C0061
// /// that do not make sense for mtimes. In particular, it is not always valid to compare mtimes using

// fs.rs:L389:C0062
// /// `<` or `>`, as there are many things that can cause the mtime of a file to be earlier than it

// fs.rs:L390:C0063
// /// was. See ["mtime comparison considered harmful" - apenwarr](https://apenwarr.ca/log/20181113).

// fs.rs:L391:C0064
// ///

// fs.rs:L392:C0065
// /// Do not derive Ord, PartialOrd, or arithmetic operation traits.

// fs.rs:L460:C0066
// /// Conversion intended for persistence and testing.

// fs.rs:L465:C0067
// /// Conversion intended for persistence.

// fs.rs:L473:C0068
// /// Returns the value wrapped by this `MTime`, for presentation to the user. The name including

// fs.rs:L474:C0069
// /// "_for_user" is to discourage misuse - this method should not be used when making decisions

// fs.rs:L475:C0070
// /// about file dirtiness.

// fs.rs:L480:C0071
// /// Temporary method to split out the behavior changes from introduction of this newtype.

// fs.rs:L540:C0072
// // SAFETY: `fcntl` will initialize the path buffer.

// fs.rs:L576:C0073
// // SAFETY: `fcntl` will initialize the kif.

// fs.rs:L596:C0074
// // Query required buffer size (in wide chars)

// fs.rs:L604:C0075
// // Allocate buffer and retrieve the path

// fs.rs:L660:C0076
// /// Returns whether the lock was taken.

// fs.rs:L693:C0077
// // std::fs::canonicalize resolves mapped network paths to UNC paths, which can

// fs.rs:L694:C0078
// // confuse some software. To mitigate this, we canonicalize the input, then rebase

// fs.rs:L695:C0079
// // the result onto the input's original volume root if both paths are on the same

// fs.rs:L696:C0080
// // volume. This keeps the same drive letter or mount point the caller used.

// fs.rs:L785:C0081
// // On Unix targets, std::fs::ReadDir panics in its Drop implementation

// fs.rs:L786:C0082
// // when an unexpected error is returned from closedir(2). We hit this

// fs.rs:L787:C0083
// // condition in production; one cause seems to be macOS's FSEventStream

// fs.rs:L788:C0084
// // incorrectly closing fds it doesn't own, resulting in closedir returning

// fs.rs:L789:C0085
// // EBADF, see https://github.com/zed-industries/zed/issues/59952#issuecomment-5080178879.

// fs.rs:L790:C0086
// //

// fs.rs:L791:C0087
// // We also see occasional errors like ENXIO and ETIMEDOUT that seem to

// fs.rs:L792:C0088
// // come from network or other exotic filesystems.

// fs.rs:L793:C0089
// //

// fs.rs:L794:C0090
// // To avoid crashing the app in this situation, we use the rustix analogue of

// fs.rs:L795:C0091
// // ReadDir, which doesn't have this panic in drop.

// fs.rs:L956:C0092
// // For case when filesystem or kernel does not support atomic no-overwrite rename.

// fs.rs:L957:C0093
// // EINVAL is returned by FUSE-based filesystems (e.g. NTFS via ntfs-3g)

// fs.rs:L958:C0094
// // that don't support RENAME_NOREPLACE.

// fs.rs:L967:C0095
// // For platforms which do not have an atomic no-overwrite rename yet.

// fs.rs:L1031:C0096
// // Waiting for the lock inside the operating system would occupy a thread until

// fs.rs:L1032:C0097
// // the lock is granted, even after the caller stopped waiting. Enough of those

// fs.rs:L1033:C0098
// // waits would leave no thread for the file operations of the lock's holder.

// fs.rs:L1051:C0099
// // We must make the path absolute or trash will make a weird abomination

// fs.rs:L1052:C0100
// // of the zed working directory (not usually the worktree) and whatever

// fs.rs:L1053:C0101
// // the path variable holds.

// fs.rs:L1054:C0102
// // We deliberately use `std::path::absolute` instead of `canonicalize`

// fs.rs:L1055:C0103
// // to avoid resolving symlinks. Otherwise trashing a symlink would trash

// fs.rs:L1056:C0104
// // its target and leave the link behind.

// fs.rs:L1104:C0105
// // Use the directory of the destination as temp dir to avoid

// fs.rs:L1105:C0106
// // invalid cross-device link error, and XDG_CACHE_DIR for fallback.

// fs.rs:L1106:C0107
// // See https://github.com/zed-industries/zed/pull/8437 for more details.

// fs.rs:L1121:C0108
// // If temp dir is set to a different drive than the destination,

// fs.rs:L1122:C0109
// // we receive error:

// fs.rs:L1123:C0110
// //

// fs.rs:L1124:C0111
// // failed to persist temporary file:

// fs.rs:L1125:C0112
// // The system cannot move the file to a different disk drive. (os error 17)

// fs.rs:L1126:C0113
// //

// fs.rs:L1127:C0114
// // This is because `ReplaceFileW` does not support cross volume moves.

// fs.rs:L1128:C0115
// // See the remark section: "The backup file, replaced file, and replacement file must all reside on the same volume."

// fs.rs:L1129:C0116
// // https://learn.microsoft.com/en-us/windows/win32/api/winbase/nf-winbase-replacefilew#remarks

// fs.rs:L1130:C0117
// //

// fs.rs:L1131:C0118
// // So we use the directory of the destination as a temp dir to avoid it.

// fs.rs:L1132:C0119
// // https://github.com/zed-industries/zed/issues/16571

// fs.rs:L1229:C0120
// // Read target metadata, if the target exists

// fs.rs:L1238:C0121
// // TODO: Also FilesystemLoop when that's stable

// fs.rs:L1243:C0122
// // For a broken or recursive symlink, return the symlink metadata. (Or

// fs.rs:L1244:C0123
// // as edge cases, a symlink into a directory we can't read, which is hard

// fs.rs:L1245:C0124
// // to distinguish from just being broken.)

// fs.rs:L1388:C0125
// // In case the `git config` command fails, which would be the case if

// fs.rs:L1389:C0126
// // the user doesn't have an `init.defaultBranch` value set, we'll just

// fs.rs:L1390:C0127
// // default to the provided `fallback_branch_name`.

// fs.rs:L1442:C0128
// /// Runs `git config` with the given arguments.

// fs.rs:L1443:C0129
// /// Will return `Ok` if the commands exit status is `0`, with the stdout

// fs.rs:L1444:C0130
// /// contents. Otherwise returns `Err` with the stderr contents.

// fs.rs:L1499:C0131
// /// Checks whether the file system is case sensitive by attempting to create two files

// fs.rs:L1500:C0132
// /// that have the same name except for the casing.

// fs.rs:L1501:C0133
// ///

// fs.rs:L1502:C0134
// /// It creates both files in a temporary directory it removes at the end.

// fs.rs:L1508:C0135
// // Note we could CAS here, but really, if we race we do this work twice at worst which isn't a big deal.

// fs.rs:L1524:C0136
// // Create file1

// fs.rs:L1527:C0137
// // Now check whether it's possible to create file2

// fs.rs:L1608:C0138
// // Use an unfair lock to ensure tests are deterministic.

// fs.rs:L1632:C0139
// // Keyed by inode because, as on a real file system, a lock belongs to the file

// fs.rs:L1633:C0140
// // rather than its path: a file created in place of a removed one is unlocked.

// fs.rs:L1659:C0141
// /// The kernel's side of file watching, as far as the real watcher code above

// fs.rs:L1660:C0142
// /// notify can tell: the paths the backend has registered and the callback that

// fs.rs:L1661:C0143
// /// delivers events for them into the native `OsWatcher`.

// fs.rs:L1668:C0144
// /// A file to create, without an event, when the given path is next watched.

// fs.rs:L1680:C0145
// // The path to the repository state directory, if this is a gitfile.

// fs.rs:L1787:C0146
// // Prefixes like `C:\\` are represented without their trailing slash, so we have to re-add it.

// fs.rs:L1907:C0147
// /// Returns the inode of the file that locking `path` locks, creating it if needed.

// fs.rs:L1916:C0148
// // Like opening one, locking a symlink whose target doesn't exist creates the target.

// fs.rs:L1926:C0149
// // A `..` applies to the directory that the symlinks before it lead to, so the

// fs.rs:L1927:C0150
// // directory is resolved through them rather than by normalizing the path.

// fs.rs:L1956:C0151
// /// Returns whether the lock was taken.

// fs.rs:L1988:C0152
// // A waiter that stopped waiting has dropped its receiver.

// fs.rs:L2050:C0153
// /// Stands in for notify at the boundary the real watcher code talks to: the

// fs.rs:L2051:C0154
// /// fake filesystem's own mutations are the "kernel" events.

// fs.rs:L2109:C0155
// /// We need to use something large enough for Windows and Unix to consider this a new file.

// fs.rs:L2110:C0156
// /// https://doc.rust-lang.org/nightly/std/time/struct.SystemTime.html#platform-specific-behavior

// fs.rs:L2159:C0157
// /// Configures whether the fake filesystem reports as case-sensitive.

// fs.rs:L2320:C0158
// /// Simulates the kernel's watch queue overflowing: all buffered

// fs.rs:L2321:C0159
// /// (undelivered) events are lost, and the watcher reports only a single

// fs.rs:L2322:C0160
// /// `Rescan` event for `root`, mirroring how the native backends report

// fs.rs:L2323:C0161
// /// lost sync (FSEvents `kFSEventStreamEventFlagMustScanSubDirs`, inotify

// fs.rs:L2324:C0162
// /// `IN_Q_OVERFLOW`, Windows `ERROR_NOTIFY_ENUM_DIR`).

// fs.rs:L2325:C0163
// ///

// fs.rs:L2326:C0164
// /// Note that the fake file system's state is unaffected; like a real

// fs.rs:L2327:C0165
// /// overflow, only the notifications are lost, not the changes themselves.

// fs.rs:L2334:C0166
// /// Every path the watcher backend has been asked to watch, in order,

// fs.rs:L2335:C0167
// /// including paths that were later unwatched.

// fs.rs:L2340:C0168
// /// The paths currently registered with the watcher backend.

// fs.rs:L2345:C0169
// /// Runs once, immediately before the next `read_dir` resolves `path`.

// fs.rs:L2353:C0170
// /// Creates `path` without emitting an event when `watch_path` is next

// fs.rs:L2354:C0171
// /// watched, simulating a change that lands while the watch is installed.

// fs.rs:L2599:C0172
// // Create ref in git state.

// fs.rs:L2607:C0173
// // Create .git/worktrees/<name>/ directory with HEAD, commondir, and gitdir.

// fs.rs:L2633:C0174
// // Create the worktree checkout directory with a .git file pointing back.

// fs.rs:L2657:C0175
// // Read gitdir to find the worktree checkout path.

// fs.rs:L2668:C0176
// // Remove the worktree checkout directory.

// fs.rs:L2679:C0177
// // Remove the .git/worktrees/<name>/ directory.

// fs.rs:L2831:C0178
// /// Put the given git repository into a state with the given status,

// fs.rs:L2832:C0179
// /// by mutating the head, index, and unmerged state.

// fs.rs:L2927:C0180
// /// Makes subsequent `remove_dir` calls for `path` fail with `message`.

// fs.rs:L2942:C0181
// /// Entry resolution in `try_entry` ignores drive prefixes, so the error

// fs.rs:L2943:C0182
// /// injection map must too.

// fs.rs:L2944:C0183
// /// Otherwise, on Windows, a key like `C:\workspace\dir` would never match a

// fs.rs:L2945:C0184
// /// lookup for `\workspace\dir`.

// fs.rs:L3039:C0185
// /// How many `read_dir` calls have been issued.

// fs.rs:L3044:C0186
// /// The roots passed to `Fs::watch` whose watchers are still alive.

// fs.rs:L3054:C0187
// /// How many `metadata` calls have been issued.

// fs.rs:L3059:C0188
// /// How many write operations have been issued for a specific path.

// fs.rs:L3159:C0189
// // Like `unlink`, removing a symlink removes the link itself.

// fs.rs:L3302:C0190
// // Truncating a file keeps its inode, and with it the locks on it.

// fs.rs:L3399:C0191
// // POSIX `rename` succeeds without doing anything when both names resolve

// fs.rs:L3400:C0192
// // to the same file. Falling through would assign the entry onto itself

// fs.rs:L3401:C0193
// // and then remove it, destroying the file. The lookup above has already

// fs.rs:L3402:C0194
// // reported a missing source, so only an existing one reaches here.

// fs.rs:L3414:C0195
// // `RealFs` reports success without moving anything here,

// fs.rs:L3415:C0196
// // leaving the source in place. Removing it instead would

// fs.rs:L3416:C0197
// // destroy a file the caller still expects to find.

// fs.rs:L3552:C0198
// // Whether or not a lock was released, the next attempt decides.

// fs.rs:L3751:C0199
// // Zero latency: the deterministic executor doesn't advance time on its

// fs.rs:L3752:C0200
// // own, so a real debounce would stall every test until `advance_clock`.

// fs.rs:L3889:C0201
// // For now we'll just assume that this failed because it was a

// fs.rs:L3890:C0202
// // collision error, which I think that, for the time being, is

// fs.rs:L3891:C0203
// // the only case where this could fail?

// fs.rs:L3943:C0204
// /// Recursively reads all of the paths in the given directory.

// fs.rs:L3944:C0205
// ///

// fs.rs:L3945:C0206
// /// Returns a vector of tuples of (path, is_dir).

// fs.rs:L3981:C0207
// // todo(windows)

// fs.rs:L3982:C0208
// // can we get file id not open the file twice?

// fs.rs:L3983:C0209
// // https://github.com/rust-lang/rust/issues/63010

// fs.rs:L4003:C0210
// // https://learn.microsoft.com/en-us/windows/win32/api/fileapi/nf-fileapi-getfileinformationbyhandle

// fs.rs:L4004:C0211
// // This function supports Windows XP+

// fs.rs:L4023:C0212
// // If the file does not exist, create it.
