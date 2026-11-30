// SPDX-License-Identifier: GPL-3.0-or-later
// Exact comments in the pinned rank-45 production scope.
// Adapted V explanations accompany the corresponding executable algorithms.
module displaymap

// display_map.rs:L1:C001
// //! This module defines where the text should be displayed in an [`Editor`][Editor].

// display_map.rs:L2:C002
// //!

// display_map.rs:L3:C003
// //! Not literally though - rendering, layout and all that jazz is a responsibility of [`EditorElement`][EditorElement].

// display_map.rs:L4:C004
// //! Instead, [`DisplayMap`] decides where Inlays/Inlay hints are displayed, when

// display_map.rs:L5:C005
// //! to apply a soft wrap, where to add fold indicators, whether there are any tabs in the buffer that

// display_map.rs:L6:C006
// //! we display as spaces and where to display custom blocks (like diagnostics).

// display_map.rs:L7:C007
// //! Seems like a lot? That's because it is. [`DisplayMap`] is conceptually made up

// display_map.rs:L8:C008
// //! of several smaller structures that form a hierarchy (starting at the bottom):

// display_map.rs:L9:C009
// //! - [`InlayMap`] that decides where the [`Inlay`]s should be displayed.

// display_map.rs:L10:C010
// //! - [`FoldMap`] that decides where the fold indicators should be; it also tracks parts of a source file that are currently folded.

// display_map.rs:L11:C011
// //! - [`TabMap`] that keeps track of hard tabs in a buffer.

// display_map.rs:L12:C012
// //! - [`WrapMap`] that handles soft wrapping.

// display_map.rs:L13:C013
// //! - [`BlockMap`] that tracks custom blocks such as diagnostics that should be displayed within buffer.

// display_map.rs:L14:C014
// //! - [`DisplayMap`] that adds background highlights to the regions of text.

// display_map.rs:L15:C015
// //!   Each one of those builds on top of preceding map.

// display_map.rs:L16:C016
// //!

// display_map.rs:L17:C017
// //! ## Structure of the display map layers

// display_map.rs:L18:C018
// //!

// display_map.rs:L19:C019
// //! Each layer in the map (and the multibuffer itself to some extent) has a few

// display_map.rs:L20:C020
// //! structures that are used to implement the public API available to the layer

// display_map.rs:L21:C021
// //! above:

// display_map.rs:L22:C022
// //! - a `Transform` type - this represents a region of text that the layer in

// display_map.rs:L23:C023
// //!   question is "managing", that it transforms into a more "processed" text

// display_map.rs:L24:C024
// //!   for the layer above. For example, the inlay map has an `enum Transform`

// display_map.rs:L25:C025
// //!   that has two variants:

// display_map.rs:L26:C026
// //!     - `Isomorphic`, representing a region of text that has no inlay hints (i.e.

// display_map.rs:L27:C027
// //!       is passed through the map transparently)

// display_map.rs:L28:C028
// //!     - `Inlay`, representing a location where an inlay hint is to be inserted.

// display_map.rs:L29:C029
// //! - a `TransformSummary` type, which is usually a struct with two fields:

// display_map.rs:L30:C030
// //!   [`input: TextSummary`][`TextSummary`] and [`output: TextSummary`][`TextSummary`]. Here,

// display_map.rs:L31:C031
// //!   `input` corresponds to "text in the layer below", and `output` corresponds to the text

// display_map.rs:L32:C032
// //!   exposed to the layer above. So in the inlay map case, a `Transform::Isomorphic`'s summary is

// display_map.rs:L33:C033
// //!   just `input = output = summary`, where `summary` is the [`TextSummary`] stored in that

// display_map.rs:L34:C034
// //!   variant. Conversely, a `Transform::Inlay` always has an empty `input` summary, because it's

// display_map.rs:L35:C035
// //!   not "replacing" any text that exists on disk. The `output` is the summary of the inlay text

// display_map.rs:L36:C036
// //!   to be injected. - Various newtype wrappers for co-ordinate spaces (e.g. [`WrapRow`]

// display_map.rs:L37:C037
// //!   represents a row index, after soft-wrapping (and all lower layers)).

// display_map.rs:L38:C038
// //! - A `Snapshot` type (e.g. [`InlaySnapshot`]) that captures the state of a layer at a specific

// display_map.rs:L39:C039
// //!   point in time.

// display_map.rs:L40:C040
// //! - various APIs which drill through the layers below to work with the underlying text. Notably:

// display_map.rs:L41:C041
// //!   - `fn text_summary_for_offset()` returns a [`TextSummary`] for the range in the co-ordinate

// display_map.rs:L42:C042
// //!     space that the map in question is responsible for.

// display_map.rs:L43:C043
// //!   - `fn <A>_point_to_<B>_point()` converts a point in co-ordinate space `A` into co-ordinate

// display_map.rs:L44:C044
// //!     space `B`.

// display_map.rs:L45:C045
// //!   - A [`RowInfo`] iterator (e.g. [`InlayBufferRows`]) and a [`Chunk`] iterator

// display_map.rs:L46:C046
// //!     (e.g. [`InlayChunks`])

// display_map.rs:L47:C047
// //!   - A `sync` function (e.g. [`InlayMap::sync`]) that takes a snapshot and list of [`Edit<T>`]s,

// display_map.rs:L48:C048
// //!     and returns a new snapshot and a list of transformed [`Edit<S>`]s. Note that the generic

// display_map.rs:L49:C049
// //!     parameter on `Edit` changes, since these methods take in edits in the co-ordinate space of

// display_map.rs:L50:C050
// //!     the lower layer, and return edits in their own co-ordinate space. The term "edit" is

// display_map.rs:L51:C051
// //!     slightly misleading, since an [`Edit<T>`] doesn't tell you what changed - rather it can be

// display_map.rs:L52:C052
// //!     thought of as a "region to invalidate". In theory, it would be correct to always use a

// display_map.rs:L53:C053
// //!     single edit that covers the entire range. However, this would lead to lots of unnecessary

// display_map.rs:L54:C054
// //!     recalculation.

// display_map.rs:L55:C055
// //!

// display_map.rs:L56:C056
// //! See the docs for the [`inlay_map`] module for a more in-depth explanation of how a single layer

// display_map.rs:L57:C057
// //! works.

// display_map.rs:L58:C058
// //!

// display_map.rs:L59:C059
// //! [Editor]: crate::Editor

// display_map.rs:L60:C060
// //! [EditorElement]: crate::element::EditorElement

// display_map.rs:L61:C061
// //! [`TextSummary`]: multi_buffer::MBTextSummary

// display_map.rs:L62:C062
// //! [`WrapRow`]: wrap_map::WrapRow

// display_map.rs:L63:C063
// //! [`InlayBufferRows`]: inlay_map::InlayBufferRows

// display_map.rs:L64:C064
// //! [`InlayChunks`]: inlay_map::InlayChunks

// display_map.rs:L65:C065
// //! [`Edit<T>`]: text::Edit

// display_map.rs:L66:C066
// //! [`Edit<S>`]: text::Edit

// display_map.rs:L67:C067
// //! [`Chunk`]: language::Chunk

// display_map.rs:L154:C068
// /// Keys for tagging text highlights.

// display_map.rs:L155:C069
// ///

// display_map.rs:L156:C070
// /// Note the order is important as it determines the priority of the highlights, lower means higher priority

// display_map.rs:L159:C071
// // Note we want semantic tokens > colorized brackets

// display_map.rs:L160:C072
// // to allow language server highlights to work over brackets.

// display_map.rs:L163:C073
// // below is sorted lexicographically, as there is no relevant ordering for these aside from coming after the above

// display_map.rs:L206:C074
// /// Decides how text in a [`MultiBuffer`] should be displayed in a buffer, handling inlay hints,

// display_map.rs:L207:C075
// /// folding, hard tabs, soft wrapping, custom blocks (like diagnostics), and highlighting.

// display_map.rs:L208:C076
// ///

// display_map.rs:L209:C077
// /// See the [module level documentation](self) for more information.

// display_map.rs:L212:C078
// /// The buffer that we are displaying.

// display_map.rs:L215:C079
// /// Decides where the [`Inlay`]s should be displayed.

// display_map.rs:L217:C080
// /// Decides where the fold indicators should be and tracks parts of a source file that are currently folded.

// display_map.rs:L219:C081
// /// Keeps track of hard tabs in a buffer.

// display_map.rs:L221:C082
// /// Handles soft wrapping.

// display_map.rs:L223:C083
// /// Tracks custom blocks such as diagnostics that should be displayed within buffer.

// display_map.rs:L225:C084
// /// Regions of text that should be highlighted.

// display_map.rs:L227:C085
// /// Regions of inlays that should be highlighted.

// display_map.rs:L229:C086
// /// The semantic tokens from the language server.

// display_map.rs:L231:C087
// /// A container for explicitly foldable ranges, which supersede indentation based fold range suggestions.

// display_map.rs:L352:C088
// /// A `SemanticToken`, but positioned to an offset in a buffer, and stylized.

// display_map.rs:L376:C089
// // Important: obtain the snapshot BEFORE creating the subscription.

// display_map.rs:L377:C090
// // snapshot() may call sync() which publishes edits. If we subscribe first,

// display_map.rs:L378:C091
// // those edits would be captured but the InlayMap would already be at the

// display_map.rs:L379:C092
// // post-edit state, causing a desync.

// display_map.rs:L419:C093
// // Reverting to no companion, recompute the block map to clear spacers

// display_map.rs:L420:C094
// // and balancing blocks.

// display_map.rs:L445:C095
// // Note, throwing away the wrap edits because we defer spacer computation to the first render.

// display_map.rs:L481:C096
// // Sync folded buffers from RHS to LHS. Also clean up stale

// display_map.rs:L482:C097
// // entries: the block map doesn't remove buffers from

// display_map.rs:L483:C098
// // `folded_buffers` when they leave the multibuffer, so we

// display_map.rs:L484:C099
// // unfold any RHS buffers whose companion mapping is missing.

// display_map.rs:L710:C100
// /// Creates folds for the given creases.

// display_map.rs:L784:C101
// /// Removes any folds with the given ranges.

// display_map.rs:L814:C102
// /// Removes any folds whose ranges intersect any of the given ranges.

// display_map.rs:L942:C103
// /// Replaces the LSP folding-range creases for a single buffer.

// display_map.rs:L943:C104
// /// Converts the supplied buffer-anchor ranges into multi-buffer creases

// display_map.rs:L944:C105
// /// by mapping them through the appropriate excerpts.

// display_map.rs:L995:C106
// /// Removes all LSP folding-range creases for a single buffer.

// display_map.rs:L1003:C107
// /// Returns `true` when at least one buffer has LSP folding-range creases.

// display_map.rs:L1506:C108
// /// When true, LSP folding ranges are used via the crease map and the

// display_map.rs:L1507:C109
// /// indent-based fallback in `crease_for_buffer_row` is skipped.

// display_map.rs:L1648:C110
// /// Returns whether tree-sitter syntax highlighting should be used.

// display_map.rs:L1649:C111
// /// Returns `false` if any buffer with semantic token highlights has the "full" mode setting,

// display_map.rs:L1650:C112
// /// meaning LSP semantic tokens should replace tree-sitter highlighting.

// display_map.rs:L1711:C113
// // used by line_mode selections and tries to match vim behavior

// display_map.rs:L1737:C114
// /// Converts a buffer offset range into one or more `DisplayPoint` ranges

// display_map.rs:L1738:C115
// /// that cover only actual buffer text, excluding any inlay hint text that

// display_map.rs:L1739:C116
// /// falls within the range.

// display_map.rs:L1747:C117
// /// Converts a non-empty buffer range into one contiguous display range.

// display_map.rs:L1748:C118
// /// Inlays at either boundary are excluded, while inlays between selected

// display_map.rs:L1749:C119
// /// buffer characters are included.

// display_map.rs:L1777:C120
// /// Returns a converter that maps buffer offset ranges to `DisplayPoint`

// display_map.rs:L1778:C121
// /// ranges (as in [`Self::isomorphic_display_point_ranges_for_buffer_range`])

// display_map.rs:L1779:C122
// /// while reusing cursor state across calls. Use this when converting many

// display_map.rs:L1780:C123
// /// ranges in a single pass; the inputs must be supplied with non-decreasing

// display_map.rs:L1781:C124
// /// offsets so the underlying cursors only advance forward.

// display_map.rs:L1842:C125
// /// Returns text chunks starting at the given display row until the end of the file

// display_map.rs:L1858:C126
// /// Returns text chunks starting at the end of the given display row in reverse until the start of the file

// display_map.rs:L1915:C127
// // track the current underline style so that we can apply it to

// display_map.rs:L1916:C128
// // inlay hints within the diagnostic's span

// display_map.rs:L1927:C129
// // For color inlays, blend the color with the editor background

// display_map.rs:L1928:C130
// // if the color has transparency (alpha < 1.0)

// display_map.rs:L1996:C131
// /// Returns combined highlight styles (tree-sitter syntax + semantic tokens)

// display_map.rs:L1997:C132
// /// for a byte range within the specified buffer.

// display_map.rs:L1998:C133
// /// Returned ranges are 0-based relative to `buffer_range.start`.

// display_map.rs:L2319:C134
// /// Returns the indent length of `row` if it starts with a closing bracket.

// display_map.rs:L2389:C135
// // End byte of the smallest syntactic node enclosing `buffer_row`.

// display_map.rs:L2390:C136
// // Used to tell standalone top-level comments (which terminate the

// display_map.rs:L2391:C137
// // fold) apart from unindented content inside a multi-line string

// display_map.rs:L2392:C138
// // or block comment belonging to the folded node (which does not).

// display_map.rs:L2436:C139
// // Include newline and whitespace before closing delimiter,

// display_map.rs:L2437:C140
// // so it appears on the same display line as the fold placeholder

// display_map.rs:L2509:C141
// /// Given a `DisplayPoint`, returns another `DisplayPoint` corresponding to

// display_map.rs:L2510:C142
// /// the start of the buffer row that is a given number of buffer rows away

// display_map.rs:L2511:C143
// /// from the provided point.

// display_map.rs:L2512:C144
// ///

// display_map.rs:L2513:C145
// /// This moves by buffer rows instead of display rows, a distinction that is

// display_map.rs:L2514:C146
// /// important when soft wrapping is enabled.

// display_map.rs:L2580:C147
// /// A zero-indexed point in a text buffer consisting of a row and column adjusted for inserted blocks.

// display_map.rs:L2722:C148
// /// Maps buffer offset ranges to `DisplayPoint` ranges covering only buffer text

// display_map.rs:L2723:C149
// /// (excluding inlay text), reusing cursor state across calls.

// display_map.rs:L2724:C150
// ///

// display_map.rs:L2725:C151
// /// Created via [`DisplaySnapshot::display_point_converter`]. Each layer

// display_map.rs:L2726:C152
// /// (inlay -> fold -> tab -> wrap -> block) is backed by a forward-only cursor,

// display_map.rs:L2727:C153
// /// so it is most efficient when ranges are supplied with non-decreasing

// display_map.rs:L2728:C154
// /// offsets. If a range starts before the previous one ended, the cursors are

// display_map.rs:L2729:C155
// /// transparently reset so the result stays correct (at the cost of an extra

// display_map.rs:L2730:C156
// /// seek), which keeps the converter robust to overlapping inputs such as the

// display_map.rs:L2731:C157
// /// base and buffer word diffs of an inline modified hunk.

// display_map.rs:L2744:C158
// // The input went backward relative to where the cursors are

// display_map.rs:L2745:C159
// // positioned; reset them so they can seek freely.
