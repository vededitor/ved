module acptransport

// Verbatim production source comments; Rust source lines are recorded in the map.
// Threads can keep a connection alive long after its agent has exited,
// so the lease is released here rather than with the connection.
// The connection owns when this starts and when it is cancelled.
