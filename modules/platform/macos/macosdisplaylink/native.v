// SPDX-License-Identifier: Apache-2.0
module macosdisplaylink

struct LinkLifetime { mut: immortal bool }
pub struct DisplayLink implements Owned, IClone, Drop {
pub:
	id u64
	host Host
mut:
	lifetime shared LinkLifetime
}
pub fn cv_display_link_create(host &Host) CreateLinkResult { return host.create_link() }
pub fn cv_display_link_set_display(host &Host, id u64, display u32) int { return host.set_display(id, display) }
pub fn cv_display_link_set_callback(host &Host, id u64, callback OutputCallback, display u32) int { return host.set_output_callback(id, callback, display) }
pub fn cv_display_link_start(host &Host, id u64) int { return host.start_link(id) }
pub fn cv_display_link_stop(host &Host, id u64) int { return host.stop_link(id) }
pub fn cv_display_link_release(host &Host, id u64) { host.release_link(id) }
pub fn cv_display_link_retain(host &Host, id u64) u64 { return host.retain_link(id) }
pub fn (mut link DisplayLink) drop() {
	mut immortal := false
	rlock link.lifetime { immortal = link.lifetime.immortal }
	if !immortal { cv_display_link_release(&link.host, link.id) }
}
fn (link &DisplayLink) pin() { lock link.lifetime { link.lifetime.immortal = true } }
pub fn (link &DisplayLink) clone() DisplayLink {
	return DisplayLink{id: cv_display_link_retain(&link.host, link.id), host: link.host.clone(), lifetime: LinkLifetime{}}
}
pub fn (link &DisplayLink) str() string { return 'DisplayLink(${link.id})' }
pub fn new_display_link(display u32, callback OutputCallback, host Host) !DisplayLink {
	created := cv_display_link_create(&host)
	if created.code != 0 { return error('could not create display link, code: ${created.code}') }
	link := DisplayLink{id: created.id, host: host, lifetime: LinkLifetime{}}
	callback_code := cv_display_link_set_callback(&link.host, link.id, callback, display)
	if callback_code != 0 { drop_owned(link); return error('could not set output callback, code: ${callback_code}') }
	display_code := cv_display_link_set_display(&link.host, link.id, display)
	if display_code != 0 { drop_owned(link); return error('could not assign display to display link, code: ${display_code}') }
	return link
}
pub fn (link &DisplayLink) start() ! {
	code := cv_display_link_start(&link.host, link.id)
	if code != 0 { return error('could not start display link, code: ${code}') }
}
pub fn (link &DisplayLink) stop() ! {
	code := cv_display_link_stop(&link.host, link.id)
	if code != 0 { return error('could not stop display link, code: ${code}') }
}
