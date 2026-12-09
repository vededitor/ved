# Snippet parser translation

Rank 883 preserves the complete selected parser: numeric tabstop ordering, repeated and nested ranges, explicit final tabstop, implicit final-stop deduplication, first-definition choices, escape rules, malformed delimiters and integer overflow. Ranges count UTF-8 bytes, as Rust String does. The source contract is a valid UTF-8 string, matching Rust str.

Public parse borrows its input and returns independently owned text, tabstops and choices. Private parser helpers use byte offsets into that borrowed input instead of returning suffix references. Their mutable ParseState owns output strings and the tabstop map. Values are cloned explicitly when extracting the ordered map into the result because a borrowed V map lookup cannot transfer its value. Snippet and TabStop implement IClone; callers must request duplication explicitly.

No missing application service is required. The native BTreeMap ordering is represented by sorting owned integer keys. usize/isize are represented by u64/i64 for the supported 64-bit target. The source Rust test module is replaced by focused behavior tests. Original production comments are retained in source_comments.v beside the adapted parser explanations.
