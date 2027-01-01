# Integration Test Template

Use this template for integration tests, which test how components work together. TST-43 requires
them for code that has external dependencies. In an integration test file, the module runs against
the real file system and a real service, and the file mocks nothing. The
[Pester rules](../powershell-pester.instructions.md) have the rules that the template follows.

The files below pass on Pester 6.3.0 under PowerShell 7.6 and Windows PowerShell 5.1 in each of
these cases:

- The service runs.
- The service is configured but does not answer.
- There is no service.

Do not use emoji in generated code, documentation, or test output. Use plain text and standard
ASCII characters only (STY-06, TST-07).

## The Code Under Test

The template tests the module `ModuleName` from the [unit test template](./unit-test-template.md).
The test file is in the `Tests` folder directly under the module root.

- `Export-Thing -Thing <object[]> -LiteralPath <string>` writes the things to a JSON file as UTF-8
  without a byte order mark. The file contains a `savedAt` time and a `things` array. The function
  supports `-WhatIf`.
- `Get-Thing -Name <string[]> -ServiceUri <uri>` reads things from the service at that address.
- `Read-ThingFile -Root <string> -ChildPath <string>` reads a file below a root folder.

The environment variable `THING_SERVICE_URI` has the address of a test instance of the service.

## The Test File

```powershell
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

#pester:no-parallel

BeforeDiscovery {
    $serviceIsMissing = [string]::IsNullOrEmpty($env:THING_SERVICE_URI)
}

BeforeAll {
    $moduleRoot = Split-Path -Path $PSScriptRoot -Parent
    $loadedCopies = @(Get-Module -Name ModuleName)
    if ($loadedCopies.Count -ne 1 -or $loadedCopies[0].ModuleBase -ne $moduleRoot) {
        # The copy in this folder is the code under test, and it has to be the only one loaded.
        $loadedCopies | Remove-Module -Force
        Import-Module -Name (Join-Path -Path $moduleRoot -ChildPath 'ModuleName.psd1')
    }
}

Describe 'Export-Thing with the real file system' -Tag 'Integration', 'SystemIntegration' {
    BeforeAll {
        $things = @(
            [PSCustomObject]@{ PSTypeName = 'ModuleName.Thing'; Name = 'alpha'; State = 'ready' }
            [PSCustomObject]@{ PSTypeName = 'ModuleName.Thing'; Name = 'beta'; State = 'stopped' }
        )
    }

    It 'Should write a file that reads back as the same things' {
        $exportPath = Join-Path -Path $TestDrive -ChildPath 'things.json'

        $things | Export-Thing -LiteralPath $exportPath

        $document = Get-Content -LiteralPath $exportPath -Raw | ConvertFrom-Json
        $expected = [PSCustomObject]@{
            things = @(
                [PSCustomObject]@{ name = 'alpha'; state = 'ready' }
                [PSCustomObject]@{ name = 'beta'; state = 'stopped' }
            )
        }
        $document | Should-BeEquivalent $expected -ExcludePath 'savedAt'
    }

    It 'Should write UTF-8 without a byte order mark' {
        $exportPath = Join-Path -Path $TestDrive -ChildPath 'encoding.json'

        $things | Export-Thing -LiteralPath $exportPath

        # 123 is the opening brace. A byte order mark would put 239 first.
        $bytes = [System.IO.File]::ReadAllBytes($exportPath)
        $bytes.Count | Should-BeGreaterThan 0
        $bytes[0] | Should-Be 123
    }

    It 'Should write nothing when -WhatIf is passed' {
        $exportPath = Join-Path -Path $TestDrive -ChildPath 'whatif.json'

        $things | Export-Thing -LiteralPath $exportPath -WhatIf

        Test-Path -LiteralPath $exportPath | Should-BeFalse
    }

    It 'Should throw when the folder does not exist' {
        $missingFolder = Join-Path -Path $TestDrive -ChildPath 'missing'
        $exportPath = Join-Path -Path $missingFolder -ChildPath 'things.json'

        $failure = { $things | Export-Thing -LiteralPath $exportPath } |
            Should-Throw -ExceptionType ([System.Management.Automation.MethodInvocationException])

        $failure.Exception.InnerException | Should-HaveType ([System.IO.DirectoryNotFoundException])
    }

    It 'Should handle path separators correctly' {
        $reportFolder = Join-Path -Path $TestDrive -ChildPath 'reports'
        $null = New-Item -Path $reportFolder -ItemType Directory
        $reportPath = Join-Path -Path $reportFolder -ChildPath 'report.txt'
        Set-Content -LiteralPath $reportPath -Value 'report' -Encoding ascii
        $childPath = Join-Path -Path 'reports' -ChildPath 'report.txt'

        Read-ThingFile -Root $TestDrive -ChildPath $childPath | Should-BeString 'report' -TrimWhitespace

        # $IsWindows does not exist on Windows PowerShell 5.1, which always runs on Windows.
        $onWindows = $PSVersionTable.PSEdition -eq 'Desktop' -or $IsWindows
        if ($onWindows) {
            $childPath | Should-MatchString '\\'
        } else {
            $childPath | Should-MatchString '/'
        }
    }
}

Describe 'Get-Thing with the real service' -Tag 'Integration', 'SystemIntegration' -Skip:$serviceIsMissing {
    BeforeAll {
        $serviceUri = [uri]$env:THING_SERVICE_URI

        # Verify once that the service can be reached.
        $serviceError = $null
        $client = [System.Net.Sockets.TcpClient]::new()
        try {
            $client.Connect($serviceUri.Host, $serviceUri.Port)
        } catch [System.Management.Automation.MethodInvocationException] {
            # The tests of this block are skipped with this text as the reason.
            $serviceError = $_.Exception.InnerException.Message
        } finally {
            $client.Dispose()
        }
    }

    BeforeEach {
        if ($null -ne $serviceError) {
            Set-ItResult -Skipped -Because "the external service is not available: $serviceError"
        }
    }

    It 'Should read a thing that exists' {
        $result = @(Get-Thing -Name 'alpha' -ServiceUri $serviceUri)

        $result | Should-BeCollection -Count 1
        $result[0] | Should-HaveType 'ModuleName.Thing'
        $result[0].Name | Should-Be 'alpha'
    }

    It 'Should report a thing that does not exist as one non-terminating error' {
        $output = Get-Thing -Name 'no-such-thing' -ServiceUri $serviceUri -ErrorAction Continue 2>&1
        $errors = @($output | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] })

        $output | Should-BeCollection -Count 1
        $errors | Should-BeCollection -Count 1
        $errors[0].FullyQualifiedErrorId | Should-Be 'ThingReadFailed,Get-Thing'
    }

    Context 'End-to-end workflow' -Tag 'EndToEnd' {
        It 'Should complete the full workflow' {
            $exportPath = Join-Path -Path $TestDrive -ChildPath 'workflow.json'

            Get-Thing -Name 'alpha' -ServiceUri $serviceUri -ErrorAction Stop |
                Export-Thing -LiteralPath $exportPath

            $document = Get-Content -LiteralPath $exportPath -Raw | ConvertFrom-Json
            $document.things | Should-BeCollection -Count 1
            $document.things[0].name | Should-Be 'alpha'
        }

        It 'Should handle partial failures gracefully' {
            $exportPath = Join-Path -Path $TestDrive -ChildPath 'partial.json'

            $output = Get-Thing -Name 'alpha', 'no-such-thing' -ServiceUri $serviceUri -ErrorAction Continue 2>&1
            $errors = @($output | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] })
            $things = @($output | Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] })
            $things | Export-Thing -LiteralPath $exportPath

            # The workflow completed, and the failure was reported for the one thing.
            $errors | Should-BeCollection -Count 1
            $document = Get-Content -LiteralPath $exportPath -Raw | ConvertFrom-Json
            $document.things | Should-BeCollection -Count 1
        }

        It 'Should maintain data consistency across components' {
            $exportPath = Join-Path -Path $TestDrive -ChildPath 'consistent.json'

            $thing = Get-Thing -Name 'alpha' -ServiceUri $serviceUri -ErrorAction Stop
            $thing | Export-Thing -LiteralPath $exportPath

            $document = Get-Content -LiteralPath $exportPath -Raw | ConvertFrom-Json
            $expected = [PSCustomObject]@{ name = $thing.Name; state = $thing.State }
            $document.things[0] | Should-BeEquivalent $expected
        }
    }
}
```

## Tests Against Stand-In Functions

The module of this template has no retry logic and no data store. The tests in this section thus run
against a small replacement module that the template defines itself. In a project, the functions
under test are those of the project. This sample omits comment-based help to stay short (DOC-01).

```powershell
# Tests/TestHelpers/IntegrationSample.psm1
Set-StrictMode -Version Latest


function Invoke-WithRetry {
    [CmdletBinding()]
    [OutputType('IntegrationSample.RetryResult')]
    param(
        [Parameter(Mandatory)]
        [scriptblock]$ScriptBlock,

        [ValidateRange(1, 10)]
        [int]$MaxRetries = 3
    )

    $attemptCount = 0
    $succeeded = $false
    $value = $null
    while (-not $succeeded -and $attemptCount -lt $MaxRetries) {
        $attemptCount++
        try {
            $value = & $ScriptBlock
            $succeeded = $true
        } catch [System.TimeoutException] {
            # A time-out is the transient failure that this function retries.
            Write-Verbose "Attempt $attemptCount timed out."
        }
    }

    [PSCustomObject]@{
        PSTypeName = 'IntegrationSample.RetryResult'
        Success = $succeeded
        AttemptCount = $attemptCount
        Value = $value
    }
}


function Invoke-WithCircuitBreaker {
    [CmdletBinding()]
    [OutputType('IntegrationSample.CircuitResult')]
    param(
        [Parameter(Mandatory)]
        [scriptblock]$ScriptBlock,

        [ValidateRange(1, 10)]
        [int]$FailureThreshold = 3
    )

    $stopwatch = [System.Diagnostics.Stopwatch]::StartNew()
    $failureCount = 0
    $succeeded = $false
    while (-not $succeeded -and $failureCount -lt $FailureThreshold) {
        try {
            $null = & $ScriptBlock
            $succeeded = $true
        } catch [System.Net.WebException] {
            # A failed request counts towards the threshold that opens the circuit.
            $failureCount++
        }
    }
    $stopwatch.Stop()

    [PSCustomObject]@{
        PSTypeName = 'IntegrationSample.CircuitResult'
        CircuitOpen = -not $succeeded
        FailureCount = $failureCount
        ExecutionTime = $stopwatch.Elapsed
    }
}


function Save-Record {
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType('IntegrationSample.SaveResult')]
    param(
        [Parameter(Mandatory)]
        [string]$StorePath,

        [Parameter(Mandatory)]
        [hashtable]$Data,

        [string]$Id = [guid]::NewGuid().ToString('N'),

        [string]$ParentId = ''
    )

    $recordPath = Join-Path -Path $StorePath -ChildPath "$Id.json"
    if (-not $PSCmdlet.ShouldProcess($recordPath, 'Save record')) {
        return
    }

    $record = [ordered]@{ id = $Id; parentId = $ParentId; data = $Data }
    $json = ConvertTo-Json -InputObject $record -Depth 5

    # One writer at a time, in this process and in others, so that a record is never half written.
    $mutex = [System.Threading.Mutex]::new($false, 'IntegrationSampleStore')
    $null = $mutex.WaitOne()
    try {
        [System.IO.File]::WriteAllText($recordPath, $json, [System.Text.UTF8Encoding]::new($false))
    } catch {
        $PSCmdlet.ThrowTerminatingError($_)
    } finally {
        $mutex.ReleaseMutex()
        $mutex.Dispose()
    }

    [PSCustomObject]@{
        PSTypeName = 'IntegrationSample.SaveResult'
        Success = $true
        RecordId = $Id
    }
}


function Get-Record {
    [CmdletBinding(DefaultParameterSetName = 'ById')]
    [OutputType('IntegrationSample.Record')]
    param(
        [Parameter(Mandatory)]
        [string]$StorePath,

        [Parameter(Mandatory, ParameterSetName = 'ById')]
        [string]$Id,

        [Parameter(Mandatory, ParameterSetName = 'ByParent')]
        [string]$ParentId
    )

    $byId = $PSCmdlet.ParameterSetName -eq 'ById'
    $filter = if ($byId) { "$Id.json" } else { '*.json' }
    foreach ($file in Get-ChildItem -LiteralPath $StorePath -Filter $filter -File) {
        $json = Get-Content -LiteralPath $file.FullName -Raw
        $record = ConvertFrom-Json -InputObject $json
        if ($byId -or $record.parentId -eq $ParentId) {
            [PSCustomObject]@{
                PSTypeName = 'IntegrationSample.Record'
                Id = $record.id
                ParentId = $record.parentId
                Data = $record.data
            }
        }
    }
}


function Remove-Record {
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    param(
        [Parameter(Mandatory)]
        [string]$StorePath,

        [Parameter(Mandatory)]
        [string]$Id,

        [switch]$Cascade
    )

    $recordIds = @($Id)
    if ($Cascade) {
        $recordIds = @(
            foreach ($child in Get-Record -StorePath $StorePath -ParentId $Id) {
                $child.Id
            }
            $Id
        )
    }

    foreach ($recordId in $recordIds) {
        $recordPath = Join-Path -Path $StorePath -ChildPath "$recordId.json"
        if ($PSCmdlet.ShouldProcess($recordPath, 'Remove record')) {
            try {
                Remove-Item -LiteralPath $recordPath -ErrorAction Stop
            } catch {
                $PSCmdlet.ThrowTerminatingError($_)
            }
        }
    }
}
```

The test file for these functions:

```powershell
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

#pester:no-parallel

BeforeAll {
    $helperPath = Join-Path -Path $PSScriptRoot -ChildPath 'TestHelpers'
    $samplePath = Join-Path -Path $helperPath -ChildPath 'IntegrationSample.psm1'
    $loadedCopies = @(Get-Module -Name IntegrationSample)
    if ($loadedCopies.Count -ne 1 -or $loadedCopies[0].ModuleBase -ne $helperPath) {
        # The copy in this folder is the code under test, and it has to be the only one loaded.
        $loadedCopies | Remove-Module -Force
        Import-Module -Name $samplePath
    }
}

Describe 'Calls to an unreliable service' -Tag 'Integration', 'SystemIntegration' {
    It 'Should retry on transient failures' {
        # The script block fails twice and then answers.
        $calls = @{ Count = 0 }
        $operation = {
            $calls.Count++
            if ($calls.Count -lt 3) {
                throw [System.TimeoutException]::new('The service did not answer.')
            }
            'answer'
        }

        $retryResult = Invoke-WithRetry -ScriptBlock $operation -MaxRetries 3

        $retryResult.Success | Should-BeTrue
        $retryResult.Value | Should-Be 'answer'
        $retryResult.AttemptCount | Should-BeGreaterThan 1
        $retryResult.AttemptCount | Should-BeLessThanOrEqual 3 -Because 'MaxRetries caps the attempts at 3'
    }

    It 'Should circuit break on persistent failures' {
        $calls = @{ Count = 0 }
        $operation = {
            $calls.Count++
            throw [System.Net.WebException]::new('The service cannot be reached.')
        }

        $circuitResult = Invoke-WithCircuitBreaker -ScriptBlock $operation -FailureThreshold 3

        $circuitResult.CircuitOpen | Should-BeTrue
        $calls.Count | Should-Be 3 -Because 'an open circuit stops the calls'
        $circuitResult.ExecutionTime | Should-BeLessThan ([timespan]::FromSeconds(10))
    }
}

Describe 'Data persistence' -Tag 'Integration', 'SystemIntegration' {
    BeforeAll {
        $storePath = Join-Path -Path $TestDrive -ChildPath 'store'
        $null = New-Item -Path $storePath -ItemType Directory
    }

    It 'Should persist data correctly' {
        $testData = @{
            Name = 'IntegrationTest'
            Value = 'TestValue'
            Timestamp = [datetime]::new(2026, 3, 31, 12, 0, 0)
            ComplexData = @{
                NestedProperty = 'NestedValue'
                ArrayProperty = @(1, 2, 3)
            }
        }

        $saveResult = Save-Record -StorePath $storePath -Data $testData
        $saveResult.Success | Should-BeTrue
        $saveResult.RecordId | Should-MatchString '^[0-9a-f]{32}$'

        $record = Get-Record -StorePath $storePath -Id $saveResult.RecordId

        # One deep comparison reports every property that the round trip changed. Timestamp is
        # excluded because storage does not return it unchanged on every edition.
        $expected = [PSCustomObject]@{
            Name = 'IntegrationTest'
            Value = 'TestValue'
            Timestamp = $testData.Timestamp
            ComplexData = [PSCustomObject]@{
                NestedProperty = 'NestedValue'
                ArrayProperty = @(1, 2, 3)
            }
        }
        $record.Data | Should-BeEquivalent $expected -ExcludePath 'Timestamp'
    }

    It 'Should handle concurrent data access' {
        $recordId = 'shared-record'
        $jobScript = {
            param($SamplePath, $StorePath, $RecordId, $WorkerId)

            Import-Module -Name $SamplePath
            Save-Record -StorePath $StorePath -Id $RecordId -Data @{ Value = "Worker$WorkerId" }
        }

        $jobs = foreach ($workerId in 1..5) {
            Start-Job -ScriptBlock $jobScript -ArgumentList $samplePath, $storePath, $recordId, $workerId
        }
        $results = @($jobs | Wait-Job | Receive-Job)
        $jobs | Remove-Job

        # Every writer finished, and the record is the complete record of one of them.
        $results | Should-BeCollection -Count 5
        $record = Get-Record -StorePath $storePath -Id $recordId
        $record.Data.Value | Should-MatchString '^Worker[1-5]$'
    }

    It 'Should maintain referential integrity' {
        $parentId = 'parent-1'
        $null = Save-Record -StorePath $storePath -Id $parentId -Data @{ Name = 'TestParent' }
        foreach ($number in 1..3) {
            $child = @{ Name = "TestChild$number" }
            (Save-Record -StorePath $storePath -ParentId $parentId -Data $child).Success | Should-BeTrue
        }

        # The relationships are stored.
        $children = @(Get-Record -StorePath $storePath -ParentId $parentId)
        $children | Should-BeCollection -Count 3
        $children | Should-All { $_.ParentId -eq $parentId }

        # Removing the parent with -Cascade removes the children.
        Remove-Record -StorePath $storePath -Id $parentId -Cascade -Confirm:$false

        @(Get-Record -StorePath $storePath -ParentId $parentId).Count | Should-Be 0
        Get-Record -StorePath $storePath -Id $parentId | Should-BeNull
    }
}
```

## What The Template Shows

### Real Files Go In The Test Drive

The tests create every file under `$TestDrive` (TST-03). Pester creates that folder for the test
file and removes it afterwards. The tests thus need no cleanup code and leave no files behind. In
`AfterAll` or `AfterEach`, restore anything else that a test changes (TST-31). Examples are an
environment variable and a record in the service.

Some resources cannot be in `$TestDrive`, such as a working folder that the code under test expects
in a fixed place. Create such a resource in `BeforeAll`. Remove it in `AfterAll`:

```powershell
BeforeAll {
    # Create the test resources.
    $workFolder = Join-Path -Path ([System.IO.Path]::GetTempPath()) -ChildPath 'IntegrationTests'
    if (-not (Test-Path -LiteralPath $workFolder)) {
        $null = New-Item -Path $workFolder -ItemType Directory
    }
}

AfterAll {
    # Clean up the test resources.
    if (Test-Path -LiteralPath $workFolder) {
        Remove-Item -LiteralPath $workFolder -Recurse -Force
    }
}
```

### A Missing Environment Is Skipped At Discovery

Read the configuration of the test environment from environment variables. `-Skip:` needs a value
that is known during discovery, so the file computes the value in `BeforeDiscovery`. Pester reports
the tests of a skipped block as `Skipped`, and the `BeforeAll` of the block does not run.

### An Unreachable Service Is Skipped At Run Time

When the address is set, `BeforeAll` checks once that the service can be reached. When the service
cannot be reached, `BeforeEach` calls `Set-ItResult -Skipped -Because '<reason>'` for every test of
the block. In a run with an address where nothing listens, Pester reported the five service tests as
`Skipped`, with the connection error as the reason. The run passed.

When an outage of a configured service must fail the build, omit the check. The tests then fail when
the service does not answer. A skip hides that failure.

A test can mark itself the same way from the `It` block, with `-Skipped` or `-Inconclusive`. Pester
6 removed `Set-ItResult -Pending`.

### Real Services In A Controlled Environment

Use real services in a controlled test environment. Mock only when a real service is not available.
The retry and circuit-breaker tests show the second case. No real service fails on request, so a
script block that fails a set number of times replaces it.

### Tags

Tag the `Describe` blocks with `Integration` and with the category, `EndToEnd` or
`SystemIntegration` (TST-04). A run can then omit them with `Filter.ExcludeTag`. In the template,
the workflow tests need the setup of the service block, so their category tag is on the `Context`.

### Test Cases From The Environment

A `-ForEach` list that is built from configuration is empty when the configuration is missing.
Pester 6 then stops discovery of the file with an error. It does not treat the file as one that has
no tests to run. That is usually the correct result. TST-30 permits `-AllowNullOrEmptyForEach` on a
block for which an empty list is a correct result, with a comment above the block that says why.

### Whole Objects Are Compared With Should-BeEquivalent

One `Should-BeEquivalent` reports every property that differs after a round trip. `-ExcludePath`
omits two kinds of value:

- A value that changes on every run, here `savedAt`.
- A value that the storage does not return unchanged, here `Timestamp`. On Windows PowerShell 5.1,
  the JSON round trip returned that time in UTC, and the comparison failed without the exclusion.

`Should-BeEquivalent` does not compare the order of a collection. When the order is part of the
contract, add assertions by index after a count.

### A .NET Failure Arrives Wrapped

`Export-Thing` writes with `[System.IO.File]::WriteAllText()` and passes on a failure with
`$PSCmdlet.ThrowTerminatingError($_)`. `Should-Throw -ExceptionType` compares the outer exception.
When an advanced function passes on the failure in this way, the outer exception is a
`MethodInvocationException`. A bare `throw` in the `catch` of the function would give the original
exception. The test asserts the outer type. It then reads the original exception from the error
record that `Should-Throw` returns.

### Workflows, Partial Failures, And Consistency

The workflow tests run the functions together, as a caller does: read from the service, then write
the file. There are three tests:

- One test completes the workflow.
- One test causes a failure for part of the input. It asserts that the rest still arrives and that
  the function reports the failure.
- One test compares what the first component returned with what the last one stored.

### Retry And Circuit Breaker

The retry test asserts these facts:

- The call passed.
- The function made more than one attempt.
- The number of attempts stayed within `MaxRetries`.

The circuit-breaker test asserts these facts:

- The circuit is open.
- The calls stopped at the threshold.
- The whole call returned quickly.

For the time limit, the test compares a `[timespan]` with a `[timespan]`.

### Persistence

The persistence tests cover the three things that a store must do correctly:

- A record reads back as it was saved.
- Concurrent writers leave a whole record.
- Child records stay with their parent, and the store removes the children with the parent.

The concurrency test starts five jobs. A job is a new process, so the script block receives every
path as an argument and imports the module itself.

### The File Does Not Run In Parallel

Integration tests use shared external resources: a database, a fixed port, a live endpoint. When two
files use the same resource at the same time, they cause failures that are difficult to diagnose.

Put the comment `#pester:no-parallel` at the top of every integration test file. When a run sets
`Run.Parallel`, the comment keeps the file out of the worker runspaces. Such files run one after
another in the main session. In other runs, the comment has no effect. `Run.Parallel` is
experimental and off by default.

A file whose tests use nothing but their own `$TestDrive` can omit the comment.

### Both Editions

The file runs unchanged on Windows PowerShell 5.1, because it does not depend on what differs there:

- Each `Join-Path` call has one child path. `Join-Path 'a' 'b' 'c'` is an error on 5.1. Nest the
  calls.
- `$IsWindows` does not exist on 5.1, and under strict mode it is an error to read the variable.
  Check `$PSVersionTable.PSEdition -eq 'Desktop' -or $IsWindows`, which reads the variable only on
  PowerShell 7 (VER-07).
- The path-separator test builds its path with `Join-Path` and asserts the separator of the
  platform. That is a backslash on Windows and a slash on other systems.
- The UTF-8 test asserts from the bytes of the file that there is no byte order mark. It does not
  use the name of the encoding, because `-Encoding utf8` means different things on the two editions
  (STY-33).

To limit a test to one edition, pass a condition that is known during discovery, such as
`-Skip:($PSVersionTable.PSEdition -ne 'Core')`.

## Integration Test Guidelines

### Test Environment Setup

- Use environment variables for configuration.
- Create isolated test resources.
- Check that external services are available.
- Remove the resources after the tests.

### End-to-End Testing

- Test complete business workflows.
- Test the interactions between components.
- Check the data flow and the consistency of the data.
- Test how an error propagates and how the code recovers.

### External Dependencies

- Use real services in a controlled environment.
- Test the connectivity and the error handling.
- Test retry and circuit-breaker patterns.
- Mock only when real services are not available.

### Data Persistence Testing

- Test create, read, update, and delete operations.
- Check the integrity and the consistency of the data.
- Test concurrent access.
- Check referential integrity.

### Cross-Platform Considerations

- Test on every PowerShell version that the project supports.
- Test the differences in path handling.
- Test platform-specific features.
- When a test applies only under a condition, run it only under that condition.
