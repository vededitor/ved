// SPDX-License-Identifier: GPL-3.0-or-later
// Original production comments from pinned crates/gpui_web/src/http_client.rs.
module webhttpclient

// Rust line 25
// /// Controls whether browser Fetch requests include credentials.

// Rust line 28
// /// Never send credentials in the request or include credentials in the response.

// Rust line 30
// /// Only send and include credentials for same-origin requests. This is the default.

// Rust line 33
// /// Always include credentials, even for cross-origin requests.

// Rust line 38
// /// Creates a browser Fetch client using the web platform's foreground executor.

// Rust line 47
// /// Creates a browser Fetch client with the given reported user agent.

// Rust line 161
// // `Headers` is a JS iterable yielding `[name, value]` pairs.

// Rust line 162
// // `js_sys::Array::from` calls `Array.from()` which accepts any iterable.

// Rust line 199
// // Request bodies are buffered into memory because streaming uploads require

// Rust line 200
// // half-duplex Fetch support that browsers largely don't ship yet.

// Rust line 215
// // Dropping this sender resolves the pump's cancellation future, which

// Rust line 216
// // cancels the browser-side `ReadableStream`.

// Rust line 222
// // The pump runs on the browser main thread while a worker may read the

// Rust line 223
// // body. futures::mpsc's internal mutex can park the main thread.

// Rust line 290
// // `ReadableStreamReadResult` is a dictionary type, so there is no runtime

// Rust line 291
// // class to check against; `unchecked_into` is the only available cast.
