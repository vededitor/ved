# Platform application menus

Translates rank 898, `crates/gpui/src/platform/app_menu.rs`, at revision `1ee5d079e0c70319134f3579db345be210b808bb`. All 17 production functions and 75 source comment tokens are mapped; the original comments are retained verbatim.

Menu and item builders preserve all four variants, nested submenus, system-menu identity, OS action associations, checked-state rules, disabled-state rules, consuming owned conversions, and recursive cloning. Checked changes apply only to action items; disabled changes apply to actions and submenus. Owned clones duplicate complete action type/argument payloads and all nested storage. Source shared menu names become independent owned V strings, preserving content and lifetime with a different allocation strategy.

`Action` is the typed missing action-registry boundary. It carries the complete action type name and encoded argument bytes, not merely a display name or borrowed numeric ID. The host must reconstruct the original typed action from this complete payload when checking availability or dispatching. Its value clone corresponds to the source's `boxed_clone` for that complete action value. `MenuItem` uses a tagged owned representation with a single submenu or action slot for its respective variants; public native integrations must maintain the constructor-established variant invariant.

## Application callbacks

`init_app_menus` registers three separate owned callbacks in source order. Each stores a real `sync.arc.Weak[AppCore]`; none retains the application. Invocations upgrade temporarily, acquire the mutable application service, and respectively clear pending keystrokes, check action availability, or dispatch the complete action. Expired applications cause open/action callbacks to do nothing and validation to return false. `AppCore` owns the service and releases it at the final strong-owner drop. The typed `Platform` registration operations may fail so a missing native integration can report its error explicitly. `AppService` is mandatory and contains the three external App operations.

Tests cover builder variant rules, nested conversion and deep action copying, service invocation, unsupported action payloads, and callback behavior after the final application owner is dropped. Imported fixtures validate a consuming menu build and reject a second use after owned conversion. The batch validator records full production ownership checks, behavior tests, ownership controls, and ASAN/UBSAN evidence.
