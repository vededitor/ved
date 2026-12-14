// SPDX-License-Identifier: GPL-3.0-or-later
module creasemap

// Original production comments, retained alongside their translated operations.
/// Returns the first Crease starting on the specified buffer row.
/// Metadata about a [`Crease`], that is used for serialization.
/// Implements `SeekTarget` for `Range<Anchor>` to enable seeking within a `SumTree` of `CreaseItem`s.
