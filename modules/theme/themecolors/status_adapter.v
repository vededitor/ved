module themecolors

pub struct StatusColors {
pub mut:
	/// Indicates some kind of conflict, like a file changed on disk while it was open, or
	/// merge conflicts in a Git repository.
	conflict               Hsla
	conflict_background    Hsla
	conflict_border        Hsla
	/// Indicates something new, like a new file added to a Git repository.
	created                Hsla
	created_background     Hsla
	created_border         Hsla
	/// Indicates that something no longer exists, like a deleted file.
	deleted                Hsla
	deleted_background     Hsla
	deleted_border         Hsla
	/// Indicates a system error, a failed operation or a diagnostic error.
	error                  Hsla
	error_background       Hsla
	error_border           Hsla
	/// Represents a hidden status, such as a file being hidden in a file tree.
	hidden                 Hsla
	hidden_background      Hsla
	hidden_border          Hsla
	/// Indicates a hint or some kind of additional information.
	hint                   Hsla
	hint_background        Hsla
	hint_border            Hsla
	/// Indicates that something is deliberately ignored, such as a file or operation ignored by Git.
	ignored                Hsla
	ignored_background     Hsla
	ignored_border         Hsla
	/// Represents informational status updates or messages.
	info                   Hsla
	info_background        Hsla
	info_border            Hsla
	/// Indicates a changed or altered status, like a file that has been edited.
	modified               Hsla
	modified_background    Hsla
	modified_border        Hsla
	/// Indicates something that is predicted, like automatic code completion, or generated code.
	predictive             Hsla
	predictive_background  Hsla
	predictive_border      Hsla
	/// Represents a renamed status, such as a file that has been renamed.
	renamed                Hsla
	renamed_background     Hsla
	renamed_border         Hsla
	/// Indicates a successful operation or task completion.
	success                Hsla
	success_background     Hsla
	success_border         Hsla
	/// Indicates some kind of unreachable status, like a block of code that can never be reached.
	unreachable            Hsla
	unreachable_background Hsla
	unreachable_border     Hsla
	/// Represents a warning status, like an operation that is about to fail.
	warning                Hsla
	warning_background     Hsla
	warning_border         Hsla
}

pub struct StatusColorsRefinement {
pub mut:
	conflict               ?Hsla
	conflict_background    ?Hsla
	conflict_border        ?Hsla
	created                ?Hsla
	created_background     ?Hsla
	created_border         ?Hsla
	deleted                ?Hsla
	deleted_background     ?Hsla
	deleted_border         ?Hsla
	error                  ?Hsla
	error_background       ?Hsla
	error_border           ?Hsla
	hidden                 ?Hsla
	hidden_background      ?Hsla
	hidden_border          ?Hsla
	hint                   ?Hsla
	hint_background        ?Hsla
	hint_border            ?Hsla
	ignored                ?Hsla
	ignored_background     ?Hsla
	ignored_border         ?Hsla
	info                   ?Hsla
	info_background        ?Hsla
	info_border            ?Hsla
	modified               ?Hsla
	modified_background    ?Hsla
	modified_border        ?Hsla
	predictive             ?Hsla
	predictive_background  ?Hsla
	predictive_border      ?Hsla
	renamed                ?Hsla
	renamed_background     ?Hsla
	renamed_border         ?Hsla
	success                ?Hsla
	success_background     ?Hsla
	success_border         ?Hsla
	unreachable            ?Hsla
	unreachable_background ?Hsla
	unreachable_border     ?Hsla
	warning                ?Hsla
	warning_background     ?Hsla
	warning_border         ?Hsla
}

pub fn (mut status StatusColors) refine(value &StatusColorsRefinement) {
	if color := value.conflict { status.conflict = color }
	if color := value.conflict_background { status.conflict_background = color }
	if color := value.conflict_border { status.conflict_border = color }
	if color := value.created { status.created = color }
	if color := value.created_background { status.created_background = color }
	if color := value.created_border { status.created_border = color }
	if color := value.deleted { status.deleted = color }
	if color := value.deleted_background { status.deleted_background = color }
	if color := value.deleted_border { status.deleted_border = color }
	if color := value.error { status.error = color }
	if color := value.error_background { status.error_background = color }
	if color := value.error_border { status.error_border = color }
	if color := value.hidden { status.hidden = color }
	if color := value.hidden_background { status.hidden_background = color }
	if color := value.hidden_border { status.hidden_border = color }
	if color := value.hint { status.hint = color }
	if color := value.hint_background { status.hint_background = color }
	if color := value.hint_border { status.hint_border = color }
	if color := value.ignored { status.ignored = color }
	if color := value.ignored_background { status.ignored_background = color }
	if color := value.ignored_border { status.ignored_border = color }
	if color := value.info { status.info = color }
	if color := value.info_background { status.info_background = color }
	if color := value.info_border { status.info_border = color }
	if color := value.modified { status.modified = color }
	if color := value.modified_background { status.modified_background = color }
	if color := value.modified_border { status.modified_border = color }
	if color := value.predictive { status.predictive = color }
	if color := value.predictive_background { status.predictive_background = color }
	if color := value.predictive_border { status.predictive_border = color }
	if color := value.renamed { status.renamed = color }
	if color := value.renamed_background { status.renamed_background = color }
	if color := value.renamed_border { status.renamed_border = color }
	if color := value.success { status.success = color }
	if color := value.success_background { status.success_background = color }
	if color := value.success_border { status.success_border = color }
	if color := value.unreachable { status.unreachable = color }
	if color := value.unreachable_background { status.unreachable_background = color }
	if color := value.unreachable_border { status.unreachable_border = color }
	if color := value.warning { status.warning = color }
	if color := value.warning_background { status.warning_background = color }
	if color := value.warning_border { status.warning_border = color }
}
