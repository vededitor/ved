# Platform input events (#429)

The port implements every input conversion, click classification/accessor,
scroll unit conversion and sign-sensitive coalescing, path loan, and platform
input category dispatch in this source. Source documentation and contracts are
preserved in `source_comments.v`.

`ClickEvent` and the payload of `PlatformInput` are closed V sums. `PlatformInput` owns an immutable Arc-backed payload with an explicit destructor. Mouse navigation buttons use
two enum variants in place of Rust's nested `Navigate` payload. Borrowed dynamic
event access returns a lifetime-annotated reference to the owning `PlatformInput`;
its `payload()` accessor exposes the immutable sum. Explicit destruction makes
escaped optional event loans reject with the current compiler. A clone retains
the same immutable payload rather than duplicating path/key buffers. File-drop events use a tagged
record, with paths meaningful for `entered`. Gesture records mirror sibling
gesture module values at the platform boundary. Pixel/point, keystroke and modifier
records are typed dependency values; platform decoding and actual rendering
remain sibling operations. External file-drag rendering returns the empty element
because the platform draws the file icons, as in Rust.

Event string/path payloads move into input sums. Path accessors borrow their owning
arrays with named lifetimes, and clones produce independent path storage. Signed
zero and NaN behavior in scroll coalescing follows Rust floating-point `signum`:
NaN never matches a sign, and positive/negative zero retain distinct signs.
