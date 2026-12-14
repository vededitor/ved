# Compliance report translation

All report counters, unique PR counting, saturating subtraction, stable issue ordering, Markdown output, escaping and directory/file writes are implemented. `Report.write_markdown` consumes the report; read methods borrow it. `errors()` returns lifetime-bound references to the report's owned entries. The report owns all commit/review strings and vectors.

`ReportSummary` explicitly implements `Owned`: its scalar counters do not make the Rust record Copy. The source `ReportReviewSummary` enum is also non-Copy, so V represents it with an owning `ReportReviewSummary` wrapper whose `kind` is `ReportReviewSummaryKind`. Read the result through `.kind`; passing either summary by value consumes it. The separate `IssueKind` tag remains copyable, matching Rust's explicit Copy derive.

The sibling Git and checks modules are represented by `CommitDetails` and `ReviewResult`, carrying the already computed PR number, title, author display string, review classification, reason display string and optional reviewer display string. No GitHub queries or review decisions are fabricated by this report module. The host supplies these values after running those external services.

The Rust generic `ReportEntry<R>` display specializations are represented by one typed entry with an explicit review-kind enum. Formatting and filtering preserve the source distinctions between success, known missing reviews, and unknown errors. Filesystem operations use V's OS implementation.

Focused coverage: six behavior groups, three ownership rejection fixtures (report, numeric summary and review-summary moves), and one positive imported control. The scalar cases reject reuse on the exact annotated diagnostic line. Validation uses unmodified V `f9a823fc87d0aaeb822ae0cb6bbb0303c3b9b770` with `-ownership -nocache -b c -cc gcc -gc none -no-parallel -W -no-skip-unused`.
