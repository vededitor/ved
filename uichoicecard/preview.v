module uichoicecard

pub struct Example {
pub:
	title string
	view CardView
}
pub struct ExampleGroup {
pub:
	title string
	examples []Example
}
pub struct Preview {
pub:
	styles []string
	groups []ExampleGroup
}
fn example(title string, card ChoiceCard, theme Theme, metrics Metrics) Example {
	return Example{title: title, view: card.render(theme, metrics)}
}
pub fn preview(theme Theme, metrics Metrics) Preview {
	return Preview{styles: ['v_flex', 'gap_6'], groups: [
		ExampleGroup{title: 'Radio', examples: [
			example('Unselected', radio('choice-radio-unselected', 'Unselected option', false), theme, metrics),
			example('Selected', radio('choice-radio-selected', 'Selected option', true), theme, metrics),
			example('With Description', radio('choice-radio-description', 'Option', true).description('A longer explanation of what this option does.'), theme, metrics),
			example('Invalid', radio('choice-radio-invalid', 'Invalid option', false).invalid(true), theme, metrics),
			example('Selected and Invalid', radio('choice-radio-selected-invalid', 'Invalid option', true).invalid(true), theme, metrics),
		]},
		ExampleGroup{title: 'Checkbox', examples: [
			example('Unselected', checkbox('choice-checkbox-unselected', 'Unselected option', false), theme, metrics),
			example('Selected', checkbox('choice-checkbox-selected', 'Selected option', true), theme, metrics),
			example('With Description', checkbox('choice-checkbox-description', 'Option', true).description('A longer explanation of what this option does.'), theme, metrics),
			example('Invalid', checkbox('choice-checkbox-invalid', 'Invalid option', false).invalid(true), theme, metrics),
			example('Selected and Invalid', checkbox('choice-checkbox-selected-invalid', 'Invalid option', true).invalid(true), theme, metrics),
		]},
		ExampleGroup{title: 'Long Text', examples: [
			example('Radio', radio('choice-radio-long-text', 'Allow the agent to read and modify every file in this project, including files ignored by version control', true).description('The agent will be able to create, edit, and delete files without asking for confirmation each time. You can revoke this permission at any point from the agent settings.'), theme, metrics),
			example('Checkbox', checkbox('choice-checkbox-long-text', 'Include terminal output, diagnostics, and recently opened buffers as additional context', false).description('Additional context can improve results for larger tasks, but it increases the size of each request and may take longer to process.'), theme, metrics),
		]},
	]}
}
