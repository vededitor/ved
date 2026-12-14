// Zed crates/gpui_web/examples/hello_web/dynamic_fonts.rs.
module dynamicfontsexample
import ui
// Pin the raw TTF rather than using Google Fonts CSS, which may supply WOFF2
// subsets that cannot be passed directly to Cosmic Text.
pub const font_url = 'https://fonts.gstatic.com/s/notosansdevanagari/v30/TuGoUUFzXI5FBtUq5a8bjKYTZjtRU6Sgv3NaV_SNmI0b8QQCQmHn6B2OHjbL_08AlXQly-A.ttf'
pub const sample = 'नमस्ते 😀 दुनिया 👨‍👩‍👧‍👦 नमस्ते ❤️'
pub type Cancel = fn (u64)
fn noop(_ u64) {}
pub struct DynamicFonts implements Drop {
pub mut:
	status string = 'Waiting for a missing Devanagari glyph…'
mut:
	attempted bool
	download u64
	subscription u64
	cancel Cancel = noop
}
pub struct FontResponse {pub: status int bytes []u8}
pub interface Host {
mut:
	subscribe_missing_glyphs() u64
	start_download(url &string) u64
	add_font(bytes []u8) !
	refresh_windows()
	notify()
	web_init()
	add_bundled_font(path &string) !
	open_window(view DynamicFonts,width int,height int) !
	activate()
}
pub fn new(mut host Host,cancel Cancel) DynamicFonts {return DynamicFonts{subscription:host.subscribe_missing_glyphs(),cancel:cancel}}
pub fn (mut d DynamicFonts) drop() {
	if d.download!=0 {d.cancel(d.download);d.download=0}
	if d.subscription!=0 {d.cancel(d.subscription);d.subscription=0}
}
pub fn (mut d DynamicFonts) missing_glyphs(glyphs &[]string,mut host Host) {
	for i in 0 .. glyphs.len {for c in (*glyphs)[i].runes() {if c>=0x0900 && c<=0x097f {d.load_font(mut host);return}}}
}
pub fn (mut d DynamicFonts) load_font(mut host Host) {
	// Many missing graphemes can request the same font, including after a failed
	// download. Keep the task so this demo makes only one attempt per page load.
	if d.attempted {return}
	d.attempted=true
	d.status='Downloading Noto Sans Devanagari (219 KB)…'
	host.notify()
	url:=font_url
	d.download=host.start_download(&url)
}
pub fn (mut d DynamicFonts) download_completed(response FontResponse,mut host Host) {
	if response.status<200 || response.status>=300 {d.status='Font loading failed: Font request failed: HTTP ${response.status}. Reload to retry.'}
	else if response.bytes.len==0 {d.status='Font loading failed: Font response was empty. Reload to retry.'}
	else {
		d.status='Font loaded. The same text is now shaped by the V UI text system.'
		host.add_font(response.bytes) or {d.status='Font loading failed: ${err.msg()}. Reload to retry.'}
	}
	host.refresh_windows();host.notify()
}
pub fn (mut d DynamicFonts) download_failed(message &string,mut host Host) {
	d.status='Font loading failed: ${*message}. Reload to retry.'
	host.refresh_windows();host.notify()
}
pub fn (d &DynamicFonts) render(frame ui.Rect) ui.Element {
	mut children:=[]ui.Element{}
	texts:=['On-demand font loading','Only IBM Plex Sans is bundled. Missing Devanagari triggers the font download.',sample,'Emoji still uses Canvas: 😀 👨‍👩‍👧‍👦',d.status.clone(),'Source: Google Fonts CDN · Noto Sans Devanagari · SIL Open Font License','Use the browser Network panel to throttle or block the font request, then reload.']
	for i in 0 .. texts.len {
		size:=if i==0 {24.0} else if i==2 {40.0} else if i==3 {32.0} else {15.0}
		children << ui.label('',texts[i].clone(),ui.rect(32,32+f64(i)*60,frame.width-64,56),ui.TextStyle{font_family:'IBM Plex Sans',color:0xffffff,size:size,lines:2})
	}
	return ui.view('dynamic-fonts',frame,ui.BoxStyle{bg:0x202030},children)
}
pub fn main_example(mut host Host,cancel Cancel) ! {
	host.web_init()
	path:='editorplatform/fonts/ibm-plex-sans/IBMPlexSans-Regular.ttf'
	host.add_bundled_font(&path)!
	view:=new(mut host,cancel)
	host.open_window(view,900,500)!
	host.activate()
}
