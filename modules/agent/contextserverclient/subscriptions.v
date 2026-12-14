// SPDX-License-Identifier: GPL-3.0-or-later
module contextserverclient

import sync.arc

struct MethodHandlers implements IClone { mut: method string ids []u64 }
pub struct NotificationSubscriptionSet {
mut:
 // we have very few subscriptions at the moment
 methods []MethodHandlers
 handlers map[u64]NotificationHandler
 next_id u64
}
pub struct SubscriptionCell { mut: data shared NotificationSubscriptionSet }
pub struct NotificationSubscription implements Owned, Drop { id u64 set arc.Arc[SubscriptionCell] }
struct RequestHandlers { mut: handlers map[string]RequestHandler }
pub struct RequestRegistry { mut: data shared RequestHandlers }
pub fn (mut set NotificationSubscriptionSet) add_handler(method &string,handler NotificationHandler) u64 {
 id:=set.next_id;set.next_id++
 set.handlers[id]=handler
 for i,entry in set.methods {
  if entry.method==*method {
   $if !prod { assert entry.ids.len<20, 'Too many MCP handlers for ${*method}. Consider using a different data structure.' }
   set.methods[i].ids<<id;return id
  }
 }
 set.methods<<MethodHandlers{method:method.clone(),ids:[id]}
 return id
}
pub fn (mut set NotificationSubscriptionSet) notify(method &string,payload JsonValue,app &arc.Arc[Resource]) {
 mut ids:=[]u64{}
 for entry in set.methods { if entry.method==*method { ids=entry.ids.clone();break } }
 for i,id in ids {
  if id in set.handlers {
   if i==ids.len-1 { set.handlers[id].call(payload,app.clone());return } else { set.handlers[id].call(payload.clone(),app.clone()) }
  }
 }
}
pub fn (mut subscription NotificationSubscription) drop() {
 cell:=subscription.set.get()
 lock cell.data {
  cell.data.handlers.delete(subscription.id)
  mut methods:=[]MethodHandlers{}
  for entry in cell.data.methods {
   mut ids:=[]u64{};for id in entry.ids { if id!=subscription.id { ids<<id } }
   if ids.len>0 { methods<<MethodHandlers{method:entry.method.clone(),ids:ids} }
  }
  cell.data.methods=methods
 }
}
pub fn (client &Client) on_notification(method &string,handler NotificationHandler) NotificationSubscription {
 cell:=client.subscriptions.get()
 mut id:=u64(0)
 lock cell.data { id=cell.data.add_handler(method,handler) }
 return NotificationSubscription{id:id,set:client.subscriptions.clone()}
}
