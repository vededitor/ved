# Control-character rendering and ownership

Rank959 completes the source API, including byte-offset remapping that was absent
from the existing private label helper. It translates all three production
functions and preserves all original production comments in `source_comments.v`.
C0 controls use Unicode Control Pictures, newline keeps the historical return
symbol, DEL uses U+2421, and C1 controls remain unchanged. Byte offsets on UTF-8
boundaries are mapped individually and out-of-range offsets clamp to the new end.
Invalid boundaries are rejected explicitly in all builds.

The Rust `Cow<str>` input becomes an immutable `TextOwner` backed by `sync.arc`.
Creating it consumes its string. An unchanged result retains the same allocation;
a changed result owns a new allocation. `is_borrowed` identifies the original
shared-storage case, and `shares_input` verifies allocation identity. `str()`
returns an explicit independent copy. The result can safely outlive the input
handle because it retains a strong owner.

This is a deliberate lifetime adaptation: V c5e0272 accepted a live returned
wrapper with an explicit borrowed string field while its source was reassigned,
including when that wrapper was a lifetime-parameterized sum. Retaining the
immutable allocation prevents dangling references without changing the compiler
or disabling ownership. It adds reference-count operations and the initial
input owner allocation. No native UI or other missing services are required.

Tests cover input identity, retained lifetime, C0/C1 behavior, Unicode byte
offsets, unchanged offsets and clamping. Imported fixtures check shared input
reuse and rejection of a consumed input owner.
