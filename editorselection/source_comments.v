// SPDX-License-Identifier: GPL-3.0-or-later
// Original selection.rs production comments, indexed beside the V implementation map.
module editorselection

// selection.rs:L4:C001
// /// How a [`crate::actions::SelectNext`] or [`crate::actions::SelectPrevious`]

// selection.rs:L5:C002
// /// action originated.

// selection.rs:L6:C003
// ///

// selection.rs:L7:C004
// /// When started from a caret, whole-word matching is always enabled, compared

// selection.rs:L8:C005
// /// to when started from a selection, where the configured whole-word option is

// selection.rs:L9:C006
// /// used instead.

// selection.rs:L47:C007
// /// Changes selections using the provided mutation function. Changes to `self.selections` occur

// selection.rs:L48:C008
// /// immediately, but when run within `transact` or `with_selection_effects_deferred` other

// selection.rs:L49:C009
// /// effects of selection change occur at the end of the transaction.

// selection.rs:L60:C010
// /// Re-resolves selection anchors so they reference live buffer fragments.

// selection.rs:L61:C011
// ///

// selection.rs:L62:C012
// /// Deleted CRDT fragments remain as tombstones. An anchor associated with a

// selection.rs:L63:C013
// /// tombstone can resolve to the correct visible offset while causing later

// selection.rs:L64:C014
// /// insertions to be ordered on the wrong side of the cursor. Round-tripping

// selection.rs:L65:C015
// /// selections through their offsets creates fresh anchors associated with

// selection.rs:L66:C016
// /// live fragments.

// selection.rs:L67:C017
// ///

// selection.rs:L68:C018
// /// This does not emit selection effects, but it replaces pending selection

// selection.rs:L69:C019
// /// state with the resolved selections.

// selection.rs:L78:C020
// /// Defers the effects of selection change, so that the effects of multiple calls to

// selection.rs:L79:C021
// /// `change_selections` are applied at the end. This way these intermediate states aren't added

// selection.rs:L80:C022
// /// to selection history and the state of popovers based on selection position aren't

// selection.rs:L81:C023
// /// erroneously updated.

// selection.rs:L118:C024
// // This is needed to cover a corner case, if we just check for an existing

// selection.rs:L119:C025
// // selection in the fold range, having a cursor at the start of the fold

// selection.rs:L120:C026
// // marks it as selected. Non-empty selections don't cause this.

// selection.rs:L249:C027
// // Keep the selection range for each line

// selection.rs:L257:C028
// // Collapse to cursor at end of line

// selection.rs:L263:C029
// // Don't insert last one if it's a multi-line selection ending at the start of a line,

// selection.rs:L264:C030
// // so this action feels more ergonomic when paired with other selection operations

// selection.rs:L326:C031
// // can only fail due to I/O

// selection.rs:L346:C032
// // Ensure that the initial range is the last selection, as

// selection.rs:L347:C033
// // `MutableSelectionsCollection::select_ranges` makes the last selection

// selection.rs:L348:C034
// // the newest selection, which the editor then relies on as the primary

// selection.rs:L349:C035
// // cursor for scroll targeting. Without this, the last match would then

// selection.rs:L350:C036
// // be automatically focused when the user started editing the selected

// selection.rs:L351:C037
// // matches.

// selection.rs:L405:C038
// // When we're iterating matches backwards, the oldest match will actually be the furthest one in the buffer.

// selection.rs:L660:C039
// // manually select word at selection

// selection.rs:L663:C040
// // ignore if word is already selected

// selection.rs:L666:C041
// // only select word if start and end point belongs to same word

// selection.rs:L706:C042
// // don't put this call in the history

// selection.rs:L709:C043
// // scroll based on transformation done to the last selection created by the user

// selection.rs:L993:C044
// // Skip any bracket pair that is already covered by the

// selection.rs:L994:C045
// // selection so repeated uses of delimiters selection only

// selection.rs:L995:C046
// // evere expands outwards to the next pair.

// selection.rs:L1039:C047
// // If best is next to a bracket and current isn't, skip

// selection.rs:L1044:C048
// // Prefer smaller lengths unless best is inside and current isn't

// selection.rs:L1427:C049
// // `select` below resets the selections' granularity to `Character`, since it's the

// selection.rs:L1428:C050
// // funnel every wholesale selection replacement goes through. When extending, the

// selection.rs:L1429:C051
// // granularity established by the selection gesture that started the extension must

// selection.rs:L1430:C052
// // survive that reset instead of being overwritten by `pending_mode`.

// selection.rs:L1505:C053
// /// Re-publishes the current selections to collaborators immediately. The

// selection.rs:L1506:C054
// /// per-change broadcast in `selections_did_change` is skipped while the

// selection.rs:L1507:C055
// /// project is unshared, so when a project becomes shared this is called to

// selection.rs:L1508:C056
// /// re-establish this editor's cursor for peers, who would otherwise not see

// selection.rs:L1509:C057
// /// it until the next selection change.

// selection.rs:L1544:C058
// // Copy selections to primary selection buffer

// selection.rs:L1645:C059
// // Snippet choices can be shown even when the cursor is in whitespace.

// selection.rs:L1646:C060
// // Dismissing the menu with actions like backspace is handled by

// selection.rs:L1647:C061
// // invalidation regions.

// selection.rs:L1840:C062
// // Anchor the columnar rectangle in x pixels rather than byte columns so

// selection.rs:L1841:C063
// // rows with multi-byte characters (e.g. diacritics) stay visually aligned.

// selection.rs:L1844:C064
// // The mouse handlers encode drags past a line's end as extra columns

// selection.rs:L1845:C065
// // beyond the line length, in em layout widths (see

// selection.rs:L1846:C066
// // `PositionMap::point_for_position`). `x_for_display_point` clamps at

// selection.rs:L1847:C067
// // the line's width, so convert that overshoot back to pixels with the

// selection.rs:L1848:C068
// // same unit to keep the rectangle tracking the mouse past short lines.

// selection.rs:L2112:C069
// // Folded display coordinates would otherwise move anchor-based jump destinations.

// selection.rs:L2703:C070
// // If cursor is already at the end of the syntax node, continue searching

// selection.rs:L2705:C071
// // If cursor is already at the start of the syntax node, continue searching

// selection.rs:L2711:C072
// // If we found a string_content node, find the largest parent that is still string_content

// selection.rs:L2712:C073
// // Enables us to skip to the end of strings without taking multiple steps inside the string
