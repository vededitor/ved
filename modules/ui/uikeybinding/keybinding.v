// Translation of crates/ui/src/components/keybinding.rs.
module uikeybinding

import sync.arc

pub enum PlatformStyle { mac linux windows }
pub enum KeyBindingStyle { default_style label }
pub enum Color { muted default_color disabled custom }
pub enum IconName { arrow_left arrow_right arrow_up arrow_down backspace delete_key return_key tab space escape page_down page_up shift control command option }
pub struct Modifiers {
pub:
 function bool
 control bool
 platform bool
 alt bool
 shift bool
}
pub fn (m &Modifiers) modified() bool { return m.function || m.control || m.platform || m.alt || m.shift }
pub struct Keystroke implements IClone {
pub:
 modifiers Modifiers
 key string
}
pub struct KeystrokeList { pub: values []Keystroke }
pub struct ActionSource { pub: action string focus ?int }
pub struct StrokeSource { pub: items arc.Arc[KeystrokeList] }
pub type Source = ActionSource | StrokeSource
pub fn (s &Source) clone() Source {
 return match s {
  ActionSource { Source(ActionSource{action: s.action.clone(), focus: s.focus}) }
  StrokeSource { Source(StrokeSource{items: s.items.clone()}) }
 }
}
pub struct App {
pub mut:
 vim_enabled bool
 visible bool = true
 platform PlatformStyle = .linux
 refreshed_windows int
}
pub struct Binding implements IClone {
pub:
 action string
 focus ?int
 keystrokes []Keystroke
}
// The host supplies keymap entries in insertion order. Reverse lookup preserves
// user-over-default precedence and context matching from GPUI's Window APIs.
pub struct BindingWindow {
pub:
 focused ?int
 bindings []Binding
}
pub fn (window &BindingWindow) highest_precedence(action &string, focus ?int) ?[]Keystroke {
 for i := window.bindings.len - 1; i >= 0; i-- {
  b := &window.bindings[i]
  if b.action == *action && b.focus == focus { return b.keystrokes.clone() }
 }
 return none
}
pub struct KeyBinding {
pub:
 source Source
pub mut:
 size_value ?f32
 style_value KeyBindingStyle
 color_value ?Color
 platform_value PlatformStyle
 vim_enabled bool
 disabled_value bool
}
pub fn default_visibility(app &App) bool { return app.visible }
pub fn set_default_visibility(mut app App, visible bool) { app.visible = visible; app.refreshed_windows++ }
pub fn is_vim_mode(app &App) bool { return app.vim_enabled }
pub fn set_vim_mode(mut app App, enabled bool) { app.vim_enabled = enabled }
pub fn new(action &string, focus ?int, app &App) KeyBinding {
 return KeyBinding{source: ActionSource{action: action.clone(), focus: focus}, platform_value: app.platform, vim_enabled: app.vim_enabled}
}
pub fn for_action(action &string, app &App) KeyBinding { return new(action, none, app) }
pub fn for_action_in(action &string, focus int, app &App) KeyBinding { return new(action, focus, app) }
pub fn from_keystrokes(strokes []Keystroke, vim_mode bool) KeyBinding {
 return KeyBinding{source: StrokeSource{items: arc.new(KeystrokeList{values: strokes})}, vim_enabled: vim_mode, platform_value: native_platform()}
}
pub fn native_platform() PlatformStyle {
 $if macos { return .mac } $else $if windows { return .windows } $else { return .linux }
}
pub fn (binding &KeyBinding) clone() KeyBinding {
 return KeyBinding{source: binding.source.clone(), size_value: binding.size_value, style_value: binding.style_value, color_value: binding.color_value, platform_value: binding.platform_value, vim_enabled: binding.vim_enabled, disabled_value: binding.disabled_value}
}
pub fn (binding KeyBinding) platform_style(platform PlatformStyle) KeyBinding { mut out := binding; out.platform_value = platform; return out }
pub fn (binding KeyBinding) size(size f32) KeyBinding { mut out := binding; out.size_value = size; return out }
pub fn (binding KeyBinding) style(style KeyBindingStyle) KeyBinding { mut out := binding; out.style_value = style; return out }
pub fn (binding KeyBinding) color(color Color) KeyBinding { mut out := binding; out.color_value = color; return out }
pub fn (binding KeyBinding) disabled(disabled bool) KeyBinding { mut out := binding; out.disabled_value = disabled; return out }
pub fn (binding KeyBinding) vim_mode(enabled bool) KeyBinding { mut out := binding; out.vim_enabled = enabled; return out }
pub fn (binding &KeyBinding) has_binding(window &BindingWindow) bool {
 match binding.source {
  ActionSource {
   if focus := binding.source.focus {
    if _ := window.highest_precedence(&binding.source.action, focus) { return true }
    if _ := window.highest_precedence(&binding.source.action, none) { return true }
   }
  }
  StrokeSource {}
 }
 return false
}
pub fn (binding &KeyBinding) resolve_keystrokes(window &BindingWindow) ?[]Keystroke {
 match binding.source {
  ActionSource {
   focus := binding.source.focus or { window.focused or { -1 } }
   if focus >= 0 {
    if strokes := window.highest_precedence(&binding.source.action, focus) { if strokes.len > 0 { return strokes } return none }
   }
   strokes := window.highest_precedence(&binding.source.action, none) or { return none }
   if strokes.len > 0 { return strokes }
  }
  StrokeSource { strokes := binding.source.items.get().values.clone(); if strokes.len > 0 { return strokes } }
 }
 return none
}
pub fn (binding &KeyBinding) keyboard_shortcut_text(window &BindingWindow) ?string {
 strokes := binding.resolve_keystrokes(window) or { return none }
 return strokes_text(&strokes, binding.platform_value, binding.vim_enabled)
}
// Native rendering consumes these descriptions. Layout metrics, icon choices,
// colors, separator placement, and grouping are computed here, not in the adapter.
pub enum ElementKind { key label icon separator group }
pub struct KeyElement {
pub:
 kind ElementKind
 text string
 icon ?IconName
 color Color
 size f32
 fixed_width bool
 horizontal_padding f32
 line_height f32 = 1
 right_margin f32
 children []KeyElement
}
pub struct Key { pub: text string color_value ?Color size_value ?f32 }
pub fn new_key(text string, color ?Color) Key { return Key{text: text, color_value: color} }
pub fn (key Key) size(size ?f32) Key { return Key{text: key.text, color_value: key.color_value, size_value: size} }
pub fn (key Key) render(default_size f32) KeyElement {
 single := key.text.len == 1
 return KeyElement{kind: .key, text: key.text, color: key.color_value or { Color.muted }, size: key.size_value or { default_size }, fixed_width: single, horizontal_padding: if single { f32(0) } else { f32(0.125) }}
}
pub struct LabelKey { pub: text string color_value ?Color size_value ?f32 }
pub fn new_label_key(text string, color ?Color) LabelKey { return LabelKey{text: text, color_value: color} }
pub fn (key LabelKey) size(size ?f32) LabelKey { return LabelKey{text: key.text, color_value: key.color_value, size_value: size} }
pub fn (key LabelKey) render(default_size f32) KeyElement { return KeyElement{kind: .label, text: key.text, color: key.color_value or { Color.default_color }, size: key.size_value or { default_size }} }
pub struct KeyIcon { pub: icon IconName color_value ?Color size_value ?f32 }
pub fn new_key_icon(icon IconName, color ?Color) KeyIcon { return KeyIcon{icon: icon, color_value: color} }
pub fn (key KeyIcon) size(size ?f32) KeyIcon { return KeyIcon{icon: key.icon, color_value: key.color_value, size_value: size} }
pub fn (key KeyIcon) render(default_size f32) KeyElement { return KeyElement{kind: .icon, icon: key.icon, color: key.color_value or { Color.muted }, size: key.size_value or { default_size }} }
pub fn capitalize(text &string) string {
 chars := text.runes()
 if chars.len == 0 { return '' }
 return chars[0].str().to_upper() + text[chars[0].str().len..]
}
pub fn icon_for_key(key &string, platform PlatformStyle) ?IconName {
 return match *key {
  'left' { .arrow_left } 'right' { .arrow_right } 'up' { .arrow_up } 'down' { .arrow_down }
  'backspace' { .backspace } 'delete' { .delete_key } 'return', 'enter' { .return_key }
  'tab' { .tab } 'space' { .space } 'escape' { .escape } 'pagedown' { .page_down } 'pageup' { .page_up }
  'shift' { if platform == .mac { IconName.shift } else { return none } }
  'control', 'function' { if platform == .mac { IconName.control } else { return none } }
  'platform' { if platform == .mac { IconName.command } else { return none } }
  'alt' { if platform == .mac { IconName.option } else { return none } }
  else { return none }
 }
}
fn styled_text(text string, color ?Color, size ?f32, style KeyBindingStyle) KeyElement {
 if style == .label { return new_label_key(text, color).size(size).render(1) }
 return new_key(text, color).size(size).render(1)
}
pub fn render_key(key &string, color ?Color, platform PlatformStyle, size ?f32, style KeyBindingStyle) KeyElement {
 if icon := icon_for_key(key, platform) { return new_key_icon(icon, color).size(size).render(0.875) }
 return styled_text(capitalize(key), color, size, style)
}
pub fn render_modifiers(modifiers &Modifiers, platform PlatformStyle, color ?Color, size ?f32, trailing bool) []KeyElement {
 return render_modifiers_with_style(modifiers, platform, color, size, trailing, .default_style)
}
pub fn render_modifiers_with_style(m &Modifiers, platform PlatformStyle, color ?Color, size ?f32, trailing bool, style KeyBindingStyle) []KeyElement {
 enabled := [m.function, m.control, m.alt, m.platform, m.shift]
 mac_labels := ['Fn', '⌃', '⌥', '⌘', '⇧']
 linux_labels := ['Fn', 'Ctrl', 'Alt', 'Super', 'Shift']
 windows_labels := ['Fn', 'Ctrl', 'Alt', 'Win', 'Shift']
 icons := [IconName.control, .control, .option, .command, .shift]
 mut out := []KeyElement{}
 for i, active in enabled {
  if !active { continue }
  if out.len > 0 && platform != .mac { out << if style == .label { styled_text('+', color, size, style) } else { KeyElement{kind: .separator, text: '+'} } }
  if platform == .mac && style == .default_style { out << new_key_icon(icons[i], color).size(size).render(0.875) }
  else { text := match platform { .mac { mac_labels[i].clone() } .linux { linux_labels[i].clone() } .windows { windows_labels[i].clone() } }; out << styled_text(text, color, size, style) }
 }
 if m.modified() && trailing && platform != .mac { out << if style == .label { styled_text('+', color, size, style) } else { KeyElement{kind: .separator, text: '+'} } }
 return out
}
pub fn render_keybinding_keystroke(stroke &Keystroke, color ?Color, size ?f32, platform PlatformStyle, vim bool) []KeyElement {
 return render_keybinding_keystroke_with_style(stroke, color, size, platform, vim, .default_style)
}
pub fn render_keybinding_keystroke_with_style(stroke &Keystroke, color ?Color, size ?f32, platform PlatformStyle, vim bool, style KeyBindingStyle) []KeyElement {
 if vim || platform != .mac { return [styled_text(keystroke_text(&stroke.modifiers, &stroke.key, platform, vim), color, size, style)] }
 mut out := []KeyElement{}
 modifiers := render_modifiers_with_style(&stroke.modifiers, platform, color, size, true, style)
 if style == .label && modifiers.len > 0 { out << KeyElement{kind: .group, children: modifiers, right_margin: 0.125} } else { out << modifiers }
 out << render_key(&stroke.key, color, platform, size, style)
 return out
}
pub struct RenderedBinding { pub: empty bool debug_selector string gap f32 = 0.25 vertical_padding f32 groups [][]KeyElement }
pub fn (binding KeyBinding) render(window &BindingWindow, app &App) RenderedBinding {
 if !default_visibility(app) { return RenderedBinding{empty: true} }
 strokes := binding.resolve_keystrokes(window) or { return RenderedBinding{empty: true} }
 color := if binding.disabled_value { ?Color(.disabled) } else { binding.color_value or { if binding.style_value == .label { Color.default_color } else { Color.muted } } }
 mut keys := []string{}
 mut groups := [][]KeyElement{}
 for stroke in strokes {
  keys << stroke.key.clone()
  // The original renderer uses the current platform, while accessibility text
  // uses platform_value. Preserve this distinction rather than silently fixing it.
  groups << render_keybinding_keystroke_with_style(&stroke, color, binding.size_value, app.platform, binding.vim_enabled, binding.style_value)
 }
 return RenderedBinding{debug_selector: 'KEY_BINDING-' + keys.join(' '), groups: groups, vertical_padding: if binding.style_value == .default_style { f32(0.125) } else { f32(0) }}
}
pub fn keystroke_text(m &Modifiers, key &string, platform PlatformStyle, vim bool) string {
 mut parts := []string{}
 if m.function { parts << if vim { 'fn' } else { 'Fn' } }
 if m.control { parts << if vim { 'ctrl' } else if platform == .mac { 'Control' } else { 'Ctrl' } }
 if m.platform { parts << match platform { .mac { if vim { 'cmd' } else { 'Command' } } .linux { if vim { 'super' } else { 'Super' } } .windows { if vim { 'win' } else { 'Win' } } } }
 if m.alt { parts << if platform == .mac { if vim { 'option' } else { 'Option' } } else { if vim { 'alt' } else { 'Alt' } } }
 if m.shift { parts << if vim { 'shift' } else { 'Shift' } }
 parts << if vim { key.clone() } else { match *key { 'pageup' { 'PageUp' } 'pagedown' { 'PageDown' } else { capitalize(key) } } }
 return parts.join('-')
}
fn strokes_text(strokes &[]Keystroke, platform PlatformStyle, vim bool) string {
 mut parts := []string{}
 for stroke in strokes { parts << keystroke_text(&stroke.modifiers, &stroke.key, platform, vim) }
 return parts.join(' ')
}
pub fn text_for_action(action &string, window &BindingWindow, app &App) ?string { strokes := window.highest_precedence(action, none) or { return none }; return text_for_keybinding_keystrokes(&strokes, app) }
pub fn text_for_keystrokes(strokes &[]Keystroke, app &App) string { return strokes_text(strokes, app.platform, app.vim_enabled) }
pub fn text_for_keybinding_keystrokes(strokes &[]Keystroke, app &App) string { return strokes_text(strokes, app.platform, app.vim_enabled) }
pub fn text_for_keystroke(modifiers &Modifiers, key &string, app &App) string { return keystroke_text(modifiers, key, app.platform, app.vim_enabled) }
pub fn scope() string { return 'Typography' }
pub fn name() string { return 'KeyBinding' }
pub fn description() string { return 'A component that displays a key binding, supporting different platform styles and vim mode.' }
pub fn parse_keystroke(input &string) ?Keystroke {
 parts := input.split('-')
 if parts.len == 0 || parts.last().len == 0 { return none }
 mut function := false; mut control := false; mut platform := false; mut alt := false; mut shift := false
 for p in parts[..parts.len-1] { match p { 'fn' { function=true } 'ctrl' { control=true } 'cmd', 'super', 'win' { platform=true } 'alt', 'option' { alt=true } 'shift' { shift=true } else { return none } } }
 return Keystroke{key: parts.last().clone(), modifiers: Modifiers{function: function, control: control, platform: platform, alt: alt, shift: shift}}
}
pub fn keybinding(input &string) KeyBinding { mut strokes := []Keystroke{}; for chunk in input.fields() { if stroke := parse_keystroke(&chunk) { strokes << stroke } }; return from_keystrokes(strokes, false) }
pub fn preview() []KeyBinding {
 cmd:='cmd-s'; ctrl:='ctrl-s'; simple:='s'; escape:='ctrl-escape'
 return [keybinding(&cmd).platform_style(.mac), keybinding(&ctrl).platform_style(.linux), keybinding(&ctrl).platform_style(.windows), keybinding(&simple).platform_style(.mac).vim_mode(true), keybinding(&ctrl).platform_style(.linux).vim_mode(true), keybinding(&escape).platform_style(.windows).vim_mode(true)]
}

pub fn default_keybinding_visibility() bool { return true }
