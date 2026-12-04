// SPDX-License-Identifier: GPL-3.0-or-later
module contextserverstore

// Exact comment-token ledger for the pinned production Rust source.

// Rust line 35
// /// Maximum timeout for context server requests

// Rust line 36
// /// Prevents extremely large timeout values from tying up resources indefinitely.

// Rust line 37
// // 10 minutes

// Rust line 46
// /// Restarts the context server.

// Rust line 57
// /// The server returned 401 and OAuth authorization is needed. The UI

// Rust line 58
// /// should show an "Authenticate" button.

// Rust line 60
// /// The server has a pre-registered OAuth client_id, but a client_secret

// Rust line 61
// /// is needed and not available in settings or the keychain.

// Rust line 65
// /// The OAuth browser flow is in progress — the user has been redirected

// Rust line 66
// /// to the authorization server and we're waiting for the callback.

// Rust line 97
// /// Initiates the OAuth flow if the transport shuts down on an

// Rust line 98
// /// authentication challenge; cancelled by any state transition.

// Rust line 110
// /// The server requires OAuth authorization before it can be used. The

// Rust line 111
// /// `OAuthDiscovery` holds everything needed to start the browser flow.

// Rust line 117
// /// A pre-registered client_id is configured but no client_secret was found

// Rust line 118
// /// in settings or the keychain.

// Rust line 125
// /// The OAuth browser flow is in progress. The user has been redirected

// Rust line 126
// /// to the authorization server and we're waiting for the callback.

// Rust line 311
// /// The working directory each server was last started with. The working

// Rust line 312
// /// directory of a stdio server depends on the resolved project root, which

// Rust line 313
// /// can only become available after the server has already started (e.g. a

// Rust line 314
// /// worktree is added moments after launch). Tracking it lets

// Rust line 315
// /// `maintain_servers` restart a server when its working directory changes,

// Rust line 316
// /// since the working directory is not part of `ContextServerConfiguration`.

// Rust line 389
// /// Returns all configured context server ids, excluding the ones that are disabled

// Rust line 465
// // When AI is disabled, stop all running servers

// Rust line 474
// // Trigger updates if AI was re-enabled or settings changed

// Rust line 545
// /// Returns the configured settings for a server, if it is present in the user

// Rust line 546
// /// or project settings. This is available regardless of whether the server is

// Rust line 547
// /// currently running, unlike [`Self::configuration_for_server`].

// Rust line 554
// /// Returns whether a server is provided by an extension (as opposed to a

// Rust line 555
// /// custom Stdio/HTTP server configured directly in settings).

// Rust line 556
// ///

// Rust line 557
// /// This is derived from the configured settings rather than the runtime

// Rust line 558
// /// configuration, so it stays correct even when a custom server is disabled

// Rust line 559
// /// or has not been started yet (in which case it has no runtime state).

// Rust line 564
// // No custom settings entry: the server can only originate from an

// Rust line 565
// // extension descriptor in the registry.

// Rust line 574
// /// Returns whether a server is enabled.

// Rust line 575
// /// Servers with no settings entry only originate from an extension

// Rust line 576
// /// descriptor in the registry, and those are enabled by default

// Rust line 577
// /// ([`ContextServerSettings::default_extension`]).

// Rust line 589
// /// Returns a sorted slice of available unique context server IDs. Within the

// Rust line 590
// /// slice, context servers which have `mcp-server-` as a prefix in their ID will

// Rust line 591
// /// appear after servers that do not have this prefix in their ID.

// Rust line 615
// // Sort context servers: ones without mcp-server- prefix first, then prefixed ones

// Rust line 619
// // If one has mcp-server- prefix and other doesn't, non-mcp comes first

// Rust line 622
// // If both have same prefix status, sort by appropriate key

// Rust line 763
// /// Watches a running server's transport and initiates the OAuth flow if it

// Rust line 764
// /// shuts down on an authentication challenge.

// Rust line 765
// ///

// Rust line 766
// /// MCP servers may accept `initialize` unauthenticated and only send a 401

// Rust line 767
// /// with a `WWW-Authenticate` challenge on a later request or notification.

// Rust line 768
// /// The HTTP transport records the challenge, and the failed send tears

// Rust line 769
// /// down the client's output loop. Observing that shutdown — rather than

// Rust line 770
// /// relying on some request to carry a typed error back to a caller — is

// Rust line 771
// /// what lets any post-initialize 401 move the server into `AuthRequired`

// Rust line 772
// /// instead of leaving it `Running` with a dead client.

// Rust line 786
// // Non-auth transport deaths leave the server state untouched,

// Rust line 787
// // as they did before this watch existed.

// Rust line 805
// // Act only if this exact server is still the one we consider running.

// Rust line 806
// // If the state has changed since the challenge was recorded, whoever

// Rust line 807
// // changed it owns the lifecycle now.

// Rust line 823
// // The 401 already tore down the client's output loop. Stop the dead

// Rust line 824
// // client, then resolve auth using the captured `WWW-Authenticate` — do

// Rust line 825
// // not restart via `run_server`, as a fresh `initialize` would succeed

// Rust line 826
// // and lose the challenge.

// Rust line 883
// /// The project root a locally-spawned stdio server should use as its working

// Rust line 884
// /// directory: the active project directory, falling back to the first visible

// Rust line 885
// /// worktree. Resolves to `None` before any worktree is available.

// Rust line 1071
// // Don't pass remote paths as working directory for locally-spawned processes

// Rust line 1147
// /// Merges context server settings from all visible worktrees so that servers defined

// Rust line 1148
// /// in any project folder in a multi-root workspace are picked up. With no visible

// Rust line 1149
// /// worktrees, falls back to user settings.

// Rust line 1157
// // Without this, user servers are missing until the first worktree is added,

// Rust line 1158
// // and never appear in a window that has no folder.

// Rust line 1237
// /// Initiate the OAuth browser flow for a server in the `AuthRequired` state.

// Rust line 1238
// ///

// Rust line 1239
// /// This starts a loopback HTTP callback server on an ephemeral port, builds

// Rust line 1240
// /// the authorization URL, opens the user's browser, waits for the callback,

// Rust line 1241
// /// exchanges the code for tokens, persists them in the keychain, and restarts

// Rust line 1242
// /// the server with the new token provider.

// Rust line 1344
// /// Store the client secret and proceed with authentication.

// Rust line 1376
// // Store the secret if non-empty (empty means public client / skip).

// Rust line 1409
// // Clear the bad secret from the keychain so the user

// Rust line 1410
// // gets a fresh prompt.

// Rust line 1476
// // Start a loopback HTTP server on an ephemeral port. The redirect URI

// Rust line 1477
// // includes this port so the browser sends the callback directly to our

// Rust line 1478
// // process.

// Rust line 1495
// // Pre-registered client. Resolve the secret from settings, then keychain.

// Rust line 1599
// /// Store the full OAuth session in the system keychain, keyed by the

// Rust line 1600
// /// server's canonical URI.

// Rust line 1614
// /// Load the full OAuth session from the system keychain for the given

// Rust line 1615
// /// server URL.

// Rust line 1631
// /// Clear the stored OAuth session from the system keychain.

// Rust line 1685
// /// Log out of an OAuth-authenticated MCP server: clear the stored OAuth

// Rust line 1686
// /// session from the keychain and stop the server.

// Rust line 1704
// // Also clear any client secret so the user gets a fresh prompt on

// Rust line 1705
// // the next authentication attempt.

// Rust line 1709
// // Trigger server recreation so the next start uses a fresh

// Rust line 1710
// // transport without the old (now-invalidated) token provider.

// Rust line 1761
// // Don't start context servers if AI is disabled

// Rust line 1764
// // Stop all running servers when AI is disabled

// Rust line 1819
// // All servers that are not in desired_servers should be removed from the store.

// Rust line 1820
// // This can happen if the user removed a server from the context server settings.

// Rust line 1839
// // A running server that was started before the project root became

// Rust line 1840
// // available keeps its stale working directory, since the working

// Rust line 1841
// // directory is not part of `ContextServerConfiguration`. Restart it

// Rust line 1842
// // when the resolved working directory no longer matches.

// Rust line 1897
// /// The working directory a server will be spawned with, mirroring the choice

// Rust line 1898
// /// made in [`ContextServerStore::create_context_server`]: only locally-spawned

// Rust line 1899
// /// stdio servers use the project root; HTTP and remote servers use none.

// Rust line 1912
// /// Determines the appropriate server state after a start attempt fails.

// Rust line 1913
// ///

// Rust line 1914
// /// When the error is an HTTP 401 with no static auth header configured,

// Rust line 1915
// /// attempts OAuth discovery so the UI can offer an authentication flow.

// Rust line 1923
// // Read the challenge from the transport rather than downcasting `err`: it

// Rust line 1924
// // is recorded before the failed send's error propagates, so a 401 is

// Rust line 1925
// // recognized even when another error (e.g. the request timeout) wins the

// Rust line 1926
// // race to become the reported startup failure.

// Rust line 1929
// // When the error is NOT a 401 but there is a cached OAuth session in the

// Rust line 1930
// // keychain, the session is likely stale/expired and caused the failure

// Rust line 1931
// // (e.g. timeout because the server rejected the token silently). Clear it

// Rust line 1932
// // so the next start attempt can get a clean 401 and trigger the auth flow.

// Rust line 1933
// // If there is no such session this is an ordinary startup error.

// Rust line 1983
// /// Runs OAuth discovery for a server that returned a 401 and produces the

// Rust line 1984
// /// appropriate state (`AuthRequired`, `ClientSecretRequired`, or `Error`).

// Rust line 1985
// ///

// Rust line 1986
// /// Shared by the startup path ([`resolve_start_failure`]) and the

// Rust line 1987
// /// post-initialize path ([`ContextServerStore::handle_auth_challenge`]) so

// Rust line 1988
// /// that a 401 at any point — not only during `initialize` — can initiate the

// Rust line 1989
// /// OAuth flow.
