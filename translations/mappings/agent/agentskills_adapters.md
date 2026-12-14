# Agent skills (rank 122)

This module translates the 39 production functions and 267 comment entries in
`crates/agent_skills/agent_skills.rs` at Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`. The inline Rust test module is
excluded, as specified by the ranking. The exact function and comment
inventory is in `agentskills_translation_map.json`.

## Implemented behavior

The module includes protocol conversions and unknown-warning filtering;
source precedence, labels and unambiguous scope matching; summaries and load
errors; candidate-based YAML frontmatter boundary scanning; strict name and
description validation versus warning-only description loading; Unicode
whitespace/scalar counting; name slugification; bounded filesystem discovery
and loading; deterministic result sorting; metadata size checks; on-demand
body reads; built-in skill loading and its original embedded asset; skill
directory helpers; nonrecursive directory watching and callback precedence;
write refusal and contextual errors; YAML file construction; path component
classification; and strict unpadded base64url sharing with size and UTF-8 checks.

The embedded `create-skill/SKILL.md` is copied byte-for-byte from the pinned
upstream resource. It is source data used by the port, not a development skill.

Path sorting and equality follow Rust `Path` component semantics. Repeated
separators and internal `.` components compare equally, while leading `.` and
`..` remain meaningful. This preserves duplicate-name precedence (a directory
`a` sorts before `a-`), watches created below a root with trailing separators,
and recognizes equivalent synthetic built-in paths. Platform-specific prefix
handling covers Windows disk, UNC, device and verbatim paths; drive letters are
case-normalized while ordinary names remain case-sensitive. Unix backslashes
remain filename bytes in both discovery and joins. Parent extraction and joins
also follow Rust's rules, including drive-relative and verbatim Windows joins.
These helpers are based on the primary
[Rust path implementation](https://doc.rust-lang.org/stable/src/std/path.rs.html)
and its Windows prefix parser, rather than V's differently normalizing
`os.join_path` and `os.dir`. Focused pure-parser cases exercise both target path
syntaxes on the build host; filesystem/watch fixtures exercise the host target.

## Ownership

Inputs used only for reading are references. Consuming protocol conversions
move strings and collections. `Skill`, summaries, errors and parser results
own their data; intentional independent copies use `clone()`. Project root
names use real `sync.arc.Arc[string]` owners. The source label and scope-prefix
accessors return lifetime-bound references to their source.

The Rust parser returns a body slice alongside owned metadata. The current V
compiler accepts some borrowed references escaping through returned aggregates,
including a minimal explicit-lifetime example with a real Drop owner. This port
therefore copies the body into a real Arc string when constructing a parser
result. `ParsedContent.body()` returns a checked borrow of that retained owner.
No pointer to the caller's transient input is stored. Returned content has the
same bytes and can safely outlive its input; the additional allocation is an
intentional implementation difference. A negative fixture verifies that the
body accessor cannot escape the parser-result owner, with a positive control
that keeps its owner alive.

Filesystem calls retain a real Arc resource. Native resource, watcher and
callback cleanup use actual Drop callbacks, including early watch termination.
Discovery and loading launch at most 16 workers at once, moving owned inputs
to each worker and transferring results through channels. Workers return void
to avoid a current upstream C-generation failure for arrays of threads whose
return type owns fields. Batches may wait for their slowest worker before the
next batch; the source's final sorting and I/O bound are preserved.

### Reading directory-load results

`SkillResult` retains the same success/error payload representation, with the
stored options private. Read it through `skill_clone()`, `failure_clone()`, or
`path()`. Each method borrows the result; a payload accessor returns an owned
clone without consuming the array element. Strings and collections have their
own storage, and a cloned project source retains the same real Arc allocation.
Returned clones remain valid after the results array is destroyed.

```v
for result in results {
    if skill := result.skill_clone() {
        println(skill.name)
    } else if failure := result.failure_clone() {
        println(failure.message)
    }
}
```

This boundary also avoids a confirmed upstream compiler defect in unmodified
V 0.5.2 `23a9611d80cba890032708cc9743e115eca3b13e`. When the fields were public,
the following ordinary-looking option projection compiled with `-ownership`
but generated duplicate cleanup of owned payload storage:

```v
for result in results {
    value := result.skill or { continue }
    println(value.name)
}
```

That direct projection is now rejected outside this module because `skill`
and `failure` are private. The supported equivalent is
`value := result.skill_clone() or { continue }`. A focused regression reads
both variants repeatedly, retains their clones past the array's scope, and
checks Arc identity and release counts. The ownership-mode AddressSanitizer
run verifies this access path. The compiler is not patched or downgraded.

## External adapters

`YamlCodec` stands in for `serde_yaml_ng`, an external Rust dependency. Its
decoder must deserialize the first document of a full YAML stream, including
quoted and multiline scalars, aliases and type validation. The local source
logic chooses each candidate closing delimiter and retries decoder failures.
Its encoder must serialize all three metadata fields. Unconnected callbacks
return explicit errors. Focused tests inject a deliberately limited fixture
decoder; this is not presented as a production YAML implementation.

`FsApi` exposes the missing filesystem's directory, metadata, read, write and
watch services. Metadata absence is distinct from a metadata error. Watch
streams return batches and retain their native resource until completion.
Hosts must support concurrent borrowed calls. `ChangeCallback` and
`SkillsUpdatedHook` hold native callback owners; GPUI global registration,
event-loop scheduling, and protocol wire serialization remain external.
Local validation, routing, sorting and lifecycle decisions remain implemented
in this module.

## Validation

Run the shared validation driver with:

```sh
bash scripts/update_v.sh
V_COMPILER="$PWD/build/toolchain/v/v" \
  python3 scripts/validate_top200_batch_114_163.py --module agentskills
python3 scripts/audit_top200_batch_114_163.py /path/to/pinned/zed --module agentskills
```

The driver compiles every production declaration with `-ownership -W -gc none
-no-parallel -cc gcc -no-skip-unused -shared`, runs focused behavior tests, and
checks both expected ownership diagnostics and positive controls. The batch
validation record states the actual compiler revision and executed results.
