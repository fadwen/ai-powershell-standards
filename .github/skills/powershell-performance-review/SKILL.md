---
name: powershell-performance-review
description: Find and fix performance problems in PowerShell code by measuring it. Use when asked to optimize, speed up, profile, or analyze the performance of PowerShell code.
---

# Performance review of PowerShell code

The rules about collections and strings are in `.github/instructions/powershell-style.instructions.md`
(STY-22, STY-24, STY-40 to STY-45, and STY-50). Unless that file is already loaded, read them first.

## Steps

1. When the user did not say it, ask what is slow and how large the real input is. An improvement that
   matters at 100,000 items can be too small to notice at 100.
2. Measure before you change anything. Use `Measure-Command` around the code with realistic input.
   Repeat the run several times. When you cannot run the code, say so and present your suggestions as
   unmeasured.
3. Some code is too slow to run with the real input. Measure such code at three or more smaller
   sizes, each about two times the size before it. Report how the time grows with the size. Do not
   state a time for the real size, because you did not measure it.
4. Look for the causes that usually take the most time:
   - An array that the code extends with `+=` inside a loop.
   - A string that the code extends with `+=` about 100 times or more. Below that, `+=` on a string is
     fine (STY-22). Do not report it.
   - A command that the code calls once for each item, when the command accepts all items at once.
   - A remote call or a disk call inside a loop, when one call outside the loop is sufficient.
   - A `Where-Object` filter, when the source command can do the same filtering.
   - A lookup that scans a collection inside a loop, when a hashtable that is built once is
     sufficient. A hashtable does not find every key that `-eq` finds. It takes the number `1` and
     the text `'1'` as two keys, and an index with a `$null` key is an error. These two results were
     measured on PowerShell 7.7.1, PowerShell 7.6.11, and Windows PowerShell 5.1. For text keys, the
     result depends on the version and on how the table is made (STY-24). Thus check the keys and
     the table before you replace the scan.
   - `ForEach-Object` over a large collection that is already in memory.
   - Output that goes to `Out-Null` in a loop that runs many times.
5. Change one thing at a time, and start with the cause that takes the most time. To find that
   cause, measure each one apart, with `Measure-Command` around its part of the code. Measure again
   with the same input after each change. Keep a change only when it is faster and the output is
   the same. A change to a smaller cause can show no gain while a larger cause is there. Measure
   such a change again after you remove the larger cause, before you discard it.
6. Do not trade correctness or clarity for a small gain. Add parallelism (`ForEach-Object -Parallel`,
   thread jobs) only when the work is slow for each item and the items are independent.

## Report

For each change that you kept, give these things:

- The measurements before and after the change.
- The size of the input.
- The PowerShell version.

A performance figure MUST come from a run that you made. Do not estimate percentages. List what you
tried that did not help.
