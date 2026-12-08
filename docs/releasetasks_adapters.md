# Release workflow adapters

`releasetasks` translates the release workflow graph and every shell template as
owned data. It does not execute shell commands, publish releases, or send Slack
messages. `ExternalJobs` supplies the `run_tests`, bundling, runner and action
factory outputs from other modules; absent factories remain explicit
`Job.external_task` placeholders. The caller also supplies the authoritative
asset list and concurrency expression. Action wrappers retain their inputs in
typed `Step` values for the eventual workflow serializer.

Release gates, compliance dispositions, draft visibility permissions, preview
version checks, notification outcome precedence, artifact preparation, token
permissions and output names are preserved. `ReleaseBundleJobs.jobs` borrows
jobs; `into_jobs`, message generation and builder inputs consume owned values.
No blanket unsafe ownership exemptions are used.
