// Zed crates/title_bar/src/onboarding_banner.rs @ 1ee5d079e0c70319134f3579db345be210b808bb, rank 1200.
// This module provides infrastructure for showing onboarding banners in the title bar.
// Currently used by the "Skills have replaced Rules" announcement; older usages
// (Claude Agent, ACP) lived here previously and were removed.
module titlebaronboarding

import ui
import log

pub struct BannerDetails {
pub:
	action string
	icon_name string
	label string
	subtitle ?string
}
// Prompts the user to try newly released Zed's features.
pub struct OnboardingBanner {
pub:
	entity_id u64
	source string
	details BannerDetails
mut:
	dismissed bool
	predicate ?string
}
// The app registry owns the banner entity; the host dispatches deferred and
// asynchronous database tasks and owns action/predicate callbacks.
pub interface BannerHost {
	read_kvp(key &string) !bool
mut:
	register_global(entity_id u64)
	global_entity() ?u64
	source_for(entity_id u64) string
	defer_restore(entity_id u64)
	predicate(id &string) bool
	write_dismissed_at(key string)
	delete_kvp(key string)
	notify()
	telemetry(event &string, source &string)
	dispatch_action(action &string)
}
pub fn new(entity_id u64, source &string, details BannerDetails, mut host BannerHost) OnboardingBanner {
	host.register_global(entity_id)
	dismissed := get_dismissed(source, &host)
	subtitle := if s := details.subtitle { s.clone() } else { 'Introducing:'.to_owned() }
	return OnboardingBanner{entity_id: entity_id, source: source.clone(), details: BannerDetails{
		action: details.action, icon_name: details.icon_name, label: details.label, subtitle: subtitle
	}, dismissed: dismissed}
}
pub fn (mut banner OnboardingBanner) visible_when(predicate string) { banner.predicate = predicate }
pub fn (banner &OnboardingBanner) should_show(mut host BannerHost) bool {
	if banner.dismissed { return false }
	if predicate := banner.predicate { return host.predicate(&predicate) }
	return true
}
pub fn (mut banner OnboardingBanner) dismiss(mut host BannerHost) {
	persist_dismissed(&banner.source, mut host)
	banner.dismissed = true
	host.notify()
}
pub fn dismissed_at_key(source &string) string {
	if *source == 'Git Onboarding' { return 'zed_git_banner_dismissed_at' }
	return source.to_lower().trim_space().replace(' ', '_') + '_banner_dismissed_at'
}
pub fn get_dismissed(source &string, host &BannerHost) bool {
	key := dismissed_at_key(source)
	return host.read_kvp(&key) or { log.error(err.msg()); false }
}
pub fn persist_dismissed(source &string, mut host BannerHost) {
	host.write_dismissed_at(dismissed_at_key(source))
}
pub fn restore_banner(mut host BannerHost) {
	if id := host.global_entity() {
		host.defer_restore(id)
		source := host.source_for(id)
		host.delete_kvp(dismissed_at_key(&source))
	}
}
pub fn (mut banner OnboardingBanner) restore(mut host BannerHost) {
	banner.dismissed = false
	host.notify()
}
pub fn (mut banner OnboardingBanner) click(mut host BannerHost) {
	event := 'Banner Clicked'
	host.telemetry(&event, &banner.source)
	banner.dismiss(mut host)
	host.dispatch_action(&banner.details.action)
}
pub fn (mut banner OnboardingBanner) close(mut host BannerHost) {
	event := 'Banner Dismissed'
	host.telemetry(&event, &banner.source)
	banner.dismiss(mut host)
}
pub fn (banner &OnboardingBanner) render(frame ui.Rect, border_color u32, muted u32, mut host BannerHost) ui.Element {
	if !banner.should_show(mut host) { return ui.view('',ui.rect(frame.x,frame.y,0,0),ui.BoxStyle{transparent:true},[]) }
	subtitle := banner.details.subtitle or { '' }
	text := if subtitle.len > 0 { '${subtitle} ${banner.details.label}' } else { banner.details.label.clone() }
	width := frame.width - 8
	return ui.view('onboarding-banner',ui.rect(frame.x,frame.y,width,frame.height),ui.BoxStyle{transparent:true,border_color:border_color,border_left:1,border_right:1,border_top:1,border_bottom:1,radius:4},[
		ui.Element{kind:.button,id:'try-a-feature',action_id:'try-a-feature',frame:ui.rect(0,0,width-26,frame.height),text:'${banner.details.icon_name} ${text}',enabled:true,text_style:ui.TextStyle{size:12,color:muted}},
		ui.Element{kind:.button,id:'close',action_id:'close',frame:ui.rect(width-26,0,26,frame.height),text:'×',enabled:true,tooltip:"Close Announcement Banner — It won't show again for this feature",text_style:ui.TextStyle{align:.center,size:12}}
	])
}
