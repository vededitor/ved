# Markdown parser translation (rank 153)

This module translates all 12 production function bodies from
[crates/markdown/src/parser.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/markdown/src/parser.rs)
at Zed revision 1ee5d079e0c70319134f3579db345be210b808bb. The production prefix
is lines 1–1036 (41,596 bytes). The inline test module at lines 1038–2084 is
excluded, as specified by the repository ranking file.

## Behavior retained

The main parse operation preserves conditional YAML frontmatter recognition,
a separately bounded frontmatter parse, the body parser restart, UTF-8 byte
offset rebasing, sorted reference-definition ranges, metadata content and row
extraction, HTML block replacement, every tag and event variant, fenced and
indented code metadata, language/path discovery, adjacent-text folding, URL
autolinking across substitutions and suppressed inline HTML, table code escapes,
root block boundaries, heading slug collision handling and footnote indexing.
The two code-content range extractors retain the original fence, indentation,
trailing-whitespace and unmatched-delimiter rules.

The event and tag enums are lowered to discriminated records. Only payload
fields belonging to the selected kind carry meaning. End tags retain heading
levels, block-quote kinds, ordered-list markers, and metadata kinds. Scalar
source ranges use byte offsets. Returned plain Text and Code events still refer
to the caller's source by range; substituted text owns its own bytes.

All 59 production comment lines are retained with their exact Rust line numbers
in markdownparser/source_comments.v. Operational comments also accompany the
relevant translated branches. The translation map lists every source-local
function and its target implementation.

## External adapters

The source depends on code from other modules and crates. ParserHost keeps those
dependencies explicit and type checked:

| Operation | Required behavior |
| --- | --- |
| parse | Produce pulldown-cmark events and reference-definition spans with offsets relative to the supplied input. Honor all eleven default parse options, enabling YAML metadata only when requested. |
| links | Return ordered, non-overlapping URL-only linkify spans. Do not include email-only links. |
| parse_html_block | Return a parsed HTML block or no recognized block, preserving the absolute source range and an owned host payload. |
| heading_slug | Implement util::markdown::generate_heading_slug, including its Unicode alphanumeric/lowercase behavior. |

Fenced source paths are parsed directly by `path_with_range` in `path_range.v`.
The parser shares the extracted path between the code tag and language lookup.

MissingParserHost is the compiling placeholder. Each operation returns a clear
dependency error. It never fabricates a successful Markdown parse. Installing
real host implementations enables the full translated local state machine.

The V entry points add a borrowed ParserHost argument and a result error to the
Rust signatures. Errors cover unavailable dependencies or malformed external
ranges. Valid provider outputs follow the original behavior. Providers must not
retain references to their input; their returned tokens and HTML blocks
own their data.

The source's BTreeMaps become integer-keyed V maps. Use html_block_offsets() or
metadata_block_offsets() to traverse their entries in the source's ascending
key order. String-keyed heading and footnote maps retain content equality.
Language name/path sets use string keys and retain their shared owners.

## Ownership mapping

Build with the latest unmodified V compiler and -ownership. SharedText holds a
real sync.arc.Arc[string]. Its clone method increments the Arc owner count and
does not duplicate the shared allocation. The zero-or-one owner array represents
a default empty SharedString safely; no null Arc is cloned or dereferenced.
Language/path entries and code tags share the same underlying owners.

Rust borrowed str/slice parameters become V &string and borrowed array/host
parameters. Metadata rows, code ranges and frontmatter candidates are scalar
ranges instead of references to temporary slices. Parser results, substitutions,
events, classes, attributes and maps are owned values. ParsedMarkdownData
implements Owned and IClone, so consuming it transfers its full contents and an
explicit clone creates independent containers while retaining shared Arc text.
There is no unsafe lifetime coercion and no raw-pointer ownership substitute.

The host returns an owned token snapshot. The state machine borrows that
snapshot while converting payloads, explicitly acquiring owned/shared values
for retained output. This changes iterator mechanics, not source ordering or
event semantics.

## Validation

The focused parser_test.v tests exercise byte-range/fence edges, Unicode metadata
trimming, YAML body isolation, rebased reference definitions, root boundaries,
autolinks spanning removed HTML, table escape substitution, shared language Arc
counts, owner-drop behavior, the duplicate-heading collision cap, footnote
first-text rules, links-only output and explicit missing-provider errors.

Run, after refreshing the compiler:

    bash scripts/update_v.sh
    build/toolchain/v/v -ownership -W -gc none -no-skip-unused -shared -o build/markdownparser.so markdownparser
    build/toolchain/v/v -ownership -W -gc none test markdownparser

The rank 1049 checks passed on V 0.5.3 `ed3f99a`. Both parser_test.v and
path_range_test.v passed normal, optimized and sanitizer builds. The latter
covers mixed line and column ranges, malformed fragments, overflow and
whitespace. See [the validation record](markdownpathrange_translation.json)
for the compiler revision and ownership checks.

The event fixtures supply only external-library outputs. They test the translated
state machine and ownership behavior, not the unported native pulldown-cmark,
linkify or HTML implementations. Whole-editor integration requires those hosts.
