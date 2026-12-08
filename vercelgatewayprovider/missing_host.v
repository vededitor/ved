// SPDX-License-Identifier: GPL-3.0-or-later
module vercelgatewayprovider

import sync.arc

// MissingHost fails explicitly at the first missing service. No provider-local
// algorithm is replaced by a success-shaped placeholder.
pub struct MissingHost {}
fn unavailable() IError { return error('GPUI/credentials/HTTP host is not connected') }
fn release_no_resource(_ u64) {}
fn inert_resource() arc.Arc[Resource] { return resource(0,release_no_resource) }
pub fn (_ &MissingHost) create_api_key(_ &string,_ &string) KeySnapshot { return KeySnapshot{} }
pub fn (_ &MissingHost) observe_settings(_ arc.Weak[StateCell]) {}
pub fn (_ &MissingHost) load_key(_ &Resource,_ &string,_ &KeySnapshot) !KeySnapshot { return unavailable() }
pub fn (_ &MissingHost) store_key(_ &Resource,_ &string,_ ?string) !KeySnapshot { return unavailable() }
pub fn (_ &MissingHost) schedule_authenticate(_ AuthenticateTask) { panic('GPUI scheduler is not connected') }
pub fn (_ &MissingHost) schedule_fetch(_ FetchModelsTask) arc.Arc[Resource] { panic('GPUI scheduler is not connected') }
pub fn (_ &MissingHost) notify() {}
pub fn (_ &MissingHost) log_error(_ &string) {}
pub fn (_ &MissingHost) new_limiters() arc.Arc[Resource] { return inert_resource() }
pub fn (_ &MissingHost) limiter_for_model(_ &Resource,_ &string) arc.Arc[Resource] { return inert_resource() }
pub fn (_ &MissingHost) acquire_stream(_ &Resource) !arc.Arc[Resource] { return unavailable() }
pub fn (_ &MissingHost) send(_ &Resource,_ HttpRequest) !HttpResponse { return unavailable() }
pub fn (_ &MissingHost) convert(_ Request,_ ConvertOptions) !ChatRequest { return unavailable() }
pub fn (_ &MissingHost) stream(_ &Resource,_ &string,_ &string,_ &[]Header,_ ChatRequest) !arc.Arc[Resource] { return unavailable() }
pub fn (_ &MissingHost) map_chat_events(stream arc.Arc[Resource]) arc.Arc[Resource] { return stream }
pub fn (_ &MissingHost) background_executor() arc.Arc[Resource] { return inert_resource() }
pub fn (_ &MissingHost) stream_in_background(stream arc.Arc[Resource],_ arc.Arc[Resource]) arc.Arc[Resource] { return stream }

pub fn (_ &MissingHost) read_response_body(response &HttpResponse) !string { return response.body.clone() }
