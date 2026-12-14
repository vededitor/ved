// SPDX-License-Identifier: GPL-3.0-or-later
// Source: crates/bedrock/src/model_catalog.rs at 1ee5d079.
module bedrockcatalog

import modules.llm.providers.bedrockcapabilities
import time

pub enum Modality { text image embedding audio video }
pub enum ProfileType { system_defined application unknown }
pub struct FoundationModel implements IClone {
pub:
 id string
 name ?string
 input []Modality
 output []Modality
 streaming ?bool
 active bool
}
pub struct InferenceProfile implements IClone {
pub:
 id string
 arn string
 name string
 active bool
 kind ProfileType
 model_arns []string
}
struct ListedModel implements IClone {
 id string
 base_model_id string
 display_name string
 supports_images bool
 active bool
mut:
 geographic string
 global string
 routes []string
}
pub struct ModelCatalog implements IClone {
 entries []ListedModel
}

pub fn supports_converse_stream(model &FoundationModel) bool {
 return .text in model.input && model.output == [Modality.text]
  && (model.streaming or { false }) && !model.id.starts_with('twelvelabs.pegasus')
}
pub fn foundation_model_id(profile &InferenceProfile) ?string {
 for arn in profile.model_arns {
  if index := arn.index('foundation-model/') { return arn[index + 'foundation-model/'.len..] }
 }
 return none
}
fn new_listed(id &string, name &string, model &FoundationModel) ListedModel {
 return ListedModel{id: id.clone(), base_model_id: model.id.clone(), display_name: name.clone(), supports_images: .image in model.input, active: model.active}
}
fn (model &'a ListedModel) request_id['a](allow_global bool) &'a string {
 if allow_global {
  if model.global != '' { return &model.global }
  if model.geographic != '' { return &model.geographic }
 } else {
  if model.geographic != '' { return &model.geographic }
  if model.global != '' { return &model.global }
 }
 return &model.id
}
fn (model &ListedModel) converse_model(request_id &string, catalog &bedrockcapabilities.CapabilityCatalog) bedrockcapabilities.ConverseModel {
 described := catalog.describe(&model.base_model_id, request_id)
 return bedrockcapabilities.ConverseModel{
  ...described
  id: model.id.clone()
  foundation_model_known: true
  route: if model.id == model.base_model_id { .automatic } else { .pinned }
  display_name: model.display_name.clone()
  supports_images: model.supports_images
 }
}
pub fn new_catalog(profiles &[]InferenceProfile, foundations &[]FoundationModel) ModelCatalog {
 mut order := []int{}
 for index in 0 .. profiles.len { order << index }
 // Sort indices rather than consuming the borrowed profiles.
 for i in 1 .. order.len {
  mut j := i
  for j > 0 {
   left := unsafe { &profiles[order[j - 1]] }
   right := unsafe { &profiles[order[j]] }
   if left.model_arns.len < right.model_arns.len || (left.model_arns.len == right.model_arns.len && left.id <= right.id) { break }
   order[j - 1], order[j] = order[j], order[j - 1]
   j--
  }
 }
 mut system := []ListedModel{}
 mut application := []ListedModel{}
 for index in order {
  profile := unsafe { &profiles[index] }
  if !profile.active { continue }
  base_id := foundation_model_id(profile) or { continue }
  mut foundation_index := -1
  // BTreeMap collection uses the last duplicate foundation identifier.
  for fi in 0 .. foundations.len {
   if foundations[fi].id == base_id && supports_converse_stream(unsafe { &foundations[fi] }) { foundation_index = fi }
  }
  if foundation_index < 0 { continue }
  foundation := unsafe { &foundations[foundation_index] }
  match profile.kind {
   .system_defined {
    mut found := -1
    for si in 0 .. system.len { if system[si].id == base_id { found = si; break } }
    if found < 0 {
     name := foundation.name or { base_id.clone() }
     system << new_listed(&base_id, &name, foundation)
     found = system.len - 1
    }
    system[found].routes << profile.id.clone()
    system[found].routes << profile.arn.clone()
    is_global := if parts := bedrockcapabilities.split_profile_id(&profile.id) { *parts.geography == bedrockcapabilities.global_geography } else { false }
    if is_global {
     if system[found].global == '' { system[found].global = profile.id.clone() }
    } else if system[found].geographic == '' { system[found].geographic = profile.id.clone() }
   }
   .application {
    mut listed := new_listed(&profile.arn, &profile.name, foundation)
    listed.routes = [profile.id.clone(), profile.arn.clone()]
    application << listed
   }
   .unknown {}
  }
 }
 system.sort(a.id < b.id)
 for item in application { system << item.clone() }
 return ModelCatalog{entries: system}
}
pub fn (catalog &ModelCatalog) models(allow_global bool, capabilities &bedrockcapabilities.CapabilityCatalog) []bedrockcapabilities.ConverseModel {
 mut result := []bedrockcapabilities.ConverseModel{}
 for model in catalog.entries { result << model.converse_model(model.request_id(allow_global), capabilities) }
 return result
}
pub fn (catalog &ModelCatalog) is_active(id &string) bool {
 for model in catalog.entries { if model.id == *id && model.active { return true } }
 return false
}
pub fn (catalog &ModelCatalog) model_for_request_id(id &string, capabilities &bedrockcapabilities.CapabilityCatalog) ?bedrockcapabilities.ConverseModel {
 for model in catalog.entries {
  if model.id == *id || *id in model.routes {
   mut result := model.converse_model(id, capabilities)
   result.id = id.clone()
   return result
  }
 }
 return none
}

// AWS SDK is an external boundary. Poll methods must be nonblocking and own
// returned data. start launches independent requests before any is polled.
pub enum RequestKind { foundation_models system_profiles application_profiles }
pub struct FoundationPage { pub: ready bool models []FoundationModel }
pub struct ProfilePage { pub: ready bool profiles []InferenceProfile next_token string }
pub interface ControlPlane {
mut:
 start(kind RequestKind, token string) !
 poll_foundations() !FoundationPage
 poll_profiles(kind ProfileType) !ProfilePage
 cancel()
}
pub interface Deadline { expired() bool }
pub struct MissingControlPlane {}
pub fn (mut client MissingControlPlane) start(kind RequestKind, token string) ! { return error('AWS Bedrock control-plane adapter is not installed (${kind}, ${token})') }
pub fn (mut client MissingControlPlane) poll_foundations() !FoundationPage { return error('AWS Bedrock control-plane adapter is not installed') }
pub fn (mut client MissingControlPlane) poll_profiles(kind ProfileType) !ProfilePage { return error('AWS Bedrock control-plane adapter is not installed (${kind})') }
pub fn (mut client MissingControlPlane) cancel() {}

pub fn list_error(operation &string, code &string, details &string) IError {
 if *code == 'AccessDeniedException' { return error('${*operation} was denied. Listing models requires the `bedrock:${*operation}` permission: ${*details}') }
 return error('${*operation} failed: ${*details}')
}
pub struct ProfileListing {
 kind ProfileType
mut:
 complete bool
 items []InferenceProfile
}
pub fn new_profile_listing(kind ProfileType) ProfileListing { return ProfileListing{kind: kind} }
// One step of the SDK paginator. Each ready page is retained and continuation
// is requested until the SDK returns an empty continuation token.
pub fn list_inference_profiles(mut state ProfileListing, mut client ControlPlane) ! {
 if state.complete { return }
 page := client.poll_profiles(state.kind) or { return error('ListInferenceProfiles (${state.kind}): ${err}') }
 if !page.ready { return }
 for profile in page.profiles { state.items << profile.clone() }
 if page.next_token == '' { state.complete = true } else {
  client.start(if state.kind == .system_defined { .system_profiles } else { .application_profiles }, page.next_token.clone())!
 }
}
pub fn list_models(mut client ControlPlane, deadline &Deadline) !ModelCatalog {
 defer { client.cancel() }
 client.start(.foundation_models, '')!
 client.start(.system_profiles, '')!
 client.start(.application_profiles, '')!
 mut foundations := []FoundationModel{}
 mut have_foundations := false
 mut system := new_profile_listing(.system_defined)
 mut application := new_profile_listing(.application)
 for {
  if !have_foundations {
   page := client.poll_foundations()!
   if page.ready { foundations = page.models.clone(); have_foundations = true }
  }
  list_inference_profiles(mut system, mut client)!
  list_inference_profiles(mut application, mut client)!
  // Poll listing before the deadline to preserve select_biased! semantics.
  if have_foundations && system.complete && application.complete {
   mut profiles := system.items.clone()
   for profile in application.items { profiles << profile.clone() }
   return new_catalog(&profiles, &foundations)
  }
  if deadline.expired() { return error('model listing deadline exceeded') }
  time.sleep(time.millisecond)
 }
}
