// SPDX-License-Identifier: GPL-3.0-or-later
module openaiprovider

import modules.llm.providers.openaicompletion as completion
import sync.arc

pub struct MissingHost {}
fn missing() IError { return error('OpenAI GPUI/native host is not connected') }
pub fn (_ &MissingHost) create_key(_ &string,_ &string) KeySnapshot { return KeySnapshot{} }
pub fn (_ &MissingHost) observe_settings(_ arc.Weak[StateCell]) {}
pub fn (_ &MissingHost) load_key(_ &Resource,_ &string,_ &KeySnapshot) !KeySnapshot { return missing() }
pub fn (_ &MissingHost) store_key(_ &Resource,_ &string,_ ?string) !KeySnapshot { return missing() }
pub fn (_ &MissingHost) handle_url_change(_ &Resource,_ &string,previous &KeySnapshot) KeySnapshot { return previous.clone() }
pub fn (_ &MissingHost) notify() {}
pub fn (_ &MissingHost) new_limiters() arc.Arc[Resource] { panic(missing().msg()) }
pub fn (_ &MissingHost) limiter_for_model(_ &Resource,_ &string) arc.Arc[Resource] { panic(missing().msg()) }
pub fn (_ &MissingHost) acquire(_ &Resource,_ bool) !arc.Arc[Resource] { return missing() }
pub fn (_ &MissingHost) start_chat(_ &Resource,_ &string,_ &string,_ completion.ChatRequest,_ &[]Header) !arc.Arc[Resource] { return missing() }
pub fn (_ &MissingHost) start_response(_ &Resource,_ &string,_ &string,_ completion.ResponseRequest,_ &[]Header) !arc.Arc[Resource] { return missing() }
pub fn (_ &MissingHost) compact_response(_ &Resource,_ &string,_ &string,_ completion.ResponseRequest,_ &[]Header) !CompactedResponse { return missing() }
pub fn (_ &MissingHost) count_input_tokens(_ &Resource,_ &string,_ &string,_ completion.ResponseRequest,_ &[]Header) !u64 { return missing() }
pub fn (_ &MissingHost) into_compacted_context(_ CompactedResponse,_ &string) !completion.ProviderCompactionState { return missing() }
pub fn (_ &MissingHost) map_chat(_ arc.Arc[Resource]) arc.Arc[Resource] { panic(missing().msg()) }
pub fn (_ &MissingHost) map_response(_ arc.Arc[Resource],_ &string) arc.Arc[Resource] { panic(missing().msg()) }
pub fn (_ &MissingHost) background_executor() arc.Arc[Resource] { panic(missing().msg()) }
pub fn (_ &MissingHost) stream_in_background(_ arc.Arc[Resource],_ arc.Arc[Resource]) arc.Arc[Resource] { panic(missing().msg()) }
