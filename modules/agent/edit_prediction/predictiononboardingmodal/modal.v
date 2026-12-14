// SPDX-License-Identifier: GPL-3.0-or-later
module predictiononboardingmodal

import ui
import sync.arc
import math

pub const telemetry_source='Edit Prediction Onboarding'
pub enum EditPredictionProvider {zed copilot other}
pub struct ModalToken {pub: id u64}
pub struct Client {pub: id u64}
pub struct UserStore {pub: id u64}
pub struct OnboardingToken {pub: id u64}
pub struct AcceptCallback {
pub:
 modal arc.Weak[ModalToken]
}
// Introduces the user to Zed's Edit Prediction feature.
pub struct ZedPredictModal {
pub:
 onboarding arc.Arc[OnboardingToken]
 focus_handle u64
}
pub interface Host {
mut:
 telemetry(string,string,map[string]string)
 set_upsell_dismissed(bool)
 // Settings host creates the edit_predictions object if absent, and
 // changes only its provider field in the user's settings file.
 set_edit_prediction_provider(EditPredictionProvider)
 emit_dismiss(u64)
 new_onboarding(arc.Arc[UserStore],arc.Arc[Client],AcceptCallback) arc.Arc[OnboardingToken]
 focus_handle() u64
 toggle_modal(ZedPredictModal)
 focus(u64)
 render_onboarding(&OnboardingToken,ui.Rect) ui.Element
 gradient_panel(ui.Rect,u32,u32,ui.Element) ui.Element
}
pub fn onboarding_event(name string,fields map[string]string,mut host Host) {
 host.telemetry(name,telemetry_source,fields)
}
pub fn set_edit_prediction_provider(provider EditPredictionProvider,mut host Host) {host.set_edit_prediction_provider(provider)}
pub fn (callback &AcceptCallback) call(mut host Host) {
 // Dismiss the upsell and configure Zed even if the modal disappeared.
 host.set_upsell_dismissed(true)
 set_edit_prediction_provider(.zed,mut host)
 if modal:=callback.modal.upgrade(){host.emit_dismiss(modal.get().id)}
}
pub fn toggle(user_store arc.Arc[UserStore],client arc.Arc[Client],modal arc.Weak[ModalToken],mut host Host) {
 onboarding:=host.new_onboarding(user_store,client,AcceptCallback{modal:modal})
 focus:=host.focus_handle()
 host.toggle_modal(ZedPredictModal{onboarding:onboarding,focus_handle:focus})
}
pub fn (modal &ZedPredictModal) cancel(id u64,mut host Host) {
 host.set_upsell_dismissed(true)
 host.emit_dismiss(id)
}
pub fn (modal &ZedPredictModal) cancel_action(id u64,mut host Host) {
 onboarding_event('Cancelled',{'trigger':'Action'},mut host)
 modal.cancel(id,mut host)
}
pub fn (modal &ZedPredictModal) close_click(id u64,mut host Host) {
 onboarding_event('Cancelled',{'trigger':'X click'},mut host)
 host.emit_dismiss(id)
}
pub fn (modal &ZedPredictModal) on_before_dismiss(mut host Host) bool {
 host.set_upsell_dismissed(true)
 return true
}
pub fn (modal &ZedPredictModal) mouse_down(mut host Host) {host.focus(modal.focus_handle)}
pub struct Theme {pub: panel_background u32; editor_background u32; border u32}
pub fn (modal &ZedPredictModal) render(frame ui.Rect,viewport_height f64,theme Theme,mut host Host) ui.Element {
 height:=math.max(0,math.min(frame.height,viewport_height-200))
 width:=f64(550)
 content:=host.render_onboarding(modal.onboarding.get(),ui.rect(12,12,width-32,height-32))
 panel:=host.gradient_panel(ui.rect(4,4,width-8,height-8),theme.panel_background,theme.editor_background,content)
 return ui.view('edit-prediction-onboarding',ui.rect(frame.x,frame.y,width,height),ui.BoxStyle{bg:theme.panel_background,border_color:theme.border,border_top:1,border_bottom:1,border_left:1,border_right:1,radius:5},[
  panel,
  ui.Element{kind:.button,id:'cancel',action_id:'cancel',text:'×',frame:ui.rect(width-40,12,28,28),enabled:true},
 ])
}
