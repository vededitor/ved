module componentpreview

// TODO: use language registry to allow rendering markdown
pub struct ComponentPreviewPage implements Owned {
	// languages: Arc<LanguageRegistry>,
pub:
	component ComponentMetadata
	reset_key u64
}

pub fn new_page(component ComponentMetadata, reset_key u64) ComponentPreviewPage {
	// languages: Arc<LanguageRegistry>
	// languages,
	return ComponentPreviewPage{ component: component, reset_key: reset_key }
}

pub fn (page &ComponentPreviewPage) render_component_status() ?Node {
	status := page.component.status
	color := match status {
		.deprecated { 'error' }
		.engineering_ready { 'info' }
		.live { 'success' }
		.work_in_progress { 'warning' }
	}
	if status == .live { return none }
	label := match status {
		.deprecated { 'Deprecated' }
		.engineering_ready { 'Engineering Ready' }
		.live { 'Live' }
		.work_in_progress { 'Work in Progress' }
	}
	return Node{
		kind:       'button_like'
		id:         'component_status'
		text:       label
		properties: {
			'padding_x':  '1.5'
			'rounded':    'small'
			'background': color
			'alpha':      '0.12'
			'size':       'small'
			'color':      color
			'tooltip':    page.component.status_description.clone()
			'disabled':   'true'
		}
	}
}

pub fn (page &ComponentPreviewPage) render_header() Node {
	mut heading := []Node{}
	heading << Node{
		kind:       'headline'
		text:       page.component.scopeless_name.clone()
		properties: {
			'size': 'xlarge'
		}
	}
	if status := page.render_component_status() { heading << status }
	return Node{
		kind:       'vertical'
		properties: {
			'min_width':     '0'
			'width':         'full'
			'padding':       '12'
			'gap':           '6'
			'background':    'surface_background'
			'border_bottom': '1'
			'border_color':  'border'
		}
		children:   [
			Node{
				kind:       'vertical'
				properties: {
					'gap': '1'
				}
				children:   [
					Node{
						kind:       'label'
						text:       page.component.scope.clone()
						properties: {
							'size':  'small'
							'color': 'muted'
						}
					},
					Node{
						kind:       'horizontal'
						properties: {
							'gap': '2'
						}
						children:   heading
					},
				]
			},
			Node{
				kind:       'label'
				text:       page.component.description.clone()
				properties: {
					'size': 'small'
				}
			},
		]
	}
}

pub fn (page &ComponentPreviewPage) render_preview(mut host Host) Node {
	return Node{
		kind:       'vertical'
		id:         'component-preview-${page.reset_key}'
		properties: {
			'size':       'full'
			'flex':       '1'
			'padding_x':  '12'
			'padding_y':  '6'
			'background': 'editor_background'
		}
		children:   [page.component.preview(mut host)]
	}
}

pub fn (page ComponentPreviewPage) render(mut host Host) Node {
	header := page.render_header()
	preview := page.render_preview(mut host)
	return Node{
		kind:       'vertical'
		properties: {
			'size':       'full'
			'flex':       '1'
			'overflow_x': 'hidden'
		}
		children:   [header, preview]
	}
}
