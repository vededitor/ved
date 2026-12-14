module mermaidcss

pub fn build_injected_css(theme &MermaidTheme, svg_id &string, adapters ColorAdapters) string {
	text := css_color(theme.text_color)
	line := css_color(theme.line_color)
	primary := css_color(theme.primary_color)
	border := css_color(theme.primary_border_color)
	secondary := css_color(theme.secondary_color)
	tertiary := css_color(theme.tertiary_color)
	background := css_color(theme.background)
	edge_label_bg := css_color(theme.edge_label_background)
	actor_bg := css_color(theme.actor_background)
	actor_border := css_color(theme.actor_border)
	note_bg := css_color(theme.note_background)
	note_border := css_color(theme.note_border)
	er_odd := css_color(theme.er_attr_bg_odd)
	er_even := css_color(theme.er_attr_bg_even)
	mut error_bg := theme.error_color
	adjust_lightness(mut error_bg, theme.dark_mode)
	error_css :=  css_color(error_bg)
	error_text := css_color(adapters.text_color_for_background(error_bg))
	mut warning_bg := theme.warning_color
	adjust_lightness(mut warning_bg, theme.dark_mode)
	warning := css_color(warning_bg)
	warning_text := css_color(adapters.text_color_for_background(warning_bg))
	mindmap_css := mindmap_section_css(theme)
	git_branch_css_text := git_branch_css(theme)
	accent_css_text := accent_css(theme)
	chart_color_css_text := chart_color_css(theme)
	timeline_css_text := timeline_css(theme)
	raw_css := '
        text, tspan, foreignObject div, foreignObject span, foreignObject p { font-family: ${theme.font_family} !important; }
        foreignObject div, foreignObject span, foreignObject p { font-size: 16px; color: ${text}; }
        .merman-foreignobject-fallback { font-weight: normal !important; letter-spacing: 0 !important; word-spacing: 0 !important; }
        defs svg { overflow: visible !important; }
        foreignObject p { margin: 0; }
        foreignObject { overflow: visible; }
        foreignObject div { max-width: none !important; }
        .label-group foreignObject { font-weight: bold; }
        .node rect, .node path { fill: ${primary}; stroke: ${border}; }
        .node polygon { fill: ${primary}; stroke: ${border}; }
        .label-container path { fill: ${primary}; stroke: ${border}; }
        ${mindmap_css}
        .mindmap-node line, .timeline-node line { stroke: transparent !important; }
        g.stateGroup rect { fill: ${primary} !important; stroke: ${border} !important; }
        g.stateGroup text { fill: ${text} !important; }
        g.stateGroup .state-title { fill: ${text} !important; }
        .stateGroup .composit { fill: ${background} !important; }
        .stateGroup .alt-composit { fill: ${tertiary} !important; }
        .state-note { stroke: ${note_border} !important; fill: ${note_bg} !important; }
        .state-note text { fill: ${text} !important; }
        .stateLabel .box { fill: ${primary} !important; }
        .stateLabel text { fill: ${text} !important; }
        .node circle.state-start { fill: ${line} !important; stroke: ${line} !important; }
        .node .fork-join { fill: ${line} !important; stroke: ${line} !important; }
        .node circle.state-end { fill: ${border} !important; stroke: ${background} !important; }
        .end-state-inner { fill: ${background} !important; }
        .statediagram-cluster rect { fill: ${primary} !important; stroke: ${border} !important; }
        .statediagram-cluster.statediagram-cluster .inner { fill: ${background} !important; }
        .statediagram-cluster.statediagram-cluster-alt .inner { fill: ${tertiary} !important; }
        .statediagram-state rect.divider { fill: ${tertiary} !important; }
        .statediagram-note rect { fill: ${note_bg} !important; stroke: ${note_border} !important; }
        .statediagram-note text { fill: ${text} !important; }
        .statediagramTitleText { fill: ${text} !important; }
        .transition { stroke: ${line} !important; }
        .cluster-label, .nodeLabel { color: ${text} !important; }
        defs #statediagram-barbEnd { fill: ${line} !important; stroke: ${line} !important; }
        #statediagram-barbEnd { fill: ${line} !important; }
        .edgeLabel .label rect { fill: ${edge_label_bg} !important; opacity: 1 !important; }
        .edgeLabel rect { fill: ${edge_label_bg} !important; opacity: 1 !important; background-color: ${edge_label_bg} !important; }
        .edgeLabel .label text { fill: ${text} !important; }
        .edgeLabel p { background-color: ${primary} !important; }
        .edgeLabel { background-color: ${primary} !important; }
        .actor { stroke: ${actor_border}; fill: ${actor_bg}; }
        text.actor { text-anchor: middle; }
        text.actor>tspan { fill: ${text} !important; stroke: none; }
        .labelText, .labelText>tspan { fill: ${text} !important; }
        .actor-line { stroke: ${actor_border} !important; fill: none !important; }
        .messageLine0 { stroke: ${text} !important; }
        .messageLine1 { stroke: ${text} !important; }
        #arrowhead path { fill: ${text} !important; stroke: ${text} !important; }
        #crosshead path { fill: ${text} !important; stroke: ${text} !important; }
        .messageText { fill: ${text} !important; }
        .loopText, .loopText>tspan { fill: ${text} !important; }
        .loopLine { stroke: ${actor_border} !important; fill: ${actor_border} !important; }
        .note { stroke: ${note_border} !important; fill: ${note_bg} !important; }
        .noteText, .noteText>tspan { fill: ${text} !important; }
        .activation0, .activation1, .activation2 { fill: ${secondary} !important; stroke: ${border} !important; }
        .labelBox { stroke: ${actor_border} !important; fill: ${actor_bg} !important; }
        .actor-man line { stroke: ${actor_border} !important; fill: none !important; }
        .actor-man circle { stroke: ${actor_border} !important; fill: ${actor_bg} !important; }
        .pieTitleText { fill: ${text} !important; }
        .slice { fill: ${text} !important; }
        .legend text { fill: ${text} !important; }
        .pieOuterCircle { stroke: ${border} !important; }
        .pieCircle { stroke: ${border} !important; }
        ${timeline_css_text}
        text.journey-section, text.task { fill: ${text} !important; }
        .relationshipLabelBox { fill: ${tertiary} !important; opacity: 0.7; background-color: ${tertiary} !important; }
        .labelBkg { background-color: ${tertiary} !important; }
        .edgeLabel .label { fill: ${text} !important; }
        .label { color: ${text} !important; }
        .relationshipLine { stroke: ${line} !important; fill: none !important; }
        .entityBox { fill: ${primary}; stroke: ${border}; }
        .node .row-rect-odd path { fill: ${er_odd} !important; }
        .node .row-rect-even path { fill: ${er_even} !important; }
        .edge-thickness-normal { stroke-width: 1px; }
        .relation { stroke: ${line}; stroke-width: 1; fill: none; }
        .edgePaths path { fill: none; }
        .marker { fill: ${line} !important; stroke: ${line} !important; }
        .marker.er { fill: none !important; stroke: ${line} !important; }
        .composition { fill: ${line} !important; stroke: ${line} !important; stroke-width: 1; }
        .extension { fill: transparent !important; stroke: ${line} !important; stroke-width: 1; }
        .aggregation { fill: transparent !important; stroke: ${line} !important; stroke-width: 1; }
        .dependency { fill: ${line} !important; stroke: ${line} !important; stroke-width: 1; }
        .lollipop { fill: ${primary} !important; stroke: ${line} !important; stroke-width: 1; }
        .sectionTitle0, .sectionTitle1, .sectionTitle2, .sectionTitle3 { fill: ${text} !important; }
        .sectionTitle { font-family: ${theme.font_family} !important; }
        .taskTextOutsideRight { fill: ${text} !important; font-family: ${theme.font_family} !important; }
        .taskTextOutsideLeft { fill: ${text} !important; }
        .active0, .active1, .active2, .active3 { fill: ${secondary} !important; stroke: ${border} !important; }
        .activeText0, .activeText1, .activeText2, .activeText3 { fill: ${text} !important; }
        .done0, .done1, .done2, .done3 { stroke: ${border} !important; fill: ${secondary} !important; stroke-width: 2; }
        .doneText0, .doneText1, .doneText2, .doneText3 { fill: ${text} !important; }
        .crit0, .crit1, .crit2, .crit3 { fill: ${error_css} !important; stroke: ${error_css} !important; }
        .critText0, .critText1, .critText2, .critText3 { fill: ${error_text} !important; }
        .activeCrit0, .activeCrit1, .activeCrit2, .activeCrit3 { fill: ${warning} !important; stroke: ${warning} !important; }
        .activeCritText0, .activeCritText1, .activeCritText2, .activeCritText3 { fill: ${warning_text} !important; }
        .doneCrit0, .doneCrit1, .doneCrit2, .doneCrit3 { fill: ${error_css} !important; stroke: ${border} !important; stroke-width: 2; }
        .doneCritText0, .doneCritText1, .doneCritText2, .doneCritText3 { fill: ${error_text} !important; }
        .titleText { fill: ${text} !important; font-family: ${theme.font_family} !important; }
        .grid .tick text { fill: ${text} !important; font-family: ${theme.font_family} !important; }
        .grid .tick { stroke: ${border} !important; }
        ${git_branch_css_text}
        .commit-merge { stroke: ${primary}; fill: ${primary}; }
        .commit-reverse { stroke: ${primary}; fill: ${primary}; stroke-width: 3; }
        .commit-highlight-inner { stroke: ${primary}; fill: ${primary}; }
        .tag-label { font-size: 10px; fill: ${text}; }
        .tag-label-bkg { fill: ${primary}; stroke: ${border}; }
        .tag-hole { fill: ${line}; }
        .commit-label { fill: ${text}; }
        .commit-label-bkg { fill: ${edge_label_bg}; }
        .commit-id, .commit-msg, .branch-label { fill: ${text}; color: ${text}; font-family: ${theme.font_family}; }
        ${accent_css_text}
        .data-point text { fill: ${text} !important; }
        ${chart_color_css_text}
        '
	return scope_css(&raw_css, svg_id)
}
