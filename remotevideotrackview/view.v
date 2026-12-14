// Zed crates/livekit_client/src/remote_video_track_view.rs.
module remotevideotrackview
import ui
import sync.arc
pub type Release = fn (u64)
pub type DropImage = fn (u64,u64)
fn noop(_ u64) {}
fn noop_image(_ u64,_ u64) {}
pub struct Frame implements Drop {
pub:
	id u64
mut:
	release Release = noop
}
pub fn (mut frame Frame) drop() {frame.release(frame.id)}
pub struct Track implements Drop {
pub:
	id u64
mut:
	release Release = noop
}
pub fn (mut track Track) drop() {track.release(track.id)}
pub struct RemoteVideoTrackView implements Drop {
	track arc.Arc[Track]
	window u64
mut:
	latest_frame ?arc.Arc[Frame]
	current_rendered_frame ?arc.Arc[Frame]
	previous_rendered_frame ?arc.Arc[Frame]
	maintain_frame u64
	cancel Release = noop
	drop_image DropImage = noop_image
}
pub enum RemoteVideoTrackViewEvent {close}
pub interface Host {
	surface(frame &Frame,bounds ui.Rect) ui.Element
	image(frame &Frame,bounds ui.Rect) ui.Element
mut:
	focus_handle()
	play_remote_video_track(track &Track,window u64) u64
	notify()
	emit(event RemoteVideoTrackViewEvent)
}
pub fn new(track arc.Arc[Track],window u64,mut host Host,cancel Release,drop_image DropImage) RemoteVideoTrackView {
	host.focus_handle()
	task:=host.play_remote_video_track(track.get(),window)
	return RemoteVideoTrackView{track:track,window:window,maintain_frame:task,cancel:cancel,drop_image:drop_image}
}
pub fn (v &RemoteVideoTrackView) clone_view(window u64,mut host Host) RemoteVideoTrackView {
	return new(v.track.clone(),window,mut host,v.cancel,v.drop_image)
}
pub fn (mut v RemoteVideoTrackView) frame_arrived(frame arc.Arc[Frame],mut host Host) {
	v.latest_frame=frame;host.notify()
}
pub fn stream_closed(mut host Host) {host.emit(.close)}
pub fn (mut v RemoteVideoTrackView) drop() {
	if v.maintain_frame!=0 {v.cancel(v.maintain_frame);v.maintain_frame=0}
	$if !macos {
		if frame:=v.previous_rendered_frame {v.drop_image(v.window,frame.get().id)}
		if frame:=v.current_rendered_frame {v.drop_image(v.window,frame.get().id)}
	}
	v.previous_rendered_frame=none
	v.current_rendered_frame=none
	v.latest_frame=none
}
pub fn (mut v RemoteVideoTrackView) render(bounds ui.Rect,host &Host) ui.Element {
	if latest:=v.latest_frame {
		$if macos {
			return host.surface(latest.get(),bounds)
		} $else {
			if current:=v.current_rendered_frame {
				if previous:=v.previous_rendered_frame {
					// Only drop the frame if it's not also the current frame.
					if previous.get().id!=current.get().id {v.drop_image(v.window,previous.get().id)}
				}
				v.previous_rendered_frame=current.clone()
			}
			v.current_rendered_frame=latest.clone()
			return host.image(latest.get(),bounds)
		}
	}
	return ui.view('',bounds,ui.BoxStyle{transparent:true},[])
}
