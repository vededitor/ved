// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright Zed Industries, Inc. Original production comments retained verbatim.
module inlayhints

// inlay_hints.rs:L162:C001
// /// Like `clear`, but only wipes tracking state for the given buffer IDs.

// inlay_hints.rs:L163:C002
// /// Hints belonging to other buffers are left intact so they are neither

// inlay_hints.rs:L164:C003
// /// re-fetched nor duplicated on the next `NewLinesShown`.

// inlay_hints.rs:L237:C004
// /// Checks inlay hint settings for enabled hint kinds and general enabled state.

// inlay_hints.rs:L238:C005
// /// Generates corresponding inlay_map splice updates on settings changes.

// inlay_hints.rs:L239:C006
// /// Does not update inlay hint cache state on disabling or inlay hint kinds change: only reenabling forces new LSP queries.

// inlay_hints.rs:L246:C007
// // If the setting for inlay hints has changed, update `enabled`. This condition avoids inlay

// inlay_hints.rs:L247:C008
// // hint visibility changes when other settings change (such as theme).

// inlay_hints.rs:L248:C009
// //

// inlay_hints.rs:L249:C010
// // Another option might be to store whether the user has manually toggled inlay hint

// inlay_hints.rs:L250:C011
// // visibility, and prefer this. This could lead to confusion as it means inlay hint

// inlay_hints.rs:L251:C012
// // visibility would not change when updating the setting if they were ever toggled.

// inlay_hints.rs:L796:C013
// /// Updates inlay hints for the visible ranges of the singleton buffer(s).

// inlay_hints.rs:L797:C014
// /// Based on its parameters, either invalidates the previous data, or appends to it.

// inlay_hints.rs:L1365:C015
// // Keep the visible inlays themselves (not only their ids): already displayed hints

// inlay_hints.rs:L1366:C016
// // take part in the bias normalization below.

// inlay_hints.rs:L1388:C017
// // If we've received hints from the cache, it means `invalidate_cache` had invalidated whatever possible there,

// inlay_hints.rs:L1389:C018
// // and most probably there are no more hints with IDs from `visible_inlay_hint_ids` in the cache.

// inlay_hints.rs:L1390:C019
// // So, if we hover such hints, no resolve will happen.

// inlay_hints.rs:L1391:C020
// //

// inlay_hints.rs:L1392:C021
// // Another issue is in the fact that changing one buffer may lead to other buffers' hints changing, so more cache entries may be removed.

// inlay_hints.rs:L1393:C022
// // Hence, clear all excerpts' hints in the multi buffer: later, the invalidated ones will re-trigger the LSP query, the rest will be restored

// inlay_hints.rs:L1394:C023
// // from the cache.

// inlay_hints.rs:L1403:C024
// // When invalidating, this task removes ALL visible hints for the buffer

// inlay_hints.rs:L1404:C025
// // but only adds back hints for its own chunk ranges. Chunks fetched by

// inlay_hints.rs:L1405:C026
// // other concurrent tasks (e.g., a scroll task that completed before this

// inlay_hints.rs:L1406:C027
// // edit task) would have their hints removed but remain marked as "already

// inlay_hints.rs:L1407:C028
// // fetched" in hint_chunk_fetching, preventing re-fetch on the next

// inlay_hints.rs:L1408:C029
// // NewLinesShown. Fix: retain only chunks that this task has results for.

// inlay_hints.rs:L1416:C030
// // Already displayed hints that survive this splice: `added_hints` keeps them from

// inlay_hints.rs:L1417:C031
// // being re-inserted, so they must take part in the shared-bias decision explicitly.

// inlay_hints.rs:L1434:C032
// // Flatten all servers' hints of the fetched chunks. Each chunk result contains

// inlay_hints.rs:L1435:C033
// // every server's cached hints for it, and colocated hints always share a chunk.

// inlay_hints.rs:L1480:C034
// // `splice_inlays` drops removed ids from `added_hints`: remember the kinds to

// inlay_hints.rs:L1481:C035
// // restore, falling back to the fetched copy's kind if the id was not tracked.

// inlay_hints.rs:L1500:C036
// // Ids that must not be inserted from `new_hints`: re-biased inlays are re-inserted

// inlay_hints.rs:L1501:C037
// // separately, and each id is inserted at most once per batch.

// inlay_hints.rs:L1507:C038
// // Already displayed hints go first, so they claim the (offset, text) dedup slot and

// inlay_hints.rs:L1508:C039
// // suppress identical copies from other servers, independently of the servers'

// inlay_hints.rs:L1509:C040
// // iteration order. The sort is stable: the relative order of the rest is preserved.

// inlay_hints.rs:L1518:C041
// // Hidden kinds must not claim a dedup slot, or they could suppress a visible

// inlay_hints.rs:L1519:C042
// // identical hint from another server.

// inlay_hints.rs:L1523:C043
// // Deduplicate identical hints from different servers by (offset, text),

// inlay_hints.rs:L1524:C044
// // independently of the anchor bias.

// inlay_hints.rs:L1538:C045
// // Skip already shown hints; `added_hints` is updated after the splice.

// inlay_hints.rs:L1546:C046
// // Re-biased displayed hints go first: at equal positions `InlayMap::splice` places

// inlay_hints.rs:L1547:C047
// // later insertions after earlier ones, so they keep preceding the new hints.

// inlay_hints.rs:L1579:C048
// // Register insertions only after the splice, which drops every removed id from

// inlay_hints.rs:L1580:C049
// // `added_hints`, including re-biased hints re-inserted under the same id.

// inlay_hints.rs:L1590:C050
// /// Makes all hints at the same buffer offset share one bias: `Right` on conflict,

// inlay_hints.rs:L1591:C051
// /// otherwise their common bias. Fetched hints are re-biased in place.

// inlay_hints.rs:L1592:C052
// ///

// inlay_hints.rs:L1593:C053
// /// Returns the displayed inlays at offsets that switched to `Right`, already re-biased

// inlay_hints.rs:L1594:C054
// /// and in their current display order. They must be removed and re-inserted before

// inlay_hints.rs:L1595:C055
// /// the fetched hints, so they keep preceding them at equal positions.
