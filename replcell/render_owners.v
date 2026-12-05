module replcell

import sync.arc

// Native Markdown and image-cache adapters retain the entities cloned by GPUI
// render nodes. The host renderer consumes these typed owners directly.
struct MarkdownState {
mut:
	text string
}

pub struct MarkdownDocument implements Drop {
mut:
	state shared MarkdownState
}

pub fn new_markdown_document(text string) MarkdownDocument {
	return MarkdownDocument{ state: MarkdownState{ text: text } }
}

pub fn (document &MarkdownDocument) reset(text string) {
	lock document.state {
		document.state.text = text
	}
}

pub fn (document &MarkdownDocument) source() string {
	rlock document.state {
		return document.state.text.clone()
	}
}

@[markused]
pub fn (mut document MarkdownDocument) drop() {
	lock document.state {
		document.state.text = ''.to_owned()
	}
}

pub struct ImageCache {
pub:
	id string
}

pub struct RenderOwners implements IClone, Drop {
pub mut:
	editors      []arc.Arc[Editor]
	markdown     []arc.Arc[MarkdownDocument]
	image_caches []arc.Arc[ImageCache]
	outputs      []Output
}

pub fn (owners &RenderOwners) clone() RenderOwners {
	mut editors := []arc.Arc[Editor]{}
	for i in 0 .. owners.editors.len { editors << owners.editors[i].clone() }
	mut markdown := []arc.Arc[MarkdownDocument]{}
	for i in 0 .. owners.markdown.len { markdown << owners.markdown[i].clone() }
	mut image_caches := []arc.Arc[ImageCache]{}
	for i in 0 .. owners.image_caches.len { image_caches << owners.image_caches[i].clone() }
	return RenderOwners{ editors: editors, markdown: markdown, image_caches: image_caches, outputs: owners.outputs.clone() }
}

@[markused]
pub fn (mut owners RenderOwners) drop() {
	owners.editors = []arc.Arc[Editor]{}
	owners.markdown = []arc.Arc[MarkdownDocument]{}
	owners.image_caches = []arc.Arc[ImageCache]{}
	owners.outputs = []Output{}
}

@[markused]
pub fn (mut node Node) drop() {
	node.owners.drop()
	node.children = []Node{}
	node.attrs = []string{}
	node.kind = ''.to_owned()
	node.id = ''.to_owned()
	node.text = ''.to_owned()
}
