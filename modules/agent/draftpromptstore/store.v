// SPDX-License-Identifier: GPL-3.0-or-later
module draftpromptstore

import modules.agent.acp.acpcontent
import strings
import unicode

// Per-thread draft prompt persistence and display label rendering.
//
// Drafts are persisted in the thread metadata store with session_id: None,
// but their unsent prompt text is kept separately here so we don't have to
// plumb draft-prompt storage through the native agent's thread database.
//
// Display-label helpers live alongside storage so the sidebar preview
// cannot drift from the format we persist.
pub const namespace = 'agent_draft_prompts'
pub const max_label_chars = 250

// The application adapter supplies KVP, ACP JSON codecs, workspace queries
// and background persistence. No workspace or editor borrow escapes a call.
pub interface DraftHost {
 read_value(string, string) !OptionalText
 write_value(string, string, string) !
 delete_value(string, string) !
 decode_blocks(string) ![]acpcontent.ContentBlockV2
 encode_blocks(&[]acpcontent.ContentBlockV2) !string
 live_drafts(string) [][]acpcontent.ContentBlockV2
 live_editor(string) LiveEditor
 agent_display_name(string) ?string
 log_error(string)
}
// Distinguish a missing persisted draft from a storage error.
pub struct OptionalText {
pub:
 value ?string
}

pub struct LiveEditor {
pub:
 present bool
 text ?string
}

pub fn read(host &DraftHost, thread_id string) ?[]acpcontent.ContentBlockV2 {
 raw := host.read_value(namespace, thread_id) or {
  host.log_error(err.msg())
  return none
 }
 value := raw.value or { return none }
 return host.decode_blocks(value) or {
  host.log_error(err.msg())
  return none
 }
}

pub fn write(host &DraftHost, thread_id string, content &[]acpcontent.ContentBlockV2) ! {
 encoded := host.encode_blocks(content)!
 host.write_value(namespace, thread_id, encoded)!
}

pub fn delete(host &DraftHost, thread_id string) ! {
 host.delete_value(namespace, thread_id)!
}

pub fn has_user_content(blocks &[]acpcontent.ContentBlockV2) bool {
 for block in blocks {
  match block {
   acpcontent.TextV2 { if block.text.trim_space() != '' { return true } }
   else { return true }
  }
 }
 return false
}

pub fn draft_has_user_content(host &DraftHost, thread_id string) bool {
 live := host.live_drafts(thread_id)
 if live.len > 0 {
  for blocks in live {
   if has_user_content(&blocks) { return true }
  }
  return false
 }
 saved := read(host, thread_id) or { return false }
 return has_user_content(&saved)
}

// Replace markdown resource mentions with their visible @label, retaining
// malformed mention syntax verbatim.
pub fn clean_mention_links(text string) string {
 mut out := strings.new_builder(text.len)
 mut offset := 0
 for offset < text.len {
  start := text.index_after('[@', offset) or {
   out.write_string(text[offset..])
   break
  }
  out.write_string(text[offset..start])
  label_end := text.index_after('](', start + 2) or {
   out.write_string('[@')
   offset = start + 2
   continue
  }
  end := text.index_after(')', label_end + 2) or {
   out.write_string('[@')
   offset = start + 2
   continue
  }
  out.write_string(text[start + 1..label_end])
  offset = end + 1
 }
 return out.str()
}

pub fn truncate_draft_label(text string) ?string {
 first := text.split_into_lines()
 if first.len == 0 { return none }
 cleaned := clean_mention_links(first[0])
 mut out := strings.new_builder(cleaned.len)
 mut pending_space := false
 mut count := 0
 for ch in cleaned.runes() {
  if unicode.is_space(ch) {
   if count > 0 { pending_space = true }
   continue
  }
  if pending_space && count < max_label_chars {
   out.write_string(' ')
   count++
  }
  if count >= max_label_chars { break }
  out.write_string(ch.str())
  count++
  pending_space = false
 }
 if count == 0 { return none }
 return out.str()
}

pub fn display_label_for_draft(host &DraftHost, thread_id string) ?string {
 live := host.live_editor(thread_id)
 if live.present {
  value := live.text or { return none }
  return truncate_draft_label(value)
 }
 saved := read(host, thread_id) or { return none }
 mut labels := []string{}
 for block in saved {
  match block {
   acpcontent.TextV2 { labels << block.text.clone() }
   acpcontent.ResourceLinkV2 { labels << block.uri.clone() }
   else {}
  }
 }
 return truncate_draft_label(labels.join(' '))
}

pub fn empty_draft_placeholder_label(host &DraftHost, agent_id string) string {
 name := if agent_id == 'zed' { 'Zed' } else { host.agent_display_name(agent_id) or { agent_id.clone() } }
 return 'New ${name} Thread'
}
