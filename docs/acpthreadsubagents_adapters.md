# ACP subagent association boundaries

The rank844 port retains all five functions. `Patch[T]` distinguishes an omitted
field, explicit null, and a supplied value. Association updates borrow their
input and copy retained data; v1 conversion consumes the input update. Activity
state is not stored in the association, matching the source.

The missing ACP generated schemas have typed local records. State updates carry
their JSON representation through strict object validation without reserializing
numeric tokens or discarding unknown states, stop reasons or extension fields.
That boundary expects the upstream v1 schema to supply a valid StateUpdate;
the port is not a replacement implementation of the entire ACP schema crate.
Association metadata is intentionally omitted during v1-to-v2 conversion.

Working directories inherit independently and retain their first representation
and order. Existing `utilpaths` native component equality supplies PathBuf-style
deduplication and absolute-path validation, without resolving parents or links.
The gate covers patch/null semantics, inheritance, native path spelling,
relative-path rejection, unknown JSON extensions and imported ownership checks.
