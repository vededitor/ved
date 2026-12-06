module filterlanguages

// Original production comment tokens, including Rust intra-doc links.
/*
//! `ep filter-languages` implementation.
//!
//! This command filters a JSONL dataset to include only examples where the
//! cursor is in a file of a specified programming language.
//!
//! # Usage
//!
//! ```text
//! ep filter-languages [input.jsonl] --languages rust,python,go
//! ```
//!
//! # Language Detection
//!
//! Language is detected based on file extension of the `cursor_path` field.
//! The extension-to-language mapping is built from the embedded language
//! config files in the `grammars` crate.
// Dev builds read grammars' language configs from the checkout at runtime
// instead of embedding them, so no build-time path is baked into the binary.
/// `ep filter-languages` CLI args.
/// Comma-separated list of languages to include
/// Comma-separated list of file extensions to include (without leading dot)
/// List all available languages and their extensions
/// Show statistics about language distribution in the input
/// Include examples where language could not be detected
/// Show top N excluded file extensions after filtering
*/
