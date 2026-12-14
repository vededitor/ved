// Zed crates/gpui/examples/opacity.rs.
module opacityexample
import ui
import modules.gpui.imageexample
pub struct HelloWorld {
pub mut:
	opacity f64 = 0.5
	animating bool
}
pub fn new() HelloWorld {return HelloWorld{}}
pub fn (mut h HelloWorld) start_animation() {h.opacity=0;h.animating=true}
pub interface Host {
	image(path &string,frame ui.Rect) ui.Element
	// Applies opacity to the entire composited subtree, not just its fill.
	opacity_layer(element ui.Element,opacity f64) ui.Element
mut:
	request_animation_frame()
	notify()
	load_fonts() bool
	open_window(assets imageexample.Assets,view HelloWorld,width int,height int) !
	activate()
}
pub fn (mut h HelloWorld) click(mut host Host) {h.start_animation();host.notify()}
pub fn (mut h HelloWorld) render(frame ui.Rect,mut host Host) ui.Element {
	if h.animating {
		h.opacity+=0.005
		if h.opacity>=1 {h.animating=false;h.opacity=1} else {host.request_animation_frame()}
	}
	w:=frame.width-64
	height:=frame.height-64
	icon:='image/app-icon.png'
	arrow:='image/arrow_circle.svg'
	cat:='image/black-cat-typing.gif'
	mut contents:=[]ui.Element{}
	contents << host.image(&icon,ui.rect(134,16,32,32))
	contents << ui.label('','Opacity Panel (Click to test)',ui.rect(0,56,300,28),ui.TextStyle{align:.center,color:0xffff00})
	contents << ui.view('',ui.rect(16,94,268,42),ui.BoxStyle{bg:0},[ui.label('deep-level-text','opacity: ${h.opacity:.1}',ui.rect(0,0,268,42),ui.TextStyle{color:0xffffff,underline:true,align:.center})])
	contents << host.image(&arrow,ui.rect(134,146,32,32))
	for i,emoji in ['🎊','✈️','🎉','🎈','🎁','🎂'] {contents << ui.label('emoji-${i}',emoji,ui.rect(48+f64(i)*34,188,34,32),ui.TextStyle{size:22})}
	contents << host.image(&cat,ui.rect(126,236,48,48))
	panel:=ui.view('panel',ui.rect(32,32,w,height),ui.BoxStyle{bg:0xffffff,border_color:0xff0000,border_left:3,border_right:3,border_top:3,border_bottom:3},[
		ui.view('',ui.rect((w-300)/2,(height-300)/2,300,300),ui.BoxStyle{bg:0x0000ff,border_color:0,border_left:3,border_right:3,border_top:3,border_bottom:3,shadow:ui.BoxShadow{color:0,opacity:0.5,x:10,y:10,blur:1,spread:5}},contents)
	])
	return ui.view('',frame,ui.BoxStyle{bg:0xe0e0e0},[
		ui.label('','This is background text.',frame,ui.TextStyle{color:0x0000ff,size:20,align:.center}),
		host.opacity_layer(panel,h.opacity)
	])
}
// Host provides hover opacity, image assets, click routing and browser startup.
pub fn run_example(base string,mut host Host) ! {
	if !host.load_fonts() {return}
	host.open_window(imageexample.Assets{base:base},new(),500,500)!
	host.activate()
}
