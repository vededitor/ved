# Markdown HTML parser adapters

This ports all 26 production functions from `crates/markdown/src/html/html_parser.rs` at `1ee5d079e0c70319134f3579db345be210b808bb`. Its production range contains no Rust comment tokens. The source's ten tests inform seven V behavior groups covering formatting byte ranges, tables, lists, images, style precedence, and dependency failures.

## Ownership and dependency boundaries

The parsed block, tagged element/chunk variants, tables, lists, images, strings, and range annotations own their contents. DOM traversal borrows immutable `HtmlNode` trees and produces independent strings and collections; returned output does not retain references into the DOM. Explicit clones implement the source's `SharedString`/string clones. Image setters transfer owned values. An imported negative fixture rejects using moved alt text, and the imported positive control proves clone-to-retain and borrowed DOM traversal.

`HtmlBackend` is the narrow boundary for the sibling `Minifier::minify` and `html::parse_html` functions and their html5ever/rcdom dependencies. Both return typed errors; `MissingHtmlBackend` reports unavailable services. The production function requests omit-doctype and collapse-whitespace options, falls back to the original source after minifier errors, and returns no block after DOM parse errors. The adapter does not implement HTML tokenization or pretend that missing integration succeeds.

DOM construction is exposed as typed owned nodes and attributes. The original module only reads rcdom `Rc`/`RefCell` nodes; shared identity and mutation do not escape into its output, so its read-only view is represented by borrowed immutable nodes. Layout-only GPUI types are represented by value types: source ranges, alignment, pixel/relative dimensions, and numeric font weights.

## Preserved details

Highlight and link arrays are drained into the next encountered text, matching `mem::take`, and adjacent text chunks merge using byte offsets. Images split text chunks. Block-level styles do not silently become a new CSS inheritance algorithm. Ordered list numbering uses the original child index, including skipped non-list nodes; empty list items are skipped and nested depth advances. Block quotes reset the list context. Tables consume explicit `thead`/`tbody` sections, preserve the last caption, clamp parsed spans to at least one, default headers to centered alignment, and preserve the source's case-sensitive table-align handling. Text alignment independently trims and normalizes case, preferring valid styles over the legacy attribute. Image dimension attributes take precedence even when invalid; repeated unit suffix trimming matches the Rust source.

The Rust `stacksafe` annotations are preserved through explicit heap work stacks. Block traversal schedules node entry and list/item/quote exit operations, retaining the original child order and list-depth context without recursively calling itself. Paragraph traversal uses a separate borrowed-node stack and preserves the original consumed style/link behavior. Deep DOM tests exercise both paths; native HTML tokenization remains the external parser boundary.
