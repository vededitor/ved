# Returned Arc payload borrow on the pinned V compiler

On unmodified V `4309b14acf57bfd2acbff8e1329acf11a3ee33f0`, the minimal fixture `editorinput/ownership_fixtures/compiler_returned_borrow_gap.v.txt` is accepted by `-ownership -check`. It stores a reference returned by an owning wrapper around `sync.arc.Arc[string]`, moves that wrapper into a consuming function, and then reads the reference. Adding explicit `'a` receiver and return lifetimes does not cause this probe to be rejected.

The probe is compiled only. It is not executed, and successful compilation is not evidence that its returned reference is safe. The declaration has a real `Drop` implementation and an actual Arc allocation; the issue is not a token-only or non-owning test stand-in.

The delivered `Text` type avoids this API shape. `Text.clone()` still shares the actual Arc allocation, but `Text.copy_string()` returns independently allocated owned storage. The allocation is an intentional tradeoff: a returned string remains valid after the original owner is destroyed, and no caller can keep a borrowed Arc payload through this API.

The passing ownership fixtures separately require rejection of reuse after moving `Text`, `Editor` or `FormatTask`, and of moving a `Text` while a direct `&Text` borrow remains live. The positive fixture checks both shared Arc counts and an owned string snapshot used after its wrapper has gone out of scope. No compiler source, ownership flag, unsafe block or checker suppression is used to obtain these results.
