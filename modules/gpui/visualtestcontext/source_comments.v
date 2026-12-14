// SPDX-License-Identifier: Apache-2.0
module visualtestcontext

// Source comments retained in order, with source-line provenance in the map.

/// A test context that uses real macOS rendering instead of mocked rendering.

/// This is used for visual tests that need to capture actual screenshots.

///

/// Unlike `TestAppContext` which uses `TestPlatform` with mocked rendering,

/// `VisualTestAppContext` uses the real `MacPlatform` to produce actual rendered output.

///

/// Windows created through this context are positioned off-screen (at coordinates like -10000, -10000)

/// so they are invisible to the user but still fully rendered by the compositor.

/// The underlying app cell

/// The background executor for running async tasks

/// The foreground executor for running tasks on the main thread

/// The test dispatcher for deterministic task scheduling

/// Creates a new `VisualTestAppContext` with real macOS platform rendering

/// but deterministic task scheduling via TestDispatcher.

///

/// This provides:

/// - Real Metal/compositor rendering for accurate screenshots

/// - Deterministic task scheduling via TestDispatcher

/// - Controllable time via `advance_clock`

///

/// Note: This uses a no-op asset source, so SVG icons won't render.

/// Use `with_asset_source` to provide real assets for icon rendering.

/// Creates a new `VisualTestAppContext` with a custom asset source.

///

/// Use this when you need SVG icons to render properly in visual tests.

/// Pass the real `Assets` struct to enable icon rendering.

// Use a seeded RNG for deterministic behavior

// Create a visual test platform that combines real Mac rendering

// with controllable TestDispatcher for deterministic task scheduling

// Get the dispatcher and executors from the platform

/// Opens a window positioned off-screen for invisible rendering.

///

/// The window is positioned at (-10000, -10000) so it's not visible on any display,

/// but it's still fully rendered by the compositor and can be captured via ScreenCaptureKit.

///

/// # Arguments

/// * `size` - The size of the window to create

/// * `build_root` - A closure that builds the root view for the window

/// Opens an off-screen window with default size (1280x800).

/// Returns whether screen capture is supported on this platform.

/// Returns the text system used by this context.

/// Returns the background executor.

/// Returns the foreground executor.

/// Runs all pending foreground and background tasks until there's nothing left to do.

/// This is essential for processing async operations like tooltip timers.

/// Advances the simulated clock by the given duration and processes any tasks

/// that become ready. This is essential for testing time-based behaviors like

/// tooltip delays.

/// Updates the app state.

/// Reads from the app state.

/// Updates a window.

/// Spawns a task on the foreground executor.

/// Checks if a global of type G exists.

/// Reads a global value.

/// Sets a global value.

/// Updates a global value.

/// Simulates a sequence of keystrokes on the given window.

///

/// Keystrokes are specified as a space-separated string, e.g., "cmd-p escape".

/// Dispatches a single keystroke to a window.

/// Simulates typing text input on the given window.

/// Simulates a mouse move event.

/// Simulates a mouse down event.

/// Simulates a mouse up event.

/// Simulates a click (mouse down followed by mouse up).

/// Simulates an input event on the given window.

/// Dispatches an action to the given window.

/// Writes to the clipboard.

/// Reads from the clipboard.

/// Waits for a condition to become true, with a timeout.

/// Captures a screenshot of the specified window using direct texture capture.

///

/// This renders the scene to a Metal texture and reads the pixels directly,

/// which does not require the window to be visible on screen.

/// Waits for animations to complete by waiting a couple of frames.
