# GPUI keymap context translation

Pinned source: `crates/gpui/src/keymap/context.rs`, rank 430, revision
`1ee5d079e0c70319134f3579db345be210b808bb`.

The V module implements context insertion with first-assignment precedence,
operating-system defaults, context parsing and formatting, predicate parsing
with the source precedence table, descendant/global-negation evaluation, depth
selection, structural superset checks and flattened logical formatting.
Unicode identifier and whitespace classification use V's Unicode properties,
including `Alphabetic` rather than just the letter categories.

Contexts and predicate trees are owned. Predicate children reside in owned
arrays, preserving unique tree ownership without raw pointers or shared mutable
nodes. Explicit `clone` creates an independent tree. `primary` and `secondary`
return named-lifetime views borrowing the original context. View accessors and
`get` return owned string snapshots rather than exposing interior optional
string references; the context stays borrowed while a view remains live.
Operating-system values are a typed placeholder for GPUI's enum.

For malformed context punctuation, the source recursive parser can fail to
advance. The V parser reports an explicit error, avoiding unbounded recursion;
valid input, including empty assigned values, retains the source behavior.
Predicate errors reject incomplete expressions and nonidentifier equality
operands. This module needs no native-service placeholders.

Focused tests cover context precedence and Unicode, all predicate operators,
hierarchy and global negation, syntax errors, formatting round trips, superset
relations, and owned tree cloning. Imported fixtures exercise valid borrowing
and reject reuse after moving a context.
