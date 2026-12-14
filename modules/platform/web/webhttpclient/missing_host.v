// SPDX-License-Identifier: GPL-3.0-or-later
module webhttpclient
import sync.arc
pub struct MissingHost {}
fn missing() IError { return error('browser Fetch/foreground executor/channel adapter is not connected') }
pub fn (_ &MissingHost) foreground_fetch(_ &Resource, _ FetchTask) !Response { return missing() }
pub fn (_ &MissingHost) create_request(_ &string, _ &FetchInit) !arc.Arc[Resource] { return missing() }
pub fn (_ &MissingHost) set_header(_ &Resource, _ &string, _ &string) ! { return missing() }
pub fn (_ &MissingHost) global_fetch(_ &Resource) !arc.Arc[Resource] { return missing() }
pub fn (_ &MissingHost) await_response(_ &Resource) !BrowserResponse { return missing() }
pub fn (_ &MissingHost) read_request_chunk(_ &Resource) !OptionalBytes { return missing() }
pub fn (_ &MissingHost) new_body_channel(_ int) arc.Arc[Resource] { panic(missing().msg()) }
pub fn (_ &MissingHost) spawn_pump(_ Pump) { panic(missing().msg()) }
pub fn (_ &MissingHost) poll_chunk(_ &Resource) ChunkPoll { panic(missing().msg()) }
pub fn (_ &MissingHost) try_send_chunk(_ &Resource, _ &Chunk) PollState { panic(missing().msg()) }
pub fn (_ &MissingHost) read_response(_ &Resource) ReadPoll { panic(missing().msg()) }
pub fn (_ &MissingHost) close_body_sender(_ &Resource) { panic(missing().msg()) }
pub fn (_ &MissingHost) cancel_reader(_ &Resource) ! { return missing() }
pub fn (_ &MissingHost) log_debug(_ &string) {}
pub fn (_ &MissingHost) log_warning(_ &string) {}
