# Simulated crates.io client

The complete in-memory client is implemented: metadata and test setup helpers,
version publishing, registry searches with filter precedence, settings updates,
owner invitations/removal and Trusted Publishing configuration limits. There are
no network calls or unimplemented client operations.

The missing sibling `types.rs` declarations are represented by local typed value
models. Integer IDs remain distinct fields; crate names and semantic version
numbers are stored as owned strings, dates as Unix seconds, and URLs as owned
text. Callers supplying semantic versions must provide values already validated
by their semantic-version adapter, as Rust's typed argument required. Owner login
variants retain their separate tags and exact display prefixes. Returned data is
an independent snapshot, just like the Rust clone operations.

The Rust `Arc<Self>` plus `Mutex<CratesIoState>` becomes a move-only client handle
with a real `sync.arc.Arc` and owned native mutex. Cloning the handle shares state;
each operation holds the mutex through its complete transaction. The private
mutable crate-map projection is confined to the held lock, and crate-map storage
is never changed while that projection is used. The source's async methods have
no internal awaits, so they are exposed as immediate V operations.

Crate and configuration enumeration explicitly sorts keys to preserve BTreeMap
order. Exact search matches are stably moved before the other alphabetical
results. User/team matching and team ID normalization use ASCII-only case folding.
Search lowercases the query once and each candidate name with the same rules.
ASCII text uses V's fast path. Other text uses `textcase.lowercase` for dotted
I expansion and context-sensitive Greek sigma. Unicode data versions may differ
from Rust's. Exact-match priority compares the original, case-sensitive text.
