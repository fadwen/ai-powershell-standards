---
name: powershell-write-tests
description: Write or extend Pester 6 tests for existing PowerShell code, following this repository's testing rules. Use when asked to add tests, raise coverage, or test a PowerShell function, script, or module.
---

# Write Pester tests for PowerShell code

Read `.github/instructions/powershell-pester.instructions.md` first, unless it is already loaded. It
holds the rules, a complete test file, and a table of assertion behaviour.

## Steps

1. Read the code under test completely: its parameters and parameter sets, validation attributes,
   output type, every `catch`, and every call that leaves the process (network, files, other modules,
   the clock).
2. Look at an existing test file in the repository. Keep its assertion style and layout. In a new
   file use the Pester 6 `Should-*` assertions.
3. List the behaviours to test before writing any: each parameter set, the documented output, each
   validation failure, each error path, pipeline input, and for a `Test-` function both outcomes.
   List a path that goes on past a failed item twice: under `-ErrorAction Continue` and under
   `-ErrorAction Stop` (TST-41).
4. Write the file so that it runs on its own: a versioned `#Requires` for Pester, the code loaded in a
   top-level `BeforeAll`, and test data built in `BeforeDiscovery`.
5. Mock only what crosses a boundary. For code inside a module, pass `-ModuleName` to `Mock` and
   `Should-Invoke`, and reach private functions with `InModuleScope`.
6. Make every test able to fail: assert specific values, assert the count before reading by index, and
   assert expected errors with `Should-Throw` or by counting error records. Never call the command
   under test with `-ErrorAction SilentlyContinue` or `Ignore`: pass `Continue`, or `Stop` where
   the test asserts the throw (TST-19).
7. Run the tests.
8. Last, run each new test against the fault (TST-18). A test that has only passed has not been shown
   to work: take the line it guards out of the code under test, or put the old code back, and see
   the test fail for the reason its name gives. Restore the code in `finally`, or make the change in
   a separate worktree. Fix a test that still passes; do not report it as covering the behaviour.

## Report

Say which behaviours are covered and which are not, the pass and fail counts, and the coverage figure
if you measured it. For each new test, say which change to the code made it fail, or that it was not
run against the fault. If a test exposes a defect in the code, report the defect; do not weaken the test
to make it pass, and do not change the code under test unless the user asked for that.
