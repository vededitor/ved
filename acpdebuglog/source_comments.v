// SPDX-License-Identifier: GPL-3.0-or-later
module acpdebuglog

// The log shows v1 and v2 traffic. v1's ID type also covers the `null` ID of error
// responses, which v2 keeps even though v2 requests can't use it.
// A batch is useful in the log but isn't a valid ACP v2 initialize reply.
// Malformed frames are useful diagnostics, but cannot authorize protocol fallback.
// Startup fallback must not depend on eviction from the diagnostic backlog.
// Client writes can race the agent's final stderr; only later
// traffic from the agent makes those diagnostics stale.
