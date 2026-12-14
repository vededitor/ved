# Language model request translation

Pinned source: `crates/language_model_core/src/request.rs`, rank 514, revision
`1ee5d079e0c70319134f3579db345be210b808bb`.

All explicit production functions are mapped: image parsing and redacted debug
formatting, tool-result legacy/current JSON forms, text/image projections,
Unicode emptiness, provider compaction state, message text aggregation,
function-tool construction, output-token limits, custom tool detection and speed
toggling. Request serialization preserves the source's externally tagged content
variants, enum spellings and omitted optional fields.

`SharedText` uses actual `sync.arc.Arc` allocation ownership, rather than copying
strings on clone. Images and result contents move into their owning aggregates;
explicit clones share Arc storage. Full request/message/tool clones independently
copy owned descendants while retaining shared Arc allocations. Provider getters return named borrowed string
references. Image iterators retain named borrows of their result owner and can
produce independent image handles that clone their Arc. `to_str` returns a
shared owner rather than Rust's bare borrowed `str`, ensuring safe independent
use without copying the text allocation. JSON values own their canonical text;
reasoning details retain a shared `Arc[JsonValue]`.

The sibling role, provider ID and tool-use/input types are typed local adapters.
The public structs retain the request data and schema shapes, while generic
derive-based hash/equality and full arbitrary request deserialization remain
standard serialization integration responsibilities; the source's custom
content deserializers and explicit serializers are implemented here.

The pinned workspace enables `serde_json`'s `preserve_order` feature. Object
serialization and case-insensitive custom lookups therefore keep insertion
order: image source lookup uses the last matching key, while text-field lookup
uses the first. The sibling tool-use adapter retains all replay metadata and
uses that sibling type's custom `type`/`value` input encoding.

Tests cover all accepted legacy content forms, rejected malformed content,
array normalization, shared owners, Unicode whitespace, message emptiness,
all output-token combinations, custom tools, optional-field omission and speed
transitions. Imported fixtures verify ownership transfer and valid shared clones.
They also reject moving a result while an explicit owner borrow is retained by
image views. Keep each owner alive through its borrowed-view accesses; the
current compiler's method-return loan limitation is documented in
`docs/top800_after400_batch13_relpath_loan_limit.md`.
