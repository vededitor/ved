// SPDX-License-Identifier: GPL-3.0-or-later
// Comments retained from the complete production prefix of parser.rs.
// Numbered locations refer to the pinned Zed source, not this V file.
module markdownparser

// Rust L43: Source spans of link reference definitions (`[id]: https://example.com`), which are
// Rust L44: consumed by the parser and never appear in any event range.
// Rust L413: Valid to use bytes since multi-byte UTF-8 doesn't use ASCII chars.
// Rust L429: Languages should never contain a slash, and PathRanges always should.
// Rust L430: (Models are told to specify them relative to a workspace root.)
// Rust L500: this is handled above separately
// Rust L619: Find links in the merged text
// Rust L819: A static-lifetime equivalent of pulldown_cmark::Event so we can cache the
// Rust L820: parse result for rendering without resorting to unsafe lifetime coercion.
// Rust L823: Start of a tagged element. Events that are yielded after this event
// Rust L824: and before its corresponding `End` event are inside this element.
// Rust L825: Start and end events are guaranteed to be balanced.
// Rust L827: End of a tagged element.
// Rust L829: Text that uses the associated range from the markdown source.
// Rust L831: Text that differs from the markdown source - typically due to substitution of HTML entities
// Rust L832: and smart punctuation.
// Rust L834: An inline code node.
// Rust L836: An inline code node that differs from the markdown source due to escape decoding.
// Rust L838: An HTML node.
// Rust L840: An inline HTML node.
// Rust L842: A reference to a footnote with given label, which may or may not be defined
// Rust L843: by an event with a `Tag::FootnoteDefinition` tag. Definitions and references to them may
// Rust L844: occur in any order.
// Rust L846: A soft line break.
// Rust L848: A hard line break.
// Rust L850: A horizontal ruler.
// Rust L852: A task list marker, rendered as a checkbox in HTML. Contains a true when it is checked.
// Rust L854: Start of a root-level block (a top-level structural element like a paragraph, heading, list, etc.).
// Rust L856: End of a root-level block. Contains the root block index.
// Rust L860: Tags for elements that can contain other elements.
// Rust L863: A paragraph of text and other inline elements.
// Rust L866: A heading, with optional identifier, classes and custom attributes.
// Rust L867: The identifier is prefixed with `#` and the last one in the attributes
// Rust L868: list is chosen, classes are prefixed with `.` and custom attributes
// Rust L869: have no prefix and can optionally have a value (`myattr` o `myattr=myvalue`).
// Rust L874: The first item of the tuple is the attr and second one the value.
// Rust L880: A code block.
// Rust L886: A HTML block.
// Rust L889: A list. If the list is ordered the field indicates the number of the first item.
// Rust L890: Contains only list items.
// Rust L891: TODO: add delim and tight for ast (not needed for html)
// Rust L893: A list item.
// Rust L896: A footnote definition. The value contained is the footnote's label by which it can
// Rust L897: be referred to.
// Rust L900: A table. Contains a vector describing the text-alignment for each of its columns.
// Rust L903: A table header. Contains only `TableCell`s. Note that the table body starts immediately
// Rust L904: after the closure of the `TableHead` tag. There is no `TableBody` tag.
// Rust L907: A table row. Is used both for header rows as body rows. Contains only `TableCell`s.
// Rust L911: span-level tags
// Rust L918: A link.
// Rust L923: Identifier of reference links, e.g. `world` in the link `[hello][world]`.
// Rust L927: An image. The first field is the link type, the second the destination URL and the third is a title,
// Rust L928: the fourth is the link identifier.
// Rust L933: Identifier of reference links, e.g. `world` in the link `[hello][world]`.
// Rust L937: A metadata block.
// Rust L948: "Fenced" means "surrounded by triple backticks."
// Rust L949: There can optionally be either a language after the backticks (like in traditional Markdown)
// Rust L950: or, if an agent is specifying a path for a source location in the project, it can be a PathRange,
// Rust L951: e.g. ```path/to/foo.rs#L123-456 instead of ```rust
