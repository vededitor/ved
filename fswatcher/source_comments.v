// SPDX-License-Identifier: GPL-3.0-or-later
module fswatcher

// Indexed production-comment ledger from the pinned Rust source.

// source-comment:32
/// Poll watches and native macOS/Windows watches cover their whole subtree;

// source-comment:33
/// native Linux (inotify) watches cover one directory.

// source-comment:66
// Check if path is a symlink and follow the target parent

// source-comment:69
// Check if symlink target is relative path, if so make it absolute

// source-comment:79
// Skipped for poll watchers: PollWatcher::watch() recursively scans

// source-comment:80
// at registration, blocking on large virtual filesystem mounts

// source-comment:172
// Registration was skipped (e.g. the native watch-limit cooldown

// source-comment:173
// is active). Retry in the background rather than silently leaving

// source-comment:174
// the path unwatched forever.

// source-comment:267
/// Whether a recursive registration on a strict ancestor of `path` already covers

// source-comment:268
/// it. Both key spellings are probed so a folded registration still matches; only

// source-comment:269
/// poll watches and native macOS/Windows watches are recursive.

// source-comment:286
/// Detect whether a path requires polling instead of native file watching.

// source-comment:287
///

// source-comment:288
/// Returns `true` for filesystem types where inotify/FSEvents/ReadDirectoryChanges

// source-comment:289
/// silently fail to deliver events: 9P (WSL drvfs), NFS, CIFS/SMB, FUSE (sshfs), etc.

// source-comment:290
///

// source-comment:291
/// Can be overridden with the `ZED_FILE_WATCHER_MODE` environment variable:

// source-comment:292
/// - `native` — always use native OS watcher

// source-comment:293
/// - `poll` — always use polling

// source-comment:294
/// - `auto` (default) — auto-detect based on filesystem type

// source-comment:468
/// Whether the volume backing `path` does case-insensitive name lookups, used to

// source-comment:469
/// pick exact vs. folded matching.

// source-comment:474
// `pathconf(_PC_CASE_SENSITIVE)` returns 1 (sensitive), 0 (insensitive), or -1

// source-comment:475
// on error; default errors to insensitive (the APFS/HFS+ default).

// source-comment:479
// SAFETY: We just initialized c_path, so it's a valid pointer

// source-comment:485
// use std::os::unix::ffi::OsStrExt as _;

// source-comment:487
// // Only ext4/f2fs casefold (`+F`) dirs are insensitive, reported by `statx` via

// source-comment:488
// // STATX_ATTR_CASEFOLD; any failure (e.g. pre-4.11 ENOSYS) means case-sensitive.

// source-comment:489
// const STATX_ATTR_CASEFOLD: u64 = 0x0000_2000;

// source-comment:490
// let Ok(c_path) = std::ffi::CString::new(path.as_os_str().as_bytes()) else {

// source-comment:491
//     return false;

// source-comment:492
// };

// source-comment:493
// let mut buf = std::mem::MaybeUninit::<libc::statx>::zeroed();

// source-comment:495
// // SAFETY: c_path is still valid, buffer has been zeroed

// source-comment:496
// if unsafe { libc::statx(libc::AT_FDCWD, c_path.as_ptr(), 0, 0, buf.as_mut_ptr()) } != 0 {

// source-comment:497
//     return false;

// source-comment:498
// }

// source-comment:500
// // SAFETY: libc statx initialized this buffer, otherwise we would've returned on a error

// source-comment:501
// // in that function call

// source-comment:502
// let buf = unsafe { buf.assume_init() };

// source-comment:503
// buf.stx_attributes_mask & STATX_ATTR_CASEFOLD != 0

// source-comment:504
//     && buf.stx_attributes & STATX_ATTR_CASEFOLD != 0

// source-comment:510
// todo(windows): Windows defaults to case in sensitive, but

// source-comment:511
// they can mark specific directories as case sensitive. Mainly

// source-comment:512
// for WSL use cases

// source-comment:518
// Other BSDs default to case-sensitive local filesystems.

// source-comment:522
/// Whether `path` is `root` or sits beneath it, folding case on case-insensitive

// source-comment:523
/// volumes so a differently-cased spelling still matches.

// source-comment:534
/// Lookup key for a watch path, shared by add, remove, and dispatch so they all

// source-comment:535
/// agree on whether two spellings denote the same directory.

// source-comment:536
///

// source-comment:537
/// On case-sensitive volumes the exact (sanitized) path is the key, so genuinely

// source-comment:538
/// distinct directories stay distinct. On case-insensitive volumes the folded

// source-comment:539
/// (lowercased) spelling is the key, so any casing of a directory collides.

// source-comment:540
///

// source-comment:541
/// The two variants are distinct map keys, so a case-sensitive registration can

// source-comment:542
/// never be hit by a folded lookup (or vice versa); dispatch can therefore probe

// source-comment:543
/// both forms of an event path without risking a cross-rule false match.

// source-comment:544
///

// source-comment:545
/// Folded keys use path-component spelling so separators and `.` components

// source-comment:546
/// agree with exact path equality. macOS also normalizes Unicode before folding.

// source-comment:563
// Event ancestors omit trailing separators, even when registration paths include them.

// source-comment:566
// macOS (APFS/HFS+) compares names normalization-insensitively (NFC vs

// source-comment:567
// NFD), and FSEvents can report NFD while a config/LSP supplies NFC, so

// source-comment:568
// normalize before folding case. Windows (NTFS) and Linux are

// source-comment:569
// normalization-sensitive, so there we only fold case.

// source-comment:616
// Probe case sensitivity now that the path exists, rather than at add

// source-comment:617
// time when it didn't.

// source-comment:741
// A rescan event names the subtrees that lost sync (FSEvents

// source-comment:742
// `MustScanSubDirs`); only a pathless one (inotify queue overflow) means

// source-comment:743
// the whole watched root is suspect.

// source-comment:823
/// Empty while a backend watch is retained for covered descendants that

// source-comment:824
/// could not get their own backend watch.

// source-comment:831
/// Has its own backend watch. On recursive backends, that watch also

// source-comment:832
/// serves the descendant registrations listed here by [`path_depth`] and

// source-comment:833
/// key, so promotion proceeds shallowest first without re-sorting.

// source-comment:837
/// Served by the recursive backend watch of this ancestor registration.

// source-comment:841
/// The registered watch paths for one backend, keyed by [`WatchKey`] so that

// source-comment:842
/// add (dedup), remove, and dispatch share a single notion of path identity.

// source-comment:890
/// The nearest strict ancestor whose recursive backend watch covers `path`.

// source-comment:891
/// Only poll watches and native macOS/Windows watches are recursive.

// source-comment:915
/// Collects the watcher ids of every registration whose directory is an

// source-comment:916
/// ancestor of (or equal to) `path`. Both exact and folded keys are probed,

// source-comment:917
/// so a real-cased event path matches a folded registration and vice versa.

// source-comment:1013
// Hold state across backend mutations. Callbacks don't acquire state or

// source-comment:1014
// invert the lock order.

// source-comment:1019
// Closing the event channel can wake the dispatch task. Keep its scheduler

// source-comment:1020
// alive through channel and task teardown, even when our owner drops first.

// source-comment:1025
/// Watches with notify's backend of `kind`, created lazily on first use so

// source-comment:1026
/// that a failure to start it can be reported by `ensure_backend`.

// source-comment:1031
/// Watches with the given backend in place of notify's; `event_sink` is how

// source-comment:1032
/// that backend reports events, standing in for notify's `EventHandler`.

// source-comment:1067
/// The callback a substitute backend uses to report events, standing

// source-comment:1068
/// in for the `EventHandler` notify would have been constructed with.

// source-comment:1188
// A renamed directory's watch survives under the old path; unwatch it

// source-comment:1189
// so the backend won't skip installation as a duplicate.

// source-comment:1242
// A retained watch stopped at its shallowest covered registration,

// source-comment:1243
// so only that registration leaving can unblock its release.

// source-comment:1253
/// Unwatches the unused backend watch at `key` once every registration it

// source-comment:1254
/// covers is served by another watch.

// source-comment:1255
///

// source-comment:1256
/// Replacements are installed shallowest first, so one can cover deeper

// source-comment:1257
/// registrations. If one cannot be installed, the watch is retained for

// source-comment:1258
/// the registrations still covered by it, and is reconsidered when the one

// source-comment:1259
/// that could not be promoted is removed.

// source-comment:1261
// Exclude this watch from coverage checks while it stays installed.

// source-comment:1304
// Forget the watch even if unwatching fails: notify can report failure

// source-comment:1305
// after dropping the watch (FSEvents restarts its stream afterwards), so

// source-comment:1306
// a later registration of this path must install a fresh watch.

// source-comment:1387
// inotify auto-removes a watch when its directory is deleted, so a

// source-comment:1388
// later unwatch races that and fails with a benign error. Either way

// source-comment:1389
// the path is no longer watched, which is all we wanted.

// source-comment:1398
// The lock is held across creation: with a check-then-insert under two

// source-comment:1399
// separate lock acquisitions, concurrent callers could each create a

// source-comment:1400
// watcher and the loser's insert would silently drop the winner's

// source-comment:1401
// watcher along with every path registered on it.

// source-comment:1406
// CORE excludes Access events, which Zed discards anyway. Without this,

// source-comment:1407
// the default mask subscribes to inotify OPEN/CLOSE_* on Linux, so every

// source-comment:1408
// file read in a watched directory would queue events, increasing the

// source-comment:1409
// risk of queue overflows (and thus full rescans) under read-heavy

// source-comment:1410
// workloads like grep or language server indexing.

// source-comment:1463
// Invalidate before callbacks can trigger a scan.

// source-comment:1465
// Overflow may have dropped removal events.

// source-comment:1485
// Descendant watches follow the directory without their own rename events.

// source-comment:1536
// A single backend overflow can enqueue many pathless rescan markers, each

// source-comment:1537
// of which rescans every watched root, so one covers the entire

// source-comment:1538
// drained batch. Rescans that name paths only cover those subtrees and are

// source-comment:1539
// all dispatched; ordinary events still run.

// source-comment:1542
// The backend can keep producing events faster than we dispatch them, so

// source-comment:1543
// don't wait for an empty queue before giving other tasks a turn.

// source-comment:1558
// Log writes can block, so keep them off the native watcher reader.

// source-comment:1582
// A failed send only happens once the dispatch thread has shut down, at

// source-comment:1583
// which point there's nothing left to dispatch to.
