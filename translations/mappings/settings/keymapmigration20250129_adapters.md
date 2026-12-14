# January 29, 2025 keymap migration

This module translates all four production transformations, 49 array rules,
11 object-unwrapping rules, seven string-action rules, two context keys, and
11 original comments from rank 929 at the pinned Zed revision. Source comments
are retained beside their logic or in `source_comments.v` with source lines.

`Query` and `QueryMatch` are the typed boundary to tree-sitter. A caller supplies
capture-name indexes and the first matching node byte ranges, exactly the inputs
used by the Rust functions. The actual matching of the four sibling query patterns
is external; `keymap_patterns` preserves their dispatch order. All map lookup,
substitution, optional capture checks and UTF-8 byte-boundary checks execute in V.
Neither malformed captures nor unknown actions manufacture replacements.

The source text, query and captures are borrowed with `&`; returned replacement
strings are independent owned data. Ranges are copyable scalar values. HashMap
iteration order is immaterial for the two context replacements because both
orders produce the same prefix transformation, including the longer key.

Focused tests cover every mapping, missing captures, unchanged contexts and invalid
UTF-8 spans. Imported positive and negative ownership programs check borrowed
source reuse and rejection of a consumed replacement.
