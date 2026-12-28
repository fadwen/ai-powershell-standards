---
name: powershell-write-tests
description: Write or extend Pester 6 tests for existing PowerShell code, following this repository's testing rules. Use when asked to add tests, raise coverage, or test a PowerShell function, script, or module.
---

# Write Pester tests for PowerShell code

Unless it is already loaded, read `.github/instructions/powershell-pester.instructions.md` first. It
has the rules, a complete test file, and a table of how the assertions behave.

## Steps

1. Read the code under test completely:
   - Its parameters, parameter sets, and validation attributes.
   - Its output type.
   - Each `catch`.
   - Each call that leaves the process: the network, files, other modules, and the clock.
2. Look at an existing test file in the repository. Keep its assertion style and its layout. In a new
   file, use the Pester 6 `Should-*` assertions (TST-10).
3. Before you write a test, list the behaviors to test:
   - Each parameter set.
   - The documented output.
   - Each validation failure.
   - Each error path.
   - Pipeline input: the piped call and the call by parameter (TST-44).
   - Both outcomes of a `Test-` function (TST-41).

   Some paths continue past a failed item. List such a path two times: under `-ErrorAction Continue`
   and under `-ErrorAction Stop` (TST-41).
4. Write the file so that it runs on its own. It has these parts:
   - A `#Requires` line with the version of Pester.
   - A top-level `BeforeAll` that loads the code.
   - A `BeforeDiscovery` that builds the data for `-ForEach` (TST-02).
5. Mock only what crosses a boundary. For code inside a module, pass `-ModuleName` to `Mock` and
   `Should-Invoke`. Reach private functions with `InModuleScope`.
6. Make sure that each test can fail:
   - Assert specific values.
   - Before you read a result by index, assert the count.
   - Assert an expected error with `Should-Throw`, or count the error records.
   - Never call the command under test with `-ErrorAction SilentlyContinue` or `Ignore` (TST-19). For a
     path on which the command reports an error and continues, pass `Continue` instead. Where the test
     asserts the throw, pass `Stop`.
7. Run the tests.
8. Last, run each new test against the fault (TST-18). A test that only passed did not yet show that
   it works. Do these steps for each test:
   1. In the code under test, remove the line that the test guards, or restore the old code.
   2. Run the test. Check that it fails for the reason that its name gives.
   3. In `finally`, undo the change of step 1.

   When you make the change in a separate worktree, you can omit step 3. When a test still passes
   against the fault, correct the test. Do not report that such a test covers the behavior.

## Report

Say these things:

- Which behaviors the tests cover, and which they do not cover.
- How many tests passed and how many failed.
- The coverage figure, when you measured it.
- For each new test, which code change made it fail, or that it did not run against the fault.

When a test exposes a defect in the code, report the defect. Do not weaken the test to make it pass.
Unless the user asked for a change of the code under test, do not change that code.
