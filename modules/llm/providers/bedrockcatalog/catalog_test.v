module bedrockcatalog

import modules.llm.providers.bedrockcapabilities

fn foundation(id string) FoundationModel {
 return FoundationModel{id: id, name: 'Vendor model', input: [.text, .image], output: [.text], streaming: true, active: true}
}
fn profile(id string, count int) InferenceProfile {
 return InferenceProfile{id: id.clone(), arn: 'arn:aws:inference-profile/${id}', name: id.clone(), active: true, kind: .system_defined, model_arns: []string{len: count, init: 'arn:aws:foundation-model/vendor.chat'}}
}
fn test_filters_and_prefers_geography_then_global() {
 profiles := [profile('global.vendor.chat', 4), profile('us.vendor.chat', 3), profile('eu.vendor.chat', 2), profile('aa.vendor.chat', 2)]
 models := [foundation('vendor.chat'), foundation('twelvelabs.pegasus-v1')]
 catalog := new_catalog(&profiles, &models)
 caps := bedrockcapabilities.CapabilityCatalog{}
 local := catalog.models(false, &caps)
 assert local.len == 1
 assert local[0].request_id == 'aa.vendor.chat'
 assert local[0].foundation_model_known
 assert local[0].supports_images
 assert local[0].display_name == 'Vendor model'
 global := catalog.models(true, &caps)
 assert global[0].request_id == 'global.vendor.chat'
 id := 'vendor.chat'
 assert catalog.is_active(&id)
 sibling := 'arn:aws:inference-profile/eu.vendor.chat'
 resolved := catalog.model_for_request_id(&sibling, &caps) or { panic('missing sibling') }
 assert resolved.id == sibling
 assert resolved.request_id == sibling
 assert resolved.route == .automatic
 missing := 'missing'
 assert catalog.model_for_request_id(&missing, &caps) == none
 bad := FoundationModel{id: 'vendor.embedding', input: [.text], output: [.embedding], streaming: true}
 assert !supports_converse_stream(&bad)
 unsupported := foundation('twelvelabs.pegasus-v1')
 assert !supports_converse_stream(&unsupported)
}
fn test_application_profile_uses_arn_and_global_fallback() {
 app := InferenceProfile{id: 'app', arn: 'arn:application/one', name: 'Application', active: true, kind: .application, model_arns: ['malformed', 'arn:foundation-model/vendor.chat']}
 profiles := [app.clone(), profile('global.vendor.chat', 2)]
 models := [foundation('vendor.chat')]
 catalog := new_catalog(&profiles, &models)
 caps := bedrockcapabilities.CapabilityCatalog{}
 listed := catalog.models(false, &caps)
 assert listed.len == 2
 assert listed[0].request_id == 'global.vendor.chat'
 assert listed[1].id == 'arn:application/one'
 assert listed[1].request_id == 'arn:application/one'
 assert listed[1].route == .pinned
 assert foundation_model_id(&app) or { '' } == 'vendor.chat'
}
struct Expired {}
fn (d &Expired) expired() bool { return true }
struct FakeClient { mut: starts []RequestKind system_polls int pending bool cancelled bool }
fn (mut client FakeClient) start(kind RequestKind, token string) ! {
 client.starts << kind
 if token != '' { assert token == 'next' }
}
fn (mut client FakeClient) poll_foundations() !FoundationPage {
 return FoundationPage{ready: !client.pending, models: [foundation('vendor.chat')]}
}
fn (mut client FakeClient) poll_profiles(kind ProfileType) !ProfilePage {
 if client.pending { return ProfilePage{} }
 if kind == .application { return ProfilePage{ready: true} }
 client.system_polls++
 if client.system_polls == 1 { return ProfilePage{ready: true, profiles: [profile('us.vendor.chat', 1)], next_token: 'next'} }
 return ProfilePage{ready: true, profiles: [profile('global.vendor.chat', 2)]}
}
fn (mut client FakeClient) cancel() { client.cancelled = true }
struct NeverExpired {}
fn (d &NeverExpired) expired() bool { return false }
fn test_listing_pagination_deadline_and_ready_bias() {
 mut client := FakeClient{}
 deadline := NeverExpired{}
 catalog := list_models(mut client, &deadline) or { panic(err) }
 assert client.cancelled
 assert client.starts.len == 4
 assert client.starts[0..3] == [RequestKind.foundation_models, .system_profiles, .application_profiles]
 id := 'vendor.chat'
 assert catalog.is_active(&id)
 mut pending := FakeClient{pending: true}
 expired := Expired{}
 if _ := list_models(mut pending, &expired) { assert false } else { assert err.msg() == 'model listing deadline exceeded' }
 assert pending.cancelled
 op := 'ListFoundationModels'
 code := 'AccessDeniedException'
 details := 'denied by service'
 assert list_error(&op, &code, &details).msg().contains('bedrock:ListFoundationModels')
}
