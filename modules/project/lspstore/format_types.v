module lspstore

pub enum FormatOnSave {
	off
	on
	modifications
	modifications_if_available
}

pub enum LineEndingSetting {
	detect
	prefer_lf
	prefer_crlf
	enforce_lf
	enforce_crlf
}

pub enum FormatterKind {
	none
	auto
	prettier
	external
	language_server
	code_action
}

pub struct Formatter implements IClone {
pub mut:
	kind             FormatterKind
	command          string
	arguments        []string
	server_name      string
	code_action_kind string
}

pub struct FormattingSettings implements IClone {
pub mut:
	remove_trailing_whitespace_on_save bool
	ensure_final_newline_on_save       bool
	line_ending                        LineEndingSetting
	code_actions_on_format             map[string]bool
	format_on_save                     FormatOnSave = .on
	formatter                          []Formatter  = [Formatter{ kind: .auto }]
	prettier_allowed                   bool
	tab_size                           int  = 4
	insert_spaces                      bool = true
}

pub struct FormattableBuffer implements IClone {
pub mut:
	handle         u64
	abs_path       ?string
	env            ?map[string]string
	ranges         ?[]LspRange
	ranges_version u64
}

pub enum LspFormatTargetKind {
	buffers
	ranges
}

pub struct LspFormatTarget implements IClone {
pub mut:
	kind    LspFormatTargetKind
	buffers []u64
	ranges  map[u64][]LspRange
}

pub struct FormatOperation implements IClone {
pub mut:
	id              u64
	buffers         []FormattableBuffer
	index           int
	child_id        u64
	transaction_id  u64
	push_to_history bool
	trigger         FormatTrigger
	transaction     ProjectTransaction
	error           string
	complete        bool
}

pub struct FormatBufferOperation implements IClone {
pub mut:
	id             u64
	buffer         FormattableBuffer
	transaction_id u64
	trigger        FormatTrigger
	settings       FormattingSettings
	servers        []ServerAndAdapter
	formatters     []Formatter
	index          int
	child_id       u64
	error          string
	complete       bool
}

pub struct FormatAction implements IClone {
pub mut:
	server_id u64
	action    CodeAction
}

pub struct FormatterOperation implements IClone {
pub mut:
	id             u64
	formatter      Formatter
	buffer         FormattableBuffer
	transaction_id u64
	settings       FormattingSettings
	trigger        FormatTrigger
	servers        []ServerAndAdapter
	server_id      u64
	request_id     u64
	deadline_ms    i64
	index          int
	ranges         []LspRange
	byte_ranges    []OffsetRange
	edits          []TextEdit
	snapshot       BufferSnapshot
	stage          string
	complete       bool
	actions        []FormatAction
	action_index   int
	error          string
	child_id       u64
	supported      bool = true
	skip_apply     bool
}

pub struct LspFormatRequest implements IClone {
pub mut:
	supported    bool
	operation_id u64
}

pub struct CodeActionKindOperation implements IClone {
pub mut:
	id              u64
	buffers         []u64
	kind            string
	push_to_history bool
	buffer_index    int
	servers         []ServerAndAdapter
	server_index    int
	request_id      u64
	child_id        u64
	transaction     ProjectTransaction
	complete        bool
	error           string
}
