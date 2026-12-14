// SPDX-License-Identifier: GPL-3.0-or-later
module uitoggle

import modules.ui.buttonlike as ui

pub fn checkbox_scope() string {return 'Input'}
pub fn switch_scope() string {return 'Input'}
pub fn switch_field_scope() string {return 'Input'}
pub fn checkbox_description() string {return 'A checkbox component that can be used for multiple choice selections'}
pub fn switch_description_text() string {return 'A switch component that represents binary states like on/off'}
pub fn switch_field_description() string {return 'A field component that combines a label, description, and switch'}
pub fn checkbox_preview(theme &ui.Theme) ui.Node {
 return ui.Node{style:ui.NodeStyle{direction:.column,gap:ui.rem(1.5)},children:[
  ui.example_group('States',[
   ui.single_example('Unselected',new_checkbox(ui.element_id('checkbox_unselected'),.unselected).render(theme)),
   ui.single_example('Placeholder',new_checkbox(ui.element_id('checkbox_indeterminate'),.selected).placeholder(true).render(theme)),
   ui.single_example('Indeterminate',new_checkbox(ui.element_id('checkbox_indeterminate'),.indeterminate).render(theme)),
   ui.single_example('Selected',new_checkbox(ui.element_id('checkbox_selected'),.selected).render(theme)),
  ]),
  ui.example_group('Styles',[
   ui.single_example('Default',new_checkbox(ui.element_id('checkbox_default'),.selected).render(theme)),
   ui.single_example('Filled',new_checkbox(ui.element_id('checkbox_filled'),.selected).fill().render(theme)),
   ui.single_example('ElevationBased',new_checkbox(ui.element_id('checkbox_elevation'),.selected).style(ToggleStyle{kind:.elevation_based,elevation:.editor_surface}).render(theme)),
   ui.single_example('Custom Color',new_checkbox(ui.element_id('checkbox_custom'),.selected).style(ToggleStyle{kind:.custom,color:ui.hsla(f32(142)/360,0.68,0.45,0.7)}).render(theme)),
  ]),
  ui.example_group('Disabled',[
   ui.single_example('Unselected',new_checkbox(ui.element_id('checkbox_disabled_unselected'),.unselected).disabled(true).render(theme)),
   ui.single_example('Selected',new_checkbox(ui.element_id('checkbox_disabled_selected'),.selected).disabled(true).render(theme)),
  ]),
  ui.example_group('With Label',[ui.single_example('Default',new_checkbox(ui.element_id('checkbox_with_label'),.selected).label('Always save on quit').render(theme))]),
  ui.example_group('Extra',[ui.single_example('Visualization-Only',new_checkbox(ui.element_id('viz_only'),.selected).visualization_only(true).render(theme))]),
 ]}
}
pub fn switch_preview(theme &ui.Theme) ui.Node {
 return ui.Node{style:ui.NodeStyle{direction:.column,gap:ui.rem(1.5)},children:[
  ui.example_group('States',[
   ui.single_example('Off',new_switch(ui.element_id('switch_off'),.unselected).on_click(ui.no_op_callback()).render(theme)),
   ui.single_example('On',new_switch(ui.element_id('switch_on'),.selected).on_click(ui.no_op_callback()).render(theme)),
  ]),
  ui.example_group('Colors',[
   ui.single_example('Accent (Default)',new_switch(ui.element_id('switch_accent_style'),.selected).on_click(ui.no_op_callback()).render(theme)),
   ui.single_example('Custom',new_switch(ui.element_id('switch_custom_style'),.selected).color(SwitchColor{kind:.custom,color:ui.hsla(f32(300)/360,0.6,0.6,1)}).on_click(ui.no_op_callback()).render(theme)),
  ]),
  ui.example_group('Disabled',[
   ui.single_example('Off',new_switch(ui.element_id('switch_disabled_off'),.unselected).disabled(true).render(theme)),
   ui.single_example('On',new_switch(ui.element_id('switch_disabled_on'),.selected).disabled(true).render(theme)),
  ]),
  ui.example_group('With Label',[
   ui.single_example('Start Label',new_switch(ui.element_id('switch_with_label_start'),.selected).label('Always save on quit').label_position(.start).render(theme)),
   ui.single_example('End Label',new_switch(ui.element_id('switch_with_label_end'),.selected).label('Always save on quit').label_position(.end).render(theme)),
   ui.single_example('Default Size Label',new_switch(ui.element_id('switch_with_label_default_size'),.selected).label('Always save on quit').label_size(.default_).render(theme)),
   ui.single_example('Small Size Label',new_switch(ui.element_id('switch_with_label_small_size'),.selected).label('Always save on quit').label_size(.small).render(theme)),
  ]),
  ui.example_group('With Keybinding',[ui.single_example('Keybinding',new_switch(ui.element_id('switch_with_keybinding'),.selected).key_binding(KeyBinding{keystrokes:['cmd-s'],secondary:false}).render(theme))]),
 ]}
}
pub fn switch_field_preview(theme &ui.Theme) ui.Node {
 return ui.Node{style:ui.NodeStyle{direction:.column,gap:ui.rem(1.5)},children:[
  ui.example_group('States',[
   ui.single_example('Unselected',new_switch_field(ui.element_id('switch_field_unselected'),'Enable notifications','Receive notifications when new messages arrive.',.unselected,ui.no_op_callback()).render(theme)),
   ui.single_example('Selected',new_switch_field(ui.element_id('switch_field_selected'),'Enable notifications','Receive notifications when new messages arrive.',.selected,ui.no_op_callback()).render(theme)),
  ]),
  ui.example_group('Colors',[
   ui.single_example('Default',new_switch_field(ui.element_id('switch_field_default'),'Default color','This uses the default switch color.',.selected,ui.no_op_callback()).render(theme)),
   ui.single_example('Accent',new_switch_field(ui.element_id('switch_field_accent'),'Accent color','This uses the accent color scheme.',.selected,ui.no_op_callback()).color(SwitchColor{}).render(theme)),
  ]),
  ui.example_group('Disabled',[ui.single_example('Disabled',new_switch_field(ui.element_id('switch_field_disabled'),'Disabled field','This field is disabled and cannot be toggled.',.selected,ui.no_op_callback()).disabled(true).render(theme))]),
  ui.example_group('No Description',[ui.single_example('No Description',new_switch_field(ui.element_id('switch_field_disabled'),'Disabled field',none,.selected,ui.no_op_callback()).render(theme))]),
  ui.example_group('With Tooltip',[
   ui.single_example('Tooltip with Description',new_switch_field(ui.element_id('switch_field_tooltip_with_desc'),'Nice Feature','Enable advanced configuration options.',.unselected,ui.no_op_callback()).tooltip_text('This is content for this tooltip!').render(theme)),
   ui.single_example('Tooltip without Description',new_switch_field(ui.element_id('switch_field_tooltip_no_desc'),'Nice Feature',none,.selected,ui.no_op_callback()).tooltip_text('This is content for this tooltip!').render(theme)),
  ]),
 ]}
}
