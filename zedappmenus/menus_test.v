module zedappmenus

import sync.arc

fn names(items &[]MenuItem) []string {
 mut result := []string{}
 for item in items { result << item.name.clone() }
 return result
}

fn test_exact_top_level_order_and_platform_branches() {
 for platform in [Platform.linux, .macos, .windows] {
  mut app := App{platform: platform}
  tree := app_menus(mut app)
  menus := tree.menus()
  mut top := []string{}
  for menu in *menus { top << menu.name.clone(); assert !menu.disabled }
  assert top == ['Zed', 'File', 'Edit', 'Selection', 'View', 'Go', 'Run', 'Window', 'Help']
  application := names(&(*menus)[0].items)
  files := names(&(*menus)[1].items)
  assert ('Services' in application) == (platform == .macos)
  assert ('Hide Zed' in application) == (platform == .macos)
  assert ('Install CLI' in application) == (platform != .windows)
  assert ('Open File...' in files) == (platform != .macos)
  assert (if platform == .macos { 'Open…' } else { 'Open Folder...' }) in files
  assert (*menus)[0].items.len == if platform == .macos { 15 } else if platform == .windows { 10 } else { 11 }
  assert (*menus)[1].items.len == if platform == .macos { 16 } else { 17 }
  assert (*menus)[0].items[3].children.len == 12
  assert (*menus)[2].items.len == 12 && (*menus)[3].items.len == 15
  assert (*menus)[5].items.len == 18 && (*menus)[6].items.len == 14
  assert (*menus)[7].items.len == 3 && (*menus)[8].items.len == 13
 }
}

fn test_ai_and_developer_controls_preserve_order() {
 for disabled in [false, true] {
  for channel in [ReleaseChannel.stable, .preview, .nightly, .dev] {
   mut app := App{disable_ai: disabled, release_channel: channel}
   tree := app_menus(mut app)
  menus := tree.menus()
   view := names(&(*menus)[4].items)
   assert ('Agent Panel' in view) == !disabled
   assert ('Toggle GPUI Inspector' in view) == (channel == .dev)
   assert view.len == 21 - int(disabled) + if channel == .dev { 2 } else { 0 }
   assert view[0..5] == ['Zoom In', 'Zoom Out', 'Reset Zoom', 'Reset All Zoom', '']
   assert (*menus)[4].items[9].children.len == 4
   assert view[view.len - 1] == ''
  }
 }
}

fn test_explicit_action_arguments_and_native_roles() {
 mut app := App{}
 tree := app_menus(mut app)
  menus := tree.menus()
 zoom := &(*menus)[4].items[0].action
 assert zoom.type_name == 'zed_actions::IncreaseBufferFontSize'
 assert 'persist' in zoom.parameters
 assert zoom.parameters['persist'].kind == .boolean && !zoom.parameters['persist'].boolean
 close := &(*menus)[1].items[14].action
 assert close.type_name == 'workspace::CloseActiveItem'
 assert 'save_intent' in close.parameters && close.parameters['save_intent'].kind == .none
 assert close.parameters['close_pinned'].boolean
 assert (*menus)[2].items[0].os_action == .undo
 assert (*menus)[2].items[3].os_action == .cut
 assert (*menus)[2].items[6].os_action == .paste
 assert (*menus)[2].items[8].action.factory == .find
 assert (*menus)[3].items[6].action.parameters['skip_soft_wrap'].boolean
 assert !(*menus)[3].items[8].action.parameters['replace_newest'].boolean
 assert (*menus)[6].items[0].action.factory == .via_modal
 assert 'reveal_target' in (*menus)[6].items[0].action.parameters
 assert (*menus)[8].items[9].action.parameters['url'].text == 'https://zed.dev/docs'
 assert (*menus)[8].items[11].action.parameters['url'].text == 'https://twitter.com/zeddotdev'
 assert (*menus)[8].items[12].action.parameters['url'].text == 'https://zed.dev/jobs'
}

fn detached_menus() MenuTree {
 mut app := App{platform: .macos, release_channel: .dev}
 return app_menus(mut app)
}

fn test_owned_result_outlives_context_and_missing_host_fails() {
 tree := detached_menus()
 menus := tree.menus()
 assert (*menus)[0].items[5].system_menu == .services
 assert (*menus)[8].items[9].action.parameters['url'].text == 'https://zed.dev/docs'
 UnavailableMenuHost{}.install(tree) or {
  assert err.msg().contains('unavailable')
  return
 }
 assert false
}

fn read_menu_owner() arc.Weak[MenuStorage] {
 mut app := App{}
 tree := app_menus(mut app)
 weak := tree.owner.downgrade()
 assert tree.menus().len == 9
 return weak
}

fn failed_install_owner() arc.Weak[MenuStorage] {
 mut app := App{}
 tree := app_menus(mut app)
 weak := tree.owner.downgrade()
 UnavailableMenuHost{}.install(tree) or { return weak }
 panic('missing host unexpectedly succeeded')
}

fn test_last_owner_releases_menu_storage() {
 read := read_menu_owner()
 assert read.upgrade() == none
 installed := failed_install_owner()
 assert installed.upgrade() == none
}
