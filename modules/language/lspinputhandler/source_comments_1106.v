module lspinputhandler

// Source-comment reference for rank 1106.
// Upstream: crates/lsp/src/input_handler.rs
// Revision: 1ee5d079e0c70319134f3579db345be210b808bb
// Original prose retained as V comments for review. Rust examples, if present,
// are references, not executable V; implementation adaptations are in the port.

// L22: Bounds the number of incoming LSP messages buffered between the background
// L23: reader and the foreground dispatcher. When the queue is full, the reader
// L24: stops reading the server's stdout, letting the OS pipe apply backpressure
// L25: to the server instead of buffering messages in memory without limit while
// L26: the foreground thread is unresponsive.
// L29: Handler for stdout of language server.
