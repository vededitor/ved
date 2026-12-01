// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright Zed Industries, Inc. Original production comments retained verbatim.
module debuggersession

// session.rs:L155:C001
// /// Represents a session that is building/initializing

// session.rs:L156:C002
// /// even if a session doesn't have a pre build task this state

// session.rs:L157:C003
// /// is used to run all the async tasks that are required to start the session

// session.rs:L426:C004
// // Of relevance: https://github.com/microsoft/vscode/issues/4902#issuecomment-368583522

// session.rs:L437:C005
// // From spec (on initialization sequence):

// session.rs:L438:C006
// // client sends a setExceptionBreakpoints request if one or more exceptionBreakpointFilters have been defined (or if supportsConfigurationDoneRequest is not true)

// session.rs:L439:C007
// //

// session.rs:L440:C008
// // Thus we should send setExceptionBreakpoints even if `exceptionFilters` variable is empty (as long as there were some options in the first place).

// session.rs:L595:C009
// /// Did this debug session stop at least once?

// session.rs:L674:C010
// // TODO(debugger): Wrap dap types with reference counting so the UI doesn't have to clone them on refresh

// session.rs:L690:C011
// /// Represents a current state of a single debug adapter and provides ways to mutate it.

// session.rs:L825:C012
// // local session will send breakpoint updates to DAP for all new breakpoints

// session.rs:L826:C013
// // remote side will only send breakpoint updates when it is a breakpoint created by that peer

// session.rs:L827:C014
// // BreakpointStore notifies session on breakpoint changes

// session.rs:L1467:C015
// // todo(debugger): Find a clean way to get around the clone

// session.rs:L1489:C016
// // Event if we stopped all threads we still need to insert the thread_id

// session.rs:L1490:C017
// // to our own data

// session.rs:L1529:C018
// // DAP defines an omitted `allThreadsContinued` as `true`.

// session.rs:L1540:C019
// // todo(debugger): We should be able to get away with only invalidating generic if all threads were continued

// session.rs:L1605:C020
// // todo(debugger): We should only send the invalidate command to downstream clients.

// session.rs:L1606:C021
// // self.invalidate_state(&ModulesCommand.into());

// session.rs:L1614:C022
// // The adapter might've enabled new exception breakpoints (or disabled existing ones).

// session.rs:L1634:C023
// // Remove the ones that no longer exist.

// session.rs:L1661:C024
// /// Ensure that there's a request in flight for the given command, and if not, send it. Use this to run requests that are idempotent.

// session.rs:L1855:C025
// // CodeLLDB returns the size of a pointed-to-memory, which we can use to make the experience of go-to-memory better.

// session.rs:L1929:C026
// // This function is a bit more involved when it comes to fetching data.

// session.rs:L1930:C027
// // Since we attempt to read memory in pages, we need to account for some parts

// session.rs:L1931:C028
// // of memory being unreadable. Therefore, we start off by fetching a page per request.

// session.rs:L1932:C029
// // In case that fails, we try to re-fetch smaller regions until we have the full range.

// session.rs:L1954:C030
// // We're done fetching. Let's grab the page and insert it into our memory store.

// session.rs:L1973:C031
// // This is the recursive bit: if we're not yet done with

// session.rs:L1974:C032
// // the whole page, we'll kick off a new request with smaller range.

// session.rs:L1975:C033
// // Note that this function is recursive only conceptually;

// session.rs:L1976:C034
// // since it kicks off a new request with callback, we don't need to worry about stack overflow.

// session.rs:L2011:C035
// // todo(debugger): We need to propagate this change to downstream sessions and send a message to upstream sessions

// session.rs:L2502:C036
// // ^ todo(debugger): We need a better way to check that we're not querying stale data

// session.rs:L2503:C037
// // We could still be using an old thread id and have sent a new thread's request

// session.rs:L2504:C038
// // This isn't the biggest concern right now because it hasn't caused any issues outside of tests

// session.rs:L2505:C039
// // But it very well could cause a minor bug in the future that is hard to track down

// session.rs:L2541:C040
// // Workaround for JavaScript debug adapter sending out "fake" stack frames for delineating await points. This is fine,

// session.rs:L2542:C041
// // except that they always use an id of 0 for it, which collides with other (valid) stack frames.

// session.rs:L2759:C042
// // Debugpy returns Python repr() escaping for string variables.

// session.rs:L2947:C043
// /// Evaluates an expression to obtain its full value for copying.

// session.rs:L3168:C044
// // TODO pass wslInfo as needed
