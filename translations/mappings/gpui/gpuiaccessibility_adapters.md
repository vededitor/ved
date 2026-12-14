# Accessibility guide translation

Rank 917 is a documentation-only Rust module: it contains **zero production
functions** and one `cfg(doc)` wildcard import. The map therefore intentionally
contains `functions: []`; the V examples are teaching scaffolding and are not
counted as translated production functions. Every original comment is preserved
in the V comment ledger. The accompanying guide translates the Rust examples
into V and preserves the explanations of identity, actions and synthetic text.

`examples.v` makes the guide's relationships executable using owned `Element`
trees and borrowed tree walks. It models ancestor IDs, source-location IDs,
explicit IDs, inaccessible text, action dispatch and UTF-8 text runs. Its checked
walk rejects duplicate global IDs so the incorrect example is testable. Native
release behavior may instead drop duplicate nodes as described upstream.

`AccessibilityBackend` is the external AccessKit/GPUI attachment point. The
missing backend returns an explicit error. The examples do not replace the
existing native accessibility subsystem and do not claim to implement its
platform hooks. `with_id` consumes an element, tree walks borrow it, callbacks
own their payloads, and synthetic text owns its UTF-8 string and byte lengths.
