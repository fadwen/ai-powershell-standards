# Unit Test Template

This template is a unit test file for functions of a module. It mocks the dependencies of the
module. The [Pester rules](../powershell-pester.instructions.md) have the rules that it follows, and
a complete test file for a standalone function. The file below passes on Pester 6.3.0 under
PowerShell 7.6 and Windows PowerShell 5.1.

## The Code Under Test

The template tests a module named `ModuleName`. The test file is in the `Tests` folder directly
under the module root.

- `Get-Thing -Name <string[]>` asks a web service for each name with `Invoke-RestMethod`. The
  function returns one `ModuleName.Thing` object for each answer. `ValidatePattern` checks the
  names. When the service fails for one name, the function writes a non-terminating error with the
  ID `ThingReadFailed` and continues.
- `Remove-Thing -Name <string[]>` sends a DELETE request for each name and supports `-WhatIf` and
  `-Confirm`.
- `Get-ThingUri` is a private function that builds the address of a request.

## The Test File

```powershell
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    $moduleRoot = Split-Path -Path $PSScriptRoot -Parent
    $loadedCopies = @(Get-Module -Name ModuleName)
    if ($loadedCopies.Count -ne 1 -or $loadedCopies[0].ModuleBase -ne $moduleRoot) {
        # The copy in this folder is the code under test, and it has to be the only one loaded.
        $loadedCopies | Remove-Module -Force
        Import-Module -Name (Join-Path -Path $moduleRoot -ChildPath 'ModuleName.psd1')
    }
}

BeforeAll {
    Mock -CommandName Write-Verbose -ModuleName ModuleName -MockWith { }
    Mock -CommandName Write-Information -ModuleName ModuleName -MockWith { }
}

Describe 'Get-Thing' -Tag 'Unit', 'Public' {
    BeforeEach {
        Mock -CommandName Invoke-RestMethod -ModuleName ModuleName -MockWith {
            [PSCustomObject]@{ name = $Uri.Segments[-1]; state = 'ready' }
        }
    }

    Context 'Parameter Validation' {
        It 'Should declare Name as a mandatory string array' {
            Get-Command -Name Get-Thing |
                Should-HaveParameter -ParameterName Name -Type ([string[]]) -Mandatory
        }

        It 'Should reject invalid input: <Description>' -ForEach @(
            @{ Description = 'null'; InvalidInput = $null; ExpectedError = '*argument is null*' }
            @{ Description = 'empty'; InvalidInput = ''; ExpectedError = '*does not match*' }
            @{ Description = 'a path separator'; InvalidInput = '../alpha'; ExpectedError = '*does not match*' }
        ) {
            $expectedFailure = @{
                ExceptionMessage = $ExpectedError
                FullyQualifiedErrorId = 'ParameterArgumentValidationError*'
            }
            { Get-Thing -Name $InvalidInput } | Should-Throw @expectedFailure

            Should-NotInvoke -CommandName Invoke-RestMethod -ModuleName ModuleName
        }

        It 'Should emit one thing for each name from the pipeline, in order' {
            $result = @('beta', 'alpha' | Get-Thing)

            $result | Should-BeCollection -Count 2
            $result[0].Name | Should-Be 'beta'
            $result[1].Name | Should-Be 'alpha'
        }
    }

    Context 'Core Functionality' {
        It 'Should return a thing with the name and state that the service reported' {
            $result = Get-Thing -Name 'alpha'

            $result | Should-HaveType 'ModuleName.Thing'
            $result.Name | Should-Be 'alpha'
            $result.State | Should-Be 'ready'
        }

        It 'Should send one GET request for each name' {
            $null = Get-Thing -Name 'alpha', 'beta'

            $alphaRequest = @{
                CommandName = 'Invoke-RestMethod'
                ModuleName = 'ModuleName'
                ParameterFilter = { $Method -eq 'Get' -and $Uri.AbsolutePath -eq '/api/things/alpha' }
            }
            Should-Invoke -CommandName Invoke-RestMethod -ModuleName ModuleName -Times 2 -Exactly
            Should-Invoke @alphaRequest -Times 1 -Exactly
        }
    }

    Context 'Error Handling' {
        BeforeEach {
            $brokenRequest = @{
                CommandName = 'Invoke-RestMethod'
                ModuleName = 'ModuleName'
                ParameterFilter = { $Uri.AbsolutePath -eq '/api/things/broken' }
            }
            Mock @brokenRequest -MockWith {
                throw [System.TimeoutException]::new('The service did not answer.')
            }
        }

        It 'Should write one non-terminating error and still return the other things' {
            $output = Get-Thing -Name 'broken', 'alpha' -ErrorAction Continue 2>&1
            $errors = @($output | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] })
            $things = @($output | Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] })

            $errors | Should-BeCollection -Count 1
            $errors[0].FullyQualifiedErrorId | Should-Be 'ThingReadFailed,Get-Thing'
            $errors[0].Exception.InnerException | Should-HaveType ([System.TimeoutException])
            $things | Should-BeCollection -Count 1
            $things[0].Name | Should-Be 'alpha'
        }

        It 'Should go on to the names after the failed one, in order' {
            $output = Get-Thing -Name 'alpha', 'broken', 'beta' -ErrorAction Continue 2>&1
            $things = @($output | Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] })

            $things | Should-BeCollection -Count 2
            $things[0].Name | Should-Be 'alpha'
            $things[1].Name | Should-Be 'beta'
            Should-Invoke -CommandName Invoke-RestMethod -ModuleName ModuleName -Times 3 -Exactly
        }

        It 'Should stop at the failure when the caller passes -ErrorAction Stop' {
            { Get-Thing -Name 'broken', 'alpha' -ErrorAction Stop } |
                Should-Throw -FullyQualifiedErrorId 'ThingReadFailed,Get-Thing'

            $alphaRequest = @{
                CommandName = 'Invoke-RestMethod'
                ModuleName = 'ModuleName'
                ParameterFilter = { $Uri.AbsolutePath -eq '/api/things/alpha' }
            }
            Should-Invoke -CommandName Invoke-RestMethod -ModuleName ModuleName -Times 1 -Exactly
            Should-Invoke @brokenRequest -Times 1 -Exactly
            Should-Invoke @alphaRequest -Times 0 -Exactly
        }
    }

    Context 'Performance Requirements' {
        It 'Should complete within acceptable time limits' {
            { Get-Thing -Name 'alpha' } | Should-BeFasterThan '5s'
        }

        It 'Should scale linearly with input size' {
            $smallInput = 1..10 | ForEach-Object { "thing$_" }
            $largeInput = 1..100 | ForEach-Object { "thing$_" }

            $smallRuns = foreach ($run in 1..3) {
                (Measure-Command { $null = Get-Thing -Name $smallInput }).TotalMilliseconds
            }
            $largeRuns = foreach ($run in 1..3) {
                (Measure-Command { $null = Get-Thing -Name $largeInput }).TotalMilliseconds
            }
            $smallBest = ($smallRuns | Measure-Object -Minimum).Minimum
            $largeBest = ($largeRuns | Measure-Object -Minimum).Minimum

            # Ten times the input should not take more than 30 times as long (allows for overhead).
            $scalingRatio = $largeBest / [math]::Max($smallBest, 1)
            $scalingRatio | Should-BeLessThan 30
        }
    }
}

Describe 'Remove-Thing' -Tag 'Unit', 'Public' {
    BeforeEach {
        Mock -CommandName Invoke-RestMethod -ModuleName ModuleName -MockWith { }
    }

    It 'Should not call the service when -WhatIf is passed' {
        Remove-Thing -Name 'alpha' -WhatIf

        Should-NotInvoke -CommandName Invoke-RestMethod -ModuleName ModuleName
    }

    It 'Should send one DELETE request when the caller confirms' {
        Remove-Thing -Name 'alpha' -Confirm:$false

        $deleteRequest = @{
            CommandName = 'Invoke-RestMethod'
            ModuleName = 'ModuleName'
            ExclusiveFilter = { $Method -eq 'Delete' -and $Uri.AbsolutePath -eq '/api/things/alpha' }
        }
        Should-Invoke @deleteRequest -Times 1 -Exactly
    }
}

Describe 'Get-ThingUri' -Tag 'Unit', 'Private' {
    It 'Should append the path of the thing to the service address' {
        InModuleScope -ModuleName ModuleName -ScriptBlock {
            $result = Get-ThingUri -ServiceUri 'https://things.example.test/' -Name 'alpha'

            $result.AbsoluteUri | Should-Be 'https://things.example.test/api/things/alpha'
        }
    }
}
```

## What The Template Shows

- **Structure.** The `Describe` block of `Get-Thing` has the standard structure (TST-06). Its
  contexts are `Parameter Validation`, `Core Functionality`, `Error Handling`, and
  `Performance Requirements`. Each `Describe` block has the test type and a second tag (TST-04), and
  the test names begin with `Should`. Each of the two short `Describe` blocks tests one behavior and
  has no contexts.
- **Loading.** The first top-level `BeforeAll` imports the module from a path built on
  `$PSScriptRoot` (TST-02, TST-03). When the test file is one folder deeper, add one more
  `Split-Path`. The second `BeforeAll` mocks `Write-Verbose` and `Write-Information` at module level
  (TST-20).
- **Mocks.** Every mock and every `Should-Invoke` names the module (TST-21). The `BeforeEach` of the
  `Describe` block declares the answer for the normal case before every test, so no context reaches
  the network. The `Error Handling` context adds a filtered mock for one address in its own
  `BeforeEach` (TST-24). `Should-Invoke` counts only the calls of the current `It` block. The
  [mocking guide](./mocking-patterns.md) explains scopes and filters.
- **Validation failures.** Each case has the message pattern that it expects. The error ID pattern
  `ParameterArgumentValidationError*` identifies a rejected argument and does not depend on the text
  of the message. `Should-NotInvoke` shows that the call did not reach the service.
- **Order.** The pipeline test asserts the count and then each index. These assertions show the
  order of the objects by one property. From Pester 6.3.0, `Should-BeCollection` with the expected
  items compares the order as well (TST-14).
- **Both pipeline paths.** Test a parameter that accepts pipeline input with a piped call and with a
  call by parameter (TST-44). A function that reduces its input to one result runs different code on
  each path. Only the piped test shows that the function collects its input first (FUN-25).
- **Per-item failures.** Three tests cover the failure of one name:
  - The first test passes `-ErrorAction Continue` and merges the error stream into the output. It
    then counts the records (TST-17). `Should-Throw` does not see this error, because a module
    function ignores the error preference that `Should-Throw` sets. It sees the error only where the
    session preference is `Stop`.
  - The second test also passes `-ErrorAction Continue`. It asserts the order of the things that the
    function still returned, and that the function requested every name.
  - The third test passes `-ErrorAction Stop`, and `Should-Throw` then sees the error. This test has
    no return value to assert, so it asserts the requests. There is one request in all, for the name
    that failed, and none for the name after it.

  TST-41 asks for the tests under `Continue` and `Stop`, because the function ends at its report for
  a caller that asked to stop. No test silences the command under test (TST-19).
- **Performance.** `Should-BeFasterThan` sets the time limit. The scaling test compares 10 names
  with 100, and it uses the best of three runs of each. With one run of each, the ratio for the same
  code was between 2 and 15. The [performance template](./performance-test-template.md) describes
  stable measurements.
- **State changes.** `-WhatIf` must not reach the service. With `-Confirm:$false`, the test runs a
  function whose `ConfirmImpact` is `High` without a prompt.
- **Private functions.** The file uses `InModuleScope` only to call `Get-ThingUri` directly
  (TST-21).

TST-41 says what to cover: each parameter set, each documented output, each validation failure,
each error path, and both outcomes of a `Test-` function. For a function that continues past a
failed item, it also asks for a test under `Continue` and a test under `Stop`. The four contexts
divide this work:

| Context | What it tests |
| --- | --- |
| `Parameter Validation` | Valid input variations, invalid input rejection, pipeline input both piped and by parameter, parameter metadata (`Should-HaveParameter`), mandatory parameters |
| `Core Functionality` | Expected return values and types, object structure, interaction with external dependencies, processing of several items, business rules |
| `Error Handling` | External dependency failures, invalid state, meaningful error messages, graceful degradation and recovery, downstream calls that are not made after a failure (`Should-NotInvoke`) |
| `Performance Requirements` | Execution time limits (`Should-BeFasterThan`), scaling, memory usage, resource cleanup, bottlenecks |

Unit tests are one of the test types that TST-43 names. The
[integration](./integration-test-template.md), [performance](./performance-test-template.md), and
[security](./security-test-template.md) templates show the others.

## Authoring Details

The [assertion guide](./assertion-guide.md) describes each assertion used above.

### Setup Blocks

From 6.2, a block can declare several `BeforeAll`, `BeforeEach`, `AfterAll`, or `AfterEach` blocks.
Setup blocks run in the order in which they are written, and teardown blocks in reverse. Thus group
setup by its purpose. Do not merge it into a single block. The template has one `BeforeAll` that
imports the module and another that declares the module-level mocks.

Pester 6.0 and 6.1 fail at the second block. A suite that must still run on those versions thus has
only one block of each kind in a block.

### Test Cases

Each key of a `-ForEach` hashtable is a variable in the `It` block, so the block needs no `param()`
block. Do not add one. Do not name a key after an automatic variable (TST-30). With a key named
`Input`, the block reads an empty value in place of the test case:

```powershell
# Non-compliant: Input is an automatic variable, and the param() block is not needed
It 'Converts <Input>' -ForEach @(@{ Input = 'alpha' }) {
    param($Input)
    ConvertTo-UpperText -Text $Input | Should-Be 'ALPHA'
}

# Compliant
It 'Converts <Text>' -ForEach @(@{ Text = 'alpha' }) {
    ConvertTo-UpperText -Text $Text | Should-Be 'ALPHA'
}
```

A `-ForEach` value that is empty or `$null` stops discovery of the file with
`was given an empty array for -ForEach` or `was given $null for -ForEach`. That is usually a real
defect: the code that builds the cases returned nothing, and TST-30 requires a list that is not
empty. When an empty list is a correct result, TST-30 permits this switch on the block:

```powershell
# A project can configure no endpoint, and there is then nothing to reach.
It 'Reaches <Endpoint>' -ForEach $configuredEndpoints -AllowNullOrEmptyForEach {
    Test-Endpoint -Uri $Endpoint | Should-BeTrue
}
```

### Test Names

In a test name, Pester expands only the text inside `<` and `>`. Everything else is literal, also
`$` and quotes.

| Name | Displayed as |
| --- | --- |
| `'Returns <Expected> for <Text>'` | The values of the keys `Expected` and `Text` |
| `'Totals <($First + $Second)>'` | The value of the expression |
| ``'Handles a literal `<placeholder>'`` | `Handles a literal <placeholder>` |
| `'Uses <Missing>'`, with no such key | `Uses <Missing>` |
