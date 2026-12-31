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
7. Run the tests. Then run PSScriptAnalyzer on each test file that you wrote or changed. When
   `./PSScriptAnalyzerSettings.psd1` exists, pass it with `-Settings`. The section "Findings of
   PSScriptAnalyzer in a test file" below says what to do with a finding.
8. Last, run each new test against the fault (TST-18). A test that only passed did not yet show that
   it works. Do these steps for each test:
   1. In the code under test, remove the line that the test guards, or restore the old code. For a
      test of a limit or of a default, change the value instead.
   2. Run the test. Check that it fails for the reason that its name gives.
   3. In `finally`, undo the change of step 1.

   When you make the change in a separate worktree, you can omit step 3. When a test still passes
   against the fault, correct the test. Do not report that such a test covers the behavior.

## Findings of PSScriptAnalyzer in a test file

PSScriptAnalyzer reports `PSUseDeclaredVarsMoreThanAssignments` for a variable that one block assigns
and only another block reads. An example is a variable from `BeforeAll` or `BeforeDiscovery` that an
`It` block or a `-ForEach` reads. PSScriptAnalyzer reports a variable that no block reads with the same
message.

Read each such finding:

- When no block reads the variable, remove the variable.
- When another block reads it, the finding is false. Do not move or rename the variable for the
  finding. Name the finding in the report.

Some projects have a gate that fails for the finding in a test file. There, suppress the rule for the
file, after you read each finding. Put a `SuppressMessageAttribute` with a `Justification` (DOC-23) on
a `param()` block, above the first block of the file. The attribute also hides a variable that no block
reads.

This was measured with PSScriptAnalyzer 1.25.0 on PowerShell 7.6.11 and PowerShell 7.7.1. Pester 6.3.0
ran a file that has the attribute, on those versions and on Windows PowerShell 5.1.

Correct each other finding, as in any file.

## Report

Say these things:

- Which behaviors the tests cover, and which they do not cover.
- How many tests passed and how many failed.
- What PSScriptAnalyzer reported for the test files, and which findings are false.
- The coverage figure, when you measured it.
- For each new test, which code change made it fail, or that it did not run against the fault.

When a test exposes a defect in the code, report the defect. Do not weaken the test to make it pass.
Unless the user asked for a change of the code under test, do not change that code.
