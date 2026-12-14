// SPDX-License-Identifier: GPL-3.0-or-later
module buttonlike

pub fn component_scope() string {return 'Input'}
pub fn component_sort_name() string {return 'ButtonZ'}
pub fn component_description() string {
 return 'A button-like element that can be used to create a custom button when\nprebuilt buttons are not sufficient. Use this sparingly, as it is\nunconstrained and may make the UI feel less consistent.\n\nThis is also used to build the prebuilt buttons.'
}
pub fn component_preview(theme &Theme) Node {
 mut basic:=[]Node{}
 basic << single_example('Default',new_button(element_id('default')).child(label('Default')).render(theme))
 basic << single_example('Filled',new_button(element_id('filled')).style(ButtonStyle{kind:.filled}).child(label('Filled')).render(theme))
 basic << single_example('Subtle',new_button(element_id('outline')).style(ButtonStyle{kind:.subtle}).child(label('Subtle')).render(theme))
 basic << single_example('Tinted',new_button(element_id('tinted_accent_style')).style(ButtonStyle{kind:.tinted,tint:.accent}).child(label('Accent')).render(theme))
 basic << single_example('Transparent',new_button(element_id('transparent')).style(ButtonStyle{kind:.transparent}).child(label('Transparent')).render(theme))
 mut rounded:=[]Node{}
 rounded << single_example('Left Rounded',new_rounded_left(element_id('left_rounded')).child(label('Left Rounded')).style(ButtonStyle{kind:.filled}).render(theme))
 rounded << single_example('Right Rounded',new_rounded_right(element_id('right_rounded')).child(label('Right Rounded')).style(ButtonStyle{kind:.filled}).render(theme))
 pair:=Node{style:NodeStyle{direction:.row,align:.center,gap:px(1)},children:[
  new_rounded_left(element_id('bg_left')).child(label('Left')).style(ButtonStyle{kind:.filled}).render(theme),
  new_rounded_right(element_id('bg_right')).child(label('Right')).style(ButtonStyle{kind:.filled}).render(theme),
 ]}
 rounded << single_example('Button Group',pair)
 return Node{style:NodeStyle{direction:.column,gap:rem(1.5)},children:[example_group('',basic),example_group('Button Group Constructors',rounded)]}
}
