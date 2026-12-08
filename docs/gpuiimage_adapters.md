# GPUI image element translation

`gpuiimage` translates production code in `crates/gpui/src/elements/img.rs`
at `1ee5d079e0c70319134f3579db345be210b808bb` (top800 rank 436).
The adjacent JSON records every production function/declaration and comment.
Rust test-support-only cache probes are outside the production inventory.

## Logic retained in V

Resource/string/path/shared-image conversions, both asset lookup modes,
removal, styles, stateful access, cache precedence, frame clamping and timing,
window-activity and reduced-motion rules, intrinsic layout, aspect ratios,
the strictly-greater-than-200ms loading threshold, timer ownership, fallback
layout/prepaint/paint, object fitting and paint-error recording execute locally.
Animation advances one frame per layout and retains elapsed-time overshoot.
Decoded display dimensions and raw frame dimensions are separate because layout
uses `render_size` while object fitting uses `size` in the source.

Resource loading locally chooses disk, HTTP, or embedded content. HTTP network
and body-read failures remain distinguishable. Non-success status bodies are
reduced to the first line with Unicode trailing whitespace removed. Embedded
load errors are intentionally treated as missing resources, as in Rust.
Raster guessing selects GIF, WebP, or static decoding; failed guessing selects
SVG at scale 1.0. Image error variants and conversion categories remain explicit.

## Missing sibling/native boundaries

`ImageBindings` describes the absent Window/App/asset-cache, filesystem, HTTP,
URL-parser, codec, SVG renderer, timer, and layout/painting operations. Its
owned native handle is the current window/application context. Custom closures
retain their own owner and receive this current context on each invocation.
Replacement elements retain their owner and receive the same context for each
layout/prepaint/paint call. None of these adapters chooses image frame, source,
fallback, cache, or format policy.

Interactivity phase adapters enter and leave native interactivity scopes around
the local image logic. They receive element and inspector IDs, bounds, hitbox,
and the retained interaction owner. Paint setup can suppress the callback, as
the sibling implementation can. Resolved corner radii are provided in pixels.
Element-state storage is an explicit caller-owned `ImgState`; a missing global
ID bypasses all persistent-state reads/writes. Native state storage must retain
one state per global element ID. The awaited-completion loading APIs are ready
to bind to the scheduler; this standalone port does not implement a browser,
HTTP client, image codec, or UI renderer.

`UriValidator` binds `url::Url::from_str` rather than approximating URL parsing.
The lossy-UTF8 callback binds the existing decoder; Unicode trim and first-line
selection execute here. `HttpResponse.body_error` represents body I/O failure
separately from request failure. Missing infrastructure is required explicitly,
not replaced with successful dummy results.

## Ownership

Native resources use real `sync.arc.Arc` owners and final-release `Drop`.
ImageSource/Img/styles/layouts move, cloned sources retain shared image and
closure owners, and loading task replacement drops the prior task owner.
Public shared-image input is an owning Arc, not an integer masquerading as an
owner. `StatefulImg.deref` uses the current apostrophe-lifetime syntax.
V style builders mutate a borrowed element instead of returning Rust's
consumed `Self`; both Img and StatefulImg expose the same behavior.

The imported negative fixture proves moved image sources cannot be reused.
The imported positive retains and reads actual shared image data. Behavior
groups cover animation timing, size inference, cache selection, loading and
fallback phases, zero-frame paint, error routing, decode selection and final
owner release. The focused batch18 receipt records the actual unmodified V
compiler and normal plus address/undefined sanitizer results.
