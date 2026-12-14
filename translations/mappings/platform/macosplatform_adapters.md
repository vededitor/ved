# macOS platform translation and native adapters

This module translates rank **196**, `crates/gpui_macos/src/platform.rs`, from Zed revision `1ee5d079e0c70319134f3579db345be210b808bb` (blob `218b296d0f03627a32cd06b7a574188c600b94d6`). The complete production range is lines **1–1680**. The source has **101 function bodies, five Carbon external function declarations, and 84 comment tokens**. No inline tests or production branches are excluded. The source's Apache-2.0 license is preserved in every V file.

`macosplatform_translation.json` maps every source function, including nested C callbacks and the five Carbon declarations, to executable V symbols. `source_comments.v` retains the exact Rust comment tokens; implementation comments describe V-specific ownership details beside the corresponding code.

## What executes locally

The module contains class and selector registration, platform initialization and state, launch and activation policy, restart command construction, deferred quit/display/sleep/wake callbacks, callback replacement during reentry, menu construction and keybinding selection, menu action tagging and validation, window options and capture ownership, appearance overrides, cursor visibility, clipboard routing, file dialogs, URL-scheme registration, credential jobs, notification command construction, path conversion, and the Sequoia filename workaround.

The menu implementation keeps the source's preference for the earliest binding whose predicate accepts the combined Mac/Workspace/Pane/Editor context, falling back to the earliest binding when none match. Only single-key bindings become native menu equivalents. Undo and redo use the GPUI selector. Stored menu actions accumulate when menu bars or dock menus are replaced, matching the source's indices. The source's Services registration receives the menu item, as written upstream.

Callbacks are removed from state before invocation and restored only if reentrant code did not install a replacement. Launch callbacks are consumed once. Menu actions are genuinely boxed-cloned before the state guard is released, then borrowed by the callback. Open-URL vectors and system-notification responses use `Callback.invoke_owned`, transferring their owned argument payload. Thermal and power callbacks receive the corresponding typed enum in `CallbackArgs`.

Both panel factories preserve the nullable AppKit return, despite the upstream generated bindings' nonnull annotation. Foreground jobs configure panels and install native completion blocks. The blocks take their oneshot sender once, filter non-file or unconvertible URLs, preserve cancellation as `None`, and apply the version-gated Sequoia workaround only to the precise three-component filename pattern. Dropping a receiver does not cancel the detached native dialog.

URL registration checks the OS version, bundle identifier, and installed application before creating the native completion block. Its returned background task waits for the independent oneshot receiver. The native callback remains owned even if that waiting task is cancelled. Repeated callbacks cannot send a second result.

## Native and other-module boundaries

`Host` is the explicit typed boundary for missing AppKit/Foundation/Carbon, GPUI executor, display/window, text, renderer, pasteboard, keychain, keyboard, notification, and screen-capture implementations. Default missing operations fail explicitly. They do not return manufactured native success.

| Boundary | Inputs and result | Native adapter obligation |
|---|---|---|
| `Host.call` | Owned `NativeCall`; fallible owned `NativeReply` | Perform exactly the selected imported/native operation. Each `NativeOp` identifies one method or constructor. Transfer native captures into retained objects or completion blocks where required. |
| Class registration | Class/superclass names, ivar name/encoding, selector, `HandlerKind`, `NativeSignature` | Register the exact Objective-C signatures and dispatch each handler to the corresponding V function. Build `Classes` once at application startup and share its real Arc owner. |
| Application and delegate | Native resource owners plus weak `PlatformObject` registrations | Use the registered GPUI application class where supplied. `run_application` executes inside an autorelease pool. Set and clear the supplied platform ivars at the indicated calls. |
| `Host.enqueue` | Unique `Job` and explicit foreground/background/main-queue executor kind | Retain the job until execution or cancellation. Return a native queue lease whose release cancels and destroys a still-queued job. Execute using `run_job`, transferring the job exactly once. |
| `Host.detach` | Unique `Task` | Retain the task until it completes; destroying it immediately is cancellation, not detachment. |
| Native completion | `CompletionHandler` in `NativeCall.handlers` | Retain or clone the actual handler owner for the native block. Invoke `complete` with the modal response or NSError description, then release the native block's owner when AppKit releases the block. |
| `Host.bindings` | Borrowed keymap resource and borrowed action | Return the bindings in original keymap order. Predicates own their imported native captures and evaluate the borrowed context. |
| `Action.clone_native` | Borrowed native action | Perform the imported `Action::boxed_clone` operation and return its independent native owner. This is not a reference-count increment. |
| `Host.notification_send` | Owned state/executor captures and `NotificationCommand` | Implement the imported `SystemNotificationState::send` and return its actual `Task`. Show detaches it; dismiss returns it to the caller. |
| Notification response / process observers | Owned callback, executor, and weak platform registration | Hold callback captures for the native registration's lifetime. A returned observer resource releases the registration and captures. Use owning delivery for `NotificationResponse`. |
| `Host.capture_sources` | Imported screen-capture receiver | Return the actual source-module receiver, with native source owners in `TaskResult.objects`. |
| `Host.wait_io` | No borrowed task payload escapes | Advance/wait for the executor's native I/O. The local continuation checks task cancellation between waits. |
| Resource destruction | Unique `Resource` with native identifier and release function | Release exactly the native lease represented by that resource. Native identity is stable while the lease lives; cursor comparisons use this identity. |

`debug_state` returns a typed snapshot; its `json()` method preserves the source JSON keys, null values, and Rust cursor enum names.

The native implementation can live in an additional `module macosplatform` platform file and use the module's task/channel constructors. The portable tests supply deterministic native adapters; they do not run AppKit or a macOS desktop on the Linux validation host.

`NativeReply.objects`, `texts`, nullable URL fields, pasteboards, and similar arrays use zero or one element for source `Option` values unless the operation explicitly returns a collection. An empty string remains distinct from a null NSString. URL `absolute` and `file_system_representation` strings represent the native C-string byte sequence; `file_path` represents the imported NSURL path conversion. Unix paths retain arbitrary bytes. UTF-8 validation is applied only where the Rust source requires `str`/NSString, and lossy conversion is limited to the source's error message.

Opaque `WindowParams.wire` and clipboard metadata carry imported-module payloads without discarding their contents. Notification buttons and response tags/action IDs are typed explicitly. The five Carbon wrappers preserve input-source ownership, property lookup nullability, keyboard type, UCKeyTranslate's status, dead-key state, actual output length, and UTF-16 output. The six imported Carbon constants have typed names.

The `font_kit` and `screen_capture` capabilities make both source feature branches available for portable validation. A native build must set them to its actual feature configuration. Main-thread affinity is an explicit native-boundary contract: construction checks the imported main-thread marker; AppKit entry points and native callbacks run on the main thread, and the queue kind preserves foreground/background/main-queue routing.

## Ownership and lifetimes

`Platform` is a concrete RAII owner around **`sync.arc.Arc[macosplatform.PlatformCell]`**. Its clone increments that real atomic reference count. Weak registrations and queued callbacks use **`sync.arc.Weak[macosplatform.PlatformCell]`** and upgrade only while executing. The concrete owner calls the Arc destructor explicitly because the current unmodified V compiler can otherwise omit a generic destructor specialization. `ErrorOwner` applies the same pattern to shared task error payloads. These wrappers do not emulate reference counts or copy platform state.

The platform payload is ordinary owned data guarded by an in-place mutex initialized after its Arc allocation reaches its final address. `PlatformGuard` and `PlatformView` carry explicit apostrophe lifetimes and real unlocking destructors. No owning `shared` payload is used. Guards are explicitly released before callbacks and native calls that can reenter application state. The limited unsafe aliases are inside these private lock/borrow implementations, exclusive registration destruction, and post-allocation initialization; they never manufacture an independently owning reference.

`Resource`, `Task`, `Sender`, `Receiver`, `CompletionHandler`, queue jobs, native mutexes, and the platform cell have concrete destruction paths. Native queue leases cancel unfinished work. A receiver owns only its channel state. A completion block owns its sender and panel until the last real block owner is released. Window creation moves cloned executor/renderer owners and the shared cursor atomic into the native window operation. Credential jobs own copies of the borrowed URL, username, and password before returning.

File and menu arrays are transferred through owned slots when needed to avoid partial-field cleanup ambiguity in the compiler. Menu reversal is performed in place after pop/move transfer; it neither clones boxed actions nor changes the source's ordering.

## Validation

The translation manifest records the exact compiler revision, commands, exit codes, behavioral groups, sanitizer configuration, source audit, and final file hashes. The focused fixture covers launch policy, callback reentry and deferred delivery, menu/keybinding branches, nil/cancelled/repeated dialog completions, URL-registration failures, credential ownership and cancellation, restart arguments and errors, window captures and cursor atomics, displays, paths, clipboard, notifications, and Carbon marshaling. Every fixture checks each tracked native token for exactly one release; weak owners and captured objects are checked at their lifetime boundaries.

Validation uses `-ownership -nocache -W -gc none -enable-globals -cc gcc -no-parallel`; the production gate additionally uses `-no-skip-unused -shared`. Sanitizer runs use AddressSanitizer and UndefinedBehaviorSanitizer. LeakSanitizer is disabled because V's standard-library ownership mode leaves some non-native library allocations to a collector; exact native-owner assertions remain enabled.
