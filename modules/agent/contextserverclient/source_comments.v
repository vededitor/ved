module contextserverclient

// Standard JSON-RPC error codes
/// Single-slot side channel for the last transport-level error. When the
/// output task encounters a send failure it stashes the error here and
/// exits; the next request to observe cancellation `.take()`s it so it
/// can fail with the underlying cause (e.g. "connection refused") instead
/// of a generic "cancelled". This is best-effort diagnostics: with
/// concurrent requests in flight, a single arbitrary one receives the
/// stashed error. Nothing may depend on it for correctness —
/// authentication challenges are observed via [`Self::wait_for_shutdown`]
/// and [`Transport::auth_challenge`], which do not involve requests.
/// Creates a new Client instance for a context server.
///
/// This function initializes a new Client by spawning a child process for the context server,
/// setting up communication channels, and initializing handlers for input/output operations.
/// It takes a server ID, binary information, and an async app context as input.
/// Creates a new Client instance for a context server.
/// Handles input from the server's stdout.
///
/// This function continuously reads lines from the provided stdout stream,
/// parses them as JSON-RPC responses or notifications, and dispatches them
/// to the appropriate handlers. It processes both responses (which are matched
/// to pending requests) and notifications (which trigger registered handlers).
/// Handles the stderr output from the context server.
/// Continuously reads and logs any error messages from the server.
/// Handles the output to the context server's stdin.
/// This function continuously receives messages from the outbound channel,
/// writes them to the server's stdin, and manages the lifecycle of response handlers.
/// A future that resolves once the transport's output loop has terminated
/// — after a send failure, or when this client is dropped — yielding the
/// authentication challenge recorded by the transport if it shut down on a
/// `401 Unauthorized` response.
///
/// Unlike `last_transport_error`, this does not require a request to be in
/// flight when the transport fails. Returns `None` if the shutdown signal
/// was already claimed: there is a single signal per client.
/// Sends a JSON-RPC request to the context server and waits for a response.
/// This function handles serialization, deserialization, timeout, and error handling.
/// Sends a notification to the context server without expecting a response.
/// This function serializes the notification and sends it through the outbound channel.
/// Notify the underlying transport of the negotiated MCP protocol version
/// so it can stamp subsequent requests (e.g. HTTP's `MCP-Protocol-Version`
/// header required from 2025-06-18 onward).
// we have very few subscriptions at the moment
