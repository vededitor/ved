// SPDX-License-Identifier: GPL-3.0-or-later
module deepseekprovider

import modules.llm.providers.openaicompletion as core
import sync.arc

pub struct MissingHost {}
fn missing() IError { return error('DeepSeek GPUI/native host is not connected') }
pub fn (_ &MissingHost) create_key(_ &string,_ &string) KeySnapshot { return KeySnapshot{} }
pub fn (_ &MissingHost) observe_settings(_ arc.Weak[StateCell]) {}
pub fn (_ &MissingHost) load_key(_ &Resource,_ &string,_ &KeySnapshot) !KeySnapshot { return missing() }
pub fn (_ &MissingHost) store_key(_ &Resource,_ &string,_ ?string) !KeySnapshot { return missing() }
pub fn (_ &MissingHost) handle_url_change(_ &Resource,_ &string,previous &KeySnapshot) KeySnapshot { return previous.clone() }
pub fn (_ &MissingHost) notify() {}
pub fn (_ &MissingHost) new_limiters() arc.Arc[Resource] { panic(missing().msg()) }
pub fn (_ &MissingHost) limiter_for_model(_ &Resource,_ &string) arc.Arc[Resource] { panic(missing().msg()) }
pub fn (_ &MissingHost) acquire(_ &Resource) !arc.Arc[Resource] { return missing() }
pub fn (_ &MissingHost) start_stream(_ &Resource,_ &string,_ &string,_ Request,_ &[]Header) !arc.Arc[Resource] { return missing() }
pub fn (_ &MissingHost) poll_stream(_ &Resource) SourcePoll { return SourcePoll{state:.ready,error_value:core.CompletionError{message:missing().msg()}} }
pub fn (_ &MissingHost) background_executor() arc.Arc[Resource] { panic(missing().msg()) }
pub fn (_ &MissingHost) stream_in_background(_ MappedStream,_ arc.Arc[Resource]) arc.Arc[Resource] { panic(missing().msg()) }
