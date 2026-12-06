# Modeline settings translation

This module translates all production logic in `crates/language/src/modeline.rs` at `1ee5d079e0c70319134f3579db345be210b808bb` (rank 495). Both Emacs forms, both Vim forms, their search precedence, Unicode whitespace, escaped colons, variable continuations, strict nonzero u32 values, boolean flags, and unknown variables are implemented locally. The two fixed source regexes are represented by deterministic scanners; no missing module adapters are needed.

Rust borrowed line slices become synchronous `&[]string`/`&string` inputs. Settings and extra variable values own their strings and arrays, options preserve the distinction between an absent value and false/empty values, and clone creates independent owned data. Returned settings therefore remain valid independently of input lines. Apostrophe lifetimes are not needed because no borrowed value escapes.

Production comments are retained verbatim in `source_comments.v`. The source map records every production function and comment. Behavior tests cover source examples plus numeric boundaries, Unicode whitespace, precedence, prefix/suffix termination, continuations, escaped colons, and independent clones. Imported ownership controls check borrowed input reuse and reject use after a settings value moves.
