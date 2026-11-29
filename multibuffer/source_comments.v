// SPDX-License-Identifier: GPL-3.0-or-later
module multibuffer

// Exact original source comments; source locations refer to the pinned Rust file.

// multi_buffer.rs:71
// /// One or more [`Buffers`](Buffer) being edited in a single view.

// multi_buffer.rs:72
// ///

// multi_buffer.rs:73
// /// See <https://zed.dev/features#multi-buffers>

// multi_buffer.rs:75
// /// A snapshot of the [`Excerpt`]s in the MultiBuffer.

// multi_buffer.rs:76
// /// Use [`MultiBuffer::snapshot`] to get a up-to-date snapshot.

// multi_buffer.rs:78
// /// Contains the state of the buffers being edited

// multi_buffer.rs:80
// /// Mapping from buffer IDs to their diff states

// multi_buffer.rs:83
// /// If true, the multi-buffer only contains a single [`Buffer`] and a single [`Excerpt`]

// multi_buffer.rs:85
// /// The history of the multi-buffer.

// multi_buffer.rs:87
// /// The explicit title of the multi-buffer.

// multi_buffer.rs:88
// /// If `None`, it will be derived from the underlying path or content.

// multi_buffer.rs:90
// /// The writing capability of the multi-buffer.

// multi_buffer.rs:92
// /// Ids of the buffers that changed or were added since the last sync. Buffers add their ids

// multi_buffer.rs:93
// /// through [`Buffer::record_changes`].

// multi_buffer.rs:133
// /// A diff hunk, representing a range of consequent lines in a multibuffer.

// multi_buffer.rs:136
// /// The row range in the multibuffer where this diff hunk appears.

// multi_buffer.rs:138
// /// The buffer ID that this hunk belongs to.

// multi_buffer.rs:140
// /// The range of the underlying buffer that this hunk corresponds to.

// multi_buffer.rs:142
// /// The range within the buffer's diff base that this hunk corresponds to.

// multi_buffer.rs:144
// /// The status of this hunk (added/modified/deleted and secondary status).

// multi_buffer.rs:146
// /// The word diffs for this hunk.

// multi_buffer.rs:165
// /// ExcerptOffset is offset into the non-deleted text of the multibuffer

// multi_buffer.rs:167
// /// ExcerptOffset is based on the non-deleted text of the multibuffer

// multi_buffer.rs:195
// // todo(lw): MultiBufferPoint

// multi_buffer.rs:211
// // todo(lw): MultiBufferPointUtf16

// multi_buffer.rs:258
// // if the range is constant, this helps LLVM to do the

// multi_buffer.rs:259
// // calculations at compile-time.

// multi_buffer.rs:683
// /// Buffer flags that `MultiBufferSnapshot` aggregates across its buffers.

// multi_buffer.rs:724
// /// Buffer state snapshots by buffer id, with counts of the buffers that have each status flag.

// multi_buffer.rs:763
// /// The contents of a [`MultiBuffer`] at a single point in time.

// multi_buffer.rs:889
// /// A boundary between `Excerpt`s in a [`MultiBuffer`]

// multi_buffer.rs:894
// /// The row in the `MultiBuffer` where the boundary is located

// multi_buffer.rs:923
// /// A slice into a [`Buffer`] that is being edited in a [`MultiBuffer`].

// multi_buffer.rs:926
// /// The location of the excerpt in the [`MultiBuffer`]

// multi_buffer.rs:930
// /// The range of the buffer to be shown in the excerpt

// multi_buffer.rs:933
// /// The last row in the excerpted slice of the buffer

// multi_buffer.rs:935
// /// A summary of the text in the excerpt

// multi_buffer.rs:940
// /// A range of text from a single [`Buffer`], to be shown as an `Excerpt`.

// multi_buffer.rs:941
// /// These ranges are relative to the buffer itself

// multi_buffer.rs:944
// /// The full range of text to be shown in the excerpt.

// multi_buffer.rs:946
// /// The primary range of text to be highlighted in the excerpt.

// multi_buffer.rs:947
// /// In a multi-buffer search, this would be the text that matched the search

// multi_buffer.rs:999
// /// Summary of a string of text.

// multi_buffer.rs:1002
// /// Length in bytes.

// multi_buffer.rs:1004
// /// Length in UTF-8.

// multi_buffer.rs:1006
// /// Length in UTF-16 code units

// multi_buffer.rs:1008
// /// A point representing the number of lines and the length of the last line.

// multi_buffer.rs:1009
// ///

// multi_buffer.rs:1010
// /// In other words, it marks the point after the last byte in the text, (if

// multi_buffer.rs:1011
// /// EOF was a character, this would be its position).

// multi_buffer.rs:1013
// /// How many `char`s are in the first line

// multi_buffer.rs:1015
// /// How many `char`s are in the last line

// multi_buffer.rs:1017
// /// How many UTF-16 code units are in the last line

// multi_buffer.rs:1019
// /// The row idx of the longest row

// multi_buffer.rs:1021
// /// How many `char`s are in the longest row

// multi_buffer.rs:1403
// /// Returns an up-to-date snapshot of the MultiBuffer.

// multi_buffer.rs:1545
// // Non-generic part of edit, hoisted out to avoid blowing up LLVM IR.

// multi_buffer.rs:1956
// // If point is at the end of the buffer, the last excerpt is returned

// multi_buffer.rs:1970
// // If point is at the end of the buffer, the last excerpt is returned

// multi_buffer.rs:1983
// // todo(lw): We shouldn't need this?

// multi_buffer.rs:2179
// // We don't read this field for inverted diffs.

// multi_buffer.rs:2237
// /// The title used for buffers not backed by a file and with no title of their own.

// multi_buffer.rs:2304
// /// Preserve preview tabs containing this multibuffer until additional edits occur.

// multi_buffer.rs:2313
// /// Whether we should preserve the preview status of a tab containing this multi-buffer.

// multi_buffer.rs:2777
// // Keep any transforms that are before the edit.

// multi_buffer.rs:2791
// // Compute the start of the edit in output coordinates.

// multi_buffer.rs:2808
// // Compute the end of the edit in output coordinates.

// multi_buffer.rs:2824
// // If this is the last edit that intersects the current diff transform,

// multi_buffer.rs:2825
// // then recreate the content up to the end of this transform, to prepare

// multi_buffer.rs:2826
// // for reusing additional slices of the old transforms.

// multi_buffer.rs:2865
// // Keep any transforms that are after the last edit.

// multi_buffer.rs:2868
// // Ensure there's always at least one buffer content transform.

// multi_buffer.rs:2908
// // Record which hunks were previously expanded.

// multi_buffer.rs:2923
// // Avoid querying diff hunks if there's no possibility of hunks being expanded.

// multi_buffer.rs:2924
// // For inverted diffs, hunks are always shown, so we can't skip this.

// multi_buffer.rs:2934
// // Visit each excerpt that intersects the edit.

// multi_buffer.rs:2937
// // Recompute the expanded hunks in the portion of the excerpt that

// multi_buffer.rs:2938
// // intersects the edit.

// multi_buffer.rs:3018
// // For every existing hunk, determine if it was previously expanded

// multi_buffer.rs:3019
// // and if it should currently be expanded.

// multi_buffer.rs:3691
// /// Resolves the given [`text::Anchor`]s to [`crate::Anchor`]s if the anchor is within a visible excerpt.

// multi_buffer.rs:3692
// ///

// multi_buffer.rs:3693
// /// The passed in anchors must be ordered.

// multi_buffer.rs:3719
// // anchor is before the first excerpt

// multi_buffer.rs:3727
// // so we skip it and try the next anchor

// multi_buffer.rs:3733
// // anchor is within the excerpt

// multi_buffer.rs:3741
// // record it and all following anchors that are within

// multi_buffer.rs:3754
// // anchor is after the excerpt, try the next one

// multi_buffer.rs:3761
// // account for `next`

// multi_buffer.rs:3770
// /// Callers should not provide a range where `end < start`

// multi_buffer.rs:3893
// /// Retrieves buffer metadata for the given range, and converts it into multi-buffer

// multi_buffer.rs:3894
// /// coordinates.

// multi_buffer.rs:3895
// ///

// multi_buffer.rs:3896
// /// The given callback will be called for every excerpt intersecting the given range. It will

// multi_buffer.rs:3897
// /// be passed the excerpt's buffer and the buffer range that the input range intersects.

// multi_buffer.rs:3898
// /// The callback should return an iterator of metadata items from that buffer, each paired

// multi_buffer.rs:3899
// /// with a buffer range.

// multi_buffer.rs:3900
// ///

// multi_buffer.rs:3901
// /// The returned iterator yields each of these metadata items, paired with its range in

// multi_buffer.rs:3902
// /// multi-buffer coordinates.

// multi_buffer.rs:3923
// // Find the excerpt and buffer offset where the given range ends.

// multi_buffer.rs:3962
// // If we have already retrieved metadata for this excerpt, continue to use it.

// multi_buffer.rs:3969
// // Otherwise, compute the intersection of the input range with the excerpt's range,

// multi_buffer.rs:3970
// // and retrieve the metadata for the resulting range.

// multi_buffer.rs:4004
// // Visit each metadata item.

// multi_buffer.rs:4008
// // Find the multibuffer regions that contain the start and end of

// multi_buffer.rs:4009
// // the metadata item's range.

// multi_buffer.rs:4035
// // Convert the metadata item's range into multibuffer coordinates.

// multi_buffer.rs:4062
// // When there are no more metadata items for this excerpt, move to the next excerpt.

// multi_buffer.rs:4260
// // widest_line_number is 0-based, so 1 is added to get the displayed line number.

// multi_buffer.rs:4535
// // move this to be a generator once those are a thing

// multi_buffer.rs:4554
// // Retrieve the language and indent size once for each disjoint region being indented.

// multi_buffer.rs:4991
// /// Maps an anchor's excerpt-space position to its output-space position by

// multi_buffer.rs:4992
// /// walking the diff transforms. The cursor is shared across consecutive

// multi_buffer.rs:4993
// /// calls, so it may already be partway through the transform list.

// multi_buffer.rs:5012
// // A right-biased anchor at a transform boundary belongs to the

// multi_buffer.rs:5013
// // *next* transform, so advance past the current one.

// multi_buffer.rs:5032
// // The anchor carries a diff-base position — resolve it

// multi_buffer.rs:5033
// // to a location inside the deleted hunk.

// multi_buffer.rs:5044
// // diff_base offset falls outside this hunk's range;

// multi_buffer.rs:5045
// // advance to see if the next transform is a better fit.

// multi_buffer.rs:5069
// // On a BufferContent (or no transform). If the anchor

// multi_buffer.rs:5070
// // carries a diff_base_anchor it needs a DeletedHunk, so

// multi_buffer.rs:5071
// // advance to find one.

// multi_buffer.rs:5092
// /// Like `resolve_summary_for_anchor` but optimized for min/max anchors.

// multi_buffer.rs:5110
// // A right-biased anchor at a transform boundary belongs to the

// multi_buffer.rs:5111
// // *next* transform, so advance past the current one.

// multi_buffer.rs:5345
// // Find the given position in the diff transforms. Determine the corresponding

// multi_buffer.rs:5346
// // offset in the excerpts, and whether the position is within a deleted hunk.

// multi_buffer.rs:5418
// /// Lifts a buffer anchor to a multibuffer anchor without checking against excerpt boundaries. Returns `None` if there are no excerpts for the buffer

// multi_buffer.rs:5424
// /// Lifts a buffer anchor range to a multibuffer anchor range without checking against excerpt boundaries. Returns `None` if there are no excerpts for the buffer.

// multi_buffer.rs:5434
// /// Creates a multibuffer anchor for the given buffer anchor, if it is contained in any excerpt.

// multi_buffer.rs:5466
// /// Creates a multibuffer anchor for the given buffer anchor, if it is contained in any excerpt.

// multi_buffer.rs:5481
// // for each search match

// multi_buffer.rs:5517
// /// Converts ranges from one buffer in start-anchor order without restarting the excerpt scan

// multi_buffer.rs:5518
// /// for every range. Unordered or mixed-buffer input falls back to independent conversions.

// multi_buffer.rs:5608
// /// Returns a buffer anchor and its buffer snapshot for the given anchor, if it is in the multibuffer.

// multi_buffer.rs:5633
// // todo(lw): should be `!self.is_empty()`

// multi_buffer.rs:5712
// // The cursor is on the diff transform that contains `start_offset`. Seek to the

// multi_buffer.rs:5713
// // start of its excerpt, so that a range starting on a transform in the middle of

// multi_buffer.rs:5714
// // an excerpt is not mistaken for one starting at the excerpt. Otherwise the walk

// multi_buffer.rs:5715
// // below would begin with an excerpt that starts before the range, and stop there.

// multi_buffer.rs:5787
// /// Allows converting several ranges within the same excerpt between buffer offsets and multibuffer offsets.

// multi_buffer.rs:5788
// ///

// multi_buffer.rs:5789
// /// If the input range is contained in a single excerpt, invokes the callback with the full range of that excerpt

// multi_buffer.rs:5790
// /// and the input range both converted to buffer coordinates. The buffer ranges returned by the callback are lifted back

// multi_buffer.rs:5791
// /// to multibuffer offsets and returned.

// multi_buffer.rs:5792
// ///

// multi_buffer.rs:5793
// /// Returns `None` if the input range spans multiple excerpts.

// multi_buffer.rs:5872
// /// Returns the smallest enclosing bracket ranges containing the given range or

// multi_buffer.rs:5873
// /// None if no brackets contain range or the range is not contained in a single

// multi_buffer.rs:5874
// /// excerpt

// multi_buffer.rs:5875
// ///

// multi_buffer.rs:5876
// /// Can optionally pass a range_filter to filter the ranges of brackets to consider

// multi_buffer.rs:5913
// /// Returns enclosing bracket ranges containing the given range or returns None if the range is

// multi_buffer.rs:5914
// /// not contained in a single excerpt

// multi_buffer.rs:5947
// /// Returns enclosing bracket ranges containing the given range or returns None if the range is

// multi_buffer.rs:5948
// /// not contained in a single excerpt

// multi_buffer.rs:6143
// // If the current row is at the start of an indented block, we want to return this

// multi_buffer.rs:6144
// // block as the enclosing indent.

// multi_buffer.rs:6161
// // If there is a blank line at the current row, search for the next non indented lines

// multi_buffer.rs:6291
// // Avoid retrieving the language settings repeatedly for every buffer row.

// multi_buffer.rs:6307
// // When encountering empty, continue until found useful line indent

// multi_buffer.rs:6308
// // then add to the indent stack with the depth found

// multi_buffer.rs:6344
// // In this case, we landed on an empty row, had to seek forward,

// multi_buffer.rs:6345
// // and discovered that the indent we where on is ending.

// multi_buffer.rs:6346
// // This means that the last display row must

// multi_buffer.rs:6347
// // be on line that ends this indent range, so we

// multi_buffer.rs:6348
// // should display the range up to the first non-empty line

// multi_buffer.rs:6663
// /// Returns the excerpt containing range and its offset start within the multibuffer or none if `range` spans multiple excerpts

// multi_buffer.rs:6765
// /// Visually annotates a position or range with the `Debug` representation of a value. The

// multi_buffer.rs:6766
// /// callsite of this function is used as a key - previous annotations will be removed.

// multi_buffer.rs:6777
// /// Visually annotates a position or range with the `Debug` representation of a value. Previous

// multi_buffer.rs:6778
// /// debug annotations with the same key will be removed. The key is also used to determine the

// multi_buffer.rs:6779
// /// annotation's color.

// multi_buffer.rs:6853
// /// If the given multibuffer range is contained in a single excerpt and contains no deleted hunks,

// multi_buffer.rs:6854
// /// returns the corresponding buffer range.

// multi_buffer.rs:6855
// ///

// multi_buffer.rs:6856
// /// Otherwise, returns None.

// multi_buffer.rs:6892
// /// If the two endpoints of the range lie in the same excerpt, return the corresponding

// multi_buffer.rs:6893
// /// buffer range. Intervening deleted hunks are allowed.

// multi_buffer.rs:6932
// /// Returns all nonempty intersections of the given buffer range with excerpts in the multibuffer in order.

// multi_buffer.rs:6933
// ///

// multi_buffer.rs:6934
// /// The multibuffer ranges are split to not intersect deleted hunks.

// multi_buffer.rs:7003
// /// Returns the number of graphemes in `range`.

// multi_buffer.rs:7004
// ///

// multi_buffer.rs:7005
// /// This counts user-visible characters like `e\u{301}` as one.
