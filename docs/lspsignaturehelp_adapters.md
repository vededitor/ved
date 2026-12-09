# LSP signature help (rank 925)

The port owns its original LSP response and independently owned labels. Shared
Markdown entities and optional language registries use `sync.arc.Arc`; cloning
these handles retains the original allocation. Read-only conversions borrow
input fields, and top-level RPC conversion functions consume their input value.

The GPUI entity renderer and Markdown parser are sibling services. Their
compilable data adapters retain text, plain-text/Markdown mode, and registry
identity. They are not a native UI or Markdown parser. Conversion, active
signature/parameter fallback, highlight selection, UTF-16 to UTF-8 conversion,
missing protobuf payload filtering, and documentation variants are implemented.
The source's exact char_indices range behavior is retained, including rejection
of UTF-16 interior-surrogate positions and terminal offsets without a following
character. Invalid reversed ranges emit a diagnostic.

Protobuf wire encoding is a sibling transport responsibility; this module maps
its complete typed data representation, including optional fields and variants.

Current-compiler ownership adaptation: optional Arc storage uses private zero/one
owner arrays. Registry and documentation accessors clone the retained Arc; they
never expose an optional owning field projection. `RegistryOwner{}` represents
None and `with_registry(owner)` represents Some. This avoids observed incorrect
cleanup of borrowed optional Arc payloads in the current unmodified compiler;
normal and ASAN/UBSan tests exercise identity and destruction.
