module lspservertree

// Original Rust production comments, with exact source-line attribution.
// Rust line 1
//! This module defines an LSP Tree.
// Rust line 2
//!
// Rust line 3
//! An LSP Tree is responsible for determining which language servers apply to a given project path.
// Rust line 4
//!
// Rust line 5
//! ## RPC
// Rust line 6
//! LSP Tree is transparent to RPC peers; when clients ask host to spawn a new language server, the host will perform LSP Tree lookup for provided path; it may decide
// Rust line 7
//! to reuse existing language server.
// Rust line 47
/// A node in language server tree represents either:
// Rust line 48
/// - A language server that has already been initialized/updated for a given project
// Rust line 49
/// - A soon-to-be-initialized language server.
// Rust line 53
/// Describes a request to launch a language server.
// Rust line 57
/// Path to the root directory of a subproject.
// Rust line 64
/// Returns a language server ID for this node if there is one.
// Rust line 65
/// Returns None if this node has not been initialized yet or it is no longer in the tree.
// Rust line 70
/// Returns a language server ID for this node if it has already been initialized; otherwise runs the provided closure to initialize the language server node in a tree.
// Rust line 71
/// May return None if the node no longer belongs to the server tree it was created in.
// Rust line 84
/// Returns a language server name as the language server adapter would return.
// Rust line 141
/// Get all initialized language server IDs for a given path.
// Rust line 155
/// Get all language server root points for a given path and language; the language servers might already be initialized at a given path.
// Rust line 238
// Find out what the root location of our subproject is.
// Rust line 239
// That's where we'll look for language settings (that include a set of language servers).
// Rust line 299
// After starting all the language servers, reorder them to reflect the desired order
// Rust line 300
// based on the settings.
// Rust line 301
//
// Rust line 302
// This is done, in part, to ensure that language servers loaded at different points
// Rust line 303
// (e.g., native vs extension) still end up in the right order at the end, rather than
// Rust line 304
// it being based on which language server happened to be loaded in first.
// Rust line 316
/// Server Tree is built up incrementally via queries for distinct paths of the worktree.
// Rust line 317
/// Results of these queries have to be invalidated when data used to build the tree changes.
// Rust line 318
///
// Rust line 319
/// The environment of a server tree is a set of all user settings.
// Rust line 320
/// Rebasing a tree means invalidating it and building up a new one while reusing the old tree where applicable.
// Rust line 321
/// We want to reuse the old tree in order to preserve as many of the running language servers as possible.
// Rust line 322
/// E.g. if the user disables one of their language servers for Python, we don't want to shut down any language servers unaffected by this settings change.
// Rust line 323
///
// Rust line 324
/// Thus, [`ServerTreeRebase`] mimics the interface of a [`ServerTree`], except that it tries to find a matching language server in the old tree before handing out an uninitialized node.
// Rust line 329
/// Remove nodes with a given ID from the tree.
// Rust line 369
/// All server IDs seen in the old tree.
// Rust line 421
// Inspect result of the query and initialize it ourselves before
// Rust line 422
// handing it off to the caller.
// Rust line 436
// Only compare settings that require server restart.
// Rust line 437
// Dynamic settings (settings.settings) can be updated via DidChangeConfiguration
// Rust line 438
// without restarting the server.
// Rust line 455
/// Returns IDs of servers that are no longer referenced (and can be shut down).
