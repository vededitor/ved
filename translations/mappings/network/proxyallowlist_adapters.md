# Hostname allowlist

The source policy and matching/covers logic are native V. External Rust `idna::domain_to_ascii` is implemented through libidn2 non-transitional UTS #46 conversion; Linux builds require libidn2 headers and library. IP syntax uses inet_pton. This is a native dependency, with Unicode-version differences from the pinned Rust IDNA implementation a remaining interoperability boundary. No network request is made by this module.

Patterns and lists own strings/arrays. Read operations borrow; `patterns()` returns an immutable Arc-retained view because upstream currently accepts a local projected-slice escape despite explicit lifetime syntax. Views safely outlive a list; `get()` returns independent pattern values. Shared storage is immutable. Production comments are retained verbatim in source_comments.v.
