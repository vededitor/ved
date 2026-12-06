module compliancereport

fn entry(number ?u64, kind ReviewKind, title string) ReportEntry {
 return new_entry(CommitDetails{title:title, author:'Alice | Bob', pr_number:number}, ReviewResult{kind:kind, description:'Reason\nnext', reviewers:'A, B'})
}
fn test_summary_matches_upstream_categories() {
 report := report_from_entries([entry(u64(100), .reviewed, 'Reviewed'),entry(u64(200),.unreviewed,'Unreviewed'),entry(none,.no_pull_request,'No PR'),entry(u64(300),.other_error,'Error'),entry(none,.other_checked,'Bump version')])
 summary := report.summary()
 assert summary.pull_requests == 3
 assert summary.reviewed_prs == 1
 assert summary.not_reviewed == 2
 assert summary.other_checked == 1
 assert summary.errors == 1
 assert summary.prs_with_errors() == 2
 assert summary.review_summary().kind == .missing_reviews_with_errors
 assert report.errors().len == 3
}
fn test_duplicate_prs_and_saturating_subtraction() {
 report := report_from_entries([entry(u64(7), .reviewed, 'first'),entry(u64(7),.reviewed,'second')])
 summary:=report.summary()
 assert summary.pull_requests == 1
 assert summary.reviewed_prs == 2
 assert summary.prs_with_errors() == 0
 assert summary.review_summary().kind == .no_issues_found
}
fn test_markdown_escaping_and_stable_order() {
 report := report_from_entries([entry(u64(1),.unreviewed,'Missing [review]|'),entry(u64(2),.other_error,'Error one'),entry(u64(3),.other_error,'Error two'),entry(none,.reviewed,'Unlinked [title]')])
 text:=report.markdown()
 first:=text.index('Error one') or { -1 }
 second:=text.index('Error two') or { -1 }
 third:=text.index('Missing') or { -1 }
 assert first < second && second < third
 assert text.contains(r'[Missing \[review\]\|](https://github.com/zed-industries/zed/pull/1)')
 assert text.contains('Alice \\| Bob')
 assert text.contains('Reason<br>next')
 assert text.contains('| Unlinked [title] | — |')
}
fn test_empty_report_and_escape_order() {
 report:=new_report()
 assert report.markdown().contains('No unreviewed commits found.\n\n## Successful commits\n\nNo successful commits found.\n\n')
 text:='a\\|[b]\r\nc'
 assert escape_markdown_link_text(&text)==r'a\\\|\[b\]<br>c'
}
fn test_failed_write_error_preserves_path_text() {
 report:=new_report()
 path:=''
 report.write_markdown(&path) or {
  assert err.msg().starts_with('Failed to create markdown report at :')
  return
 }
 assert false
}

fn test_review_summary_owning_tag_preserves_all_categories() {
 missing := ReportSummary{not_reviewed: 1}
 assert missing.review_summary().kind == .missing_reviews
 errors := ReportSummary{errors: 1}
 assert errors.review_summary().kind == .missing_reviews_with_errors
 clean := ReportSummary{}
 assert clean.review_summary().kind == .no_issues_found
}
