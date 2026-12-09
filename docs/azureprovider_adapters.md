# Azure DevOps provider (rank 865)

All production methods and comments from the selected Azure provider are
translated. Remote parsing preserves the source's accepted HTTPS, SCP-style SSH,
and Visual Studio forms, including DefaultCollection, repeated `.git` trimming,
and its deliberate lack of validation for the `v3`/`_git` marker segments.

Local typed Git request and URL records supply missing cross-module definitions.
URL resolution uses V `net.urllib`; query encoding follows the special-URL
query encoding used by Rust `url`, and branch names use UTF-8 percent encoding.
The anchored pull-request regex has a direct fixed-pattern parser that rejects
missing digits, non-ASCII digits, and u32 overflow, matching Rust's capture plus
integer conversion without a global lazy regex allocation.

Remote and message inputs are borrowed. `build_permalink` consumes its remote
and request; commit and pull-request helpers borrow their remote. Accessors
return independent owners. Positive and negative ownership fixtures exercise
those public API contracts. These adapters do not register a native Git hosting
provider with the full application.
