# Documentation workflow boundaries

The rank842 port retains all nineteen functions, the exact channel-selection
shell script and pinned action/workflow versions. Consuming job builders own
their steps, inputs, environment and secrets expressions. Existing
`workflowsteps` helpers supply checkout, runner hardening, Cargo caching,
dependency installation and Clang setup.

The missing runner/variable modules supply typed `Dependencies`: runner and
secret-expression strings, rather than actual credentials. Local workflow,
event, input and reusable-job records represent gh_workflow fields not present
in the existing shared Job type. A workflow serializer can attach to these
records; translation tests do not deploy documentation or call Cloudflare.

Behavior validation checks job/step ordering, expressions and permissions, and
executes the actual generated Bash script against all three channels, the main
branch fallback and both error branches. Imported controls check consuming job
ownership and independent clones.
