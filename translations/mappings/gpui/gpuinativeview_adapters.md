# GPUI native views

`gpuinativeview` translates the native-view handle and window logic from `crates/gpui/src/window/native_view.rs`. The V handle uses actual `sync.arc.Arc` ownership and the window stores actual `Weak` references. The attachment lease is released when the last handle or element owner leaves scope. Mutable background, shown-hitbox and action reservations use a mutex around interior mutations.

`PlatformHost` is the missing native compositor/GPUI boundary. It attaches and retains the native view, supplies focus/layout identities, schedules refresh/composition work, updates native focus, and performs platform pixel snapping. `MissingPlatform` rejects attachment and fails explicitly for unavailable operations. The pointer passed to `new` must satisfy the source's native-view lifetime and hierarchy requirements; this module does not dereference it.

`DispatchHost` supplies the existing dispatch-tree queries and event delivery. Source-local logic selects continuation/reservation priority, reserves first keys of longer bindings, flushes broken pending bindings and avoids delivering keys twice. `HitTestHost` supplies the existing rendered-frame hit test; the source-local lookup considers only the topmost hitbox.

Element conversion retains the native handle, full relative size and focus tracking; `focus_handle` exposes the focus identity to the renderer. Prepaint preserves clipping, window identity and the first visible occurrence; paint records the same primitive fields. Platform/native integration remains supplied by the host contracts. Production comments are retained inline and in `source_comments.v`.
