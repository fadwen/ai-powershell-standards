# Evidence for the PowerShell module rules

This file has the measurements behind the notes in
`.github/instructions/powershell-modules.instructions.md`. It contains no rules. Read it to check or
dispute a statement, or before you measure one again. No agent loads it automatically.

Each heading names the rule. "The sample" is the code under the same rule in that file.

Unless a paragraph says otherwise, a measurement ran on Windows with PowerShell 7.6.11, PowerShell
7.7.1, and Windows PowerShell 5.1. Each of those ran with strict mode off and with
`Set-StrictMode -Version Latest`, and the two modes gave the same results. The error preference was
`Continue` where a paragraph does not name another one.

The packages of MOD-10, MOD-12, and MOD-13 were made on PowerShell 7 only: with PSResourceGet 1.2.1
on PowerShell 7.6.11, and with 1.3.1 on PowerShell 7.7.1. Packing was not measured on Windows
PowerShell 5.1.

## MOD-10

On 2026-11-19, four unlisted versions each downloaded from their direct URL.

A small module that is the root of its own git repository was packed with `Compress-PSResource`. The
package contained `.git`, the tests, and the build scripts. Both versions gave the same result, and
version 1.2.0 did so before.

An earlier measurement counted the files of one real module. The package of the repository root had
313 files and 975 KB, all 213 files of `.git` among them. The module itself has 46 files and 507 KB.

## MOD-11

The sample ran on a module under a folder whose name holds a space, and on one under a folder whose
name holds an apostrophe:

| Command and module | Exit code | Returned |
| --- | --- | --- |
| A script block with `-args`, for either folder | 0 | The exported names, as strings, which matched the manifest |
| A string with `-args`, for either folder | 1 | Nothing |
| A script block, for a root module that throws | 1 | Nothing |
| A script block, for a manifest that does not exist | 1 | Nothing |

## MOD-12

Nothing in this section was measured with strict mode off and on, except the line endings and the
tags in the package.

Two modules built to these standards were refused for their release notes:

| Module | Characters with LF | Characters with CRLF |
| --- | --- | --- |
| First | 11,190 | 11,319 |
| Second | 12,523 | 12,699 |

Both modules were released afterwards under the number of the refused upload, after the tag was moved
to the new merge commit.

In April 2023, the refusal of the Gallery named a limit of 10,000 characters.

The Gallery's feed was read on 2026-11-19. It had 776,860 package versions. None published after
January 2016 has release notes of more than 10,600 characters, and one has exactly 10,600. No
description is longer than 4,000 characters when a line break is counted as one character, and one
has exactly 4,000.

For a manifest saved with LF and for one saved with CRLF, the release notes in the `.nuspec` had
CRLF on Windows. The manifest in the package kept its own line endings. Both versions gave the same
result. On Linux, version 1.2.1 wrote LF, and on macOS version 1.2.0 did.

PSResourceGet wrote the manifest's `Tags` and `PSModule` into the package, and nothing for the
commands. That was so with versions 1.2.1 and 1.3.1 on Windows, 1.2.1 on Linux, and 1.2.0 on macOS.

The tags that the Gallery adds are `PSEdition_<edition>` for each compatible edition,
`PSIncludes_Function`, and `PSFunction_<name>` and `PSCommand_<name>` for every exported function. A
module that exports cmdlets or DSC resources gains further tags of the same kind. `Find-PSResource`
shows the whole list.

A module with 100 functions, for which that list has 6,709 characters, was accepted. On 2026-11-19
the Gallery served a list of 9,031 characters for a package whose own tags have 92. The list is thus
not limited to 4,000 characters. A limit on the manifest's own `Tags` was not found either. No
version published since 2025 has more than 2,500 characters of its own tags.

## MOD-13

`IconUri = ''` failed the pack with `IconUrl cannot be empty`, `ProjectUri = ''` with
`ProjectUrl cannot be empty`, and `LicenseUri = ''` with `LicenseUrl cannot be empty`. Both versions
gave the same result, and version 1.2.0 did so before.

The pages of two modules that set `IconUri` were read on 2026-11-19. Each showed the default icon of
the Gallery and did not refer to the address in the key.
