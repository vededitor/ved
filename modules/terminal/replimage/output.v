// Zed crates/repl/src/outputs/image.rs.
module replimage
import ui
import sync.arc
import encoding.base64
pub enum ImageFormat {png jpeg gif webp tiff bmp ico unsupported}
pub struct EncodedImage {pub: format ImageFormat bytes []u8}
pub struct DecodedImage {pub: format ImageFormat width u32 height u32 rgba []u8}
pub struct RenderImage {pub: width u32 height u32 bgra []u8}
// ImageView renders an image inline in an editor, adapting to the line height to fit the image.
pub struct ImageView {
	clipboard_image arc.Arc[EncodedImage]
	height u32
	width u32
	image arc.Arc[RenderImage]
}
pub interface ImageHost {
	decode(bytes &[]u8) !DecodedImage
	render(image &RenderImage,frame ui.Rect) ui.Element
}
pub fn from(data &string,host &ImageHost) !ImageView {
	// STANDARD_INDIFFERENT accepts standard alphabet with or without padding.
	mut filtered:=[]u8{}
	for b in data.bytes() {
		if b in [u8(32),10,9,13,11,12] {continue}
		if !((b>=65 && b<=90)||(b>=97 && b<=122)||(b>=48 && b<=57)||b in [u8(43),47,61]) {return error('invalid base64')}
		filtered << b
	}
	text:=filtered.bytestr()
	bytes:=base64.decode(text)
	mut decoded:=host.decode(&bytes)!
	if decoded.format==.unsupported {return error('unsupported image format')}
	if decoded.width==0 || decoded.height==0 || decoded.rgba.len%4!=0 || u64(decoded.rgba.len)/4!=u64(decoded.width)*u64(decoded.height) {return error('invalid RGBA dimensions')}
	// Convert from RGBA to BGRA.
	for i:=0;i<decoded.rgba.len;i+=4 {temp:=decoded.rgba[i];decoded.rgba[i]=decoded.rgba[i+2];decoded.rgba[i+2]=temp}
	// Convert back to a GPUI image for use with the clipboard: V stores the
	// original encoded data and shares the converted frame separately.
	width:=decoded.width
	height:=decoded.height
	return ImageView{clipboard_image:arc.new(EncodedImage{format:decoded.format,bytes:bytes}),width:width,height:height,image:arc.new(RenderImage{width:width,height:height,bgra:decoded.rgba})}
}
pub struct Size {pub: height f64 width f64}
pub fn (v &ImageView) scaled_size(line_height f64,max_width ?f64,max_height ?f64) Size {
	mut h:=f64(v.height)
	mut w:=f64(v.width)
	if line_height>0 && h/line_height==255 {h=255*line_height;w=f64(v.width)*h/f64(v.height)}
	mut scale:=1.0
	if max:=max_width {if w>max && max/w<scale {scale=max/w}}
	if max:=max_height {if h>max && max/h<scale {scale=max/h}}
	return Size{height:h*scale,width:w*scale}
}
pub fn (v &ImageView) render(line_height f64,max_width ?f64,max_lines int,host &ImageHost) ui.Element {
	mut max_height:=?f64(none)
	if max_lines>0 {max_height=line_height*f64(max_lines)}
	size:=v.scaled_size(line_height,max_width,max_height)
	return host.render(v.image.get(),ui.rect(0,0,size.width,size.height))
}
pub fn (v &ImageView) clipboard_content() arc.Arc[EncodedImage] {return v.clipboard_image.clone()}
pub fn (v &ImageView) has_clipboard_content() bool {return true}
