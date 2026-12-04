# Scrollbar translation and adapter boundary

`uiscrollbar` translates rank 203, `crates/ui/src/components/scrollbar.rs`, from Zed revision `1ee5d079e0c70319134f3579db345be210b808bb` (blob `de9df116bcad9cda8fee83aac984f00f0a3e1ed7`). Its complete production range is lines 1–1734: 102 function/trait declarations and 71 actual Rust comment tokens. The exact function map and comments are in [uiscrollbar_translation.json](uiscrollbar_translation.json); `uiscrollbar/source_comments.v` retains the comment tokens, including the commented-out convenience methods and uniform-list implementation.

## Local behavior

The module implements configuration and keyed state reuse, parent corner/border conversion, automatic and manually tracked handles, overflow and reserved-space decisions, setting changes, delayed hide scheduling and cancellation, visibility transitions, reduced-motion behavior, independent content/scroll reveal rules, thumb geometry, track-click and drag offsets, parent/thumb hover transitions, and all four event callbacks.

`ScrollbarElement.prepaint` computes both axes, minimum thumb length, mutual-axis padding, editor border insets, hitbox selection, animation advancement and frame requests. `paint` returns the complete ordered GPUI paint plan: outer content mask; clipped, extended rounded track; separately painted border; thumb blending/fade; arrow cursor placement; and four owned handlers. Horizontal and vertical track corners follow the parent's inner radii. A hidden thumb can preserve a bordered track. Geometry comparison deliberately ignores absolute translation, as the Rust implementation does.

`DivPlan` carries the resulting child, automatic tracking handle, overflow axes and optional bottom/right padding. `StateCache` owns keyed state until its caller clears it; the surrounding GPUI integration is responsible for the same element-cache lifetime as `Window::use_keyed_state`. Builder methods use borrowed `mut` configuration receivers instead of Rust's consuming chaining syntax. `HandleKind` preserves dispatch to ordinary, uniform-list base and variable-list handle operations; only variable lists receive explicit drag start/end calls.

## Ownership and callback execution

`State`, `ScrollHandle` and `HostOwner` own real `sync.arc.Arc` allocations with concrete `Drop` wrappers. Their clones retain the same underlying allocation. State contains ordinary owned payloads behind an inline private mutex initialized after the Arc reaches its final address. Explicit lifetime-bound guards release the lock before imported callbacks, notifications or task cancellation can reenter the state.

The settings subscription and hide timer are unique `Resource` owners. Settings callbacks borrow a weak state reference. Hide jobs also hold a weak state reference and retain the host needed to report an expired entity. Replacing a hide timer releases the previous resource synchronously; an expired or superseded queued job cannot modify newer state. A host that completes a timer synchronously is handled by matching the generation before installing the returned task owner. Every paint plan retains four independent state references for its handlers. Dropping a plan releases those captures.

`StateView.handle['a]` and `ScrollHandle.native['a]` expose borrowed views tied to their actual owner; they do not manufacture independent native ownership. Public `Resource` implements `Owned` and releases a nonzero native token exactly once.

## Required external services

`Host` and `HandleOps` are typed placeholders for imported GPUI services. They cover native scroll-handle creation/access, entity IDs, notifications, system settings, settings subscriptions, global observer registration/marker publication, timer scheduling, hitboxes, native layout and animation requests. Global settings callback bodies remain local: `GlobalSettingsCallback.invoke` publishes the scrollbar-settings marker through the host.

GPUI's `Hsla.min`, `Hsla.blend`, easing function and `ui::inner_corner_radius` remain explicit typed callbacks. `Color` preserves the H/S/L/alpha values; the translated branches choose colors and apply alpha exactly as the source directs. The host applies native color blending. Native style/layout calls are represented by `LayoutRequest`, `DivPlan` and `PaintPlan`, not a replacement rendering engine. Paint cursor operations mean the Arrow cursor used by the Rust source.

Missing required services fail explicitly with the service name. A missing system auto-hide setting returns `none`, which follows the source's always-visible system fallback. Native adapters must retain owned callbacks/jobs for the registration's lifetime and destroy them on cancellation; they must preserve paint operation order, mask nesting, cursor hitboxes and event dispatch phases. The fixtures implement those contracts and release every allocated native token.

## Validation scope

Validation uses the unmodified current V ownership compiler, with `-ownership -nocache -W -gc none -enable-globals -cc gcc -no-parallel`, adding `-no-skip-unused -shared` for the full production module. The manifest records the actual compiler revision, commands, exit statuses, log locations and source hashes.

Twelve focused groups cover visibility policy, thumb geometry and clamping, independent scroll/content change, keyed reuse, reserved space and corner radii, tracked/untracked handles, regular/editor prepaint, clipped rounded track borders, timer replacement and stale jobs, expired weak captures, reduced motion, reentrant notification, drag/hover/scroll dispatch and exact callback/native-resource destruction. The same groups run normally and with AddressSanitizer plus UndefinedBehaviorSanitizer. LeakSanitizer is disabled because V standard-library allocation behavior under `-gc none` is outside this module; explicit token and Arc-reference assertions check translated resource lifetimes. These are adapter-backed behavior tests; they do not claim a live GPUI window or display-server integration.
