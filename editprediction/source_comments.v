// SPDX-License-Identifier: GPL-3.0-or-later
// Every indexed comment in the complete pinned production source is preserved.
module editprediction

// edit_prediction.rs:L117:C001
// /// Resets the edit prediction onboarding state.

// edit_prediction.rs:L119:C002
// /// Clears the edit prediction history.

// edit_prediction.rs:L124:C003
// /// Maximum number of events to track.

// edit_prediction.rs:L128:C004
// // ~2048 tokens or ~50% of typical prompt budget

// edit_prediction.rs:L158:C005
// /// Configuration for using the raw Zeta2 endpoint.

// edit_prediction.rs:L159:C006
// /// When set, the client uses the raw endpoint and constructs the prompt itself.

// edit_prediction.rs:L160:C007
// /// The version is also used as the Baseten environment name (lowercased).

// edit_prediction.rs:L258:C008
// /// An event with associated metadata for reconstructing buffer state.

// edit_prediction.rs:L281:C009
// // Events must be for the same buffer and be contiguous across included snapshots to be mergeable.

// edit_prediction.rs:L313:C010
// // If events come from the same source (both predicted or both manual) then

// edit_prediction.rs:L314:C011
// // we would have coalesced them already.

// edit_prediction.rs:L323:C012
// // Events near to the latest edit are not merged if their sources differ.

// edit_prediction.rs:L331:C013
// // Events that are distant from each other are not merged.

// edit_prediction.rs:L537:C014
// // This reduces the occurrence of UI thrash from replacing edits

// edit_prediction.rs:L538:C015
// //

// edit_prediction.rs:L539:C016
// // TODO: This is fairly arbitrary - should have a more general heuristic that handles multiple edits.

// edit_prediction.rs:L560:C017
// /// If true, the task is dropped immediately on cancel (cancelling the HTTP request).

// edit_prediction.rs:L561:C018
// /// If false, the task is awaited to completion so rejection can be reported.

// edit_prediction.rs:L565:C019
// /// A prediction from the perspective of a buffer.

// edit_prediction.rs:L613:C020
// /// Marks where the prompt's edit history ended. Sample data may only include

// edit_prediction.rs:L614:C021
// /// content the user produced after this point.

// edit_prediction.rs:L616:C022
// /// The seq of the first event this capture is expected to observe: the

// edit_prediction.rs:L617:C023
// /// event that was pending when the prediction was requested, or the next

// edit_prediction.rs:L618:C024
// /// event to be created if none was pending. Observing a later seq first

// edit_prediction.rs:L619:C025
// /// means events were lost while the prediction request was in flight.

// edit_prediction.rs:L621:C026
// /// The prompt's end snapshot within the event that was pending when the

// edit_prediction.rs:L622:C027
// /// prediction was requested, if any. The first observed event is trimmed

// edit_prediction.rs:L623:C028
// /// to its suffix after this snapshot.

// edit_prediction.rs:L628:C029
// /// Records the project's last event (pending or finalizing) into this

// edit_prediction.rs:L629:C030
// /// sample's future edit history. Returns false if the sample must be

// edit_prediction.rs:L630:C031
// /// dropped because its future history can't be captured accurately.

// edit_prediction.rs:L645:C032
// // Events were finalized before this capture was enqueued,

// edit_prediction.rs:L646:C033
// // so events are missing from the future history.

// edit_prediction.rs:L691:C034
// /// Project-wide monotonic sequence number identifying this event.

// edit_prediction.rs:L780:C035
// /// The portion of this event that happened after `boundary_snapshot`, or

// edit_prediction.rs:L781:C036
// /// None if the buffer hasn't changed since.

// edit_prediction.rs:L1538:C037
// // TODO [zeta2] init with recent paths

// edit_prediction.rs:L1865:C038
// // can't hold &mut project_state ref across report_changes_for_buffer_call

// edit_prediction.rs:L1930:C039
// // in case items have accumulated after failure

// edit_prediction.rs:L2029:C040
// // The prediction was obliterated by a huge edit;

// edit_prediction.rs:L2030:C041
// // kept-rate against it would be meaningless and the

// edit_prediction.rs:L2031:C042
// // region would blow the body size cap.

// edit_prediction.rs:L2591:C043
// // If this task was cancelled before the throttle timeout expired,

// edit_prediction.rs:L2592:C044
// // do not perform a request. Also skip if another task already

// edit_prediction.rs:L2593:C045
// // proceeded since we were enqueued (duplicate).

// edit_prediction.rs:L2604:C046
// // Another request has been already sent since this was enqueued

// edit_prediction.rs:L2626:C047
// // When a prediction completes, remove it from the pending list, and cancel

// edit_prediction.rs:L2627:C048
// // any pending predictions that were enqueued before it.

// edit_prediction.rs:L2791:C049
// // Cloud rejects these requests too; skipping them avoids futile round trips.

// edit_prediction.rs:L3252:C050
// // Fall back to the legacy KV entry captured when the store was

// edit_prediction.rs:L3253:C051
// // created, preserving existing users' choices without per-request

// edit_prediction.rs:L3254:C052
// // database reads.

// edit_prediction.rs:L3485:C053
// // To make this backwards compatible with older versions of Zed, we

// edit_prediction.rs:L3486:C054
// // check if the user has seen the previous Edit Prediction Onboarding

// edit_prediction.rs:L3487:C055
// // before, by checking the data collection choice which was written to

// edit_prediction.rs:L3488:C056
// // the database once the user clicked on "Accept and Enable"

// edit_prediction.rs:L3515:C057
// /// Returns whether the user is set up to use Zed's hosted edit predictions but their plan

// edit_prediction.rs:L3516:C058
// /// doesn't include them. Other providers, including Ollama and OpenAI-compatible servers that

// edit_prediction.rs:L3517:C059
// /// run Zeta, don't go through Zed's servers and are unaffected.

// edit_prediction.rs:L3523:C060
// /// Returns whether Zed's edit predictions should be treated as turned off: the user's plan

// edit_prediction.rs:L3524:C061
// /// doesn't include them and Zed is only their provider by default. Users who explicitly chose

// edit_prediction.rs:L3525:C062
// /// Zed keep the status bar button, which explains why predictions aren't available.

// edit_prediction.rs:L3551:C063
// // Accepted predictions are metered per billing period, so a nonzero count identifies users

// edit_prediction.rs:L3552:C064
// // who were actually relying on edit predictions rather than just having the default provider.

// edit_prediction.rs:L3566:C065
// // Recorded when shown rather than when dismissed, so users see this once even if they

// edit_prediction.rs:L3567:C066
// // never interact with it.
