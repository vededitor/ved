// SPDX-License-Identifier: GPL-3.0-or-later
module aionboarding
import sync.arc

pub enum SignInStatus { signed_in signing_in signed_out }
pub enum Plan { zed_free zed_pro_trial zed_pro zed_business zed_vip zed_student }
pub struct ClientStatus {pub: signing_in bool signed_out bool}
pub fn sign_in_status(status ClientStatus) SignInStatus {
 if status.signing_in {return .signing_in}
 if status.signed_out {return .signed_out}
 return .signed_in
}
pub interface Client {status() ClientStatus}
pub struct UserSnapshot {pub: plan ?Plan account_too_young bool}
pub enum UrlKind { upgrade_to_pro start_trial }
pub interface Host {
mut:
 telemetry(event string,key string,value string)
 open_url(kind UrlKind) !
 // The scheduler consumes a retained client and performs the asynchronous
 // sign_in_with_optional_connect call, detaching and logging its error.
 spawn_sign_in(client arc.Arc[Client],connect bool) !
}
pub struct MissingHost {}
pub fn (_ &MissingHost) telemetry(_ string,_ string,_ string) {}
pub fn (_ &MissingHost) open_url(_ UrlKind) ! {return error('Zed URL adapter unavailable')}
pub fn (_ &MissingHost) spawn_sign_in(_ arc.Arc[Client],_ bool) ! {return error('client sign-in scheduler adapter unavailable')}
pub interface Callback {call(mut Host) !}
pub struct SignInCallback {client arc.Arc[Client]}
pub fn (callback &SignInCallback) call(mut host Host) ! {host.spawn_sign_in(callback.client.clone(),true)!}
pub struct NoopCallback {}
pub fn (_ NoopCallback) call(mut _ Host) ! {}
pub struct NativeCallback implements Drop {
pub:
 id u64
 invoke fn(u64,mut Host) ! @[required]
 release fn(u64) @[required]
}
pub fn (callback &NativeCallback) call(mut host Host) ! {callback.invoke(callback.id,mut host)!}
pub fn (mut callback NativeCallback) drop() {callback.release(callback.id)}
pub enum ActionKind { dismiss sign_in upgrade start_trial }
pub struct Action {
pub:
 kind ActionKind
 callback ?arc.Arc[Callback]
}
pub fn (action &Action) invoke(mut host Host) ! {
 match action.kind {
  .dismiss {host.telemetry('Banner Dismissed','source','AI Onboarding')}
  .sign_in {host.telemetry('Start Trial Clicked','state','pre-sign-in')}
  .upgrade {host.telemetry('Upgrade To Pro Clicked','state','young-account')}
  .start_trial {host.telemetry('Start Trial Clicked','state','post-sign-in')}
 }
 if callback:=action.callback {callback.get().call(mut host)!}
 match action.kind {.upgrade {host.open_url(.upgrade_to_pro)!} .start_trial {host.open_url(.start_trial)!} else {}}
}
// Native GPUI and sibling plan definitions are explicit rendering boundaries.
// The tree retains callbacks independently of its consumed onboarding builder.
pub struct Element {
pub mut:
 kind string
 id string
 text string
 styles []string
 disabled bool
 action ?Action
 children []Element
}
pub fn (element &Element) click(mut host Host) !bool {
 if element.disabled {return false}
 if action:=element.action {action.invoke(mut host)!;return true}
 return false
}
pub interface Renderer {render(Element) !}
pub struct MissingRenderer {}
pub fn (_ MissingRenderer) render(_ Element) ! {return error('onboarding GPUI renderer adapter unavailable')}
pub struct ZedAiOnboarding {
pub:
 sign_in_status SignInStatus
 plan ?Plan
 account_too_young bool
 continue_with_zed_ai arc.Arc[Callback]
 sign_in arc.Arc[Callback]
mut:
 dismiss_onboarding ?arc.Arc[Callback]
}
pub fn new_onboarding(client arc.Arc[Client],user_store &UserSnapshot,continue_with_zed_ai arc.Arc[Callback]) ZedAiOnboarding {
 status:=client.get().status()
 callback:=Callback(SignInCallback{client:client})
 return ZedAiOnboarding{sign_in_status:sign_in_status(status),plan:user_store.plan,account_too_young:user_store.account_too_young,continue_with_zed_ai:continue_with_zed_ai,sign_in:arc.new(callback)}
}
pub fn (onboarding ZedAiOnboarding) with_dismiss(callback Callback) ZedAiOnboarding {
 mut owned:=onboarding;owned.dismiss_onboarding=arc.new(callback);return owned
}
fn label(text string,styles []string) Element {return Element{kind:'label',text:text,styles:styles}}
fn headline(text string) Element {return Element{kind:'headline',text:text}}
fn plans(kind string) Element {return Element{kind:'plan_definitions',id:kind}}
fn divider() Element {return Element{kind:'divider',styles:['horizontal']}}
fn root() Element {return Element{kind:'v_flex',styles:['w_full','relative','gap_1']}}
fn button(id string,text string,action Action) Element {
 return Element{kind:'button',id:id,text:text,styles:['w_full','style_tinted:accent'],action:action}
}
fn stamp(name string,color string) Element {
 return Element{kind:'div',styles:['absolute','bottom_1','right_1'],children:[Element{kind:'vector',id:name,styles:['width_rems:9.75','height_rems:3.75','color:${color}','alpha:0.8']}]}
}
pub fn certified_user_stamp() Element {return stamp('ProUserStamp','text_accent')}
pub fn pro_trial_stamp() Element {return stamp('ProTrialStamp','text')}
pub fn business_stamp() Element {return stamp('BusinessStamp','text_accent')}
pub fn vip_stamp() Element {return stamp('VipStamp','text')}
pub fn student_stamp() Element {return stamp('StudentStamp','text')}
