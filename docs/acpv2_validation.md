# ACP v2 validation

The final module passed the pinned V 0.5.2 ownership checker with `-ownership -enable-globals -nocache -no-parallel -message-limit 1000 -check -shared acpv2`, exit 0 and no diagnostics. The source inventory and declaration map contain all 84 production functions; the exact comment ledger contains all 30 source comments. The source generator verified the pinned SHA256 and all nine source struct field inventories.

No tests were ported, written or run. Native shared-library and combined executable compilation are assigned to the root integration pass. File hashes and the frozen module manifest are in `acpv2_validation.json`.

## Final integration result

The native shared library, the combined ownership-enabled executable and its
production example all completed with exit code 0. Source hashes were unchanged
throughout the final build. See the [batch validation](ranks_20_22_24_validation.md)
and [machine-readable build record](ranks_20_22_24_build.json), including the
combined compiler scheduling patch. No tests were run.
