module uikeybinding
fn test_text_modifiers_and_platforms() {
 key:='pageup'; modifiers:=Modifiers{function:true,control:true,platform:true,alt:true,shift:true}
 assert keystroke_text(&modifiers,&key,.mac,false)=='Fn-Control-Command-Option-Shift-PageUp'
 assert keystroke_text(&modifiers,&key,.linux,true)=='fn-ctrl-super-alt-shift-pageup'
 assert keystroke_text(&modifiers,&key,.windows,false)=='Fn-Ctrl-Win-Alt-Shift-PageUp'
}
fn test_binding_precedence_context_fallback_and_empty() {
 app:=App{platform:.mac}; action:='save'
 window:=BindingWindow{focused:7,bindings:[Binding{action:'save',keystrokes:[Keystroke{key:'a'}]},Binding{action:'save',focus:7,keystrokes:[Keystroke{key:'b'}]},Binding{action:'save',keystrokes:[Keystroke{key:'c'}]}]}
 binding:=for_action(&action,&app)
 assert binding.keyboard_shortcut_text(&window) or {''} == 'B'
 assert !binding.has_binding(&window)
 focused:=for_action_in(&action,99,&app)
 assert focused.has_binding(&window)
 assert focused.keyboard_shortcut_text(&window) or {''} == 'C'
 empty:=from_keystrokes([]Keystroke{},false)
 assert empty.keyboard_shortcut_text(&window)==none
}
fn test_shared_source_clone_retains_original_owner() {
 binding:=from_keystrokes([Keystroke{key:'s'}],false)
 clone:=binding.clone()
 match binding.source { StrokeSource { assert binding.source.items.strong_count()==2 } else { assert false } }
 window:=BindingWindow{}
 assert clone.keyboard_shortcut_text(&window) or {''} == 'S'
 assert binding.keyboard_shortcut_text(&window) or {''} == 'S'
}
fn test_icons_are_distinct_and_modifier_order_is_preserved() {
 backspace:='backspace'; delete_key:='delete'; control:='control'
 assert icon_for_key(&backspace,.mac) or {panic('icon')} != icon_for_key(&delete_key,.mac) or {panic('icon')}
 assert icon_for_key(&control,.linux)==none
 m:=Modifiers{control:true,platform:true,alt:true}
 icons:=render_modifiers(&m,.mac,none,none,true)
 assert icons.len==3 && icons[1].icon==?IconName(.option) && icons[2].icon==?IconName(.command)
 labels:=render_modifiers(&m,.windows,none,none,true)
 assert labels.len==6 && labels[0].text=='Ctrl' && labels[2].text=='Alt' && labels[4].text=='Win' && labels[5].text=='+'
}
fn test_label_style_groups_modifiers_and_key_metrics() {
 stroke:=Keystroke{key:'x',modifiers:Modifiers{control:true,shift:true}}
 elements:=render_keybinding_keystroke_with_style(&stroke,none,none,.mac,false,.label)
 assert elements.len==2 && elements[0].kind==.group && elements[0].right_margin==0.125
 assert elements[0].children[0].text=='⌃' && elements[1].kind==.label
 compact:=new_key('x',none).render(1)
 word:=new_key('Space',none).render(1)
 assert compact.fixed_width && compact.horizontal_padding==0
 assert !word.fixed_width && word.horizontal_padding==0.125
}
fn test_visibility_disabled_and_render_platform_distinction() {
 mut app:=App{platform:.linux}; window:=BindingWindow{}
 binding:=from_keystrokes([Keystroke{key:'s',modifiers:Modifiers{platform:true}}],false).platform_style(.mac).disabled(true)
 assert binding.keyboard_shortcut_text(&window) or {''} == 'Command-S'
 output:=binding.render(&window,&app)
 assert output.groups[0][0].text=='Super-S' && output.groups[0][0].color==.disabled
 set_default_visibility(mut app,false)
 hidden:=from_keystrokes([Keystroke{key:'s'}],false).render(&window,&app)
 assert hidden.empty && app.refreshed_windows==1
}
fn test_chords_and_vim_global() {
 mut app:=App{platform:.linux}; set_vim_mode(mut app,true)
 strokes:=[Keystroke{key:'k',modifiers:Modifiers{control:true}},Keystroke{key:'s',modifiers:Modifiers{control:true}}]
 assert text_for_keystrokes(&strokes,&app)=='ctrl-k ctrl-s'
 assert text_for_keybinding_keystrokes(&strokes,&app)=='ctrl-k ctrl-s'
}
fn test_preview_and_component_metadata() { examples:=preview(); assert examples.len==6; assert scope()=='Typography'; assert name()=='KeyBinding'; assert description().contains('vim'); assert default_keybinding_visibility() }
