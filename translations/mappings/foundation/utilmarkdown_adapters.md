# Markdown utilities translation

This module translates `crates/util/src/markdown.rs` at pinned Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`, rank 794 in `top800.txt`.
All nine production functions are implemented. Original production comments,
including the Apache attribution for the CommonMark formatting algorithms, are
retained in `utilmarkdown/source_comments.v`.

## Ownership

`MarkdownString` owns its string and provides an explicit independent clone.
Formatting methods and immediate parsing functions borrow their arguments.
Their returned strings are independently owned.

Rust's retained `&str` formatting wrappers and URL slices are represented by
owned immutable snapshots in V. The unmodified V compiler at revision
`d2e47e499b4ebf28bb09d06db79230c9e8dd38ac` accepted a wrapper containing a reference
to a local string escaping its lifetime. Consequently, these public wrappers
retain no references to caller storage. `new_escaped`, `new_inline_code`,
`new_code_block`, and `split_local_url_fragment` borrow input strings and copy
them once into their owners. Direct wrapper construction can instead consume
an owned string. This adds allocation compared with Rust's borrowed wrappers,
while preserving all formatting and parsing results. The behavior tests verify
both that callers retain their input and that returned wrappers survive their
source's destruction or replacement.

Move and active-borrow rejection fixtures exercise `MarkdownString`; the
positive fixture checks independent cloning and borrowed formatting. No unsafe
escape, compiler modification, or ownership-check suppression is used.

## Character and formatter services

V's `strings.Builder` replaces Rust's `Formatter`. Writes target an owned
in-memory string, so formatting errors from external sinks are not applicable.
URI scheme parsing and checked `u32` decimal parsing are implemented locally.

`unicode.v` reuses the repository's verified Rust 1.100.0 / Unicode 18.0.0
alphanumeric and lowercasing tables from `devcontainer/unicode.v`. This retains
Alphabetic combining marks and the first scalar of a multi-scalar lowercase
mapping, matching `char::to_lowercase().next()`. Provenance and the MIT notice
remain in `docs/devcontainer_unicode.json` and
`docs/licenses/rust_unicode_MIT.txt`. Unicode whitespace uses V's equivalent
White_Space classification. There are no missing external-service placeholders.

## Validation

Validated using unmodified V 0.5.3 d2e47e4 with `-ownership -gc none`.
The complete production module builds with `-no-skip-unused`. Seven behavior
groups cover slugs, local fragments, numeric source positions, Markdown
escaping, inline code, fenced code, and retained storage lifetime. Two negative
fixtures reject moved owners and moves during an active borrow; one imported
positive fixture exercises the supported ownership flow.
