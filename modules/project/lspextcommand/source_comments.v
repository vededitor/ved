module lspextcommand

// Original pinned production comments.

// Rust line 522
// // https://rust-analyzer.github.io/book/contributing/lsp-extensions.html#runnables

// Rust line 523
// // Taken from https://github.com/rust-lang/rust-analyzer/blob/3aaa35b49ef27e15144952aa4f7ba3eecd36fbb4/crates/rust-analyzer/src/lsp/ext.rs#L425-L489

// Rust line 524
// //

// Rust line 525
// // Note that in rust-analyzer, `Runnable` is defined as:

// Rust line 526
// //

// Rust line 527
// // ```

// Rust line 528
// // #[derive(Deserialize, Serialize, Debug, Clone)]

// Rust line 529
// // #[serde(rename_all = "camelCase")]

// Rust line 530
// // pub struct Runnable {

// Rust line 531
// //     pub label: String,

// Rust line 532
// //     #[serde(skip_serializing_if = "Option::is_none")]

// Rust line 533
// //     pub location: Option<lsp_types::LocationLink>,

// Rust line 534
// //     pub kind: RunnableKind,

// Rust line 535
// //     pub args: RunnableArgs,

// Rust line 536
// // }

// Rust line 537
// //

// Rust line 538
// // #[derive(Deserialize, Serialize, Debug, Clone)]

// Rust line 539
// // #[serde(rename_all = "camelCase")]

// Rust line 540
// // #[serde(untagged)]

// Rust line 541
// // pub enum RunnableArgs {

// Rust line 542
// //     Cargo(CargoRunnableArgs),

// Rust line 543
// //     Shell(ShellRunnableArgs),

// Rust line 544
// // }

// Rust line 545
// // ```

// Rust line 546
// //

// Rust line 547
// // i.e., RunnableArgs uses serde(untagged) and is not associated with

// Rust line 548
// // RunnableKind. But rust-analyzer always syncs RunnableKind with RunnableArgs:

// Rust line 549
// //

// Rust line 550
// // * https://github.com/rust-lang/rust-analyzer/blob/3aaa35b49ef27e15144952aa4f7ba3eecd36fbb4/crates/rust-analyzer/src/lsp/to_proto.rs#L1608-L1633

// Rust line 551
// // * https://github.com/rust-lang/rust-analyzer/blob/3aaa35b49ef27e15144952aa4f7ba3eecd36fbb4/crates/rust-analyzer/src/lsp/to_proto.rs#L1648-L1653

// Rust line 552
// // * https://github.com/rust-lang/rust-analyzer/blob/3aaa35b49ef27e15144952aa4f7ba3eecd36fbb4/crates/rust-analyzer/src/handlers/request.rs#L1052-L1066

// Rust line 553
// //

// Rust line 554
// // And it really doesn't make any sense for it to be any other way. On top of

// Rust line 555
// // that, the Shell and Cargo variants are similar enough that serde(untagged)

// Rust line 556
// // deserialization has been observed to confuse one for the other. So we rely on

// Rust line 557
// // RunnableKind to determine which variant to deserialize.

// Rust line 584
// /// The `kind` field in the JSON determines which variant is deserialized; see

// Rust line 585
// /// comment on `Runnables` above for more discussion.

// Rust line 600
// /// Command to be executed instead of cargo

// Rust line 605
// // command, --package and --lib stuff

// Rust line 608
// // stuff after --

// Rust line 667
// // rust-analyzer's doctest data may contain things like `X<T>::new`

// Rust line 668
// // which cause shell issues when run as `$SHELL -i -c "cargo test ..."`.

// Rust line 669
// // Escape extra cargo args unconditionally as those are unlikely to contain `~`.
