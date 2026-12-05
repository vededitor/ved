# Editor movement ownership translation

`editormovement` translates rank 225, `crates/editor/src/movement.rs`, at Zed
revision `1ee5d079e0c70319134f3579db345be210b808bb`. Its source map covers all
39 production functions and 121 comments in lines 1–1022. Inline Rust tests
are excluded. `source_comments.v` preserves the exact original comment corpus,
including examples and documentation; behavioral comments also accompany the
V code where useful.

## Local behavior

The module implements horizontal and vertical movement, byte and display-point
clipping decisions, soft-wrap and indentation toggles, word/subword starts and
ends, directional boundary searches and trails, greedy deletion boundaries,
paragraph and comment-paragraph navigation, excerpt navigation, and splitting
display ranges into their constituent nonempty lines plus the final range.

All movement decisions are local. The native contracts supply the imported
immutable buffer/display projections and platform text-layout operations. They
do not replace any of the 39 source algorithms. Vertical movement preserves
the source's horizontal goals, including wrapped goals and the right endpoint
of horizontal-range goals, and retries clipping with the opposite bias if a
block would otherwise skip past the intended line. Word and subword movement
retains the language classifier, punctuation-skipping rules, newline behavior,
hyphen word-character check, underscore boundaries, and Unicode case changes.

Greedy deletion first limits its range to the nearest strictly interior bracket
endpoint, then selects a whitespace run containing at least two Unicode scalar
values. Byte length and character count remain distinct. Comment paragraphs
require the source's comment scope and at least one Unicode alphanumeric
character, so decorative comment dividers do not join adjacent paragraphs.
Previous-comment movement skips the entire current comment paragraph.

## Imported contracts

| Contract | Native implementation requirements |
| --- | --- |
| `BufferApi` | Project immutable UTF-8 text into multi-buffer byte/point coordinates; supply indentation, blank-line checks, current language classifiers, scopes, bracket ranges, and excerpt lookup. All projections describe exactly the text owned by `BufferSnapshot`. |
| `ClassifierApi` | Preserve the language-specific character kind and whitespace, punctuation, and word-character queries. Methods are distinct because the source sometimes intentionally uses Rust Unicode whitespace instead of classifier whitespace. |
| `DisplayApi` | Provide folding, soft-wrap, inlay and block mapping, bias-aware clipping and conversions, logical line boundaries, native pixel layout, and anchor/excerpt validity. Default conversions and explicit-bias conversions are separate required methods. |
| `NativeResource` | Own the actual native text system, editor style, shared scroll anchor, and vertical scroll-margin state, and release each final owner. Identity is only an observation helper; ownership is the Arc handle. |

`TextLayoutDetails` retains all source layout inputs. Native layout executes on
its original UI thread. Rust `Rc<WindowTextSystem>` and shared scroll objects
become actual V Arc owners, with explicit clone and final-drop behavior. `Point`,
`DisplayPoint`, anchors, ranges, and selection goals are small copied values.
Concrete native adapter owners implement `Owned, Drop`; declaring a same-named
method on a copy-only mock does not enable V destruction. Native anchor
identities must retain the original buffer/excerpt identity and
original offset semantics.

Unicode character classification uses the repository's existing pinned Rust
Unicode 18 tables in `vimmotion`; no ASCII-only approximation is introduced.
Language-specific classification remains the required classifier contract.

## Ownership and validation

`DisplaySnapshot`, `BufferSnapshot`, `CharClassifier`, and opaque native values
have real Arc storage and release through required native drop operations.
Cloning snapshots retains the same immutable text and native projection.
`CharIterator['a]` borrows its snapshot through an explicit lifetime, walks
UTF-8 scalar boundaries in either direction, and yields copied byte ranges.
It neither clones nor owns its snapshot. Stateful boundary predicates use an
exclusive mutable interface borrow, matching Rust `&mut dyn FnMut`.

The module includes ten behavioral groups exercising UTF-8 ranges, snapshot
reference counts and exact destruction, horizontal/vertical clipping and
layout goals, wrapped/indented line boundaries, mutable predicate order,
word/subword cases, boundary trails, bracket/whitespace deletion, paragraph
classification, excerpt navigation, and final empty-range preservation. The
negative fixtures reject an escaping borrowed snapshot text view and a reused moved
owner; the positive fixture uses the public ownership and classifier APIs.

Run the complete source audit, all production declarations, behavioral tests,
and ownership fixtures with:

```sh
V_COMPILER="$PWD/build/toolchain/v/v" \
  python3 scripts/validate_top400_batch6.py --module editormovement
```

The gate uses the current unmodified upstream compiler with `-ownership`,
`-gc none`, and `-no-skip-unused` for production declarations. The validation
receipt records the actual compiler version and revision. Full native editor,
text-layout and display-map integration remains a required adapter task; the
local tests supply deterministic projections of those APIs.

The current upstream compiler rejects direct snapshot-text reference escape. It
still accepts an escaping mutable iterator aggregate in an exploratory fixture;
the explicit iterator lifetime is retained, but that additional rejection is
not claimed by this gate. Callers must keep the snapshot alive while using its
iterator, as required by the public lifetime contract. No compiler patch or
downgrade is used.
