# Vim motion translation and external adapters

Rank 46 translates all 72 production functions in
`crates/vim/src/motion.rs` at Zed commit
`1ee5d079e0c70319134f3579db345be210b808bb`. The 3,398-line production
prefix is 114,931 bytes. The 2,291-line inline `mod test` is excluded,
as required by `top 200.txt`. All 149 production comments remain verbatim
in the indexed V ledger; adapted explanations also accompany the code.
The translation map covers eight macro invocations and all 55 action
registration closures, including deprecated Backspace/Space aliases.

## Executed local behavior

`Motion` dispatches every source variant and retains its distinct failure
rules. Forward finds and sneak return their optional result directly;
other fallible motions fail when the position is unchanged. Repeating a
find skips a zero-distance match once, and reversed repetition swaps the
direction while retaining each `before`/`after` flag. Rust's recursive
`Box<Motion>` becomes an owned zero-or-one `last_find` array.

The module implements horizontal and wrapped movement, buffer and display
row motion, persistent wrapped/x goals, inlay-aware clipping, word/subword
boundaries, byte-safe Unicode navigation, sentence/paragraph scanning,
line/document/percentage/column navigation, bracket and preprocessor
matching, comment delimiters, HTML-tag destination selection, unmatched
brackets, single-character finds, two-character sneak, window positions,
syntax-object navigation and indentation motion.

Operator range construction preserves the `w` end-of-line exception,
blank-line linewise result, forced-motion inclusive/exclusive inversion,
exclusive column-zero endpoint handling, end-of-paragraph inclusion,
linewise expansion and search-result unions. `expand_selection` mutates
only the resulting endpoints. Search completion restores visual-mode
selections before routing the motion. Vim dispatch removes pending find
operators, consumes count/forced state, chooses the correct mode-specific
sibling method, clears operators, and retains an unfinished surround target
with its original pre-count.

## Ownership

Compile with `v -ownership`. `Motion`, `DisplaySnapshot`, classifier strings,
action descriptors, operator targets and native commands are owners.
`MotionKind`, points, offsets, ranges, goals and anchors have only scalar
fields and remain copyable, corresponding to the Rust `Copy` values.

Every algorithm borrows `&DisplaySnapshot`; motion metadata and execution
borrow `&Motion`. Mutations use exclusive `mut` receivers. Passing a motion
to `Vim.motion` or `Vim.search_motion` consumes it. Repeated-find capture
and native command snapshots use explicit independent `clone()` calls.
The recursive payload belongs to its containing motion, with no fabricated
pointer, manual free or ownership-check suppression.

The 43 remaining method APIs are thin forwarding wrappers. Their implementation bodies
live in ordinary module functions with the same borrowed, mutable or consuming
parameters. The unmodified pinned compiler otherwise omits implicit cleanup
for methods in a non-main module because its ownership checker and C generator
use different qualified method names. This lowering ensures the translated
method locals and consumed arguments receive normal ownership cleanup. The
translation map records both each source method and its implementation helper;
`vim_motion_compiler_limitations.md` records the measured reproduction.
The owning `classifier_at(&snapshot, point)` accessor is an exported free
function so the caller also receives correct return-ownership metadata. All
internal classifier selection uses this explicit borrowed-receiver form.

The synchronous boundary scanner uses an exclusively borrowed `Boundary`
record in place of Rust's `&mut FnMut`. Its owned `WordClassifier` is selected
from `ClassifierSpan` at the **original cursor position**. Each repetition
retains that original classifier, even when scanning crosses another
language injection. The default classifier uses the snapshot's configured
word characters and the exact Rust Unicode alphanumeric property.

The source file does not create a shared entity or reference-counted
resource. Its borrowed editor/context calls are represented by synchronous
typed callbacks. A callback's numeric context ID only routes a call; it is
not a native owner. The caller must retain the external context for the
duration of that call. Any host that queues a consumed `VimCommand` must own
it until processing completes, and must separately retain its native editor.

The focused regression returns owning test-only Arc probes from an ordinary
factory function, then wraps real recursive
`Motion.move_point` calls. The forwarding helper releases its temporary clone
on both a successful result and an early `none` return; final scope exit
releases the allocation exactly once. This probe does not add a native owner
to any production motion type.

## Display-map and layout adapter

`new_snapshot` consumes its UTF-8 source string and snapshot options. It owns
byte-indexed scalar records, line starts, language-classifier spans, syntax
captures and excerpt coordinates. Its default `plain_projection` adapter
is an unfolded, unwrapped, monospace text view. Setting
`clip_at_line_ends: false` exposes the byte position after a line's final
character, as needed by operator/selection callers.

For real Zed display maps, install `ProjectionAdapter.project`. It receives
a borrowed immutable snapshot and a scalar `ProjectionRequest`, and returns
a scalar `ProjectionReply`. The host implements only APIs originating in
other Rust modules; source-local decisions remain in V.

| Projection operations | Required host behavior |
| --- | --- |
| `clip`, `clip_ignoring_line_ends`, `clip_at_line_end` | Respect UTF-8 boundaries, line-end policy, inlays, folds and bias. |
| `to_buffer`, `from_buffer` | Convert display and multibuffer byte-column points using the current map. |
| `max_point`, `line_len` | Return actual display extents, including wraps and folded headers. |
| `previous_line_boundary`, `next_line_boundary` | Return both the buffer point and display point for the logical boundary. |
| `relative_row` | Locate the start of the requested relative buffer row. |
| `to_fold`, `from_fold`, `clip_fold`, `fold_max`, `folded_header` | Supply the folded-row view used by local vertical navigation. |
| `x_for_point`, `column_for_x` | Use shaped proportional-font coordinates from `TextLayoutDetails.context_id`; preserve positive infinity. |
| `movement_up`, `movement_down` | Implement the editor movement primitive's preserved-column and clipping rules. |
| `anchor`, `jump` | Resolve stable anchors and invoke the sibling `normal/mark.rs` jump behavior. |
| `excerpt_start`, `excerpt_end` | Implement sibling movement's next/previous excerpt boundary primitive. |
| `buffer_line` | Resolve the current underlying buffer, clip the requested zero-based line and map an anchor back into an excerpt; set `present: false` if no excerpt contains it. |

`TextLayoutDetails` supplies scroll-top display coordinates, optional visible
rows, fractional scroll offset and vertical scroll margin. The native host
must capture these from one consistent display/layout snapshot. Window
top/middle/bottom arithmetic and margin decisions execute locally.

## Syntax and language snapshots

Parsing and Tree-sitter queries belong to other Rust modules. Populate the
owned `objects`, `brackets` and `html_tags` fields with captures projected
into the current multibuffer's UTF-8 byte offsets. `objects.start_depth`
retains the native query depth: method, comment and section motions enforce
their original limits of four, six and three. Section navigation sorts
captures and filters functions nested in the preceding class/function range.

`brackets` contains ordered opening and closing ranges from the native
snapshot. The local code applies quote filtering, enclosing/on-delimiter
selection, closest-distance selection, comment priorities, HTML special
cases and text-based fallback. The host must project buffer-local captures
into the matching excerpt, preserving the original capture order for ties.
`html_tags` contains the sibling object module's inner/outer surrounding-tag
ranges; local code chooses the source's opening/closing destination.
Plain text may provide empty capture arrays and still supports text-based
bracket and preprocessor matching. Empty arrays are not an implementation
of a missing configured parser: a native integration must populate captures
before invoking syntax-dependent motions.

Classifier spans use half-open byte ranges. Put the most specific active
language span first when ranges overlap; the first containing span wins.
Without a matching span, the global `word_characters` option applies.

All word/uppercase/lowercase/space properties come from Zed's Rust 1.100.0
toolchain (Unicode 18.0.0), not the operating system's Unicode database.
Smartcase retains the upstream distinction: Unicode Uppercase decides
whether a target is case sensitive, while candidate folding is **ASCII
only**. The generator and provenance record allow the tables to be reproduced.

## Vim and GPUI adapters

`VimHost.register_actions` takes ownership of all action descriptors. The
host registers callbacks that construct `ActionInput` and invoke
`Vim.dispatch_action`; default boolean/character payloads are false/zero.
Parameterized actions deny unknown serialized fields. Unit action aliases
are carried in the descriptors.

`VimHost.command` takes ownership of a `VimCommand`. The commands preserve
source order and carry the necessary motion, operator, selection ranges,
count and forced-motion flag. `normal_motion`, `visual_motion`,
`helix_normal_motion` and `helix_select_motion` belong to sibling Vim
modules. Selection mutation and operator lifecycle effects belong to
Editor/GPUI and the broader Vim state module. Their default handlers return
named missing-adapter errors; they never report a native operation completed.

The standalone example executes source-local motion logic without those
native hosts. It does not launch a graphical editor.
