// SPDX-License-Identifier: GPL-3.0-or-later
// Complete production-comment ledger from the pinned source.
module golang

// Rust crates/languages/src/go.rs:278
// // Gopls returns nested fields and methods as completions.

// Rust crates/languages/src/go.rs:279
// // To syntax highlight these, combine their final component

// Rust crates/languages/src/go.rs:280
// // with their detail.

// Rust crates/languages/src/go.rs:611
// // A row may declare several string fields (e.g. `{ name: "x", label: "y" }`), so

// Rust crates/languages/src/go.rs:612
// // the query emits one `@_field_name` + `@run` pair per field, in source order.

// Rust crates/languages/src/go.rs:613
// //

// Rust crates/languages/src/go.rs:614
// // When the loop body calls `t.Run(tc.<field>, ...)`, `@_field_check` names that

// Rust crates/languages/src/go.rs:615
// // field; pick the pair whose `@_field_name` matches it. Without a `@_field_check`

// Rust crates/languages/src/go.rs:616
// // (e.g. map-keyed tables) the first pair wins.

// Rust crates/languages/src/go.rs:629
// // `@run` and `@_table_test_case_name` tag the same string literal, so the chosen

// Rust crates/languages/src/go.rs:630
// // run's text is the case name.

// Rust crates/languages/src/go.rs:675
// // Prefer the relative form `./my-nested-package/is-here` over

// Rust crates/languages/src/go.rs:676
// // absolute path, because it's more readable in the modal, but

// Rust crates/languages/src/go.rs:677
// // the absolute path also works.

// Rust crates/languages/src/go.rs:697
// // Walk dirtree up until getting the first go.mod file
