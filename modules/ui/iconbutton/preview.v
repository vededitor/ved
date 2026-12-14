// SPDX-License-Identifier: GPL-3.0-or-later
module iconbutton
import modules.ui.buttonlike

pub struct Example {pub: name string button RenderedButton tooltip_text string}
pub struct ExampleGroup {pub: title string examples []Example}
fn sample(name string, button IconButton, theme &buttonlike.Theme) Example {
 return Example{name:name,button:button.layer(.background).render(theme,FixedIconMetrics{})}
}
pub fn preview(theme &buttonlike.Theme) []ExampleGroup {
 return [
  ExampleGroup{title:'Icon Button Styles',examples:[
   sample('Default',new_button('default','Check'),theme),
   sample('Filled',new_button('filled','Check').style(buttonlike.ButtonStyle{kind:.filled}),theme),
   sample('Subtle',new_button('subtle','Check').style(buttonlike.ButtonStyle{kind:.subtle}),theme),
   sample('Tinted',new_button('tinted','Check').style(buttonlike.ButtonStyle{kind:.tinted,tint:.accent}),theme),
   sample('Transparent',new_button('transparent','Check').style(buttonlike.ButtonStyle{kind:.transparent}),theme)
  ]},
  ExampleGroup{title:'Icon Button Shapes',examples:[
   sample('Square',new_button('square','Check').shape(.square).style(buttonlike.ButtonStyle{kind:.filled}),theme),
   sample('Wide',new_button('wide','Check').shape(.wide).style(buttonlike.ButtonStyle{kind:.filled}),theme)
  ]},
  ExampleGroup{title:'Icon Button Sizes',examples:[
   sample('XSmall',new_button('xsmall','Check').icon_size(IconSize{kind:.xsmall}).style(buttonlike.ButtonStyle{kind:.filled}),theme),
   sample('Small',new_button('small','Check').icon_size(IconSize{kind:.small}).style(buttonlike.ButtonStyle{kind:.filled}),theme),
   sample('Medium',new_button('medium','Check').icon_size(IconSize{kind:.medium}).style(buttonlike.ButtonStyle{kind:.filled}),theme),
   sample('XLarge',new_button('xlarge','Check').icon_size(IconSize{kind:.xlarge}).style(buttonlike.ButtonStyle{kind:.filled}),theme)
  ]},
  ExampleGroup{title:'Special States',examples:[
   sample('Disabled',new_button('disabled','Check').disabled(true).style(buttonlike.ButtonStyle{kind:.filled}),theme),
   sample('Selected',new_button('selected','Check').toggle_state(true).style(buttonlike.ButtonStyle{kind:.filled}),theme),
   sample('With Indicator',new_button('indicator','Check').indicator(Indicator{kind:'dot',color:.success}).style(buttonlike.ButtonStyle{kind:.filled}),theme),
   Example{name:'With Tooltip',button:new_button('tooltip','Check').style(buttonlike.ButtonStyle{kind:.filled}).layer(.background).render(theme,FixedIconMetrics{}),tooltip_text:'As mentioned - with a tooltip'}
  ]},
  ExampleGroup{title:'Custom Colors',examples:[
   sample('Custom Icon Color',new_button('custom_color','Check').icon_color(.accent).style(buttonlike.ButtonStyle{kind:.filled}),theme),
   sample('With Alpha',new_button('alpha','Check').alpha(0.5).style(buttonlike.ButtonStyle{kind:.filled}),theme),
   sample('With Hover Color',new_button('hover_color','Check').icon_color(.muted).hover_color(.default_),theme)
  ]}
 ]
}
