// SPDX-License-Identifier: GPL-3.0-or-later
module aisettingitem

import sync.arc

pub enum AiSettingItemStatus { stopped starting running error auth_required client_secret_required authenticating }
pub enum Color { muted success error warning }
pub enum AiSettingItemSource { extension custom registry }

pub fn (status AiSettingItemStatus) tooltip_text() string {
 return match status {
  .stopped {'Server is stopped.'}
  .starting {'Server is starting.'}
  .running {'Server is active.'}
  .error {'Server has an error.'}
  .auth_required {'Authentication Required.'}
  .client_secret_required {'Client Secret Required.'}
  .authenticating {'Waiting for Authorization…'}
 }
}
pub fn (status AiSettingItemStatus) indicator_color() ?Color {
 return match status {.stopped {none} .starting,.authenticating {Color.muted} .running {Color.success} .error {Color.error} .auth_required,.client_secret_required {Color.warning}}
}
pub fn (status AiSettingItemStatus) is_animated() bool {return status in [.starting,.authenticating]}
pub fn (source AiSettingItemSource) icon_name() string {return match source {.extension {'zed_src_extension'} .custom {'zed_src_custom'} .registry {'acp_registry'}}}
pub fn (source AiSettingItemSource) tooltip_text(label &string) string {
 return match source {.extension {'${*label} was installed from an extension.'} .custom {'${*label} was configured manually.'} .registry {'${*label} was installed from the ACP registry.'}}
}

// Owned rendering boundary for GPUI AnyElement. A renderer consumes this
// ordered tree, including its animation and theme-relative style properties.
pub struct Element {
pub mut:
 kind string
 id string
 text ?arc.Arc[string]
 icon string
 color ?Color
 tooltip string
 styles []string
 children []Element
 animation ?Animation
}
pub struct Animation {
pub:
 id string
 seconds f64
 repeat bool
 opacity_min f64
 opacity_max f64
}

pub interface Renderer { render(Element) ! }
pub struct MissingRenderer {}
pub fn (_ MissingRenderer) render(_ Element) ! {return error('GPUI element renderer adapter unavailable')}

pub fn element(kind string) Element {return Element{kind:kind}}
pub fn label(text string) Element {return Element{kind:'label',text:arc.new(text)}}
pub fn icon(name string) Element {return Element{kind:'icon',icon:name,color:.muted,styles:['size_small']}}
pub fn button(id string, name string) Element {return Element{kind:'icon_button',id:id,icon:name,color:.muted,styles:['icon_size_small']}}

/// A reusable setting item row for AI-related configuration lists.
pub struct AiSettingItem {
mut:
 id string
 status AiSettingItemStatus
 source AiSettingItemSource
 icon_value ?Element
 label_value arc.Arc[string]
 detail_label_value ?arc.Arc[string]
 actions []Element
 details_value ?Element
}

pub fn new_item(id string, text string, status AiSettingItemStatus, source AiSettingItemSource) AiSettingItem {
 return AiSettingItem{id:id,status:status,source:source,label_value:arc.new(text)}
}
pub fn (item AiSettingItem) icon(value Element) AiSettingItem {mut output:=item;output.icon_value=value;return output}
pub fn (item AiSettingItem) detail_label(value string) AiSettingItem {mut output:=item;output.detail_label_value=arc.new(value);return output}
pub fn (item AiSettingItem) action(value Element) AiSettingItem {mut output:=item;output.actions<<value;return output}
pub fn (item AiSettingItem) details(value Element) AiSettingItem {mut output:=item;output.details_value=value;return output}

pub fn (item AiSettingItem) render() Element {
 source_id:='source-${item.id}'
 icon_id:='icon-${item.id}'
 status_tooltip:=item.status.tooltip_text()
 source_tooltip:=item.source.tooltip_text(item.label_value.get())
 mut fallback:='?'
 runes:=item.label_value.get().runes()
 if runes.len>0 {
  r:=runes[0]
  fallback=if r>=`a` && r<=`z` {(r-32).str()} else {r.str()}
 }
 icon_element:=item.icon_value or {Element{
  kind:'h_flex'
  styles:['size_5','flex_none','justify_center','rounded_sm','border_1','border_color:border_variant','background:element_active:0.2']
  children:[Element{kind:'label',text:arc.new(fallback),color:.muted,styles:['size_small','buffer_font']}]
 }}
 icon_child:=if item.status.is_animated() {Element{
  kind:'div',children:[icon_element],animation:Animation{id:'icon-pulse-${item.id}',seconds:2,repeat:true,opacity_min:0.4,opacity_max:0.8}
 }} else {icon_element}
 mut icon_container:=Element{kind:'div',id:icon_id,styles:['relative','flex_none'],tooltip:status_tooltip,children:[icon_child]}
 if color:=item.status.indicator_color() {
  icon_container.children<<Element{kind:'icon_decoration',icon:'dot',color:color,styles:['background:panel_background','size_px:12','position_x_px:-3','position_y_px:-3']}
 }
 mut name_row:=Element{kind:'h_flex',styles:['flex_1','min_w_0','gap_1p5'],children:[
  icon_container,
  Element{kind:'label',text:item.label_value,styles:['flex_shrink_0','truncate']},
  Element{kind:'div',id:source_id,styles:['min_w_0','flex_none'],tooltip:source_tooltip,children:[icon(item.source.icon_name())]},
 ]}
 if detail:=item.detail_label_value {name_row.children<<Element{kind:'label',text:detail,color:.muted,styles:['size_small']}}
 mut row:=Element{kind:'h_flex',styles:['min_w_0','w_full','gap_1p5','justify_between'],children:[name_row]}
 if item.actions.len>0 {row.children<<Element{kind:'h_flex',styles:['gap_0p5','flex_none'],children:item.actions}}
 mut output:=Element{kind:'v_flex',id:item.id,styles:['min_w_0','py_2'],children:[row]}
 if details:=item.details_value {output.children<<details}
 return output
}

pub fn scope() string {return 'Agent'}
pub fn description() string {return 'A reusable row used in AI-related configuration lists to display a server or provider\'s name, source, current status, and associated actions.'}
fn container(child Element) Element {return Element{kind:'v_flex',styles:['w_80','p_2','gap_2','border_1','border_color:border_variant','background:panel_background'],children:[child]}}
fn single_example(title string, child Element) Element {return Element{kind:'single_example',text:arc.new(title),children:[container(child)]}}
fn details_row(icon_name string, color Color, message string) Element {
 return Element{kind:'h_flex',styles:['py_1','min_w_0','w_full','gap_2','justify_between'],children:[Element{
  kind:'h_flex',styles:['pr_4','min_w_0','w_full','gap_2'],children:[
   Element{kind:'icon',icon:icon_name,color:color,styles:['size_xsmall']},
   Element{kind:'div',styles:['min_w_0','flex_1'],children:[Element{kind:'label',text:arc.new(message),color:.muted,styles:['size_small']}]}
  ]
 }]}
}

pub fn preview() Element {
 mut error_details:=details_row('x_circle',.error,'Failed to connect: connection refused')
 error_details.children<<Element{kind:'button',id:'logout',text:arc.new('Log Out'.to_owned()),styles:['style_outlined','label_size_small']}
 return Element{kind:'example_group',children:[
  single_example('MCP server with letter avatar (running)',new_item('ext-mcp','Postgres',.running,.extension).detail_label('3 tools').action(button('menu','settings')).action(button('toggle','check')).render()),
  single_example('MCP server (stopped)',new_item('custom-mcp','my-local-server',.stopped,.custom).render()),
  single_example('MCP server (starting, animated)',new_item('starting-mcp','Context7',.starting,.extension).render()),
  single_example('Agent with icon (running)',new_item('ext-agent','Claude Agent',.running,.extension).icon(icon('ai_claude')).action(button('restart','rotate_cw')).action(button('delete','trash')).render()),
  single_example('Registry agent (starting, animated)',new_item('reg-agent','Devin Agent',.starting,.registry).icon(icon('zed_assistant')).render()),
  single_example('Error with details',new_item('error-mcp','Amplitude',.error,.extension).details(error_details).render()),
 ]}
}
