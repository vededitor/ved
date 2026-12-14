// Zed crates/gpui/examples/image/image.rs.
module imageexample

import os
import ui
import sync.arc

pub struct Assets { pub: base string }
pub fn (a &Assets) load(path &string) ![]u8 { return os.read_bytes(os.join_path(a.base.clone(),path.clone())) }
pub fn (a &Assets) list(path &string) ![]string { return os.ls(os.join_path(a.base.clone(),path.clone())) }
pub enum ImageKind { local remote asset }
pub struct ImageSource { pub: kind ImageKind location string }
pub struct ImageContainer { pub: text string src ImageSource }
pub fn new_container(text string,src ImageSource) ImageContainer { return ImageContainer{text:text,src:src} }
pub enum Sizing { fixed auto_width auto_height max_width }
// The V UI image host resolves local EXIF orientation, downloaded resources,
// SVG assets and intrinsic image dimensions.
pub interface ImageHost {
	image(src &ImageSource,frame ui.Rect,sizing Sizing) ui.Element
mut:
	init_logger()
	init_http(user_agent &string)
	load_fonts() bool
	activate()
	register_quit(key &string,menu &string)
	open_window(title &string,bounds ui.Rect,showcase ImageShowcase,assets Assets) !
}
pub fn (c &ImageContainer) render(frame ui.Rect,host &ImageHost) ui.Element {
	return ui.view('',frame,ui.BoxStyle{transparent:true},[
		ui.label('',c.text.clone(),ui.rect(0,0,frame.width,36),ui.TextStyle{lines:2}),
		host.image(&c.src,ui.rect((frame.width-256)/2,40,256,256),.fixed),
	])
}
pub struct ImageShowcase {
	local_resource arc.Arc[string]
	remote_resource string
	asset_resource string
}
pub fn (s &ImageShowcase) render(frame ui.Rect,host &ImageHost) ui.Element {
	w:=frame.width
	badge:=ImageSource{kind:.remote,location:'https://github.com/zed-industries/zed/actions/workflows/ci.yml/badge.svg'}
	remote:=ImageSource{kind:.remote,location:s.remote_resource.clone()}
	local:=new_container('Image loaded from a local file with EXIF orientation',ImageSource{kind:.local,location:s.local_resource.get().clone()})
	web:=new_container('Image loaded from a remote resource',ImageSource{kind:.remote,location:s.remote_resource.clone()})
	asset:=new_container('Image loaded from an asset',ImageSource{kind:.asset,location:s.asset_resource.clone()})
	column:=(w-40)/3
	return ui.view('main',frame,ui.BoxStyle{bg:0xffffff},[
		host.image(&badge,ui.rect((w-240)/2,16,240,24),.auto_width),
		local.render(ui.rect(20,56,column,300),host),
		web.render(ui.rect(20+column,56,column,300),host),
		asset.render(ui.rect(20+2*column,56,column,300),host),
		ui.label('','Auto Width',ui.rect(20,376,w/2-20,24),ui.TextStyle{}),
		host.image(&remote,ui.rect(20,400,w/2-20,180),.auto_width),
		ui.label('','Auto Height',ui.rect(w/2,376,w/2-20,24),ui.TextStyle{}),
		host.image(&remote,ui.rect(w/2,400,180,180),.auto_height),
		ui.label('','image with max width 100%',ui.rect(20,604,w-40,24),ui.TextStyle{}),
		host.image(&remote,ui.rect(20,632,w-40,400),.max_width),
	])
}
// The native host provides the scroll container, menu and window event loop.
pub fn run_example(manifest_dir &string,mut host ImageHost) ! {
	host.init_logger()
	agent:='gpui example'
	host.init_http(&agent)
	if !host.load_fonts() {return}
	host.activate()
	key:='cmd-q'
	menu:='Image'
	host.register_quit(&key,&menu)
	// Relative path to your root project path
	path:=os.join_path(manifest_dir.clone(),'examples/image/exif-orientation-rotate-180.jpg')
	showcase:=ImageShowcase{local_resource:arc.new(path),remote_resource:'https://picsum.photos/800/400',asset_resource:'image/color.svg'}
	title:='Image Example'
	host.open_window(&title,ui.rect(200,200,1100,600),showcase,Assets{base:os.join_path(manifest_dir.clone(),'examples')})!
}
