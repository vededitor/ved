// SPDX-License-Identifier: GPL-3.0-or-later
module contextserverclient

import sync.arc
import time

pub struct MissingHost {}
fn missing() IError { return error('Context server native transport/executor host is not connected') }
pub fn (_ &MissingHost) stdio_transport(_ ModelContextServerBinary,_ ?string,_ &Resource) !arc.Arc[Resource] { return missing() }
pub fn (_ &MissingHost) unbounded_channel() ChannelPair { panic(missing().msg()) }
pub fn (_ &MissingHost) barrier_channel() ChannelPair { panic(missing().msg()) }
pub fn (_ &MissingHost) background_executor(_ &Resource) arc.Arc[Resource] { panic(missing().msg()) }
pub fn (_ &MissingHost) spawn_io(_ IoJobs,_ &Resource,_ &Resource) []arc.Arc[Resource] { panic(missing().msg()) }
pub fn (_ &MissingHost) receive(_ &Resource) StringPoll { panic(missing().msg()) }
pub fn (_ &MissingHost) receive_err(_ &Resource) StringPoll { panic(missing().msg()) }
pub fn (_ &MissingHost) send(_ &Resource,_ string) ! { return missing() }
pub fn (_ &MissingHost) try_send(_ &Resource,_ string) ! { return missing() }
pub fn (_ &MissingHost) receive_outbound(_ &Resource) StringPoll { panic(missing().msg()) }
pub fn (_ &MissingHost) signal_ready(_ &Resource) bool { panic(missing().msg()) }
pub fn (_ &MissingHost) auth_challenge(_ &Resource) ?AuthChallenge { panic(missing().msg()) }
pub fn (_ &MissingHost) set_protocol_version(_ &Resource,_ &string) { panic(missing().msg()) }
pub fn (_ &MissingHost) cancel_ready(_ &Resource) bool { panic(missing().msg()) }
pub fn (_ &MissingHost) monotonic_ms() u64 { return u64(time.sys_mono_now()/1000000) }
pub fn (_ &MissingHost) yield_now() { panic(missing().msg()) }
pub fn (_ &MissingHost) log(_ &string,_ &string) {}
