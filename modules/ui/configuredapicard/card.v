// SPDX-License-Identifier: GPL-3.0-or-later
module configuredapicard

import ui

pub interface ClickHandler {
 click(u64,u64)
}
pub struct ConfiguredApiCard {
pub:
 id string
 label string
pub mut:
 button_label ?string
 button_tab_index ?int
 tooltip_label ?string
 disabled bool
mut:
 handlers []ClickHandler
}
pub fn new(id string,label string) ConfiguredApiCard {return ConfiguredApiCard{id:id,label:label}}
pub fn (mut card ConfiguredApiCard) on_click(handler ClickHandler) {
 card.handlers.clear()
 card.handlers << handler
}
pub fn (mut card ConfiguredApiCard) set_button_label(label string) {card.button_label=label}
pub fn (mut card ConfiguredApiCard) set_tooltip_label(label string) {card.tooltip_label=label}
pub fn (mut card ConfiguredApiCard) set_disabled(disabled bool) {card.disabled=disabled}
pub fn (mut card ConfiguredApiCard) set_button_tab_index(index int) {card.button_tab_index=index}
pub struct Theme {pub: background u32; border_variant u32; success u32; muted u32; text u32}
pub struct RenderedCard {
pub:
 element ui.Element
 button_id string
 tooltip ?string
 tab_index ?int
 disabled bool
 handlers []ClickHandler
}
pub fn (rendered &RenderedCard) click(event u64,window u64) {
 if !rendered.disabled&&rendered.handlers.len>0 {rendered.handlers[0].click(event,window)}
}
// RenderOnce moves the unique callback owner into the rendered V UI card;
// the host attaches its tooltip and tab index and forwards button clicks.
pub fn (card ConfiguredApiCard) render(frame ui.Rect,theme Theme) RenderedCard {
 label:=card.button_label or {'Reset Key'}
 id:=card.id
 mut children:=[]ui.Element{}
 children << ui.label('','✓',ui.rect(8,4,16,24),ui.TextStyle{color:theme.success})
 children << ui.label('',card.label,ui.rect(28,4,frame.width-156,24),ui.TextStyle{color:theme.text})
 children << ui.Element{kind:.button,id:id.clone(),action_id:id.clone(),text:'↶ ${label}',frame:ui.rect(frame.width-120,4,116,26),enabled:!card.disabled,tooltip:card.tooltip_label or {''}}
 element:=ui.view('configured-api-card',frame,ui.BoxStyle{bg:theme.background,border_color:theme.border_variant,border_left:1,border_right:1,border_top:1,border_bottom:1,radius:6},children)
 mut handlers:=card.handlers
 if card.disabled {handlers.clear()}
 return RenderedCard{element:element,button_id:id,tooltip:card.tooltip_label,tab_index:card.button_tab_index,disabled:card.disabled,handlers:handlers}
}
pub fn scope() string {return 'Agent'}
pub fn description() string {
 return 'A card used in AI provider settings to indicate that an API has been configured, with an optional action button to manage or reconfigure it.'
}
pub fn examples() []ConfiguredApiCard {
 mut custom:=new('custom-button-label','OpenAI API key configured')
 custom.set_button_label('Remove Key')
 mut tooltip:=new('with-tooltip','Anthropic API key configured')
 tooltip.set_tooltip_label('Click to reset your API key')
 mut disabled:=new('disabled','API key is configured')
 disabled.set_disabled(true)
 return [new('default','API key is configured'),custom,tooltip,disabled]
}
