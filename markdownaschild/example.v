// Zed crates/markdown/examples/markdown_as_child.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module markdownaschild

import ui
import sync.arc
pub const markdown_example = '\nthis text should be selectable\n\nwow so cool\n\n## Heading 2\n'
pub struct Markdown {
pub:
	source string
}
pub struct MarkdownStyle {
pub:
	font_family string = 'Zed Mono'
	text u32
	editor_background u32
	rule_color u32
	block_quote_border_color u32
	block_quote_color u32
	link_color u32
	underline_thickness f64 = 1
	code_margin_rem f64 = 4
	selection_background_color u32
}
pub struct HelloWorld {
	markdown arc.Arc[Markdown]
}
pub fn new() HelloWorld {return HelloWorld{markdown:arc.new(Markdown{source:markdown_example})}}
// The markdown sibling and V UI host own selection, theme, syntax styling,
// language registry, fake filesystem, unavailable Node runtime and copy action.
pub interface MarkdownHost {
	style() MarkdownStyle
	render_markdown(markdown &Markdown,style &MarkdownStyle,frame ui.Rect) ui.Element
mut:
	init_logger()
	init_test_settings()
	bind_copy(key &string)
	init_languages_without_node()
	load_base_themes()
	load_fonts() !
	activate()
	open_window(view HelloWorld) !
}
pub fn main_example(mut host MarkdownHost) ! {
	host.init_logger()
	host.init_test_settings()
	key:='cmd-c'
	host.bind_copy(&key)
	host.init_languages_without_node()
	host.load_base_themes()
	host.load_fonts()!
	host.activate()
	host.open_window(new())!
}
pub fn (hello &HelloWorld) render(frame ui.Rect,host &MarkdownHost) ui.Element {
	style:=host.style()
	md:=hello.markdown.get()
	return ui.view('markdown-as-child',ui.rect((frame.width-700)/2,(frame.height-700)/2,700,700),ui.BoxStyle{bg:0x2e7d32,border_color:0x0000ff,border_left:1,border_right:1,border_top:1,border_bottom:1},[
		host.render_markdown(md,&style,ui.rect(80,80,540,540))
	])
}
// Native selectable fallback for the fixed example, not a general parser.
pub fn fixed_markdown_element(frame ui.Rect,style &MarkdownStyle) ui.Element {
	text:='this text should be selectable\n\nwow so cool\n\nHeading 2'
	runs:=[
		ui.TextRun{text:'this text should be selectable\n\nwow so cool\n\n',style:ui.TextStyle{font_family:style.font_family.clone(),color:style.text,size:15}},
		ui.TextRun{text:'Heading 2',style:ui.TextStyle{font_family:style.font_family.clone(),color:style.text,size:24,bold:true}},
	]
	return ui.Element{kind:.text_area,id:'markdown-text',text:text,frame:frame,readonly:true,text_runs:runs,box:ui.BoxStyle{transparent:true},text_style:ui.TextStyle{font_family:style.font_family.clone(),color:style.text}}
}
