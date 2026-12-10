module headlessappcontext

// Original production comments; corresponding implementation comments describe V ownership and UI2 adaptations.

// source:L1
// //! Cross-platform headless app context for tests that need real text shaping.

// source:L2
// //!

// source:L3
// //! This replaces the macOS-only `HeadlessMetalAppContext` with a platform-neutral

// source:L4
// //! implementation backed by `TestPlatform`. Tests supply a real `PlatformTextSystem`

// source:L5
// //! (e.g. `DirectWriteTextSystem` on Windows, `AppleTextSystem` on macOS) to get

// source:L6
// //! accurate glyph measurements while keeping everything else deterministic.

// source:L7
// //!

// source:L8
// //! Optionally, a renderer factory can be provided to enable real GPU rendering

// source:L9
// //! and screenshot capture via [`HeadlessAppContext::capture_screenshot`].

// source:L22
// /// A cross-platform headless app context for tests that need real text shaping.

// source:L23
// ///

// source:L24
// /// Unlike the old `HeadlessMetalAppContext`, this works on any platform. It uses

// source:L25
// /// `TestPlatform` for deterministic scheduling and accepts a pluggable

// source:L26
// /// `PlatformTextSystem` so tests get real glyph measurements.

// source:L27
// ///

// source:L28
// /// # Usage

// source:L29
// ///

// source:L30
// /// ```ignore

// source:L31
// /// let text_system = Arc::new(gpui_wgpu::CosmicTextSystem::new("fallback"));

// source:L32
// /// let mut cx = HeadlessAppContext::with_platform(

// source:L33
// ///     text_system,

// source:L34
// ///     Arc::new(Assets),

// source:L35
// ///     || gpui_platform::current_headless_renderer(),

// source:L36
// /// );

// source:L37
// /// ```

// source:L39
// /// The underlying app cell.

// source:L41
// /// The background executor for running async tasks.

// source:L43
// /// The foreground executor for running tasks on the main thread.

// source:L50
// /// Creates a new headless app context with the given text system.

// source:L55
// /// Creates a new headless app context with a custom text system and asset source.

// source:L63
// /// Creates a new headless app context with the given text system, asset source,

// source:L64
// /// and an optional renderer factory for screenshot support.

// source:L103
// /// Opens a window for headless rendering.

// source:L128
// /// Runs all pending tasks until parked.

// source:L133
// /// Simulates the window moving to a display with a different scale factor.

// source:L142
// /// Advances the simulated clock.

// source:L147
// /// Enables parking mode, allowing blocking on real I/O (e.g., async asset loading).

// source:L152
// /// Disables parking mode, returning to deterministic test execution.

// source:L157
// /// Updates app state.

// source:L163
// /// Updates a window and calls draw to render.

// source:L173
// /// Captures a screenshot from a window.

// source:L174
// ///

// source:L175
// /// Requires that the context was created with a renderer factory that

// source:L176
// /// returns `Some` via [`HeadlessAppContext::with_platform`].

// source:L182
// /// Returns the text system.

// source:L187
// /// Returns the background executor.

// source:L192
// /// Returns the foreground executor.

// source:L200
// // Shut down the app so windows are closed and entity handles are

// source:L201
// // released before the LeakDetector runs.
