# GPUI publishing plan, rank 991

Repository URL parsing, GitHub-host validation, owner/repository extraction, .git suffix handling, full SHA validation, workspace/fork naming, display, and reverse-dependency publish-plan construction are translated. Unsupported package origins retain their descriptive error. Repository values remain non-Copy owners; read methods borrow them.

## Ownership adaptation

The Rust CratePublishInfo borrows its repository and crate name, and each source PublishPlanEntry borrows package metadata from the graph. An initial direct translation used named &'a references. Unmodified V 0.5.3 1eb34bd rejected escaping a local reference, but accepted consuming/dropping the repository while its returned info still borrowed it. A focused AddressSanitizer probe confirmed a heap-use-after-free for that invalid caller. No compiler patch or ownership-disable flag was used.

The public V results therefore own immutable snapshots: CratePublishInfo owns repository/name values, and PublishPlanEntry owns its package metadata. This preserves publication coordinates, target names and plan order, safely extends metadata lifetimes, and adds copying. It deliberately changes pointer identity: results no longer point at the caller's original repository or name. Tests cover results used after the originals leave scope; imported ownership fixtures reject reuse after moving the owning info. These are safe ownership adaptations, not a claim of identical Rust borrowing diagnostics.

CrateGraphHost.gpui_crates_reverse is the missing sibling crate_graph function and must return selected package indices in reverse dependency order. V net.urllib handles URL parsing, with source-specific GitHub/path checks executed locally. Native Cargo graph discovery remains a typed external boundary.
