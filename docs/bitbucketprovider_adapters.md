# Bitbucket provider translation boundaries

This GPL-3.0-or-later module translates all 17 production functions and comments from `crates/git_hosting_providers/src/providers/bitbucket.rs` at `1ee5d079e0c70319134f3579db345be210b808bb`. The Unicode decimal table separately retains its MIT OR Apache-2.0 notice.

Owned `Url` and Git parameter records supply the missing sibling types. URL operations use `net.urllib`; URL and provider accessors return independent snapshots. An `Arc[HttpClient]` stores injectable static HTTP/environment callbacks; the default send returns a missing-integration error. `AvatarTask` preserves lazy execution, owns input strings, clones borrowed inputs, and retains the client. Its consuming `run` explicitly releases the retained Arc on success, missing-avatar and error paths. Actual asynchronous I/O scheduling remains with the injected HTTP runtime.

All source-local rules are implemented: enterprise detection, optional `scm` removal, nested owners, repeated `.git` suffix trimming, public/server permalink and line-fragment formats, branch query escaping, first-line/first-match PR extraction, Unicode decimal captures followed by u32 parsing, both API endpoint and JSON shapes, HTTP client-error classification, UTF-8 validation, required JSON fields, absent avatars and URL validation. The task's ignored author-email argument matches the Rust source.

Behavior suites cover the differing server/public forms, source branches, pull-request boundaries, request headers, nullable avatars and HTTP/schema/UTF-8 errors. Weak-reference expiry checks consumed client release; ownership fixtures verify moves and independent provider/URL values. No live Bitbucket network request is part of validation.
