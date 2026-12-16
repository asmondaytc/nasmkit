---
tags: [instruction, group/string]
aliases: [CMPSB, CMPSW, CMPSQ]
---
# CMPS

Compare the element at `[rsi]` with the element at `[rdi]` (flags as for `cmp [rsi], [rdi]`), then step both pointers. With `repe` it finds the first difference between two buffers: the x86 `memcmp`.

**Forms:** `cmpsb` (`A6`) · `cmpsw` (`66 A7`) · `cmpsd` (`A7`) · `cmpsq` (`48 A7`) · **Extension:** base

## Operation
```text
temp = mem[rsi] - mem[rdi]        ; flags set like CMP; result discarded
rsi += size; rdi += size          ; or -= with DF = 1
```
Note the order: the **source** (`rsi`) is the left operand. `jb` after `cmpsb` means `[rsi] < [rdi]` (unsigned).

## Flags
| CF | OF | SF | ZF | AF | PF |
|---|---|---|---|---|---|
| as `cmp [rsi], [rdi]` | ✓ | ✓ | ✓ | ✓ | ✓ |

## Examples
```nasm
    lea rsi, [a1]           ; "abcdef"
    lea rdi, [a2]           ; "abcxef"
    mov ecx, 6
    repe cmpsb              ; compare while equal and rcx != 0
    je  .same               ; ZF = 1 -> no difference found
    ; rsi and rdi point ONE PAST the differing bytes
    lea rbx, [rsi-1]
    sub rbx, a1             ; rbx = 3
```
Checked on this machine: ZF = 0, `rcx` = 2 left, index 3. With `a1` = `"d"` and `a2` = `"x"`, `cmpsb` / `setb` gives 1 (`'d'` < `'x'`). A complete program is in [[REP]].

## Notes
- **Termination**: `repe cmps` stops when `rcx` reaches 0 or a pair differs. Test ZF afterwards, not `rcx`: if the *last* pair differs, `rcx` is 0 *and* ZF = 0. See [[REP#Termination]].
- **`rcx` = 0** at the start: nothing is compared and the flags are not changed (checked: CF set before stays set). Make sure you do not test stale flags; compare with a zero length is "equal" only if you arrange ZF = 1 first.
- **The `cmpsd` name clash.** Without operands `cmpsd` is this string compare (dword). With operands (`cmpsd xmm0, xmm1, 0`) it is the SSE2 scalar-double compare (`cmpeqsd`). See [[Floating-Point Comparisons]].
- `repe cmpsb` is not fast-string optimised; it works more or less element by element. For long buffers, SSE compares with [[PCMPEQB]] and [[PMOVMSKB]] are much faster.

## See also
- [[REP]], [[SCAS]], [[MOVS]], [[CLD]]
- [[CMP]], [[Condition Codes]]
