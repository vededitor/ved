// Zed crates/language_onboarding/src/python.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module basedpyrightbanner

import ui

pub const key = 'basedpyright-banner'
pub enum ToolbarItemLocation { hidden secondary }
pub type Unsubscribe = fn (u64)
fn noop(_ u64) {}

pub interface BannerHost {
	dismissed(key &string) bool
	editor_target_path(item u64) ?string
mut:
	subscribe_project(workspace u64) u64
	set_dismissed(key &string, value bool)
	notify()
	open_url(url &string)
}
pub struct BasedPyrightBanner implements Drop {
mut:
	dismissed bool
	have_basedpyright bool
	subscription u64
	unsubscribe Unsubscribe = noop
}
pub fn new(workspace u64, mut host BannerHost, unsubscribe Unsubscribe) BasedPyrightBanner {
	subscription := host.subscribe_project(workspace)
	banner_key := key
	return BasedPyrightBanner{dismissed: host.dismissed(&banner_key), subscription: subscription, unsubscribe: unsubscribe}
}
pub fn (mut banner BasedPyrightBanner) language_server_added(name &string) {
	if *name == 'basedpyright' { banner.have_basedpyright = true }
}
pub fn (banner &BasedPyrightBanner) onboarding_banner_enabled() bool {
	return !banner.dismissed && banner.have_basedpyright
}
pub fn (mut banner BasedPyrightBanner) dismiss(mut host BannerHost) {
	banner.dismissed = true
	banner_key := key
	host.set_dismissed(&banner_key, true)
	host.notify()
}
pub fn learn_more(mut host BannerHost) {
	url := 'https://zed.dev/docs/languages/python'
	host.open_url(&url)
}
pub fn (banner &BasedPyrightBanner) render(frame ui.Rect) ui.Element {
	if !banner.onboarding_banner_enabled() {
		return ui.view(key, frame, ui.BoxStyle{transparent: true}, [])
	}
	return ui.view(key, frame, ui.BoxStyle{bg: 0x303840, radius: 4}, [
		ui.label('', 'Basedpyright is now the only default language server for Python', ui.rect(8, 4, frame.width - 150, 20), ui.TextStyle{}),
		ui.label('', 'We have disabled PyRight and pylsp by default. They can be re-enabled in your settings.', ui.rect(8, 26, frame.width - 150, 20), ui.TextStyle{size: 12, color: 0xaaaaaa}),
		ui.label('learn-more', 'Learn More ⇗', ui.rect(frame.width - 140, 12, 110, 28), ui.TextStyle{size: 12}),
		ui.label('dismiss', '×', ui.rect(frame.width - 28, 12, 24, 28), ui.TextStyle{align: .center}),
	])
}
pub fn (banner &BasedPyrightBanner) set_active_pane_item(item ?u64, host &BannerHost) ToolbarItemLocation {
	if !banner.onboarding_banner_enabled() { return .hidden }
	if id := item {
		if path := host.editor_target_path(id) {
			if path.ends_with('.py') { return .secondary }
		}
	}
	return .hidden
}
pub fn (mut banner BasedPyrightBanner) drop() {
	if banner.subscription != 0 { banner.unsubscribe(banner.subscription); banner.subscription = 0 }
}
