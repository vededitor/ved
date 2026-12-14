// SPDX-License-Identifier: GPL-3.0-or-later
module projectsearchcore

// Verbatim production source comments; Rust locations are audit references.

// Rust line 46
/// Represents search setup, before it is actually kicked off with Search::into_results

// Rust line 48
/// Search for candidates by inspecting file contents on file system, avoiding loading the buffer unless we know that a given file contains a match.

// Rust line 53
/// Query remote host for candidates. As of writing, the host runs a local search in "buffers with matches only" mode.

// Rust line 59
/// Run search against a known set of candidates. Even when working with a remote host, this won't round-trip to host.

// Rust line 63
/// Represents results of project search and allows one to either obtain match positions OR

// Rust line 64
/// just the handles to buffers that may match the search. Grabbing the handles is cheaper than obtaining full match positions, because in that case we'll look for

// Rust line 65
/// at most one match in each file.

// Rust line 99
/// Start off with all paths in project and filter them based on:

// Rust line 100
/// - Include filters

// Rust line 101
/// - Exclude filters

// Rust line 102
/// - Only open buffers

// Rust line 103
/// - Scan ignored files

// Rust line 104
/// Put another way: filter out files that can't match (without looking at file contents)

// Rust line 106
/// After that, if the buffer is not yet loaded, we'll figure out if it contains at least one match

// Rust line 107
/// based on disk contents of a buffer. This step is not performed for buffers we already have in memory.

// Rust line 168
/// Prepares a project search run. The resulting [`SearchResultsHandle`] has to be used to specify whether you're interested in matching buffers

// Rust line 169
/// or full search results.

// Rust line 396
// The caller of `into_handle` decides whether they're interested in all matches (files that matched + all matching ranges) or

// Rust line 397
// just the files. *They are using the same stream as the guts of the project search do*.

// Rust line 398
// This means that we cannot grab values off of that stream unless it's strictly needed for making a progress in project search.

// Rust line 399
//

// Rust line 400
// Grabbing buffer snapshots is only necessary when we're looking for all matches. If the caller decided that they're not interested

// Rust line 401
// in all matches, running that task unconditionally would hinder caller's ability to observe all matching file paths.

// Rust line 475
// Pre-fetch all of the ignored directories as they're going to be searched.

// Rust line 541
// This file did not produce a match, hence skip it.

// Rust line 558
/// Background workers cannot open buffers by themselves, hence main thread will do it on their behalf.

// Rust line 719
/// Ok, we're back in background: run full scan & find all matches in a given buffer snapshot.

// Rust line 720
/// Then, when you're done, share them via the channel you were given.

// Rust line 747
// WorkerA: grabs a request for "find all matches in file/a" <- takes 5 minutes

// Rust line 748
// right after: WorkerB: grabs a request for "find all matches in file/b" <- takes 5 seconds

// Rust line 760
// Whenever we notice that some step of a pipeline is closed, we don't want to close subsequent

// Rust line 761
// steps straight away. Another worker might be about to produce a value that will

// Rust line 762
// be pushed there, thus we'll replace current worker's pipe with a dummy one.

// Rust line 763
// That way, we'll only ever close a next-stage channel when ALL workers do so.

// Rust line 780
// If we're the last worker to notice that this is not producing values, close the upstream.

// Rust line 877
// Yes, we should scan the whole file.

// Rust line 996
/// This struct encapsulates the logic to decide whether a given gitignored directory should be

// Rust line 997
/// scanned based on include/exclude patterns of a search query (as include/exclude parameters may match paths inside it).

// Rust line 998
/// It is kind-of doing an inverse of glob. Given a glob pattern like `src/**/` and a parent path like `src`, we need to decide whether the parent

// Rust line 999
/// may contain glob hits.

// Rust line 1008
// To do an inverse glob match, we split each glob into it's prefix and the glob part.

// Rust line 1009
// For example, `src/**/*.rs` becomes `src/` and `**/*.rs`. The glob part gets dropped.

// Rust line 1010
// Then, when checking whether a given directory should be scanned, we check whether it is a non-empty substring of any glob prefix.

// Rust line 1043
// 3. Check Exclusions (Pruning)

// Rust line 1044
// If the current path is a child of an excluded path, we stop.

// Rust line 1051
// 4. Check Inclusions (Traversal)

// Rust line 1056
// We scan if the current path is a descendant of an include prefix

// Rust line 1057
// OR if the current path is an ancestor of an include prefix (we need to go deeper to find it).

// Rust line 1073
// Logic:

// Rust line 1074
// 1. entry_matches_prefix: We are inside the target zone (e.g. glob: src/, current: src/lib/). Keep scanning.

// Rust line 1075
// 2. prefix_matches_entry: We are above the target zone (e.g. glob: src/foo/, current: src/). Keep scanning to reach foo.

// Rust line 1104
/// Adaptive batcher that starts eager (small batches) and grows batch size

// Rust line 1105
/// when items arrive quickly, reducing RPC overhead while preserving low latency

// Rust line 1106
/// for slow streams.

// Rust line 1137
// Chosen arbitrarily based on some experimentation with plots.

// Rust line 1150
// Items channel closed - send any remaining batch before exiting

// Rust line 1172
// Drain any remaining items before exiting
