// SPDX-License-Identifier: GPL-3.0-or-later
module lspcore

// Original production commentary, retained verbatim with pinned source locations.

// crates/lsp/src/lsp.rs:47
/// The default amount of time to wait while initializing or fetching LSP servers, in seconds.

// crates/lsp/src/lsp.rs:48
///

// crates/lsp/src/lsp.rs:49
/// Should not be used (in favor of DEFAULT_LSP_REQUEST_TIMEOUT) and is exported solely for use inside ProjectSettings defaults.

// crates/lsp/src/lsp.rs:51
/// A timeout representing the value of [DEFAULT_LSP_REQUEST_TIMEOUT_SECS].

// crates/lsp/src/lsp.rs:52
///

// crates/lsp/src/lsp.rs:53
/// Should **only be used** in tests and as a fallback when a corresponding config value cannot be obtained!

// crates/lsp/src/lsp.rs:57
/// The shutdown timeout for LSP servers (including Prettier/Copilot).

// crates/lsp/src/lsp.rs:84
/// Kind of language server stdio given to an IO handler.

// crates/lsp/src/lsp.rs:92
/// Represents a launchable language server. This can either be a standalone binary or the path

// crates/lsp/src/lsp.rs:93
/// to a runtime with arguments to instruct it to launch the actual language server file.

// crates/lsp/src/lsp.rs:101
/// Configures the search (and installation) of language servers.

// crates/lsp/src/lsp.rs:104
/// Whether the adapter should look at the users system

// crates/lsp/src/lsp.rs:106
/// Whether the adapter should download its own version

// crates/lsp/src/lsp.rs:108
/// Whether the adapter should download a pre-release version

// crates/lsp/src/lsp.rs:117
/// A running language server process.

// crates/lsp/src/lsp.rs:127
/// Configuration sent to the server, stored for display in the language server logs

// crates/lsp/src/lsp.rs:128
/// buffer. This is represented as the message sent to the LSP in order to avoid cloning it (can

// crates/lsp/src/lsp.rs:129
/// be large in cases like sending schemas to the json server).

// crates/lsp/src/lsp.rs:134
/// Tasks spawned by `on_custom_request` to compute responses. Tracked so that

// crates/lsp/src/lsp.rs:135
/// incoming `$/cancelRequest` notifications can cancel them by dropping the task.

// crates/lsp/src/lsp.rs:152
/// Identifies a running language server.

// crates/lsp/src/lsp.rs:167
/// A name of a language server.

// crates/lsp/src/lsp.rs:214
/// Handle to a language server RPC activity subscription.

// crates/lsp/src/lsp.rs:226
/// Language server protocol RPC request message ID.

// crates/lsp/src/lsp.rs:227
///

// crates/lsp/src/lsp.rs:228
/// [LSP Specification](https://microsoft.github.io/language-server-protocol/specifications/lsp/3.17/specification/#requestMessage)

// crates/lsp/src/lsp.rs:256
/// Language server protocol RPC request message.

// crates/lsp/src/lsp.rs:257
///

// crates/lsp/src/lsp.rs:258
/// [LSP Specification](https://microsoft.github.io/language-server-protocol/specifications/lsp/3.17/specification/#requestMessage)

// crates/lsp/src/lsp.rs:271
/// Language server protocol RPC request response message before it is deserialized into a concrete type.

// crates/lsp/src/lsp.rs:282
/// Language server protocol RPC request response message.

// crates/lsp/src/lsp.rs:283
///

// crates/lsp/src/lsp.rs:284
/// [LSP Specification](https://microsoft.github.io/language-server-protocol/specifications/lsp/3.17/specification/#responseMessage)

// crates/lsp/src/lsp.rs:301
/// Language server protocol RPC notification message.

// crates/lsp/src/lsp.rs:302
///

// crates/lsp/src/lsp.rs:303
/// [LSP Specification](https://microsoft.github.io/language-server-protocol/specifications/lsp/3.17/specification/#notificationMessage)

// crates/lsp/src/lsp.rs:316
/// Language server RPC notification message before it is deserialized into a concrete type.

// crates/lsp/src/lsp.rs:438
// SAFETY: This is standard pin projection, we're pinned so our fields must be pinned.

// crates/lsp/src/lsp.rs:453
/// Combined capabilities of the server and the adapter.

// crates/lsp/src/lsp.rs:456
// Reported capabilities by the server

// crates/lsp/src/lsp.rs:458
// List of code actions supported by the LspAdapter matching the server

// crates/lsp/src/lsp.rs:462
// See the VSCode docs [1] and the LSP Spec [2]

// crates/lsp/src/lsp.rs:463
//

// crates/lsp/src/lsp.rs:464
// [1]: https://code.visualstudio.com/api/language-extensions/semantic-highlight-guide#standard-token-types-and-modifiers

// crates/lsp/src/lsp.rs:465
// [2]: https://microsoft.github.io/language-server-protocol/specifications/lsp/3.17/specification/#semanticTokenTypes

// crates/lsp/src/lsp.rs:482
// Not in the spec, but in the docs.

// crates/lsp/src/lsp.rs:489
// Only in the spec, not in the docs.

// crates/lsp/src/lsp.rs:490
// Language specific things below.

// crates/lsp/src/lsp.rs:491
// C#

// crates/lsp/src/lsp.rs:493
// Rust

// crates/lsp/src/lsp.rs:507
// Language specific things below.

// crates/lsp/src/lsp.rs:508
// Rust

// crates/lsp/src/lsp.rs:513
/// Starts a language server process.

// crates/lsp/src/lsp.rs:514
/// A request_timeout of zero or Duration::MAX indicates an indefinite timeout.

// crates/lsp/src/lsp.rs:725
/// List of code action kinds this language server reports being able to emit.

// crates/lsp/src/lsp.rs:784
// Don't starve the main thread when receiving lots of notifications at once.

// crates/lsp/src/lsp.rs:820
// Don't starve the main thread when receiving lots of messages at once.

// crates/lsp/src/lsp.rs:987
// NB: Do not have this resolved, otherwise Zed becomes slow to complete things

// crates/lsp/src/lsp.rs:988
// "textEdit".to_string(),

// crates/lsp/src/lsp.rs:1168
/// Initializes a language server by sending the `Initialize` request.

// crates/lsp/src/lsp.rs:1169
/// Note that `options` is used directly to construct [`InitializeParams`], which is why it is owned.

// crates/lsp/src/lsp.rs:1170
///

// crates/lsp/src/lsp.rs:1171
/// [LSP Specification](https://microsoft.github.io/language-server-protocol/specifications/lsp/3.17/specification/#initialize)

// crates/lsp/src/lsp.rs:1203
/// Sends a shutdown request to the language server process and prepares the [`LanguageServer`] to be dropped.

// crates/lsp/src/lsp.rs:1273
/// Register a handler to handle incoming LSP notifications.

// crates/lsp/src/lsp.rs:1274
///

// crates/lsp/src/lsp.rs:1275
/// [LSP Specification](https://microsoft.github.io/language-server-protocol/specifications/lsp/3.17/specification/#notificationMessage)

// crates/lsp/src/lsp.rs:1285
/// Register a handler to handle incoming LSP requests.

// crates/lsp/src/lsp.rs:1286
///

// crates/lsp/src/lsp.rs:1287
/// [LSP Specification](https://microsoft.github.io/language-server-protocol/specifications/lsp/3.17/specification/#requestMessage)

// crates/lsp/src/lsp.rs:1299
/// Registers a handler to inspect all language server process stdio.

// crates/lsp/src/lsp.rs:1313
/// Removes a request handler registers via [`Self::on_request`].

// crates/lsp/src/lsp.rs:1318
/// Removes a notification handler registers via [`Self::on_notification`].

// crates/lsp/src/lsp.rs:1433
/// Get the name of the running language server.

// crates/lsp/src/lsp.rs:1438
/// Get the version of the running language server.

// crates/lsp/src/lsp.rs:1443
/// Get the readable version of the running language server.

// crates/lsp/src/lsp.rs:1447
// Gopls returns a detailed JSON object as its version string; we must parse it to extract the semantic version.

// crates/lsp/src/lsp.rs:1448
// Example: `{"GoVersion":"go1.26.0","Path":"golang.org/x/tools/gopls","Main":{},"Deps":[],"Settings":[],"Version":"v0.21.1"}`

// crates/lsp/src/lsp.rs:1466
/// Get the process name of the running language server.

// crates/lsp/src/lsp.rs:1471
/// Get the reported capabilities of the running language server.

// crates/lsp/src/lsp.rs:1476
/// Update the capabilities of the running language server.

// crates/lsp/src/lsp.rs:1481
/// Get the individual configuration settings for the running language server.

// crates/lsp/src/lsp.rs:1482
/// Does not include globally applied settings (which are stored in ProjectSettings::GlobalLspSettings).

// crates/lsp/src/lsp.rs:1487
/// Get the ID of the running language server.

// crates/lsp/src/lsp.rs:1492
/// Get the process ID of the running language server, if available.

// crates/lsp/src/lsp.rs:1497
/// Get the binary information of the running language server.

// crates/lsp/src/lsp.rs:1502
/// Send a RPC request to the language server.

// crates/lsp/src/lsp.rs:1503
///

// crates/lsp/src/lsp.rs:1504
/// [LSP Specification](https://microsoft.github.io/language-server-protocol/specifications/lsp/3.17/specification/#requestMessage)

// crates/lsp/src/lsp.rs:1654
/// Internal function to return a Future from a configured timeout duration.

// crates/lsp/src/lsp.rs:1655
/// If the duration is zero or `Duration::MAX`, the returned future never completes.

// crates/lsp/src/lsp.rs:1671
/// Obtain a request timer for the LSP.

// crates/lsp/src/lsp.rs:1676
/// Sends a RPC notification to the language server.

// crates/lsp/src/lsp.rs:1677
///

// crates/lsp/src/lsp.rs:1678
/// [LSP Specification](https://microsoft.github.io/language-server-protocol/specifications/lsp/3.17/specification/#notificationMessage)

// crates/lsp/src/lsp.rs:1700
/// Add new workspace folder to the list.

// crates/lsp/src/lsp.rs:1732
/// Remove existing workspace folder from the list.

// crates/lsp/src/lsp.rs:1828
/// Detaching a subscription handle prevents it from unsubscribing on drop.

// crates/lsp/src/lsp.rs:1902
/// Mock language server for use in tests.

// crates/lsp/src/lsp.rs:1913
/// Construct a fake language server.

// crates/lsp/src/lsp.rs:2027
/// See [`LanguageServer::notify`].

// crates/lsp/src/lsp.rs:2032
/// See [`LanguageServer::request`].

// crates/lsp/src/lsp.rs:2045
/// Attempts [`Self::try_receive_notification`], unwrapping if it has not received the specified type yet.

// crates/lsp/src/lsp.rs:2050
/// Consumes the notification channel until it finds a notification for the specified type.

// crates/lsp/src/lsp.rs:2064
/// Registers a handler for a specific kind of request. Removes any existing handler for specified request type.

// crates/lsp/src/lsp.rs:2097
/// Registers a handler for a specific kind of notification. Removes any existing handler for specified notification type.

// crates/lsp/src/lsp.rs:2118
/// Removes any existing handler for specified notification type.

// crates/lsp/src/lsp.rs:2126
/// Simulate that the server has started work and notifies about its progress with the specified token.

// crates/lsp/src/lsp.rs:2154
/// Simulate that the server has completed work and notifies about that with the specified token.
