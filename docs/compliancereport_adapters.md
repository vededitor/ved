# Compliance report translation

All report counters, unique PR counting, saturating subtraction, stable issue ordering, Markdown output, escaping and directory/file writes are implemented. `Report.write_markdown` consumes the report; read methods borrow it. `errors()` returns lifetime-bound references to the report's owned entries. The report owns all commit/review strings and vectors.

The sibling Git and checks modules are represented by `CommitDetails` and `ReviewResult`, carrying the already computed PR number, title, author display string, review classification, reason display string and optional reviewer display string. No GitHub queries or review decisions are fabricated by this report module. The host supplies these values after running those external services.

The Rust generic `ReportEntry<R>` display specializations are represented by one typed entry with an explicit review-kind enum. Formatting and filtering preserve the source distinctions between success, known missing reviews, and unknown errors. Filesystem operations use V's OS implementation.
