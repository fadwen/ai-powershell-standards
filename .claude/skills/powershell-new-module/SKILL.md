---
name: powershell-new-module
description: Create a new PowerShell module with a manifest, a root module, Public and Private folders, a first function, and Pester tests, following this repository's PowerShell standards. Use when asked to create, scaffold, or start a PowerShell module.
---

# Create a new PowerShell module

Unless they are already loaded, read these files before you write a file:

- `.github/copilot-instructions.md`, or `AGENTS.md` when the repository has no such file. The file that
  you read has the core rules and the function template.
- `.github/instructions/powershell-modules.instructions.md`
- `.github/instructions/powershell-version.instructions.md`.

## Steps

1. Ask the user for these facts, or confirm them with the user:
   - The name of the module.
   - What the module is for.
   - Whether it must run on Windows PowerShell 5.1. When it does not have to, target PowerShell 7.6.
   - Whether the module is the root of the repository or a folder in it. A repository that exists for
     one module uses its root, as the layout of the module rules does.
2. Create the layout from the module rules: `ModuleName.psd1`, `ModuleName.psm1`, `Public/`,
   `Private/`, and `Tests/`. Put the unit tests in `Tests/Unit/`. Add these folders in these
   cases:
   - `Tests/Integration/` and `Tests/Performance/`, when the module has such tests.
   - `Classes/`, only when the module defines a class.

   Add another folder only when the module has something to put in it (MOD-01).
3. Write the manifest with literal values only:
   - Generate the GUID once with `New-Guid`. Paste the result.
   - Set `PowerShellVersion` and `CompatiblePSEditions` for the target.
   - List the exported functions by name.
   - For `Author`, `CompanyName`, and the copyright holder, use each value that the user gives. Take
     each other value from `.github/powershell-attribution.md`, when the project has that file
     (DOC-18). When its `Copyright holder` line is empty, name the author as the holder (MOD-03).
   - Take the project links from the user or the repository.
   - Omit what you do not know.
4. Write the root module exactly as the module rules show it. It has these parts, in this order:
   - A `#Requires -Version` line that matches the `PowerShellVersion` of the manifest (MOD-08).
   - Strict mode.
   - A loop that dot-sources `Classes`, `Private`, and `Public`, in that order. When a file fails to
     load, the loop fails the import.
5. Add the first function with the `powershell-new-function` skill, or follow its steps.
6. Import the module in a new session with `Import-Module ./ModuleName.psd1 -Force`. Check that
   `Get-Command -Module ModuleName` lists exactly the exported functions. Run the tests. Then run each
   new test against the fault (TST-18), as step 8 of the `powershell-new-function` skill says.
7. Add a `README.md` that follows `.github/instructions/powershell-readme.instructions.md`.

## Report

List these things:

- The files that you created.
- The target version.
- The results of the import check and of the tests.
- For each new test, which code change made it fail, or that it did not run against the fault.

Unless the user asked for them, do not add dependencies or CI workflows. Mention them as possible next
steps instead.

Git does not keep an empty folder. Thus a clone has no `Private/` until that folder has a file. Say
that a coverage path must not name `Private/` before then. If it does, the run passes on the
computer that has the empty folder. In a clone, Pester writes an error and reports 0 percent for the
whole run (TST-40). In a CI step, whose session has the error preference `Stop`, the run returns no
result instead, and the gate fails with `Pester ran no tests.`.

Every module generates its command help with PlatyPS (PLT-10). Do that with the
`powershell-module-help` skill, or say that it is not done yet.
