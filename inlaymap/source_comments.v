// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright Zed Industries, Inc. Original production comments retained verbatim.
module inlaymap

// inlay_map.rs:L1:C001
// //! The inlay map. See the [`display_map`][super] docs for an overview of how the inlay map fits

// inlay_map.rs:L2:C002
// //! into the rest of the [`DisplayMap`][super::DisplayMap]. Much of the documentation for this

// inlay_map.rs:L3:C003
// //! module generalizes to other layers.

// inlay_map.rs:L4:C004
// //!

// inlay_map.rs:L5:C005
// //! The core of this module is the [`InlayMap`] struct, which maintains a vec of [`Inlay`]s, and

// inlay_map.rs:L6:C006
// //! [`InlaySnapshot`], which holds a sum tree of [`Transform`]s.

// inlay_map.rs:L32:C007
// /// Decides where the [`Inlay`]s should be displayed.

// inlay_map.rs:L33:C008
// ///

// inlay_map.rs:L34:C009
// /// See the [`display_map` module documentation](crate::display_map) for more information.

// inlay_map.rs:L81:C010
// /// Summary of the text before inlays have been applied.

// inlay_map.rs:L83:C011
// /// Summary of the text after inlays have been applied.

// inlay_map.rs:L232:C012
// /// text, char bitmap, tabs bitmap

// inlay_map.rs:L244:C013
// /// Whether the inlay should be customly rendered.

// inlay_map.rs:L287:C014
// // If we're already at the transform boundary, skip to the next transform

// inlay_map.rs:L294:C015
// // Determine split index handling edge cases

// inlay_map.rs:L441:C016
// // Determine split index handling edge cases

// inlay_map.rs:L445:C017
// // Need to take at least one character to make progress

// inlay_map.rs:L605:C018
// // Fast path: without inlays, the InlayMap is a passthrough, so rebuild a single

// inlay_map.rs:L606:C019
// // isomorphic transform and forward buffer edits as inlay edits verbatim.

// inlay_map.rs:L643:C020
// // Remove all the inlays and transforms contained by the edit.

// inlay_map.rs:L648:C021
// // Push the unchanged prefix.

// inlay_map.rs:L686:C022
// // Apply the rest of the edit.

// inlay_map.rs:L698:C023
// // If the next edit doesn't intersect the current isomorphic transform, then

// inlay_map.rs:L699:C024
// // we can push its remainder.

// inlay_map.rs:L749:C025
// // Avoid inserting empty inlays.

// inlay_map.rs:L982:C026
// /// Converts a buffer offset range into one or more `InlayOffset` ranges that

// inlay_map.rs:L983:C027
// /// cover only the actual buffer text, skipping any inlay hint text that falls

// inlay_map.rs:L984:C028
// /// within the range. When there are no inlays the returned vec contains a

// inlay_map.rs:L985:C029
// /// single element identical to the input mapped into inlay-offset space.

// inlay_map.rs:L1401:C030
// /// Forward-only cursor that maps buffer-offset ranges to the inlay-point ranges

// inlay_map.rs:L1402:C031
// /// covering only actual buffer text (excluding inlay text), reusing its tree

// inlay_map.rs:L1403:C032
// /// position across calls.

// inlay_map.rs:L1404:C033
// ///

// inlay_map.rs:L1405:C034
// /// This is the streaming equivalent of

// inlay_map.rs:L1406:C035
// /// [`InlaySnapshot::buffer_offset_to_inlay_ranges`] composed with

// inlay_map.rs:L1407:C036
// /// [`InlaySnapshot::to_point`]. Because the cursor only seeks forward, callers

// inlay_map.rs:L1408:C037
// /// must provide ranges with non-decreasing offsets.

// inlay_map.rs:L1415:C038
// /// Resets the cursor to the start so it can seek backward again.

// inlay_map.rs:L1453:C039
// // Leave the cursor on the transform containing `range.end`

// inlay_map.rs:L1454:C040
// // rather than advancing past it, so a subsequent call with a

// inlay_map.rs:L1455:C041
// // larger (but possibly same-transform) start does not seek

// inlay_map.rs:L1456:C042
// // backward.
