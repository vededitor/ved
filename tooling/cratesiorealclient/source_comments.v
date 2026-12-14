// SPDX-License-Identifier: GPL-3.0-or-later
// Exact production comments from tooling/crates_io_client/src/real_crates_io_client.rs at pinned upstream revision.
module cratesiorealclient

// Rust line 17
// User agent and request rate requirements: https://crates.io/data-access

// Rust line 23
/// Reserving the send time before waiting makes concurrent requests queue up

// Rust line 24
/// behind each other instead of all waking at the same instant.

// Rust line 44
/// The request rate limit is enforced per client, so share a single client.

// Rust line 132
/// Adding and removing owners share their request and response bodies.

// Rust line 158
/// crates.io joins one sentence per added owner with commas, which crate

// Rust line 159
/// names, usernames, and team logins cannot contain.

// Rust line 210
/// A query string for the next page, which preserves the filters.
