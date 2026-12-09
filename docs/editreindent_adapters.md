# Streaming reindentation translation

Rank 885 preserves indent-kind selection, signed space/tab differences, blank-line filtering, consensus and inconsistent-line fallback, separate first/rest deltas, immediate non-whitespace emission, buffering of incomplete leading whitespace, zero-clamped outdents, and verbatim whitespace-only lines. UTF-8 content is copied byte-for-byte; indentation characters are the same one-byte spaces or tabs as Rust.

IndentDelta, LineIndent and IndentPair are Copy values. Reindenter is an exclusive Owned stream state. push borrows its input; finish and drain take a mutable borrow of the state. Returned output strings own their storage. compute_rest_indent_delta consumes its vector adapter for Rust IntoIterator. Rust's signed pointer-sized delta is represented by i64 on the supported 64-bit target.

LineIndent is a typed value adapter for the missing language module, with the source tabs, spaces and line_blank fields. The indentation algorithm is implemented here; the adapter does not defer any selected logic. Original production comments are retained verbatim in source_comments.v and local comments explain the V ownership representation.
