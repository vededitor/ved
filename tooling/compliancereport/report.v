// SPDX-License-Identifier: GPL-3.0-or-later
module compliancereport

import os

pub const pull_request_base_url = 'https://github.com/zed-industries/zed/pull'

// Typed data boundaries for the sibling git and checks modules. The caller
// supplies their already computed review result, formatting, and PR identity.
pub struct CommitDetails {
pub:
 title string
 author string
 pr_number ?u64
}

pub enum ReviewKind {
 reviewed
 other_checked
 no_pull_request
 unreviewed
 unexpected_zippy_action
 other_error
}

pub struct ReviewResult {
pub:
 kind ReviewKind
 description string
 reviewers ?string
}

pub fn (result &ReviewResult) is_ok() bool {
 return result.kind in [.reviewed, .other_checked]
}

pub struct ReportEntry {
pub:
 commit CommitDetails
 reason ReviewResult
}

pub fn new_entry(commit CommitDetails, reason ReviewResult) ReportEntry {
 return ReportEntry{commit: commit, reason: reason}
}

pub fn (entry &ReportEntry) commit_cell() string {
 title := escape_markdown_link_text(&entry.commit.title)
 if number := entry.commit.pr_number {
  return '[${title}](${pull_request_base_url}/${number})'
 }
 return escape_markdown_table_text(&entry.commit.title)
}

pub fn (entry &ReportEntry) pull_request_cell() string {
 if number := entry.commit.pr_number { return '#${number}' }
 return '—'.to_owned()
}

pub fn (entry &ReportEntry) author_cell() string {
 return escape_markdown_table_text(&entry.commit.author)
}

pub fn (entry &ReportEntry) reason_cell() string {
 return escape_markdown_table_text(&entry.reason.description)
}

pub fn (entry &ReportEntry) is_unknown_error() bool {
 return entry.reason.kind == .other_error
}

pub enum IssueKind { error not_reviewed }

pub fn (entry &ReportEntry) issue_kind() IssueKind {
 return if entry.reason.kind == .other_error { .error } else { .not_reviewed }
}

pub fn (kind IssueKind) label() string {
 return if kind == .error { 'Error' } else { 'Not reviewed' }
}

pub fn (entry &ReportEntry) reviewers_cell() string {
 if reviewers := entry.reason.reviewers { return escape_markdown_table_text(&reviewers) }
 return '—'.to_owned()
}

pub struct ReportSummary implements Owned {
pub mut:
 pull_requests uint
 reviewed_prs uint
 other_checked uint
 not_reviewed uint
 errors uint
}

pub enum ReportReviewSummaryKind { missing_reviews missing_reviews_with_errors no_issues_found }

// The source enum does not implement Copy. Its scalar tag is exposed through
// an owning wrapper so passing the summary by value still consumes it.
pub struct ReportReviewSummary implements Owned {
pub:
 kind ReportReviewSummaryKind
}

pub fn summary_from_entries(entries &[]ReportEntry) ReportSummary {
 mut summary := ReportSummary{}
 mut numbers := map[u64]bool{}
 for entry in entries {
  if number := entry.commit.pr_number { numbers[number] = true }
  if entry.reason.is_ok() {
   if _ := entry.commit.pr_number { summary.reviewed_prs++ } else { summary.other_checked++ }
  }
  if entry.reason.kind in [.no_pull_request, .unreviewed, .unexpected_zippy_action] {
   summary.not_reviewed++
  }
  if entry.is_unknown_error() { summary.errors++ }
 }
 summary.pull_requests = uint(numbers.len)
 return summary
}

pub fn (summary &ReportSummary) review_summary() ReportReviewSummary {
 if summary.errors > 0 { return ReportReviewSummary{kind: .missing_reviews_with_errors} }
 return ReportReviewSummary{kind: if summary.not_reviewed == 0 { .no_issues_found } else { .missing_reviews }}
}

pub fn (summary &ReportSummary) has_errors() bool { return summary.errors > 0 }

pub fn (summary &ReportSummary) prs_with_errors() uint {
 return if summary.pull_requests > summary.reviewed_prs { summary.pull_requests - summary.reviewed_prs } else { 0 }
}

pub struct Report {
pub mut:
 entries []ReportEntry
}

pub fn new_report() Report { return Report{} }

pub fn report_from_entries(entries []ReportEntry) Report { return Report{entries: entries} }

pub fn (mut report Report) add(commit CommitDetails, result ReviewResult) {
 report.entries << new_entry(commit, result)
}

// The borrowed iterator is materialized as references tied to this report.
pub fn (report &'a Report) errors['a]() []&'a ReportEntry {
 mut entries := []&ReportEntry{}
 for i in 0 .. report.entries.len {
  if !report.entries[i].reason.is_ok() { entries << &report.entries[i] }
 }
 return entries
}

pub fn (report &Report) summary() ReportSummary { return summary_from_entries(&report.entries) }

pub fn (report Report) write_markdown(path &string) ! {
 parent := os.dir(*path)
 if parent != '' && parent != '.' {
  os.mkdir_all(parent) or { return error('Failed to create parent directory for markdown report at ${*path}: ${err}') }
 }
 text := report.markdown()
 mut file := os.create(*path) or { return error('Failed to create markdown report at ${*path}: ${err}') }
 defer { file.close() }
 file.write_string(text)!
 file.flush()
}

pub fn (report &Report) markdown() string {
 summary := report.summary()
 mut lines := ['# Compliance report', '', '## Overview', '',
  '- PRs: ${summary.pull_requests}', '- Reviewed: ${summary.reviewed_prs}',
  '- Not reviewed: ${summary.not_reviewed}', '- Differently validated commits: ${summary.other_checked}']
 if summary.has_errors() { lines << '- Errors: ${summary.errors}' }
 lines << ''
 lines << write_issue_table(&report.entries, &summary)
 lines << write_success_table(&report.entries)
 return lines.join('\n') + '\n'
}

pub fn write_issue_table(entries &[]ReportEntry, summary &ReportSummary) string {
 mut lines := [if summary.has_errors() { '## Errors and unreviewed commits' } else { '## Unreviewed commits' }, '']
 mut issue_count := 0
 for entry in entries { if !entry.reason.is_ok() { issue_count++ } }
 if issue_count == 0 {
  lines << if summary.has_errors() { 'No errors or unreviewed commits found.' } else { 'No unreviewed commits found.' }
  lines << ''
  return lines.join('\n')
 }
 lines << '| Commit | PR | Author | Outcome | Reason |'
 lines << '| --- | --- | --- | --- | --- |'
 // Stable partition by IssueKind reproduces Rust's stable sort_by_key.
 for kind in [IssueKind.error, .not_reviewed] {
  for entry in entries {
   if entry.reason.is_ok() || entry.issue_kind() != kind { continue }
   lines << '| ${entry.commit_cell()} | ${entry.pull_request_cell()} | ${entry.author_cell()} | ${kind.label()} | ${entry.reason_cell()} |'
  }
 }
 lines << ''
 return lines.join('\n')
}

pub fn write_success_table(entries &[]ReportEntry) string {
 mut lines := ['## Successful commits', '']
 mut success_count := 0
 for entry in entries { if entry.reason.is_ok() { success_count++ } }
 if success_count == 0 {
  lines << 'No successful commits found.'
  lines << ''
  return lines.join('\n')
 }
 lines << '| Commit | PR | Author | Reviewers | Reason |'
 lines << '| --- | --- | --- | --- | --- |'
 for entry in entries {
  if !entry.reason.is_ok() { continue }
  lines << '| ${entry.commit_cell()} | ${entry.pull_request_cell()} | ${entry.author_cell()} | ${entry.reviewers_cell()} | ${entry.reason_cell()} |'
 }
 lines << ''
 return lines.join('\n')
}

pub fn escape_markdown_link_text(input &string) string {
 return escape_markdown_table_text(input).replace('[', r'\[').replace(']', r'\]')
}

pub fn escape_markdown_table_text(input &string) string {
 return input.replace('\\', r'\\').replace('|', r'\|').replace('\r', '').replace('\n', '<br>')
}
