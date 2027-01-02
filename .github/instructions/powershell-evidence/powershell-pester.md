# Evidence for the PowerShell Pester rules

This file has the measurements behind the notes in
`.github/instructions/powershell-pester.instructions.md`. It contains no rules. Read it to check or
dispute a statement, or before you measure one again. No agent loads it automatically.

Each heading names the rule. "The sample" is the code under the same rule in that file.

Unless a paragraph says otherwise, a measurement ran on Windows with PowerShell 7.6.11, PowerShell
7.7.1, and Windows PowerShell 5.1, each with Pester 6.3.0. Each of those ran with strict mode off
and with `Set-StrictMode -Version Latest`, and the two modes gave the same results. The error
preference was `Continue` where a paragraph does not name another one.

## TST-05

One suite of 111 files spent 21 seconds of an 80-second run on `Import-Module -Force` in every
`BeforeAll` and `Remove-Module` in every `AfterAll`. On one module, `Import-Module -Force` cost
about 190 ms warm and 800 ms cold, and importing a module that is already loaded cost about 9 ms.

The cost was measured again with a module of 60 generated functions. A repeated
`Import-Module -Force` took between 396 and 430 ms, and an import of the loaded module took about
1 ms. Strict mode in the calling script made no clear difference to either.

Three guards were compared with four tests of one module, in a folder whose name has a space. The
first guard tests the name of the module, and the second looks for the source among the loaded
copies. The third is that of the sample. The tests called the exported command, called a private
function inside `InModuleScope`, mocked a command with `-ModuleName`, and ran code inside the
module.

| Loaded before the run | By name | Source among the copies | The guard of the sample |
| --- | --- | --- | --- |
| Nothing | 4 passed | 4 passed | 4 passed |
| The installed copy | 2 passed | 4 passed | 4 passed |
| The source | 4 passed | 4 passed | 4 passed |
| The source, then the installed copy | 0 passed | 0 passed | 4 passed |
| The installed copy, then the source | 1 passed | 1 passed | 4 passed |

With two copies loaded, the exported command was that of the copy that was imported last. The guard
of the sample left one copy loaded in every row. For a copy that was already the only one, it cost
less than 0.1 ms.

## TST-11

Two texts of two lines were compared, where one has a soft hyphen (U+00AD) inside a word. A second
pair was a composed and a decomposed `e` with an acute accent, U+00E9 and U+0065 U+0301. Each
assertion in this table passed for both pairs on the three versions:

| Assertion | Result for both pairs |
| --- | --- |
| `Should-Be` | Passed |
| `Should-BeString`, with and without `-CaseSensitive` and `-NormalizeLineEnding` | Passed |
| `Should-BeEquivalent` | Passed |
| `Should-BeCollection` on the lines of the two texts | Passed |
| `Should -BeExactly` | Passed |

`Should-BeLikeString`, with and without `-CaseSensitive`, passed for both pairs on PowerShell 7.6.11
and 7.7.1, and failed for both on Windows PowerShell 5.1. `Should-NotBe` and `Should-NotBeString`,
the second with and without `-CaseSensitive`, failed for both pairs on the three versions: each took
the two texts as the same.

`Should-MatchString ('^' + [regex]::Escape($expected) + '$')`, with and without `-CaseSensitive`,
failed for both pairs and passed for two equal texts, on the three versions.

`[string]::Equals($actual, $expected, [System.StringComparison]::Ordinal) | Should-BeTrue` failed
for both pairs and passed for two equal texts, on the three versions.

## TST-14

Pester 6.2.0 ran on Windows PowerShell 5.1. There `1, 2, 3 | Should-BeCollection @(3, 2, 1)` passed,
because that version does not check order. The same assertion with `-IgnoreOrder` failed, because
that version does not have the parameter. On Pester 6.3.0 the first failed and the second passed.

## TST-15

`[int]::Parse('x')` raises a `FormatException`, which PowerShell wraps in a
`MethodInvocationException`. With Pester 6.3.0, `Should-Throw -ExceptionType` passed for one of the
two types. A function had the same result in the test file and in a module:

| What stands between the method call and `Should-Throw` | Type that passed |
| --- | --- |
| Nothing: the call is in the script block | `FormatException` |
| A function without attributes, also with a bare `throw` in its `catch` | `FormatException` |
| A function without attributes, with `throw $_` in its `catch` | `MethodInvocationException` |
| A function with `[Parameter()]` on a parameter and without `[CmdletBinding()]` | `MethodInvocationException` |
| An advanced function | `MethodInvocationException` |
| An advanced function with `throw $_` or `$PSCmdlet.ThrowTerminatingError($_)` in its `catch` | `MethodInvocationException` |
| An advanced function with a bare `throw` in its `catch` | `FormatException` |
| The same function, called by another advanced function | `FormatException` |
| A function without attributes, called by an advanced function | `MethodInvocationException` |
| The same with a bare `throw` in the `catch` of the inner function | `FormatException` |
| An advanced function, called by a function without attributes | `MethodInvocationException` |
| An advanced function, called inside the `try` of another one that has a bare `throw` | `MethodInvocationException` |

With Pester 6.2.0, `MethodInvocationException` passed in each of these cases. The error record that
`Should-Throw` returned had the wrapper in each case, with both versions of Pester.

Each row of the table of assertions in the rule file gave the result that the table states.

## TST-18

The sample ran with the files under a folder whose name has an apostrophe and a space. The source
file was saved as UTF-8 with a byte order mark. The child was the same version of PowerShell as the
caller.

The guarded function has the line `Set-StrictMode -Off` and reads a variable that has no value. With
that line removed, the test passed when neither its file nor the caller set strict mode. With
`Set-StrictMode -Version Latest` in the `BeforeAll` of the test file, it failed with
`The variable '$bonus' cannot be retrieved because it has not been set`.

The strict mode of the script that calls `Invoke-Pester` reaches the tests of a sequential run, and
not those of a parallel run. The table is under "What a Test Takes From Its Caller" in
`.github/instructions/pester-supporting-docs/test-execution.md`.

In both runs the changed copy kept the byte order mark, and the file was restored byte for byte. The
call ended with exit code 0 in both, also after the failed test. Inside the child, `$LASTEXITCODE`
was the number of failed tests.

With the path written into the text of the command, the apostrophe ended the child with exit code 1,
and no test ran.

## TST-19

Both tests of the sample passed for the function as described. For a copy that reports the error
before it calls `Remove-PartialAccount`, the first test still passed. So did a third test that made
the call with `-ErrorAction SilentlyContinue` and asserted the removal. Only the test under `Stop`
failed.

`Tools/Test-StandardsCompliance.ps1` reads a silent call in these forms: `-ErrorAction`, a prefix of
it from `-ErrorA` on, `-ea`, and a hashtable that the test splats. It reads the value in quotes, as
a member of the enumeration, or as a number.

It does not read a call through a wrapper function or a test file with another name than its
command. It also does not read a preference taken from a variable or from `-ForEach` data, or
`$ErrorActionPreference` set in the test.

## TST-22

The function under test called `Remove-PartialAccount` for `beta` and for one other name.
`Should-Invoke -Times 1 -Exactly -ParameterFilter { $Name -eq 'beta' }` passed. With
`-ExclusiveFilter` in its place the assertion failed, and its message said that one call did not
match.

## TST-40

With `'./Public/*.ps1'` alone as the coverage path, Pester 6.3.0 analyzed 1 command in 1 file. With
`'./Classes/*.ps1'` added and no `Classes` folder, it wrote the error
`Could not resolve coverage path`, analyzed 0 commands in 0 files, and reported 0 percent. The
result was `Passed` in both runs. The error preference of these runs was `Continue`.

The outcome follows the error preference of the session, not the one that the script sets. A gate
script set `$ErrorActionPreference = 'Stop'` on its first line, and one of its coverage paths named
a missing folder. This was measured with Pester 6.3.0 on PowerShell 7.7.1, PowerShell 7.6.11, and
Windows PowerShell 5.1:

| How the script starts | Preference of the session | Outcome |
| --- | --- | --- |
| `pwsh -File gate.ps1` | `Stop`, because the script runs in the global scope | No result object, and nothing thrown |
| `pwsh -Command "& ./gate.ps1"` | `Continue` | `Passed`, 0 percent |
| The same, after the session set `Stop` | `Stop` | No result object, and nothing thrown |

Without a result, a gate script fails with `Pester ran no tests.`, and the error above that message
has the cause. A GitHub Actions step with `shell: pwsh` sets `Stop` for the session. A script that
sets `Stop` (CIC-05) gets the first outcome only when it is started with `-File`.

For a folder without test files, Pester wrote an error and returned nothing.

## TST-46

In one suite, a shuffled run found three tests that passed only because an earlier test had created
their folder. That was not measured again.
