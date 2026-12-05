// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of crates/activity_indicator/src/activity_indicator.rs.
module activityindicator

import sync.arc

// Equivalent of util::truncate_and_trailoff's Unicode scalar limit.
pub fn truncate_and_trailoff(text &string, maximum int) string {
 runes := text.runes()
 if runes.len <= maximum { return text.clone() }
 return runes[..maximum].string() + '…'
}

pub fn (mut indicator ActivityIndicator) render(snapshot &Snapshot, mut host Host) View {
 content := indicator.content_to_render(snapshot, mut host) or { return View{listener: indicator.downgrade()} }
 truncate := content.message.len > max_message_len
 label := if truncate { truncate_and_trailoff(&content.message, max_message_len) } else { content.message.clone() }
 mut tooltip := ?string(none)
 if truncate { tooltip = content.message.clone() }
 else if text := content.tooltip_message { tooltip = text.clone() }
 mut action := ?arc.Arc[ClickAction](none)
 if handler := content.on_click { action = handler.clone() }
 mut icon := ?ActivityIcon(none)
 if content.icon != .loading_spinner { icon = content.icon }
 button := Button{label: label, tooltip: tooltip, click: action, loading: content.icon == .loading_spinner, icon: icon, listener: indicator.downgrade()}
 mut factory := ?MenuFactory(none)
 if content.on_click == none { factory = MenuFactory{indicator: indicator.downgrade()} }
 return View{trigger: button, menu: factory, listener: indicator.downgrade()}
}

pub fn (button &Button) invoke(mut indicator ActivityIndicator, snapshot &Snapshot, mut host Host) bool {
 weak := button.listener or { return false }
 mut owner := weak.upgrade() or { return false }
 defer { owner.release() }
 if owner.id() != indicator.identity.id() { return false }
 action := button.click or { return false }
 action.get().invoke(mut indicator, snapshot, mut host)
 return true
}

pub fn (view &View) dispatch(action string, mut indicator ActivityIndicator, snapshot &Snapshot, mut host Host) bool {
 weak := view.listener or { return false }
 mut owner := weak.upgrade() or { return false }
 defer { owner.release() }
 if owner.id() != indicator.identity.id() { return false }
 match action {
  'show_error_message' { indicator.show_error_message(mut host) }
  'dismiss_message' { indicator.dismiss_message(snapshot, mut host) }
  else { return false }
 }
 return true
}

pub fn (factory &MenuFactory) build_menu(indicator &ActivityIndicator, snapshot &Snapshot) ?Menu {
 mut owner := factory.indicator.upgrade() or { return none }
 defer { owner.release() }
 if owner.id() != indicator.identity.id() { return none }
 mut entries := []MenuEntry{}
 mut cancellable := false
 pending := indicator.pending_language_server_work(snapshot)
 for work in pending.items {
  mut title := if value := work.progress.title { value.clone() } else { work.progress_token.text() }
  if work.progress.is_cancellable {
   cancellable = true
   entries << MenuEntry{title: 'Cancel ${title}', icon: 'close', cancel: CancelAction{
    indicator: factory.indicator.clone(), server_id: work.language_server_id, token: work.progress_token.clone()}}
  } else {
   if message := work.progress.message { title += ': ${message}' }
   entries << MenuEntry{title: title}
  }
 }
 if !cancellable { return none }
 return Menu{entries: entries}
}

pub fn (action &CancelAction) invoke(indicator &ActivityIndicator, mut host Host) bool {
 mut owner := action.indicator.upgrade() or { return false }
 defer { owner.release() }
 if owner.id() != indicator.identity.id() { return false }
 host.cancel_language_server_work(&indicator.project, action.server_id, action.token.clone())
 host.hide_context_menu()
 host.notify()
 return true
}

pub fn (mut indicator ActivityIndicator) set_active_pane_item() {}
pub fn (indicator &ActivityIndicator) hide_setting() ?string {
 // Activity indicator auto-hides when there's no work to display.
 return none
}

pub fn (view &View) listener_alive() bool {
 weak := view.listener or { return false }
 mut owner := weak.upgrade() or { return false }
 owner.release()
 return true
}
