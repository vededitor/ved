// SPDX-License-Identifier: GPL-3.0-or-later
// Every comment in the pinned rank-56 production prefix is preserved.
// Comments within excluded test-support helpers remain documentary evidence.
module bufferdiff

// buffer_diff.rs:L140:C001
// /// Diff of Working Copy vs Index

// buffer_diff.rs:L141:C002
// /// aka 'is this hunk staged or not'

// buffer_diff.rs:L143:C003
// /// Unstaged

// buffer_diff.rs:L145:C004
// /// Partially staged

// buffer_diff.rs:L147:C005
// /// Staged

// buffer_diff.rs:L149:C006
// /// We are unstaging

// buffer_diff.rs:L151:C007
// /// We are stagind

// buffer_diff.rs:L155:C008
// /// A diff hunk resolved to rows in the buffer.

// buffer_diff.rs:L158:C009
// /// The buffer range as points.

// buffer_diff.rs:L160:C010
// /// The range in the buffer to which this hunk corresponds.

// buffer_diff.rs:L162:C011
// /// The range in the buffer's diff base text to which this hunk corresponds.

// buffer_diff.rs:L165:C012
// // Anchors representing the word diff locations in the active buffer

// buffer_diff.rs:L167:C013
// // Offsets relative to the start of the deleted diff that represent word diff locations

// buffer_diff.rs:L171:C014
// /// We store [`InternalDiffHunk`]s internally so we don't need to store the additional row range.

// buffer_diff.rs:L207:C015
// /// Override the secondary status of the matched hunk (used by the

// buffer_diff.rs:L208:C016
// /// uncommitted diff to show a hunk as staging/unstaging in place).

// buffer_diff.rs:L210:C017
// /// Suppress the matched hunk entirely (used by the unstaged/staged diffs so

// buffer_diff.rs:L211:C018
// /// that a hunk disappears the moment it is staged/unstaged).

// buffer_diff.rs:L380:C019
// /// Like [`hunks_intersecting_range`], but ignores optimistic pending hunks

// buffer_diff.rs:L381:C020
// /// (both secondary-status overrides and suppressions) and does not compute a

// buffer_diff.rs:L382:C021
// /// secondary status.

// buffer_diff.rs:L408:C022
// /// Maps a range in this diff's main buffer to the range it covers in the

// buffer_diff.rs:L409:C023
// /// base text, expanding to whole hunks wherever the range endpoints fall

// buffer_diff.rs:L410:C024
// /// inside or touch a hunk (`edit_for_old_position` is inclusive on both

// buffer_diff.rs:L411:C025
// /// boundaries, matching `raw_hunks_intersecting_range`). Used by the

// buffer_diff.rs:L412:C026
// /// index-write path to compute the index-coordinate footprint of a staging

// buffer_diff.rs:L413:C027
// /// operation; like the raw hunks, the mapping ignores optimistic pending

// buffer_diff.rs:L414:C028
// /// hunks.

// buffer_diff.rs:L511:C029
// /// If this function returns `true`, the base texts are equal. If this

// buffer_diff.rs:L512:C030
// /// function returns `false`, they might be equal, but might not. This

// buffer_diff.rs:L513:C031
// /// result is used to avoid recalculating diffs in situations where we know

// buffer_diff.rs:L514:C032
// /// nothing has changed.

// buffer_diff.rs:L527:C033
// /// Returns the last hunk whose start is less than or equal to the given position.

// buffer_diff.rs:L563:C034
// /// Returns a patch mapping the provided main buffer snapshot to the base text of this diff.

// buffer_diff.rs:L564:C035
// ///

// buffer_diff.rs:L565:C036
// /// The returned patch is guaranteed to be accurate for all main buffer points in the provided range,

// buffer_diff.rs:L566:C037
// /// but not necessarily for points outside that range.

// buffer_diff.rs:L680:C038
// /// Returns a patch mapping the base text of this diff to the provided main buffer snapshot.

// buffer_diff.rs:L681:C039
// ///

// buffer_diff.rs:L682:C040
// /// The returned patch is guaranteed to be accurate for all base text points in the provided range,

// buffer_diff.rs:L683:C041
// /// but not necessarily for points outside that range.

// buffer_diff.rs:L831:C042
// // Compute the edits to apply to the index, and the resulting pending hunks,

// buffer_diff.rs:L832:C043
// // for a stage or unstage operation on the uncommitted diff.

// buffer_diff.rs:L850:C044
// // If the file doesn't exist in either HEAD or the index, then the

// buffer_diff.rs:L851:C045
// // entire file must be either created or deleted in the index.

// buffer_diff.rs:L884:C046
// // Process only the hunks the user acted on, skipping any already in the

// buffer_diff.rs:L885:C047
// // desired state.

// buffer_diff.rs:L905:C048
// // Advance unstaged_hunk_cursor to skip unstaged hunks before current hunk

// buffer_diff.rs:L913:C049
// // Find where this hunk is in the index if it doesn't overlap

// buffer_diff.rs:L919:C050
// // Merge this hunk with any overlapping unstaged hunks.

// buffer_diff.rs:L938:C051
// // If any unstaged hunks were merged, then subsequent acted-on hunks

// buffer_diff.rs:L939:C052
// // may now overlap this hunk. Merge them.

// buffer_diff.rs:L964:C053
// // Clamp to the index text bounds. The overshoot mapping assumes that

// buffer_diff.rs:L965:C054
// // text between unstaged hunks is identical in the buffer and index.

// buffer_diff.rs:L966:C055
// // When the buffer has been edited since the diff was computed, anchor

// buffer_diff.rs:L967:C056
// // positions shift while diff_base_byte_range values don't, which can

// buffer_diff.rs:L968:C057
// // cause index_end to exceed index_text.len().

// buffer_diff.rs:L969:C058
// // See `test_stage_all_with_stale_buffer` which would hit an assert

// buffer_diff.rs:L970:C059
// // without these min calls

// buffer_diff.rs:L991:C060
// // Distinct worktree hunks can project to touching index ranges

// buffer_diff.rs:L992:C061
// // (e.g. a staged deletion ending exactly where the next hunk's

// buffer_diff.rs:L993:C062
// // index position starts). Merge them so the edit list stays

// buffer_diff.rs:L994:C063
// // strictly disjoint, which the pending-edit eviction logic relies

// buffer_diff.rs:L995:C064
// // on to not evict one of these edits when the other is inserted.

// buffer_diff.rs:L1012:C065
// // invariants: non-overlapping and sorted

// buffer_diff.rs:L1142:C066
// // ignore

// buffer_diff.rs:L1180:C067
// // The secondary status is not used by callers of this method.

// buffer_diff.rs:L1224:C068
// // A common case in Zed is that the empty buffer is represented as just a newline,

// buffer_diff.rs:L1225:C069
// // but if we just compute a naive diff you get a "preserved" line in the middle,

// buffer_diff.rs:L1226:C070
// // which is a bit odd.

// buffer_diff.rs:L1244:C071
// // Canonicalize the placement of ambiguous hunks (git's slider/indent

// buffer_diff.rs:L1245:C072
// // heuristic). Without this, diffs of the same buffer against different

// buffer_diff.rs:L1246:C073
// // base texts (e.g. HEAD vs index) can anchor the same logical change at

// buffer_diff.rs:L1247:C074
// // different rows, and code that correlates hunks across those diffs

// buffer_diff.rs:L1248:C075
// // misbehaves: hunks render as staged when they aren't, and staging or

// buffer_diff.rs:L1249:C076
// // unstaging them corrupts the index.

// buffer_diff.rs:L1754:C077
// /// Installs optimistic pending hunks in this diff, merging them with any

// buffer_diff.rs:L1755:C078
// /// existing pending hunks (newest wins on overlap) and emitting a

// buffer_diff.rs:L1756:C079
// /// `DiffChanged` covering both the new hunks and any existing pending hunks

// buffer_diff.rs:L1757:C080
// /// they replace. `hunks` must be sorted by `buffer_range.start` and

// buffer_diff.rs:L1758:C081
// /// non-overlapping.

// buffer_diff.rs:L1759:C082
// ///

// buffer_diff.rs:L1760:C083
// /// `buffer` must be a current snapshot of this diff's main buffer: the

// buffer_diff.rs:L1761:C084
// /// incoming hunks carry anchors minted from the current buffer, which this

// buffer_diff.rs:L1762:C085
// /// diff's internal snapshot (from the last settled recalculation) may not

// buffer_diff.rs:L1763:C086
// /// have observed yet.

// buffer_diff.rs:L1799:C087
// // Drop any overlapping or adjacent existing pending hunks, folding

// buffer_diff.rs:L1800:C088
// // them into the changed range so that views repaint their full

// buffer_diff.rs:L1801:C089
// // extent (a replaced hunk can be wider than its replacement).

// buffer_diff.rs:L1833:C090
// /// Optimistically marks every stageable (resp. unstageable) hunk in this diff

// buffer_diff.rs:L1834:C091
// /// as staging (resp. unstaging). Used by whole-file staging from the git

// buffer_diff.rs:L1835:C092
// /// panel, where the actual index change is performed by `git add`/`reset`

// buffer_diff.rs:L1836:C093
// /// rather than the optimistic index patch.

// buffer_diff.rs:L1889:C094
// /// Computes the index-text edits for unstaging the given staged (HEAD-vs-index)

// buffer_diff.rs:L1890:C095
// /// hunks. `index_buffer` is this diff's main buffer (the index text). The

// buffer_diff.rs:L1891:C096
// /// returned edits are in index coordinates.

// buffer_diff.rs:L1900:C097
// // With no HEAD, the whole file is one staged addition; unstaging it

// buffer_diff.rs:L1901:C098
// // removes the file from the index entirely.

// buffer_diff.rs:L2218:C099
// /// Used in cases where the change set isn't derived from git.

// buffer_diff.rs:L2219:C100
// ///

// buffer_diff.rs:L2220:C101
// /// Dropping the returned task cancels the update, leaving the diff

// buffer_diff.rs:L2221:C102
// /// unchanged. Calls must not overlap; to re-run this when the buffer or

// buffer_diff.rs:L2222:C103
// /// base text changes, store the task somewhere that the next call will

// buffer_diff.rs:L2223:C104
// /// overwrite, so that the previous call is cancelled.

// buffer_diff.rs:L2422:C105
// // Line range, deleted, added, status
