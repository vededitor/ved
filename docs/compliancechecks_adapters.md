# Commit compliance checks

Rank 349 translates all 16 production functions and both production comment tokens from `tooling/compliance/src/checks.rs`, lines 1–446, at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. Source comments remain inline. All success/failure descriptions, reviewer ordering and deduplication, API error paths, automated-change validation, review/comment/coauthor precedence, approval criteria, and report ordering execute in V.

## Logic and imported contracts

The checker first requires a pull request, except for a detected Zed Zippy automated commit. For a pull request it checks reviews, then approval comments, then authorized coauthors. Self-approval, absent users, insufficient author associations and non-approving content fail the same predicates as Rust. API failures propagate as the source's `Other` failure. Automated validation checks detected intent, metadata presence, bot identity, coauthor absence (including present-but-empty), signature presence/validity, changed line counts, and expected files in source order.

`CommitDetails`, authors, metadata and detected change values are typed owned snapshots supplied by the missing `git.rs` / `github.rs` modules. The author `display` string contains exactly the sibling formatter's output. Automated `actor` is the raw login; this module produces the `@login` reviewer display. The two imported automated kinds retain their pinned expected files and line counts. `GithubApiClient` is a required interface with fallible methods and no successful dummy implementations. Repository selection is fixed to Zed in this focused adapter contract.

## Ownership and concurrency

`Reporter` owns its commit list and a real `Arc[GithubService]`; the service owns the supplied interface implementation. Each in-flight report task gets its own Arc clone and owning commit snapshot. Report helpers borrow the reporter and commit. Snapshots cloned from map lookups remain independently owned. Report generation moves the reporter's fields, runs at most the requested number of native tasks, joins in input order, and releases the last client owner after completion. A scalar `ReportTask` wrapper accommodates the upstream compiler's direct array-of-thread clone code-generation limitation without patching V.

Rust's single-threaded `Rc` plus async buffering is adapted to shared Arc ownership and bounded native tasks. The GitHub adapter must support concurrent reads. Concurrency must be positive; zero is rejected rather than constructing a stalled buffered stream. These two integration requirements are explicit adaptations. The checker never performs GitHub mutations.

## Validation

Unmodified upstream V revision `929a437f0278ec29a60348bfc04f629b09c28b30` compiles all production declarations with `-ownership -nocache -no-parallel -cc gcc -gc none -no-skip-unused -shared`. Nine behavior groups pass: approval predicates, source precedence, coauthor filtering, missing metadata, API errors, unique reviewer formatting, all automated validation failures, automated success, ordered report results, and final shared-owner release. Two negative fixtures check a consumed commit and an escaping borrow; the positive Arc control checks shared ownership.
