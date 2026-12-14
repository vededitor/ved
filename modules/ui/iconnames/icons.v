// SPDX-License-Identifier: GPL-3.0-or-later
// Port of crates/icons/src/icons.rs at 1ee5d079.
module iconnames

import sync.arc

pub enum IconName {
    acp_registry
    ai_anthropic
    ai_anthropic_compat
    ai_bedrock
    ai_claude
    ai_deep_seek
    ai_edit
    ai_gemini
    ai_google
    ai_llama_cpp
    ai_lm_studio
    ai_mistral
    ai_ollama
    ai_open_ai
    ai_open_ai_compat
    ai_open_ai_gpt_sub
    ai_open_code
    ai_open_router
    ai_vercel
    ai_x_ai
    ai_zed
    archive
    arrow_circle
    arrow_down
    arrow_down10
    arrow_down_right
    arrow_left
    arrow_right
    arrow_right_left
    arrow_up
    arrow_up_right
    at_sign
    audio_off
    audio_on
    backspace
    bell
    bell_dot
    bell_off
    bell_ring
    binary
    bitbucket
    blocks
    bookmark
    bolt_filled
    bolt_outlined
    book
    box
    box_open
    case_sensitive
    chat
    check
    check_double
    chevron_down
    chevron_down_up
    chevron_left
    chevron_right
    chevron_up
    chevron_up_down
    circle
    circle_help
    clock
    close
    cloud_download
    code
    codeberg
    command
    compact
    control
    copilot
    copilot_disabled
    copilot_error
    copilot_init
    copy
    countdown_timer
    crosshair
    cursor_i_beam
    dash
    debug
    debug_breakpoint
    debug_continue
    debug_continue_thread
    debug_detach
    debug_disabled_breakpoint
    debug_disabled_log_breakpoint
    debug_ignore_breakpoints
    debug_log_breakpoint
    debug_pause
    debug_step_into
    debug_step_out
    debug_step_over
    delete
    diff
    diff_split
    diff_split_auto
    diff_unified
    disconnected
    download
    editor_atom
    editor_cursor
    editor_emacs
    editor_jet_brains
    editor_sublime
    editor_vs_code
    ellipsis
    envelope
    eraser
    escape
    exit
    expand_down
    expand_up
    expand_vertical
    eye
    eye_off
    fast_forward
    fast_forward_off
    fast_forward_ultrafast
    file
    file_code
    file_code_off
    file_diff
    file_doc
    file_generic
    file_git
    file_ignored
    file_lock
    file_markdown
    file_multiple
    file_rust
    file_text_filled
    file_text_outlined
    file_toml
    file_tree
    filter
    filter_funnel
    flame
    fold_vertical
    folder
    folder_add
    folder_include
    folder_open
    folder_search
    folder_share
    folder_shared
    font
    font_size
    font_weight
    forgejo
    forward_arrow
    forward_arrow_up
    generic_close
    generic_maximize
    generic_minimize
    generic_restore
    gerrit
    git_branch
    git_branch_plus
    git_commit
    git_graph
    git_merge_conflict
    git_worktree
    gitea
    github
    gitlab
    hash
    history_rerun
    image
    inception
    info
    json
    keyboard
    line_height
    link
    linux
    list_collapse
    list_todo
    list_tree
    list_x
    load_circle
    location_edit
    lock_icon
    lock_off
    magnifying_glass
    maximize
    maximize_alt
    menu
    mic
    mic_mute
    minimize
    notepad
    on_call
    option
    page_down
    page_up
    paperclip
    pencil
    pencil_unavailable
    person
    pin
    play_filled
    play_outlined
    plus
    power
    public_icon
    pull_request
    queue_message
    quote
    reader
    refresh_title
    regex
    repl_neutral
    replace
    replace_all
    replace_next
    reply_arrow_right
    rerun
    return_icon
    rotate_ccw
    rotate_cw
    scissors
    screen
    select_all
    send
    server
    settings
    share
    shift
    signal_high
    signal_low
    signal_medium
    slash
    sourcehut
    space
    sparkle
    split
    split_alt
    square_dot
    square_minus
    square_plus
    square_r
    star
    star_filled
    stop
    tab
    table
    terminal
    terminal_alt
    text_wrap
    text_unwrap
    thinking_mode
    thinking_mode_off
    this_window
    thread
    thread_from_summary
    threads_sidebar_left_closed
    threads_sidebar_left_open
    threads_sidebar_right_closed
    threads_sidebar_right_open
    thumbs_down
    thumbs_up
    todo_complete
    todo_pending
    todo_progress
    tool_delete_file
    tool_diagnostics
    tool_hammer
    tool_pencil
    tool_search
    tool_terminal
    tool_think
    tool_web
    trash
    triangle
    undo
    unpin
    user_arrow_up
    user_check
    user_group
    user_round_pen
    warning
    whole_word
    x_circle
    x_circle_filled
    zed_agent
    zed_agent_two
    zed_assistant
    zed_predict
    zed_predict_disabled
    zed_predict_down
    zed_predict_error
    zed_predict_up
    zed_src_custom
    zed_src_extension
}

pub fn all_names() []IconName {
    return [
        IconName.acp_registry,
        IconName.ai_anthropic,
        IconName.ai_anthropic_compat,
        IconName.ai_bedrock,
        IconName.ai_claude,
        IconName.ai_deep_seek,
        IconName.ai_edit,
        IconName.ai_gemini,
        IconName.ai_google,
        IconName.ai_llama_cpp,
        IconName.ai_lm_studio,
        IconName.ai_mistral,
        IconName.ai_ollama,
        IconName.ai_open_ai,
        IconName.ai_open_ai_compat,
        IconName.ai_open_ai_gpt_sub,
        IconName.ai_open_code,
        IconName.ai_open_router,
        IconName.ai_vercel,
        IconName.ai_x_ai,
        IconName.ai_zed,
        IconName.archive,
        IconName.arrow_circle,
        IconName.arrow_down,
        IconName.arrow_down10,
        IconName.arrow_down_right,
        IconName.arrow_left,
        IconName.arrow_right,
        IconName.arrow_right_left,
        IconName.arrow_up,
        IconName.arrow_up_right,
        IconName.at_sign,
        IconName.audio_off,
        IconName.audio_on,
        IconName.backspace,
        IconName.bell,
        IconName.bell_dot,
        IconName.bell_off,
        IconName.bell_ring,
        IconName.binary,
        IconName.bitbucket,
        IconName.blocks,
        IconName.bookmark,
        IconName.bolt_filled,
        IconName.bolt_outlined,
        IconName.book,
        IconName.box,
        IconName.box_open,
        IconName.case_sensitive,
        IconName.chat,
        IconName.check,
        IconName.check_double,
        IconName.chevron_down,
        IconName.chevron_down_up,
        IconName.chevron_left,
        IconName.chevron_right,
        IconName.chevron_up,
        IconName.chevron_up_down,
        IconName.circle,
        IconName.circle_help,
        IconName.clock,
        IconName.close,
        IconName.cloud_download,
        IconName.code,
        IconName.codeberg,
        IconName.command,
        IconName.compact,
        IconName.control,
        IconName.copilot,
        IconName.copilot_disabled,
        IconName.copilot_error,
        IconName.copilot_init,
        IconName.copy,
        IconName.countdown_timer,
        IconName.crosshair,
        IconName.cursor_i_beam,
        IconName.dash,
        IconName.debug,
        IconName.debug_breakpoint,
        IconName.debug_continue,
        IconName.debug_continue_thread,
        IconName.debug_detach,
        IconName.debug_disabled_breakpoint,
        IconName.debug_disabled_log_breakpoint,
        IconName.debug_ignore_breakpoints,
        IconName.debug_log_breakpoint,
        IconName.debug_pause,
        IconName.debug_step_into,
        IconName.debug_step_out,
        IconName.debug_step_over,
        IconName.delete,
        IconName.diff,
        IconName.diff_split,
        IconName.diff_split_auto,
        IconName.diff_unified,
        IconName.disconnected,
        IconName.download,
        IconName.editor_atom,
        IconName.editor_cursor,
        IconName.editor_emacs,
        IconName.editor_jet_brains,
        IconName.editor_sublime,
        IconName.editor_vs_code,
        IconName.ellipsis,
        IconName.envelope,
        IconName.eraser,
        IconName.escape,
        IconName.exit,
        IconName.expand_down,
        IconName.expand_up,
        IconName.expand_vertical,
        IconName.eye,
        IconName.eye_off,
        IconName.fast_forward,
        IconName.fast_forward_off,
        IconName.fast_forward_ultrafast,
        IconName.file,
        IconName.file_code,
        IconName.file_code_off,
        IconName.file_diff,
        IconName.file_doc,
        IconName.file_generic,
        IconName.file_git,
        IconName.file_ignored,
        IconName.file_lock,
        IconName.file_markdown,
        IconName.file_multiple,
        IconName.file_rust,
        IconName.file_text_filled,
        IconName.file_text_outlined,
        IconName.file_toml,
        IconName.file_tree,
        IconName.filter,
        IconName.filter_funnel,
        IconName.flame,
        IconName.fold_vertical,
        IconName.folder,
        IconName.folder_add,
        IconName.folder_include,
        IconName.folder_open,
        IconName.folder_search,
        IconName.folder_share,
        IconName.folder_shared,
        IconName.font,
        IconName.font_size,
        IconName.font_weight,
        IconName.forgejo,
        IconName.forward_arrow,
        IconName.forward_arrow_up,
        IconName.generic_close,
        IconName.generic_maximize,
        IconName.generic_minimize,
        IconName.generic_restore,
        IconName.gerrit,
        IconName.git_branch,
        IconName.git_branch_plus,
        IconName.git_commit,
        IconName.git_graph,
        IconName.git_merge_conflict,
        IconName.git_worktree,
        IconName.gitea,
        IconName.github,
        IconName.gitlab,
        IconName.hash,
        IconName.history_rerun,
        IconName.image,
        IconName.inception,
        IconName.info,
        IconName.json,
        IconName.keyboard,
        IconName.line_height,
        IconName.link,
        IconName.linux,
        IconName.list_collapse,
        IconName.list_todo,
        IconName.list_tree,
        IconName.list_x,
        IconName.load_circle,
        IconName.location_edit,
        IconName.lock_icon,
        IconName.lock_off,
        IconName.magnifying_glass,
        IconName.maximize,
        IconName.maximize_alt,
        IconName.menu,
        IconName.mic,
        IconName.mic_mute,
        IconName.minimize,
        IconName.notepad,
        IconName.on_call,
        IconName.option,
        IconName.page_down,
        IconName.page_up,
        IconName.paperclip,
        IconName.pencil,
        IconName.pencil_unavailable,
        IconName.person,
        IconName.pin,
        IconName.play_filled,
        IconName.play_outlined,
        IconName.plus,
        IconName.power,
        IconName.public_icon,
        IconName.pull_request,
        IconName.queue_message,
        IconName.quote,
        IconName.reader,
        IconName.refresh_title,
        IconName.regex,
        IconName.repl_neutral,
        IconName.replace,
        IconName.replace_all,
        IconName.replace_next,
        IconName.reply_arrow_right,
        IconName.rerun,
        IconName.return_icon,
        IconName.rotate_ccw,
        IconName.rotate_cw,
        IconName.scissors,
        IconName.screen,
        IconName.select_all,
        IconName.send,
        IconName.server,
        IconName.settings,
        IconName.share,
        IconName.shift,
        IconName.signal_high,
        IconName.signal_low,
        IconName.signal_medium,
        IconName.slash,
        IconName.sourcehut,
        IconName.space,
        IconName.sparkle,
        IconName.split,
        IconName.split_alt,
        IconName.square_dot,
        IconName.square_minus,
        IconName.square_plus,
        IconName.square_r,
        IconName.star,
        IconName.star_filled,
        IconName.stop,
        IconName.tab,
        IconName.table,
        IconName.terminal,
        IconName.terminal_alt,
        IconName.text_wrap,
        IconName.text_unwrap,
        IconName.thinking_mode,
        IconName.thinking_mode_off,
        IconName.this_window,
        IconName.thread,
        IconName.thread_from_summary,
        IconName.threads_sidebar_left_closed,
        IconName.threads_sidebar_left_open,
        IconName.threads_sidebar_right_closed,
        IconName.threads_sidebar_right_open,
        IconName.thumbs_down,
        IconName.thumbs_up,
        IconName.todo_complete,
        IconName.todo_pending,
        IconName.todo_progress,
        IconName.tool_delete_file,
        IconName.tool_diagnostics,
        IconName.tool_hammer,
        IconName.tool_pencil,
        IconName.tool_search,
        IconName.tool_terminal,
        IconName.tool_think,
        IconName.tool_web,
        IconName.trash,
        IconName.triangle,
        IconName.undo,
        IconName.unpin,
        IconName.user_arrow_up,
        IconName.user_check,
        IconName.user_group,
        IconName.user_round_pen,
        IconName.warning,
        IconName.whole_word,
        IconName.x_circle,
        IconName.x_circle_filled,
        IconName.zed_agent,
        IconName.zed_agent_two,
        IconName.zed_assistant,
        IconName.zed_predict,
        IconName.zed_predict_disabled,
        IconName.zed_predict_down,
        IconName.zed_predict_error,
        IconName.zed_predict_up,
        IconName.zed_src_custom,
        IconName.zed_src_extension,
    ]
}

pub fn (name IconName) as_str() string {
    return match name {
        .acp_registry { 'acp_registry' }
        .ai_anthropic { 'ai_anthropic' }
        .ai_anthropic_compat { 'ai_anthropic_compat' }
        .ai_bedrock { 'ai_bedrock' }
        .ai_claude { 'ai_claude' }
        .ai_deep_seek { 'ai_deep_seek' }
        .ai_edit { 'ai_edit' }
        .ai_gemini { 'ai_gemini' }
        .ai_google { 'ai_google' }
        .ai_llama_cpp { 'ai_llama_cpp' }
        .ai_lm_studio { 'ai_lm_studio' }
        .ai_mistral { 'ai_mistral' }
        .ai_ollama { 'ai_ollama' }
        .ai_open_ai { 'ai_open_ai' }
        .ai_open_ai_compat { 'ai_open_ai_compat' }
        .ai_open_ai_gpt_sub { 'ai_open_ai_gpt_sub' }
        .ai_open_code { 'ai_open_code' }
        .ai_open_router { 'ai_open_router' }
        .ai_vercel { 'ai_vercel' }
        .ai_x_ai { 'ai_x_ai' }
        .ai_zed { 'ai_zed' }
        .archive { 'archive' }
        .arrow_circle { 'arrow_circle' }
        .arrow_down { 'arrow_down' }
        .arrow_down10 { 'arrow_down10' }
        .arrow_down_right { 'arrow_down_right' }
        .arrow_left { 'arrow_left' }
        .arrow_right { 'arrow_right' }
        .arrow_right_left { 'arrow_right_left' }
        .arrow_up { 'arrow_up' }
        .arrow_up_right { 'arrow_up_right' }
        .at_sign { 'at_sign' }
        .audio_off { 'audio_off' }
        .audio_on { 'audio_on' }
        .backspace { 'backspace' }
        .bell { 'bell' }
        .bell_dot { 'bell_dot' }
        .bell_off { 'bell_off' }
        .bell_ring { 'bell_ring' }
        .binary { 'binary' }
        .bitbucket { 'bitbucket' }
        .blocks { 'blocks' }
        .bookmark { 'bookmark' }
        .bolt_filled { 'bolt_filled' }
        .bolt_outlined { 'bolt_outlined' }
        .book { 'book' }
        .box { 'box' }
        .box_open { 'box_open' }
        .case_sensitive { 'case_sensitive' }
        .chat { 'chat' }
        .check { 'check' }
        .check_double { 'check_double' }
        .chevron_down { 'chevron_down' }
        .chevron_down_up { 'chevron_down_up' }
        .chevron_left { 'chevron_left' }
        .chevron_right { 'chevron_right' }
        .chevron_up { 'chevron_up' }
        .chevron_up_down { 'chevron_up_down' }
        .circle { 'circle' }
        .circle_help { 'circle_help' }
        .clock { 'clock' }
        .close { 'close' }
        .cloud_download { 'cloud_download' }
        .code { 'code' }
        .codeberg { 'codeberg' }
        .command { 'command' }
        .compact { 'compact' }
        .control { 'control' }
        .copilot { 'copilot' }
        .copilot_disabled { 'copilot_disabled' }
        .copilot_error { 'copilot_error' }
        .copilot_init { 'copilot_init' }
        .copy { 'copy' }
        .countdown_timer { 'countdown_timer' }
        .crosshair { 'crosshair' }
        .cursor_i_beam { 'cursor_i_beam' }
        .dash { 'dash' }
        .debug { 'debug' }
        .debug_breakpoint { 'debug_breakpoint' }
        .debug_continue { 'debug_continue' }
        .debug_continue_thread { 'debug_continue_thread' }
        .debug_detach { 'debug_detach' }
        .debug_disabled_breakpoint { 'debug_disabled_breakpoint' }
        .debug_disabled_log_breakpoint { 'debug_disabled_log_breakpoint' }
        .debug_ignore_breakpoints { 'debug_ignore_breakpoints' }
        .debug_log_breakpoint { 'debug_log_breakpoint' }
        .debug_pause { 'debug_pause' }
        .debug_step_into { 'debug_step_into' }
        .debug_step_out { 'debug_step_out' }
        .debug_step_over { 'debug_step_over' }
        .delete { 'delete' }
        .diff { 'diff' }
        .diff_split { 'diff_split' }
        .diff_split_auto { 'diff_split_auto' }
        .diff_unified { 'diff_unified' }
        .disconnected { 'disconnected' }
        .download { 'download' }
        .editor_atom { 'editor_atom' }
        .editor_cursor { 'editor_cursor' }
        .editor_emacs { 'editor_emacs' }
        .editor_jet_brains { 'editor_jet_brains' }
        .editor_sublime { 'editor_sublime' }
        .editor_vs_code { 'editor_vs_code' }
        .ellipsis { 'ellipsis' }
        .envelope { 'envelope' }
        .eraser { 'eraser' }
        .escape { 'escape' }
        .exit { 'exit' }
        .expand_down { 'expand_down' }
        .expand_up { 'expand_up' }
        .expand_vertical { 'expand_vertical' }
        .eye { 'eye' }
        .eye_off { 'eye_off' }
        .fast_forward { 'fast_forward' }
        .fast_forward_off { 'fast_forward_off' }
        .fast_forward_ultrafast { 'fast_forward_ultrafast' }
        .file { 'file' }
        .file_code { 'file_code' }
        .file_code_off { 'file_code_off' }
        .file_diff { 'file_diff' }
        .file_doc { 'file_doc' }
        .file_generic { 'file_generic' }
        .file_git { 'file_git' }
        .file_ignored { 'file_ignored' }
        .file_lock { 'file_lock' }
        .file_markdown { 'file_markdown' }
        .file_multiple { 'file_multiple' }
        .file_rust { 'file_rust' }
        .file_text_filled { 'file_text_filled' }
        .file_text_outlined { 'file_text_outlined' }
        .file_toml { 'file_toml' }
        .file_tree { 'file_tree' }
        .filter { 'filter' }
        .filter_funnel { 'filter_funnel' }
        .flame { 'flame' }
        .fold_vertical { 'fold_vertical' }
        .folder { 'folder' }
        .folder_add { 'folder_add' }
        .folder_include { 'folder_include' }
        .folder_open { 'folder_open' }
        .folder_search { 'folder_search' }
        .folder_share { 'folder_share' }
        .folder_shared { 'folder_shared' }
        .font { 'font' }
        .font_size { 'font_size' }
        .font_weight { 'font_weight' }
        .forgejo { 'forgejo' }
        .forward_arrow { 'forward_arrow' }
        .forward_arrow_up { 'forward_arrow_up' }
        .generic_close { 'generic_close' }
        .generic_maximize { 'generic_maximize' }
        .generic_minimize { 'generic_minimize' }
        .generic_restore { 'generic_restore' }
        .gerrit { 'gerrit' }
        .git_branch { 'git_branch' }
        .git_branch_plus { 'git_branch_plus' }
        .git_commit { 'git_commit' }
        .git_graph { 'git_graph' }
        .git_merge_conflict { 'git_merge_conflict' }
        .git_worktree { 'git_worktree' }
        .gitea { 'gitea' }
        .github { 'github' }
        .gitlab { 'gitlab' }
        .hash { 'hash' }
        .history_rerun { 'history_rerun' }
        .image { 'image' }
        .inception { 'inception' }
        .info { 'info' }
        .json { 'json' }
        .keyboard { 'keyboard' }
        .line_height { 'line_height' }
        .link { 'link' }
        .linux { 'linux' }
        .list_collapse { 'list_collapse' }
        .list_todo { 'list_todo' }
        .list_tree { 'list_tree' }
        .list_x { 'list_x' }
        .load_circle { 'load_circle' }
        .location_edit { 'location_edit' }
        .lock_icon { 'lock' }
        .lock_off { 'lock_off' }
        .magnifying_glass { 'magnifying_glass' }
        .maximize { 'maximize' }
        .maximize_alt { 'maximize_alt' }
        .menu { 'menu' }
        .mic { 'mic' }
        .mic_mute { 'mic_mute' }
        .minimize { 'minimize' }
        .notepad { 'notepad' }
        .on_call { 'on_call' }
        .option { 'option' }
        .page_down { 'page_down' }
        .page_up { 'page_up' }
        .paperclip { 'paperclip' }
        .pencil { 'pencil' }
        .pencil_unavailable { 'pencil_unavailable' }
        .person { 'person' }
        .pin { 'pin' }
        .play_filled { 'play_filled' }
        .play_outlined { 'play_outlined' }
        .plus { 'plus' }
        .power { 'power' }
        .public_icon { 'public' }
        .pull_request { 'pull_request' }
        .queue_message { 'queue_message' }
        .quote { 'quote' }
        .reader { 'reader' }
        .refresh_title { 'refresh_title' }
        .regex { 'regex' }
        .repl_neutral { 'repl_neutral' }
        .replace { 'replace' }
        .replace_all { 'replace_all' }
        .replace_next { 'replace_next' }
        .reply_arrow_right { 'reply_arrow_right' }
        .rerun { 'rerun' }
        .return_icon { 'return' }
        .rotate_ccw { 'rotate_ccw' }
        .rotate_cw { 'rotate_cw' }
        .scissors { 'scissors' }
        .screen { 'screen' }
        .select_all { 'select_all' }
        .send { 'send' }
        .server { 'server' }
        .settings { 'settings' }
        .share { 'share' }
        .shift { 'shift' }
        .signal_high { 'signal_high' }
        .signal_low { 'signal_low' }
        .signal_medium { 'signal_medium' }
        .slash { 'slash' }
        .sourcehut { 'sourcehut' }
        .space { 'space' }
        .sparkle { 'sparkle' }
        .split { 'split' }
        .split_alt { 'split_alt' }
        .square_dot { 'square_dot' }
        .square_minus { 'square_minus' }
        .square_plus { 'square_plus' }
        .square_r { 'square_r' }
        .star { 'star' }
        .star_filled { 'star_filled' }
        .stop { 'stop' }
        .tab { 'tab' }
        .table { 'table' }
        .terminal { 'terminal' }
        .terminal_alt { 'terminal_alt' }
        .text_wrap { 'text_wrap' }
        .text_unwrap { 'text_unwrap' }
        .thinking_mode { 'thinking_mode' }
        .thinking_mode_off { 'thinking_mode_off' }
        .this_window { 'this_window' }
        .thread { 'thread' }
        .thread_from_summary { 'thread_from_summary' }
        .threads_sidebar_left_closed { 'threads_sidebar_left_closed' }
        .threads_sidebar_left_open { 'threads_sidebar_left_open' }
        .threads_sidebar_right_closed { 'threads_sidebar_right_closed' }
        .threads_sidebar_right_open { 'threads_sidebar_right_open' }
        .thumbs_down { 'thumbs_down' }
        .thumbs_up { 'thumbs_up' }
        .todo_complete { 'todo_complete' }
        .todo_pending { 'todo_pending' }
        .todo_progress { 'todo_progress' }
        .tool_delete_file { 'tool_delete_file' }
        .tool_diagnostics { 'tool_diagnostics' }
        .tool_hammer { 'tool_hammer' }
        .tool_pencil { 'tool_pencil' }
        .tool_search { 'tool_search' }
        .tool_terminal { 'tool_terminal' }
        .tool_think { 'tool_think' }
        .tool_web { 'tool_web' }
        .trash { 'trash' }
        .triangle { 'triangle' }
        .undo { 'undo' }
        .unpin { 'unpin' }
        .user_arrow_up { 'user_arrow_up' }
        .user_check { 'user_check' }
        .user_group { 'user_group' }
        .user_round_pen { 'user_round_pen' }
        .warning { 'warning' }
        .whole_word { 'whole_word' }
        .x_circle { 'x_circle' }
        .x_circle_filled { 'x_circle_filled' }
        .zed_agent { 'zed_agent' }
        .zed_agent_two { 'zed_agent_two' }
        .zed_assistant { 'zed_assistant' }
        .zed_predict { 'zed_predict' }
        .zed_predict_disabled { 'zed_predict_disabled' }
        .zed_predict_down { 'zed_predict_down' }
        .zed_predict_error { 'zed_predict_error' }
        .zed_predict_up { 'zed_predict_up' }
        .zed_src_custom { 'zed_src_custom' }
        .zed_src_extension { 'zed_src_extension' }
    }
}

pub fn from_str(value &string) ?IconName {
    return match *value {
        'acp_registry' { IconName.acp_registry }
        'ai_anthropic' { IconName.ai_anthropic }
        'ai_anthropic_compat' { IconName.ai_anthropic_compat }
        'ai_bedrock' { IconName.ai_bedrock }
        'ai_claude' { IconName.ai_claude }
        'ai_deep_seek' { IconName.ai_deep_seek }
        'ai_edit' { IconName.ai_edit }
        'ai_gemini' { IconName.ai_gemini }
        'ai_google' { IconName.ai_google }
        'ai_llama_cpp' { IconName.ai_llama_cpp }
        'ai_lm_studio' { IconName.ai_lm_studio }
        'ai_mistral' { IconName.ai_mistral }
        'ai_ollama' { IconName.ai_ollama }
        'ai_open_ai' { IconName.ai_open_ai }
        'ai_open_ai_compat' { IconName.ai_open_ai_compat }
        'ai_open_ai_gpt_sub' { IconName.ai_open_ai_gpt_sub }
        'ai_open_code' { IconName.ai_open_code }
        'ai_open_router' { IconName.ai_open_router }
        'ai_vercel' { IconName.ai_vercel }
        'ai_x_ai' { IconName.ai_x_ai }
        'ai_zed' { IconName.ai_zed }
        'archive' { IconName.archive }
        'arrow_circle' { IconName.arrow_circle }
        'arrow_down' { IconName.arrow_down }
        'arrow_down10' { IconName.arrow_down10 }
        'arrow_down_right' { IconName.arrow_down_right }
        'arrow_left' { IconName.arrow_left }
        'arrow_right' { IconName.arrow_right }
        'arrow_right_left' { IconName.arrow_right_left }
        'arrow_up' { IconName.arrow_up }
        'arrow_up_right' { IconName.arrow_up_right }
        'at_sign' { IconName.at_sign }
        'audio_off' { IconName.audio_off }
        'audio_on' { IconName.audio_on }
        'backspace' { IconName.backspace }
        'bell' { IconName.bell }
        'bell_dot' { IconName.bell_dot }
        'bell_off' { IconName.bell_off }
        'bell_ring' { IconName.bell_ring }
        'binary' { IconName.binary }
        'bitbucket' { IconName.bitbucket }
        'blocks' { IconName.blocks }
        'bookmark' { IconName.bookmark }
        'bolt_filled' { IconName.bolt_filled }
        'bolt_outlined' { IconName.bolt_outlined }
        'book' { IconName.book }
        'box' { IconName.box }
        'box_open' { IconName.box_open }
        'case_sensitive' { IconName.case_sensitive }
        'chat' { IconName.chat }
        'check' { IconName.check }
        'check_double' { IconName.check_double }
        'chevron_down' { IconName.chevron_down }
        'chevron_down_up' { IconName.chevron_down_up }
        'chevron_left' { IconName.chevron_left }
        'chevron_right' { IconName.chevron_right }
        'chevron_up' { IconName.chevron_up }
        'chevron_up_down' { IconName.chevron_up_down }
        'circle' { IconName.circle }
        'circle_help' { IconName.circle_help }
        'clock' { IconName.clock }
        'close' { IconName.close }
        'cloud_download' { IconName.cloud_download }
        'code' { IconName.code }
        'codeberg' { IconName.codeberg }
        'command' { IconName.command }
        'compact' { IconName.compact }
        'control' { IconName.control }
        'copilot' { IconName.copilot }
        'copilot_disabled' { IconName.copilot_disabled }
        'copilot_error' { IconName.copilot_error }
        'copilot_init' { IconName.copilot_init }
        'copy' { IconName.copy }
        'countdown_timer' { IconName.countdown_timer }
        'crosshair' { IconName.crosshair }
        'cursor_i_beam' { IconName.cursor_i_beam }
        'dash' { IconName.dash }
        'debug' { IconName.debug }
        'debug_breakpoint' { IconName.debug_breakpoint }
        'debug_continue' { IconName.debug_continue }
        'debug_continue_thread' { IconName.debug_continue_thread }
        'debug_detach' { IconName.debug_detach }
        'debug_disabled_breakpoint' { IconName.debug_disabled_breakpoint }
        'debug_disabled_log_breakpoint' { IconName.debug_disabled_log_breakpoint }
        'debug_ignore_breakpoints' { IconName.debug_ignore_breakpoints }
        'debug_log_breakpoint' { IconName.debug_log_breakpoint }
        'debug_pause' { IconName.debug_pause }
        'debug_step_into' { IconName.debug_step_into }
        'debug_step_out' { IconName.debug_step_out }
        'debug_step_over' { IconName.debug_step_over }
        'delete' { IconName.delete }
        'diff' { IconName.diff }
        'diff_split' { IconName.diff_split }
        'diff_split_auto' { IconName.diff_split_auto }
        'diff_unified' { IconName.diff_unified }
        'disconnected' { IconName.disconnected }
        'download' { IconName.download }
        'editor_atom' { IconName.editor_atom }
        'editor_cursor' { IconName.editor_cursor }
        'editor_emacs' { IconName.editor_emacs }
        'editor_jet_brains' { IconName.editor_jet_brains }
        'editor_sublime' { IconName.editor_sublime }
        'editor_vs_code' { IconName.editor_vs_code }
        'ellipsis' { IconName.ellipsis }
        'envelope' { IconName.envelope }
        'eraser' { IconName.eraser }
        'escape' { IconName.escape }
        'exit' { IconName.exit }
        'expand_down' { IconName.expand_down }
        'expand_up' { IconName.expand_up }
        'expand_vertical' { IconName.expand_vertical }
        'eye' { IconName.eye }
        'eye_off' { IconName.eye_off }
        'fast_forward' { IconName.fast_forward }
        'fast_forward_off' { IconName.fast_forward_off }
        'fast_forward_ultrafast' { IconName.fast_forward_ultrafast }
        'file' { IconName.file }
        'file_code' { IconName.file_code }
        'file_code_off' { IconName.file_code_off }
        'file_diff' { IconName.file_diff }
        'file_doc' { IconName.file_doc }
        'file_generic' { IconName.file_generic }
        'file_git' { IconName.file_git }
        'file_ignored' { IconName.file_ignored }
        'file_lock' { IconName.file_lock }
        'file_markdown' { IconName.file_markdown }
        'file_multiple' { IconName.file_multiple }
        'file_rust' { IconName.file_rust }
        'file_text_filled' { IconName.file_text_filled }
        'file_text_outlined' { IconName.file_text_outlined }
        'file_toml' { IconName.file_toml }
        'file_tree' { IconName.file_tree }
        'filter' { IconName.filter }
        'filter_funnel' { IconName.filter_funnel }
        'flame' { IconName.flame }
        'fold_vertical' { IconName.fold_vertical }
        'folder' { IconName.folder }
        'folder_add' { IconName.folder_add }
        'folder_include' { IconName.folder_include }
        'folder_open' { IconName.folder_open }
        'folder_search' { IconName.folder_search }
        'folder_share' { IconName.folder_share }
        'folder_shared' { IconName.folder_shared }
        'font' { IconName.font }
        'font_size' { IconName.font_size }
        'font_weight' { IconName.font_weight }
        'forgejo' { IconName.forgejo }
        'forward_arrow' { IconName.forward_arrow }
        'forward_arrow_up' { IconName.forward_arrow_up }
        'generic_close' { IconName.generic_close }
        'generic_maximize' { IconName.generic_maximize }
        'generic_minimize' { IconName.generic_minimize }
        'generic_restore' { IconName.generic_restore }
        'gerrit' { IconName.gerrit }
        'git_branch' { IconName.git_branch }
        'git_branch_plus' { IconName.git_branch_plus }
        'git_commit' { IconName.git_commit }
        'git_graph' { IconName.git_graph }
        'git_merge_conflict' { IconName.git_merge_conflict }
        'git_worktree' { IconName.git_worktree }
        'gitea' { IconName.gitea }
        'github' { IconName.github }
        'gitlab' { IconName.gitlab }
        'hash' { IconName.hash }
        'history_rerun' { IconName.history_rerun }
        'image' { IconName.image }
        'inception' { IconName.inception }
        'info' { IconName.info }
        'json' { IconName.json }
        'keyboard' { IconName.keyboard }
        'line_height' { IconName.line_height }
        'link' { IconName.link }
        'linux' { IconName.linux }
        'list_collapse' { IconName.list_collapse }
        'list_todo' { IconName.list_todo }
        'list_tree' { IconName.list_tree }
        'list_x' { IconName.list_x }
        'load_circle' { IconName.load_circle }
        'location_edit' { IconName.location_edit }
        'lock' { IconName.lock_icon }
        'lock_off' { IconName.lock_off }
        'magnifying_glass' { IconName.magnifying_glass }
        'maximize' { IconName.maximize }
        'maximize_alt' { IconName.maximize_alt }
        'menu' { IconName.menu }
        'mic' { IconName.mic }
        'mic_mute' { IconName.mic_mute }
        'minimize' { IconName.minimize }
        'notepad' { IconName.notepad }
        'on_call' { IconName.on_call }
        'option' { IconName.option }
        'page_down' { IconName.page_down }
        'page_up' { IconName.page_up }
        'paperclip' { IconName.paperclip }
        'pencil' { IconName.pencil }
        'pencil_unavailable' { IconName.pencil_unavailable }
        'person' { IconName.person }
        'pin' { IconName.pin }
        'play_filled' { IconName.play_filled }
        'play_outlined' { IconName.play_outlined }
        'plus' { IconName.plus }
        'power' { IconName.power }
        'public' { IconName.public_icon }
        'pull_request' { IconName.pull_request }
        'queue_message' { IconName.queue_message }
        'quote' { IconName.quote }
        'reader' { IconName.reader }
        'refresh_title' { IconName.refresh_title }
        'regex' { IconName.regex }
        'repl_neutral' { IconName.repl_neutral }
        'replace' { IconName.replace }
        'replace_all' { IconName.replace_all }
        'replace_next' { IconName.replace_next }
        'reply_arrow_right' { IconName.reply_arrow_right }
        'rerun' { IconName.rerun }
        'return' { IconName.return_icon }
        'rotate_ccw' { IconName.rotate_ccw }
        'rotate_cw' { IconName.rotate_cw }
        'scissors' { IconName.scissors }
        'screen' { IconName.screen }
        'select_all' { IconName.select_all }
        'send' { IconName.send }
        'server' { IconName.server }
        'settings' { IconName.settings }
        'share' { IconName.share }
        'shift' { IconName.shift }
        'signal_high' { IconName.signal_high }
        'signal_low' { IconName.signal_low }
        'signal_medium' { IconName.signal_medium }
        'slash' { IconName.slash }
        'sourcehut' { IconName.sourcehut }
        'space' { IconName.space }
        'sparkle' { IconName.sparkle }
        'split' { IconName.split }
        'split_alt' { IconName.split_alt }
        'square_dot' { IconName.square_dot }
        'square_minus' { IconName.square_minus }
        'square_plus' { IconName.square_plus }
        'square_r' { IconName.square_r }
        'star' { IconName.star }
        'star_filled' { IconName.star_filled }
        'stop' { IconName.stop }
        'tab' { IconName.tab }
        'table' { IconName.table }
        'terminal' { IconName.terminal }
        'terminal_alt' { IconName.terminal_alt }
        'text_wrap' { IconName.text_wrap }
        'text_unwrap' { IconName.text_unwrap }
        'thinking_mode' { IconName.thinking_mode }
        'thinking_mode_off' { IconName.thinking_mode_off }
        'this_window' { IconName.this_window }
        'thread' { IconName.thread }
        'thread_from_summary' { IconName.thread_from_summary }
        'threads_sidebar_left_closed' { IconName.threads_sidebar_left_closed }
        'threads_sidebar_left_open' { IconName.threads_sidebar_left_open }
        'threads_sidebar_right_closed' { IconName.threads_sidebar_right_closed }
        'threads_sidebar_right_open' { IconName.threads_sidebar_right_open }
        'thumbs_down' { IconName.thumbs_down }
        'thumbs_up' { IconName.thumbs_up }
        'todo_complete' { IconName.todo_complete }
        'todo_pending' { IconName.todo_pending }
        'todo_progress' { IconName.todo_progress }
        'tool_delete_file' { IconName.tool_delete_file }
        'tool_diagnostics' { IconName.tool_diagnostics }
        'tool_hammer' { IconName.tool_hammer }
        'tool_pencil' { IconName.tool_pencil }
        'tool_search' { IconName.tool_search }
        'tool_terminal' { IconName.tool_terminal }
        'tool_think' { IconName.tool_think }
        'tool_web' { IconName.tool_web }
        'trash' { IconName.trash }
        'triangle' { IconName.triangle }
        'undo' { IconName.undo }
        'unpin' { IconName.unpin }
        'user_arrow_up' { IconName.user_arrow_up }
        'user_check' { IconName.user_check }
        'user_group' { IconName.user_group }
        'user_round_pen' { IconName.user_round_pen }
        'warning' { IconName.warning }
        'whole_word' { IconName.whole_word }
        'x_circle' { IconName.x_circle }
        'x_circle_filled' { IconName.x_circle_filled }
        'zed_agent' { IconName.zed_agent }
        'zed_agent_two' { IconName.zed_agent_two }
        'zed_assistant' { IconName.zed_assistant }
        'zed_predict' { IconName.zed_predict }
        'zed_predict_disabled' { IconName.zed_predict_disabled }
        'zed_predict_down' { IconName.zed_predict_down }
        'zed_predict_error' { IconName.zed_predict_error }
        'zed_predict_up' { IconName.zed_predict_up }
        'zed_src_custom' { IconName.zed_src_custom }
        'zed_src_extension' { IconName.zed_src_extension }
        else { none }
    }
}

// Returns the path to this icon.
pub fn (name IconName) path() arc.Arc[string] {
    stem := name.as_str()
    return arc.new('icons/${stem}.svg')
}
