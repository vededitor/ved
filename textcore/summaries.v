// SPDX-License-Identifier: GPL-3.0-or-later
// Modified V translation of Zed crates/text/src/text.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module textcore

// Explicit defaults replace Rust's Summary/Dimension trait associated methods.
pub fn fragment_text_summary_zero() FragmentTextSummary { return FragmentTextSummary{} }
pub fn insertion_fragment_key_zero() InsertionFragmentKey { return InsertionFragmentKey{} }
pub fn full_offset_zero() FullOffset { return FullOffset{} }
pub fn visible_offset_zero() int { return 0 }
pub fn locator_dimension_zero() ?Locator { return none }
pub fn versioned_full_offset_zero() VersionedFullOffset { return VersionedFullOffset{} }
pub fn insertion_fragment_insert_new(fragment &Fragment) InsertionFragment { return insertion_fragment(fragment) }
pub fn anchor_from_anchor(anchor Anchor) Anchor { return anchor }
pub fn point_from_anchor(anchor Anchor,snapshot &BufferSnapshot) Point { return snapshot.summary_for_anchor(anchor).point }
pub fn point_utf16_from_anchor(anchor Anchor,snapshot &BufferSnapshot) PointUtf16 { return snapshot.summary_for_anchor(anchor).point_utf16 }
pub fn offset_from_anchor(anchor Anchor,snapshot &BufferSnapshot) int { return snapshot.offset_for_anchor(anchor) }
