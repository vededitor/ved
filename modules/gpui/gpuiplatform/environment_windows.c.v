// SPDX-License-Identifier: Apache-2.0
module gpuiplatform

import os

#include <windows.h>

fn C.ProcessIdToSessionId(process_id u32, session_id &u32) int

fn native_windows_session_id() !u32 {
	mut session_id := u32(0)
	// session_id is a writable scalar valid throughout this synchronous OS call.
	if C.ProcessIdToSessionId(u32(os.getpid()), &session_id) == 0 {
		return error('ProcessIdToSessionId failed')
	}
	return session_id
}
