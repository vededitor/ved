# Captured host filesystem locations

This module translates all 16 production functions and all 161 production comment tokens of rank 545, `crates/sandbox/src/util/host_filesystem_location.rs`, at source revision `1ee5d079e0c70319134f3579db345be210b808bb`. Licensing remains GPL-3.0-or-later. It preserves the opaque canonical identity, untrusted display provenance, reconstruction, redirection disclosure, platform accessors, normalization, debug output and object equality.

## Ownership and native behavior

The existing `canonicalpath` module supplies real Linux O_PATH descriptors, canonical capture, verified reconstruction, inode/device equality and F_DUPFD_CLOEXEC duplication. `HostFilesystemLocation` retains a canonical owner with `sync.arc.Arc`; explicit clones share the captured identity. Custom Drop releases that owner and the owned raw path. Replacing a path on disk never changes the identity of an existing handle.

Display and path accessors return independent string snapshots. `linux_fd()` returns an explicitly owning retained view of the same descriptor, with its own Drop. This conservatively extends the descriptor lifetime while the view exists and avoids relying on incomplete returned-borrow checks. It does not duplicate the fd. `linux_dup_fd()` returns the sibling module's independently owned descriptor, which closes separately. No caller receives a raw borrowed pointer to local ownership storage. Bind the retained fd view to a local before querying it: the current compiler does not reliably destroy an unnamed owning temporary used only as a method receiver. The integration fixture uses this explicit local-owner form.

Normalization compares captured canonical paths using the existing platform-aware component iterator. It retains the first equal location, removes already-covered children, evicts earlier children when a broader parent arrives, preserves remaining input order and creates no new identity. A consuming input owner and retained output clones explicitly release every covered or evicted native owner. Behavior tests check live native descriptors, final-owner expiry, antichain/subset/coverage/idempotence properties and component boundaries.

## Typed integration boundaries

`Services.location_is_within` is the typed boundary to the sibling sandbox policy's captured-object containment operation. The existing `sandbox` port uses a different host-location representation; the hook lets its eventual integration bridge the two representations. The default reports an unconnected integration with a panic rather than treating a string comparison as Linux inode containment. The local `is_within` function forwards the captured locations unchanged. A test adapter verifies this forwarding with real object identity.

The current platform's `pathcore` lexical normalization supplies the missing utility for display redirection; relative paths return no comparison, and dot/parent/repeated-separator differences do not count as redirects. The existing `canonicalpath.PlatformServices` hooks remain the macOS/Windows canonicalization boundaries. Linux native operations are exercised here; this batch does not claim native macOS or Windows execution.

## Validation

The production module and its local dependencies compile using the current unmodified upstream V compiler with `-ownership -gc none -no-skip-unused`. Tests exercise capture through aliases, verified reconstruction, unchanged captured identity after rename, retained descriptor views, independent descriptor duplication, exact closure and normalization cleanup. Imported fixtures reject moved-owner reuse and prove safe retained views after the original owner drops. The machine-readable batch receipt records compiler identity, all executed checks and sanitizer results.
