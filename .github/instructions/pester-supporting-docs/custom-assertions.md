# Custom Assertion Guide

This guide shows how to add an assertion to the `Should-*` family with `New-ShouldAssertion`. Pester
6.1 added that command, and it does not exist in 6.0. Every statement about behavior was measured on
Pester 6.3.0. The [assertion guide](./assertion-guide.md) describes the built-in assertions.

The older mechanism, `Add-ShouldOperator`, extends only the classic `Should -Be` syntax and permits
at most 32 operators. For new work, use `New-ShouldAssertion`.

## When To Write One

Write a custom assertion when both of these conditions are true:

- The same check occurs in several test files.
- The message of a built-in assertion cannot explain what went wrong.

When the custom assertion gives no better message than `Should-BeTrue` with `-Because`, do not write
it.

| Situation | Do this |
| --- | --- |
| One test needs a special check | Plain PowerShell and `Should-Be` |
| The shape of an object | `Should-BeEquivalent -ExcludePathsNotOnExpected` |
| A condition on every item | `Should-All { ... }` |
| A project rule checked in many files, where the message must name the item that breaks it | Custom assertion |

A custom assertion gets what the built-in ones have:

- Input from the pipeline or from `-Actual`.
- The value formatting of Pester.
- The hint about piped collections.
- Soft assertions.
- Use inside the `-ParameterFilter` of a mock.

## The Shape

The functions in this guide omit comment-based help to stay short. A real one has it (DOC-01). After
the first function, they also omit the suppression that "No Process Block" below describes.

```powershell
function Assert-BeValidSemVer {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute(
        'PSUseProcessBlockForPipelineCommand', '',
        Justification = 'New-ShouldAssertion reads the whole pipeline from $Input, which has it only
        in the end block. A process block would run the body for each piped item.')]
    [CmdletBinding()]
    param(
        [Parameter(Position = 0, ValueFromPipeline)]
        [object]$Actual,

        [string]$Because
    )

    $assert = New-ShouldAssertion -Caller $PSCmdlet -Actual $Actual -Buffer $Input
    $value = $assert.Actual()

    $version = $null
    $isVersion = [version]::TryParse($value, [ref]$version)
    if (-not $isVersion -or $version.Build -lt 0 -or $version.Revision -ge 0) {
        $assert.Fail(
            'Expected a Major.Minor.Patch version,<because> but got <actual>.',
            @{ Because = $Because })
    }
}


Set-Alias -Name Should-BeValidSemVer -Value Assert-BeValidSemVer
```

```powershell
'1.2.3' | Should-BeValidSemVer
$manifest.ModuleVersion | Should-BeValidSemVer -Because 'the module is published to a gallery'
```

```text
Expected a Major.Minor.Patch version, because the module is published to a gallery, but got '1.0'.
```

Three instructions cover most of the function:

1. Call `New-ShouldAssertion` once, at the top. Pass three values each time: the `$PSCmdlet` of the
   function, the value of its `-Actual`, and `$Input`. For a piped call, `-Actual` is `$null`. For a
   call with `-Actual`, `$Input` is empty. The helper determines which one the caller used.
2. Read the value from `$assert.Actual()`, not from `$Actual`. The method handles the input as the
   built-in assertions do. Keep the value in a variable with another name, such as `$value`. A
   variable MUST NOT have the name of a parameter (STY-16).
3. For a pass, do nothing. The function ends and does not call `Fail()`.

A custom assertion is the one place where a function reads the automatic variable `$Input`. The
function never assigns it (STY-13).

### No Process Block

Do not add a `process` block, although the parameter takes pipeline input. The body must run once,
in the `end` block. The body of a function runs there when it names no blocks. Only there does
`$Input` contain the whole pipeline.

This is an exception to FUN-21, which requires a `process` block for such a parameter. It applies
only to a function that calls `New-ShouldAssertion`. PSScriptAnalyzer reports the function with
`PSUseProcessBlockForPipelineCommand`. Suppress that finding on the function, with a justification
(DOC-23), as the first sample does.

A `process` block causes no error, but it changes what the assertion does. The body runs once for
each piped item. The hint then describes a collection that the assertion never saw.

```powershell
'ok', 'bad' | Should-BeOk
```

```text
Body in the end block:      runs once.   Expected ok but got @('ok', 'bad').
Body in a process block:    runs twice.  Expected ok but got 'bad'.
```

For a check on each item, use `Should-All`.

### Parameter Positions

Use the positions of the built-in assertions, so that a call of a custom assertion reads the same
way. `-Actual` always accepts pipeline input. Its position depends on whether the assertion has an
expected value:

| Shape | `-Expected` | `-Actual` | Built-in examples |
| --- | --- | --- | --- |
| Nothing to compare with | none | `Position = 0` | `Should-BeNull`, `Should-BeTrue`, `Should-BeHashtable` |
| An expected value | `Position = 0`, mandatory | `Position = 1` | `Should-Be`, `Should-BeString`, `Should-HaveType` |

To see the positions of an assertion, run `Get-Command -Syntax` with its name, as in
`Get-Command -Syntax Should-BeHashtable`.

## Collecting The Input: -As

`-As` selects how the helper collects piped input, and which hint it adds to a failure.

| `-As` | A single piped item | Hint added when | Use for |
| --- | --- | --- | --- |
| `Scalar` (default) | Unrolled | A collection was piped and inspected as one value | A value assertion, like `Should-Be` |
| `ExactType` | Unrolled | A typed collection was piped and lost its type | A type assertion, like `Should-HaveType` |
| `Collection` | Kept as a one-item array | A single value, `$null`, or a dictionary was given | A whole-collection assertion, like `Should-BeCollection` |
| `CollectionItems` | Kept as a one-item array | A dictionary was given | An item-by-item assertion, like `Should-All` |
| `None` | Unrolled | Never | A structural comparison, like `Should-BeEquivalent` |

Several piped items reach the assertion as an `[Object[]]` in every mode.

```powershell
function Assert-HaveTag {
    [CmdletBinding()]
    param(
        [Parameter(Position = 1, ValueFromPipeline)]
        [object]$Actual,

        [Parameter(Position = 0, Mandatory)]
        [string]$Expected,

        [string]$Because
    )

    $assert = New-ShouldAssertion -Caller $PSCmdlet -Actual $Actual -Buffer $Input -As Collection
    $blocks = $assert.Actual()

    $untagged = @($blocks | Where-Object { $_.Tag -notcontains $Expected })
    if ($untagged.Count -gt 0) {
        $assert.Fail(
            'Expected every block to be tagged <expected>,<because> but <Untagged> were not.',
            @{ Expected = $Expected; Because = $Because; Untagged = $untagged.Name })
    }
}


Set-Alias -Name Should-HaveTag -Value Assert-HaveTag
```

```powershell
$blocks | Should-HaveTag 'Unit' -Because 'the tagging audit depends on it'
```

```text
Expected every block to be tagged 'Unit', because the tagging audit depends on it, but
@('Connectivity', 'Retry') were not.
```

The message names the items that break the rule. That is the reason to write this assertion in place
of `$blocks | Should-All { $_.Tag -contains 'Unit' }`.

## The Failure Message

Call `Fail(message)` or `Fail(message, data)`. The message is a template and `data` is a hashtable.

Four keys of `data` have a fixed meaning:

| Key | Effect |
| --- | --- |
| `Expected` | Fills `<expected>` and `<expectedType>` |
| `Actual` | Fills `<actual>` and `<actualType>`. When you omit the key, Pester uses the collected input. |
| `Because` | Fills `<because>` with a space, `because <text>`, and a comma. With no text, it fills `<because>` with nothing. |
| `Hint` | Replaces the default hint. Pester prints it after a blank line as `Hint: <text>`. |

Every other key fills the token of the same name, such as `<Untagged>`. Pester formats these values
as it does all others. A string is in quotes, a collection has the form `@(...)`, and a type name
has the form `[int]`.

- Pester fills `<because>` only when `data` has the key `Because`. A `-Because` parameter in the
  declaration is not sufficient. Pass its value to `Fail()`, as both functions in this guide do.
- Write the comma before `<because>`, as in `Expected <expected>,<because> but got <actual>.` The
  sentence then reads correctly with and without a reason.
- A token for a custom key must have the same letter case as the key. With the key `Untagged`,
  Pester fills `<Untagged>`, and `<untagged>` stays in the message as written. A token with no key
  also stays as written, and nothing reports it. Thus, when you write the assertion, read the
  message once.

### Hint

When the assertion knows something more useful than the default hint, add the `Hint` key:

```powershell
$assert.Fail(
    'Expected at most 5 characters,<because> but <actual> has <Length>.',
    @{
        Because = $Because
        Length = $value.Length
        Hint = 'Rename the function rather than abbreviating the noun.'
    })
```

Without that key, the default hint covers the usual mistake with piped input:

```text
Expected a Major.Minor.Patch version, but got @('1.2.3', '2.0.0').

Hint: You piped a [Object[]] into a single-value assertion, but the pipeline streams a multi-item
collection and re-collects it into a single [Object[]], so the whole collection was inspected as one
value. To assert on a collection use Should-BeCollection or Should-BeEquivalent; to assert on a
single value pass it as the -Actual argument instead of piping it, e.g. -Actual $value.
```

## Other Members Of $assert

| Member | Purpose |
| --- | --- |
| `Actual()` | The collected value to assert on |
| `Fail(message)`, `Fail(message, data)`, `Fail(message, data, pretty)` | Report a failure. `pretty` is a Boolean that formats values over several lines. |
| `EnsureScalar(expected)` | Returns `expected`, or throws when it is a collection |
| `Format(value)` | Formats a value as Pester does in messages |
| `IsCollection(value)` | Whether Pester treats the value as a collection |
| `Hint()` | The default hint, or `$null` |

`EnsureScalar` guards the expected side of an assertion for one value only. Before you compare, call
it:

```powershell
$expectedValue = $assert.EnsureScalar($Expected)
```

```text
You provided a collection to the -Expected parameter. Using a collection on the -Expected side is
not allowed by Assert-BeUnder, because it leads to unexpected behavior. To compare collections use
Should-BeCollection, or a more specialized collection assertion such as Should-Any or Should-All.
```

The message names the function, not the alias that the caller used.

When the check uses an operator or a method that fails on a collection, guard the actual side as
well. Such a failure is an ordinary PowerShell error. It occurs before the code reaches `Fail()`,
and it has no hint. Thus check the value first. When it is a collection, call `Fail()`.

## Packaging: Name It Assert-, Export A Should- Alias

`Should` is not an approved verb (STY-10). When a module exports a function named `Should-*`,
`Import-Module` warns about unapproved verbs, on PowerShell 7 and Windows PowerShell 5.1. The name
of the function in `FunctionsToExport` does not prevent the warning. `-DisableNameChecking` only
moves the problem to the users of the module. Each user who imports the module without the switch
gets the warning again.

Name the function with the approved verb `Assert`. Export a `Should-*` alias for it. `Import-Module`
does not check aliases:

```powershell
# Tests/TestHelpers/Assertions.psd1
@{
    RootModule = 'Assertions.psm1'
    ModuleVersion = '1.0.0'
    FunctionsToExport = @('Assert-BeValidSemVer', 'Assert-HaveTag')
    CmdletsToExport = @()
    AliasesToExport = @('Should-BeValidSemVer', 'Should-HaveTag')
}
```

The root module contains the functions and the `Set-Alias` lines shown above. Pester works from the
`$PSCmdlet` that you pass as `-Caller`, not from the name of the command. The assertion thus does
the same when a test calls it through the alias.

The warning applies only to modules. A test file that defines or dot-sources a `Should-*` function
directly gets no warning and needs no alias. Where PSScriptAnalyzer checks the test files, its
`PSUseApprovedVerbs` rule still reports the name (STY-10).

## Where To Put Them

Custom assertions are test helpers, and each test file loads the helpers that it uses (TST-02). The
[test structure guide](./test-structure-guide.md) describes the folder layout.

```text
Tests/
  TestHelpers/
    Assertions.psd1
    Assertions.psm1
    Assertions.Tests.ps1
  Unit/
```

```powershell
# In Tests/Unit/Get-Thing.Tests.ps1
BeforeAll {
    $testRoot = Split-Path -Path $PSScriptRoot -Parent
    $helperFolder = Join-Path -Path $testRoot -ChildPath 'TestHelpers'
    Import-Module -Name (Join-Path -Path $helperFolder -ChildPath 'Assertions.psd1') -Force
}
```

A shared setup file, `Pester.BeforeContainer.ps1` in the repository root, can load them for every
test file. Use it only when the user asks for it or the project already has it (TST-48). Then put
the same import in a `BeforeAll` block of that file. The import must be inside `BeforeAll`, because
top-level code in the file runs during discovery only.

The [configuration guide](./pester-configuration.md) describes `Run.RepoRoot`, the folder where
Pester starts to look for that file. Pester marks the setup file as experimental. The import in the
`BeforeAll` of each test file needs no such file.

## Test The Assertion Itself

An assertion that cannot fail is worse than no assertion. Cover the pass, the failure, and the
message:

```powershell
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    Import-Module -Name (Join-Path -Path $PSScriptRoot -ChildPath 'Assertions.psd1') -Force
}

Describe 'Should-BeValidSemVer' -Tag 'Unit', 'TestHelpers' {
    It 'Passes for <Version>' -ForEach @(
        @{ Version = '1.2.3' }
        @{ Version = '0.0.1' }
        @{ Version = '10.20.30' }
    ) {
        $Version | Should-BeValidSemVer
    }

    It 'Fails for <Version>' -ForEach @(
        @{ Version = '1.0' }
        @{ Version = 'v1.2.3' }
        @{ Version = '1.2.3.4' }
    ) {
        { $Version | Should-BeValidSemVer } |
            Should-Throw -ExceptionMessage 'Expected a Major.Minor.Patch version*'
    }

    It 'Names the value and the reason in the message' {
        $failure = { '1.0' | Should-BeValidSemVer -Because 'the module is published' } | Should-Throw

        $expected = "Expected a Major.Minor.Patch version, because the module is published, but got '1.0'."
        $failure.Exception.Message | Should-BeString $expected
    }
}
```

The message pattern in the second test matters. Without a pattern, `Should-Throw` also passes when
PowerShell does not find the assertion. The third test finds a token that Pester did not fill.

## Soft Assertions And Mock Filters

Soft assertions and mock filters both work without extra code, because `Fail()` uses the failure
path of the built-in assertions. With `Should.ErrorAction = 'Continue'`, Pester records a failed
custom assertion, and the test continues.

Inside a `-ParameterFilter`, an assertion that passes returns `$true`, so the filter matches. An
assertion that fails ends the test with the message of that assertion:

```powershell
Should-Invoke -CommandName Publish-Module -ModuleName ModuleName -Times 1 -Exactly -ParameterFilter {
    $RequiredVersion | Should-BeValidSemVer
    $true
}
```

The trailing `$true` keeps the result of the filter explicit when the assertion is not the last
statement.
