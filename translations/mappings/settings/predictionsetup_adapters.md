# Edit prediction provider setup (rank 392)

This port translates all twelve production functions in
`crates/settings_ui/src/pages/edit_prediction_provider_setup.rs` at Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`. The source contains no comment tokens.
All seventeen field descriptors and their executable getters and writers are
present, along with the complete provider page and its asynchronous callbacks.

## Settings and rendering

The page preserves the source order: selector, Zed Predictions, GitHub Copilot,
Mercury, Codestral, Ollama, and OpenAI Compatible API. The owned `Node` tree records
all source containers, headers, labels, links, icons, padding, gaps, widths,
scroll tracking, outlined dropdown attachment, configured-key cards, input
accessibility labels, environment-variable instructions, and extra-fields
spacing. Its spacing numbers refer to the original UI scale; a native renderer
maps them to the corresponding GPUI methods.

The runtime receives each settings section as indexed field descriptors, with
`sub_page` set to true. The six sections contain 5, 5, 4, 1, 1, and 1 fields for
Ollama, OpenAI Compatible API, Codestral, Mercury, Zed, and Copilot respectively.
Titles, descriptions, JSON paths, placeholders, absent organization overrides,
and USER file scope match the pinned source. The settings mirror contains the
relevant portion of imported `SettingsContent`; its bridge maps these fields to
the native settings structure without replacing unrelated content.

Each descriptor contains a typed, non-copy field environment. Its `pick['a]`
method returns a typed view tied directly to the caller's settings; `value()`
borrows the actual selected field. Its typed `write` method executes the source
closure's actual nested assignment. Native optional
sections and values are represented by arrays of zero or one element. Every
writer initializes the edit-predictions section and its provider section, even
when clearing a value. Model strings and API URLs remain strings; Ollama's model
retains its distinct `OllamaModelName` type; token limits are `u32`; debounce uses
the `DelayMs` wrapper around `u64`; all twelve imported prompt-format variants
are retained. Each view owns a one-element reference array and frees that array
through `Drop`; its explicit settings lifetime prevents it escaping the content,
and the owning receiver ties `value()` to the live view. This avoids an upstream
checker gap for a direct optional reference to a nested array element. The
negative field fixtures exercise actual getter/view escapes, rather than an
unrelated artificial borrow. No settings data is copied into the view.

## Asynchronous loading and native boundaries

`WindowState` is retained by the native window's corresponding state scope.
`render_api_key_provider` obtains credentials and evaluates the live URL for the
key. On the first use of that key, the initializer evaluates the URL again and
starts `Runtime.load_key_if_needed`. Its `KeyLoadTask` owns the native task lease
and only a real Weak reference to the settings page. `poll_loads` registers a
wake while the operation is pending. Success and failure both continue to the
weak page notification, matching `task.await.ok()`; an expired page is ignored.
A completed key remains initialized while used in consecutive frames, so an
ordinary rerender does not restart its load. The full page renderer calls
`begin_frame` and `end_frame`; unused URL keys and Copilot state are retired at
the end of each frame, matching GPUI's state lifetime. An A-to-B-to-A URL change
therefore cancels the old A load and starts a new A load on return. A native
adapter calling individual provider renderers instead of the full page uses
those same explicit frame boundaries. `release_key` supports explicit removal,
and dropping the window state cancels all remaining operations.

Creating a task calls `Runtime.schedule_key_load_poll`, which schedules its
initial poll through the native executor. Pending polls call
`register_key_load_wait`; its wake drives `poll_loads` again. The host drives
these callbacks independently of repaint and does not synchronously wait for
credentials while rendering.

Write callbacks retain the actual API-key entity owner and the URL function,
and obtain fresh credentials and a fresh URL for every confirmation or reset.
`Some("")` becomes `None`; whitespace is preserved. Store tasks transfer to
`Runtime.detach_and_log_error`, which owns them through completion or
cancellation and logs native failures. An environment-provided key disables
reset and carries the exact unset-environment-variable tooltip.

The provider selector filters providers without a display name, compares the
actual provider enum for selection, and gives every callback its own filesystem
Arc. Invoking a callback clones that Arc into the imported provider writer.
Copilot configuration is retained once per state scope in EditPrediction mode.
Its executable authentication callback reacquires global application state,
calls `try_get_or_init_copilot`, and returns false when auth is absent.

`Runtime` is the required typed boundary for imported credentials, API-key
entities, native futures/executor wakes, settings section rendering, filesystem
writes, and Copilot UI/authentication. It provides no success-only fallback.
Owning arguments passed into native methods must be retained or released by the
native implementation. The deterministic test runtime uses explicit scoped
drops for those transferred owners.

## Ownership and validation

`Handle` wraps an actual `sync.arc.Arc[NativeLease]`; `WeakHandle` wraps its actual
Weak type. The final native owner calls the supplied release function exactly
once. Load tasks, field environments, provider entries, key callbacks, and
rendered nodes are non-copy owners. Custom task/window destructors replace their
owned fields so both elements and backing storage are released. A repeated URL
drops the unused initializer capture, including its Weak page owner. Short-lived
weak upgrades are explicitly dropped after notification or auth queries.

Behavior tests exercise all settings getters/writers, optional initialization,
provider/menu and page order, live URL evaluation, pending and failed loads,
completed-key reuse, cancellation, expired pages, detached key stores, environment
cards, Copilot state/auth, and exact native release counts. Ownership fixtures
reject a reused key callback, an escaping borrowed field, and an escaping settings
view, with an imported
positive control. The batch validation receipt records the actual unmodified
compiler revision and complete-declaration flags used for the final checks.
