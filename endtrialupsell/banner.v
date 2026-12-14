// Zed crates/agent_ui/src/ui/end_trial_upsell.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module endtrialupsell

import ui

pub type DismissUpsell = fn ()
fn noop() {}
pub struct EndTrialUpsell {
	dismiss_upsell DismissUpsell = noop
}
pub fn new(dismiss_upsell DismissUpsell) EndTrialUpsell {
	return EndTrialUpsell{dismiss_upsell: dismiss_upsell}
}
// The plan definitions, telemetry and URL service are sibling boundaries.
// The V UI host retains the callback until the banner is destroyed.
pub interface UpsellHost {
	pro_plan(frame ui.Rect) ui.Element
	free_plan(frame ui.Rect) ui.Element
	upgrade_url() string
mut:
	telemetry(event &string, property &string, value &string)
	open_url(url &string)
}
pub fn (banner &EndTrialUpsell) upgrade(mut host UpsellHost) {
	event := 'Upgrade To Pro Clicked'
	key := 'state'
	value := 'end-of-trial'
	host.telemetry(&event, &key, &value)
	url := host.upgrade_url()
	host.open_url(&url)
}
pub fn (banner &EndTrialUpsell) dismiss(mut host UpsellHost) {
	event := 'Banner Dismissed'
	key := 'source'
	value := 'AI Onboarding'
	host.telemetry(&event, &key, &value)
	banner.dismiss_upsell()
}
pub fn (banner &EndTrialUpsell) render(frame ui.Rect, host &UpsellHost) ui.Element {
	width := frame.width - 24
	mut children := []ui.Element{}
	children << ui.label('', 'Your Zed Pro Trial has expired', ui.rect(12, 12, width - 28, 26), ui.TextStyle{size: 16})
	children << ui.label('', "You've been automatically reset to the Free plan.", ui.rect(12, 40, width, 26), ui.TextStyle{color: 0x999999})
	children << ui.label('', 'Pro', ui.rect(12, 76, 40, 18), ui.TextStyle{size: 12, color: 0x77aaff})
	children << ui.view('', ui.rect(56, 85, width - 44, 1), ui.BoxStyle{bg: 0x555555}, [])
	pro := host.pro_plan(ui.rect(12, 98, width, 120))
	pro_bottom := pro.frame.y + pro.frame.height
	children << pro
	children << ui.view('cta-button', ui.rect(12, pro_bottom + 4, width, 30), ui.BoxStyle{bg: 0x304b79, radius: 4}, [
		ui.label('', 'Upgrade to Zed Pro', ui.rect(0, 0, width, 30), ui.TextStyle{align: .center})
	])
	free_y := pro_bottom + 46
	children << ui.label('', 'Free', ui.rect(12, free_y, 44, 18), ui.TextStyle{size: 12, color: 0x999999})
	children << ui.label('', '(Current Plan)', ui.rect(56, free_y, 95, 18), ui.TextStyle{size: 12, color: 0x777777})
	children << ui.view('', ui.rect(155, free_y + 9, width - 143, 1), ui.BoxStyle{bg: 0x555555}, [])
	children << host.free_plan(ui.rect(12, free_y + 22, width, 100))
	children << ui.label('dismiss_onboarding', '×', ui.rect(frame.width - 32, 12, 20, 20), ui.TextStyle{align: .center})
	return ui.view('end-trial-upsell', frame, ui.BoxStyle{bg: 0x282828, radius: 6}, children)
}
pub fn scope() string { return 'Onboarding' }
pub fn name() string { return 'End of Trial Upsell Banner' }
pub fn sort_name() string { return name() }
pub fn description() string {
	return "A banner shown in the agent panel when a user's trial has ended, inviting them to upgrade to a paid plan to continue using the agent."
}
pub fn preview(frame ui.Rect, host &UpsellHost) ui.Element {
	banner := new(noop)
	return banner.render(frame, host)
}
