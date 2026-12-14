# Tool schema normalization, rank 993

The owned Value tree represents JSON objects, arrays, strings, numbers, booleans and null. Every recursive walk borrows its input and returns independent owned storage. Normalization first attempts reference expansion transactionally, removes root schema/title/description metadata, and adds empty properties to object inputs when absent.

Only #/$defs/<name> and #/definitions/<name> references are supported. Definition objects accept sibling keyword overrides, scalar definitions retain their scalar value, repeated references on the active traversal stack become empty schemas, and failed resolution leaves definitions and reference structure untouched. Arrays and nested object values are recursively processed. Removing metadata after a failed expansion follows the source's normalization order.

root_schema_for delegates the external schemars generator using draft07, no meta schema, and inline subschemas. JSON text decoding/encoding uses the V standard json2 implementation. No provider-specific validation keywords are removed. Focused tests cover recursion, sibling overrides, transactional failure, metadata, empty inputs and idempotence.
