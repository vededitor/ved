# AI discovery artifacts

Port of `crates/docs_preprocessor/src/ai_discovery.rs` at the pinned source revision. All production functions are implemented, including metadata extraction, Markdown copies, index and sitemap generation, channel-aware links, redirect aliases and alternate links. Filesystem operations use V's actual `os` implementation and propagate contextual errors.

`BookItem` is the placeholder for mdbook's external iterator. Its input order must be the original preorder, with chapter source paths optional and part titles interspersed. It is borrowed by `docs_pages`; generated pages own independent strings, corresponding to Rust clones. All transformation inputs borrow strings, and returned strings/collections move to callers. The immutable front-matter matcher has the same first-match single-line greedy capture as the Rust cached regular expression; it requires no shared mutable state. No network services are introduced.

Tests cover metadata, omitted draft/summary pages, channel link exclusions, fragment conversions, front matter insertion, actual filesystem outputs, aliases and alternate-link path boundaries. Ownership fixtures verify a consumed page cannot be reused and text inputs stay usable after borrowed transformations.
