// SPDX-License-Identifier: GPL-3.0-or-later
module audiopipeline

// Source comment ledger (exact Rust wording).
// Rust source line 26: // echo canceller and livekit want 10ms of audio
// Rust source line 31: // TODO(jk): this is currently cached only once - we should observe and react instead
// Rust source line 134: // TODO(jk): upstream patch
// Rust source line 135: // if let Some(input_device) = default_host().device_by_id(id) {
// Rust source line 136: //     builder.device(input_device);
// Rust source line 137: // }
// Rust source line 180: // CPAL's virtual default devices use ActivateAudioInterfaceAsync, which can fail
// Rust source line 181: // with RPC_E_CHANGED_MODE. Resolve a concrete WASAPI endpoint instead; the
// Rust source line 182: // current default is selected again when the stream is reopened.
// Rust source line 214: // otherwise the mixer ends as it's empty
// Rust source line 216: // apply echo cancellation just before output
