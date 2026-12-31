---
name: powershell-new-function
description: Write a new PowerShell function with its comment-based help and Pester tests, following this repository's PowerShell standards. Use when asked to create, add, or scaffold a PowerShell function or command.
---

# Write a new PowerShell function

Unless they are already loaded, read these files before you write code:

- `.github/copilot-instructions.md`, or `AGENTS.md` when the repository has no such file. The file that
  you read has the core rules and the function template.
- `.github/instructions/powershell-functions.instructions.md`
- `.github/instructions/powershell-error-handling.instructions.md`
- `.github/instructions/powershell-help.instructions.md`.

## Steps

1. Find the target version. Read the `#requires -Version` lines and the nearest module manifest. When
   the project declares nothing and it is not clear which target applies, ask. When you cannot ask,
   target PowerShell 7.6 and say that you assumed it.
2. Choose the name. Use a verb that `Get-Verb` lists and a singular noun. Before you create a function,
   search the repository for one that has that name or purpose.
3. Decide where the file goes:
   - In a module, an exported function goes in `Public/<Name>.ps1`. Add its name to
     `FunctionsToExport` in the manifest.
   - In a module, an internal function goes in `Private/<Name>.ps1`.
   - Outside a module, put the file where the user asked.
4. Write the function in the shape of the function template. It has these parts:
   - The help, as the first thing in the body.
   - `[CmdletBinding()]` and `[OutputType()]`. A function that returns nothing has no
     `[OutputType()]`, as `Remove-StaleReport` under FUN-30 shows. Its `.OUTPUTS` says `None`.
   - Parameters that have a type and validation.
   - A `process` block for pipeline input.
   - `try` and `$PSCmdlet.ThrowTerminatingError()`, for a failure that ends the function.
   - `$PSCmdlet.WriteError()`, for a failure of one item.
   - Output that goes to the pipeline one object at a time, when each object is ready.
5. When the function changes state, add `SupportsShouldProcess`. Guard each change with
   `$PSCmdlet.ShouldProcess()`. When the function only reads, do not add them.
6. Write the tests as `.github/instructions/powershell-pester.instructions.md` says. Put them in
   `Tests/Unit/<Name>.Tests.ps1` (MOD-01), or beside the tests that the project already has. Cover
   these things:
   - Each parameter set.
   - The documented output.
   - Each validation failure.
   - Each error path.
   - Pipeline input: the piped call and the call by parameter (TST-44).
   - Both outcomes of a `Test-` function (TST-41).

   Some paths continue past a failed item. Test such a path under `-ErrorAction Continue` and under
   `-ErrorAction Stop` (TST-41). Never call the function under test with `SilentlyContinue` or
   `Ignore` (TST-19).
7. Run PSScriptAnalyzer on the new files. When `./PSScriptAnalyzerSettings.psd1` exists, pass it with
   `-Settings`. Run the tests. Fix what PSScriptAnalyzer and the tests report. For a finding in the
   test file, the section "Findings of PSScriptAnalyzer in a test file" of the
   `powershell-write-tests` skill says what to do.
8. Run each new test against the fault (TST-18). Do these steps for each test:
   1. In the function, remove the line that the test guards. For a test of a limit or of a default,
      change the value instead.
   2. Run the test. Check that it fails for the reason that its name gives.
   3. Restore the function.

   When a test still passes against the fault, correct the test.
9. When the function joins a module or a project that already has these, add the function to them:
   - The README, where it lists or shows the commands (RDM-03). For an example that you add, add a
     test that runs it as written (TST-45). Then run the tests again.
   - The help Markdown under `docs/`, for an exported function. Use the `powershell-module-help`
     skill. CI fails for an exported command that has no help Markdown (PLT-09).
   - `CHANGELOG.md`, under `## [Unreleased]` (PRQ-31).

## Report

Say these things:

- Which files you created or changed.
- Which PowerShell version you targeted, and why.
- What you ran, and what it reported. Name each finding of PSScriptAnalyzer that is false.
- What you could not verify.
- For each new test, which code change made it fail, or that it did not run against the fault.

When the purpose, the inputs, or the output of the function is not clear, ask. Do not guess.
