// SPDX-License-Identifier: GPL-3.0-or-later
module anthropiccompletion

// Production comments retained with pinned Rust source line numbers.

// Rust line 27:
// Packages a compaction block's opaque `encrypted_content` into provider

// Rust line 28:
// state owned by `owner`.

// Rust line 29:
//

// Rust line 30:
// Anthropic requires the metadata to be round-tripped verbatim, and only the

// Rust line 31:
// backend whose infrastructure produced it can make sense of it. The owner

// Rust line 32:
// recorded here is what [`provider_compaction_encrypted_content`] later

// Rust line 33:
// compares against, so it must identify that backend, not merely the wire

// Rust line 34:
// protocol.

// Rust line 46:
// Recovers the `encrypted_content` to round-trip from `state` if it is owned

// Rust line 47:
// by `owner`, or `None` when the state belongs to a different backend and the

// Rust line 48:
// summary should be replayed without it.

// Rust line 65:
// Collects one paused compaction stream into replacement context and usage.

// Rust line 66:
//

// Rust line 67:
// # Errors

// Rust line 68:
//

// Rust line 69:
// Returns an error when the stream fails, ends without finalized replacement

// Rust line 70:
// context, or reports that the provider abandoned compaction.

// Rust line 425:
// Only the last selection at this boundary governs the reply.

// Rust line 457:
// When caching is enabled, mark the static prefix (tools + system) with an

// Rust line 458:
// explicit long-TTL breakpoint, and let Anthropic's automatic top-level

// Rust line 459:
// cache_control handle the short-TTL conversation breakpoint. Anthropic

// Rust line 460:
// requires that longer TTLs appear earlier in the prefix, and the prefix

// Rust line 461:
// order is tools → system → messages, so long-TTL tools/system before a

// Rust line 462:
// short-TTL conversation breakpoint is a valid mix.

// Rust line 536:
// Opt into Anthropic's automatic prompt caching for the conversation

// Rust line 537:
// tail. Omitting `ttl` uses the default (short) TTL, which refreshes

// Rust line 538:
// for free on every cache hit — ideal for the rapidly-changing

// Rust line 539:
// conversation suffix.

// Rust line 590:
// `compaction_state_owner` identifies the backend whose infrastructure

// Rust line 591:
// produced this stream, so that any `encrypted_content` it emits is only

// Rust line 592:
// ever round-tripped back to that same backend.

// Rust line 704:
// Unlike summary text, `encrypted_content` arrives whole:

// Rust line 705:
// a later delta carries a complete replacement value, not

// Rust line 706:
// a chunk to append (Anthropic's own SDKs assign it, the

// Rust line 707:
// way they do thinking signatures).

// Rust line 725:
// Try to convert invalid (incomplete) JSON into

// Rust line 726:
// valid JSON that serde can accept, e.g. by closing

// Rust line 727:
// unclosed delimiters. This way, we can update the

// Rust line 728:
// UI with whatever has been streamed back so far.

// Rust line 749:
// A compaction block that closes without content is a

// Rust line 750:
// documented failed compaction, which the server treats

// Rust line 751:
// as a no-op: there is nothing to persist, and the

// Rust line 752:
// conversation continues on the uncompacted transcript.

// Rust line 830:
// Classifier timing does not identify which content triggered it.

// Rust line 846:
// Anthropic closes every content block before ending the

// Rust line 847:
// message, so an unclosed compaction block means the stream

// Rust line 848:
// was malformed and its finalized summary never arrived.

// Rust line 849:
// Consumers would otherwise see `Started` with no terminal

// Rust line 850:
// event and treat the compaction as still in progress.

// Rust line 884:
// Updates usage data by preferring counts from `new`.
