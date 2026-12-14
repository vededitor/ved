// SPDX-License-Identifier: GPL-3.0-or-later
// All comments in the pinned rank-48 production source.
// Adapted comments also accompany the executable V logic.
module openaicompletion

// completion.rs:L34:C001
// /// Translates the request's `Speed` into the corresponding OpenAI service tier.

// completion.rs:L35:C002
// /// `Standard` leaves the field unset so that the project's default tier applies.

// completion.rs:L44:C003
// /// Omitting effort enables reasoning on Sol/Luna/Terra, which then reject temperature.

// completion.rs:L102:C004
// // Including whitespace-only user messages can cause error with OpenAI compatible APIs

// completion.rs:L103:C005
// // See https://github.com/zed-industries/zed/issues/40097

// completion.rs:L266:C006
// /// `compaction_state_owner` identifies the backend this request will be sent

// completion.rs:L267:C007
// /// to for the purpose of replaying provider-native compaction state. Multiple

// completion.rs:L268:C008
// /// backends share this conversion, but their encrypted compaction items are

// completion.rs:L269:C009
// /// not interchangeable, so only state owned by this id is replayed; state

// completion.rs:L270:C010
// /// owned by any other backend falls back to replaying the full transcript.

// completion.rs:L310:C011
// // Collect the initial prompt separately so a compaction window cannot

// completion.rs:L311:C012
// // discard it. Later instructions must retain their position.

// completion.rs:L398:C013
// // Match Codex: the current system prompt precedes even a replayed

// completion.rs:L399:C014
// // compaction window, which is passed through unchanged.

// completion.rs:L479:C015
// // The canonical replacement window already encodes all

// completion.rs:L480:C016
// // context retained at the compaction point, so everything

// completion.rs:L481:C017
// // accumulated before it -- earlier input items, earlier parts

// completion.rs:L482:C018
// // of this same message, and replay bookkeeping -- is

// completion.rs:L483:C019
// // superseded and must not be resent. When a transcript

// completion.rs:L484:C020
// // contains multiple compactions, each later window supersedes

// completion.rs:L485:C021
// // the previous one, so the last compaction wins. State owned

// completion.rs:L486:C022
// // by another backend yields `None`, in which case we fall

// completion.rs:L487:C023
// // back to replaying the full transcript.

// completion.rs:L765:C024
// /// The backend whose infrastructure produced this stream; stamped on any

// completion.rs:L766:C025
// /// compaction state it emits so replay is limited to the same backend.

// completion.rs:L1138:C026
// // A compaction item that was added but never done means the server

// completion.rs:L1139:C027
// // already pruned its context, but we never received the canonical

// completion.rs:L1140:C028
// // replacement window. Continuing as if the turn succeeded would

// completion.rs:L1141:C029
// // leave the conversation unable to continue coherently.
