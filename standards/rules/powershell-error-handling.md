# PowerShell error handling, strict mode, and streams

These rules apply to every `.ps1` and `.psm1` file. They separate two kinds of code. One is a script
that is run directly. The other is a function: a caller calls it, and it must leave the caller in
control.

## Rules

### Scripts and modules

- **ERR-01** A script that is run directly MUST set `Set-StrictMode -Version Latest` and
  `$ErrorActionPreference = 'Stop'` immediately after its `param()` block.
- **ERR-02** Module code MUST NOT set `$ErrorActionPreference`, at module scope or inside a
  function. A module sets `Set-StrictMode -Version Latest` once, at the top of its `.psm1`. Do not
  set strict mode in a file that a caller dot-sources.
- **ERR-03** Code MUST run without errors under strict mode:

  - Assign a variable before you read it.
  - Check for an optional property with `$object.PSObject.Properties['Name']`.
  - Check for a hashtable key with `.ContainsKey()`.
  - Wrap a result in `@()` before you read `.Count` or an index.

### Reporting failure from a function

- **ERR-10** In an advanced function, put the work that can fail inside `try`. On an unrecoverable
  failure, end the function with `$PSCmdlet.ThrowTerminatingError()` in `catch`.
- **ERR-11** An advanced function MUST NOT use `throw` or `Write-Error -ErrorAction Stop`. Use
  `throw` only where `$PSCmdlet` does not exist: top-level script code, class methods, and plain
  script blocks.
- **ERR-12** Inside `try`, pass `-ErrorAction Stop` to every command whose failure the `catch` must
  see. A non-terminating error does not enter `catch`.
- **ERR-13** When one input item fails and the code can still process the rest, report the failure
  with `$PSCmdlet.WriteError()`. Then continue with the next item.
- **ERR-14** To add context to a failure, create a new `ErrorRecord` whose exception wraps the
  original as its inner exception. Code MUST NOT throw an error again as a string.
- **ERR-15** Write output to the pipeline after the `try` block, not inside it. Otherwise, the
  `catch` of this function catches an error that a command further down the pipeline raises.
- **ERR-16** When callers need to distinguish an error scenario, define a custom exception class for
  it. Derive the class from one base exception class of the module. Put the exception in an
  `ErrorRecord`. Raise the record as ERR-10 and ERR-13 say.
- **ERR-17** In the `catch` for one item, the report is the last statement before `continue`. Record
  the failure in the state that the function keeps. Remove what the item left behind. Do both before
  `$PSCmdlet.WriteError()`. When the caller asked to stop, the report ends the function.
- **ERR-18** A function that collects errors and reports them at its end writes its result first.

### Handling failure

- **ERR-20** A `catch` block MUST NOT be empty and MUST NOT hide the error. To tolerate one expected
  failure, catch that exception type. State the reason in a comment.
- **ERR-21** In `catch`, read the error from `$_`. Code MUST NOT use `$Error[0]`.
- **ERR-22** Release resources in `finally`. Release a COM object there as well. Before `try`,
  assign every variable that `finally` reads.
- **ERR-23** After a native executable runs, check `$LASTEXITCODE`. When the exit code reports an
  error, fail. A non-zero exit code does not raise a PowerShell error by default.
- **ERR-24** In a script, pass `-ErrorAction Stop` to a module command whose non-terminating errors
  must stop the script. The script's own `$ErrorActionPreference` does not reach module functions.
  Set the preference as well (ERR-01). `-ErrorAction Stop` on a call does not make a terminating
  error of that command end the script. Say the same in text for callers, such as a README, a
  runbook, or a help example.

### Streams

- **ERR-30** Send only data to the success stream. Use these commands for messages:

  - `Write-Verbose` for progress detail.
  - `Write-Debug` for diagnostics.
  - `Write-Warning` for a condition that did not stop the work, but that the caller needs to know
    about.
  - `Write-Information` for status messages.

  When a project requires PSFramework, do not change its `Write-PSFMessage` calls into these
  commands.
- **ERR-31** A function or a module MUST NOT use `Write-Host`. In a script, use it only when colored
  console output is explicitly required.
- **ERR-32** Some code runs for every item of a large input. There, a `Write-Verbose` or
  `Write-Debug` call that builds its message SHOULD be inside a check of `$VerbosePreference` or
  `$DebugPreference`.

### Measurement and diagnostics

- **ERR-40** Measure the run time of a critical operation with `[System.Diagnostics.Stopwatch]`.
  Measure the memory that the operation used with `[System.GC]::GetTotalMemory($false)` before and
  after it. Write the figures to the verbose stream, so that you can set a baseline.
- **ERR-41** A module SHOULD provide a command that exports diagnostic data to a file for remote
  troubleshooting: system information, `$PSVersionTable`, the loaded modules, and performance
  counters.

## Notes and examples

### A script that is run directly (ERR-01, ERR-23, ERR-24)

```powershell
#requires -Version 7.6

<#
.SYNOPSIS
Publishes the build output.

.PARAMETER OutputPath
Folder that contains the build output.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string]$OutputPath
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$files = @(Get-ChildItem -LiteralPath $OutputPath -File)
if ($files.Count -eq 0) {
    throw "Nothing to publish: '$OutputPath' contains no files."
}

& git tag --annotate 'release' --message 'Release'
if ($LASTEXITCODE -ne 0) {
    throw "git tag failed with exit code $LASTEXITCODE."
}
```

With `$ErrorActionPreference = 'Stop'`, the script stops on any terminating error. It also stops on
any error from a cmdlet (a compiled command), and on any error from a function that the script
itself defines.

### A function (ERR-10 to ERR-15)

```powershell
function Get-ReleaseNote {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [string]$LiteralPath
    )

    try {
        $content = Get-Content -LiteralPath $LiteralPath -Raw -ErrorAction Stop
    } catch [System.Management.Automation.ItemNotFoundException] {
        $message = "Release notes were not found at '$LiteralPath'. Run the changelog task first."
        $exception = [System.InvalidOperationException]::new($message, $_.Exception)
        $category = [System.Management.Automation.ErrorCategory]::ObjectNotFound
        $errorRecord = [System.Management.Automation.ErrorRecord]::new(
            $exception, 'ReleaseNoteNotFound', $category, $LiteralPath)
        $PSCmdlet.ThrowTerminatingError($errorRecord)
    } catch {
        $PSCmdlet.ThrowTerminatingError($_)
    }

    $content.Trim()
}
```

The first `catch` adds context and keeps the original as `InnerException`. The second one passes on
any other failure unchanged. The function writes the result after the `try` block.

Put the entire transaction in the `try` block, not only the risky call (ERR-10). The steps that
depend on that call then do not run after it fails. Write only the output after the `try` (ERR-15).

When each input item can fail on its own, report the failure and continue (ERR-13). Again, the
function writes the object after the `try` block:

```powershell
process {
    foreach ($item in $Name) {
        try {
            $record = Get-Record -Name $item -ErrorAction Stop
        } catch {
            $PSCmdlet.WriteError($_)
            continue
        }

        $record
    }
}
```

Suppose that the function writes `$record` inside the `try`. An error that a later command in the
caller's pipeline throws, as in `Get-Thing | ForEach-Object { throw 'stop' }`, then arrives in this
`catch`. The function reports it as its own failure and continues, and the caller never sees it.

### Reporting last (ERR-17, ERR-18)

A report is non-terminating only for a caller that did not ask to stop. This was measured on
PowerShell 7.7.1, PowerShell 7.6.11, and Windows PowerShell 5.1. A script that was started with
`-File` called a module function that fails for the second of three items. `$PSCmdlet.WriteError()`
and `Write-Error` gave the same results:

| The calling script | What the report does |
| --- | --- |
| Sets no preference, or passes `-ErrorAction Continue` | The function continues |
| Sets `$ErrorActionPreference = 'Stop'`, or passes `-ErrorAction Stop` | The function ends there, and the caller's `catch` receives the error |

GitHub Actions sets `Stop` for a `pwsh` step, as does a script that follows ERR-01. For that caller,
what a `catch` does after the report is lost. This sample thus reports last:

```powershell
foreach ($item in $Name) {
    try {
        Set-Account -Name $item -ErrorAction Stop
    } catch {
        $failedNames.Add($item)
        Remove-PartialAccount -Name $item
        $PSCmdlet.WriteError($_)
        continue
    }
}
```

A function that wrote its collected errors and then its result gave the stopping caller no result.
One that wrote the result first gave it to a pipeline, but not to a variable that was assigned from
the call. When the caller must have a result, write each part of it when that part is ready
(FUN-11).

### Custom exception classes (ERR-16)

The base class has what every error of the module has, and one derived class describes each
scenario:

```powershell
class BaseModuleException : System.Exception {
    [string]$Component
    [string]$Operation
    [hashtable]$Context

    BaseModuleException([string]$Message, [string]$Component, [string]$Operation) : base($Message) {
        $this.Component = $Component
        $this.Operation = $Operation
        $this.Context = @{}
    }

    [void] AddContext([string]$Key, [object]$Value) {
        $this.Context[$Key] = $Value
    }
}

class ValidationException : BaseModuleException {
    [string]$ParameterName
    [object]$ParameterValue

    ValidationException(
        [string]$Message,
        [string]$ParameterName,
        [object]$ParameterValue
    ) : base($Message, 'Validation', 'ParameterValidation') {
        $this.ParameterName = $ParameterName
        $this.ParameterValue = $ParameterValue
    }
}
```

The function puts the exception in an `ErrorRecord`:

```powershell
$exception = [ValidationException]::new('Limit must not exceed 10.', 'Limit', $Limit)
$category = [System.Management.Automation.ErrorCategory]::InvalidArgument
$errorRecord = [System.Management.Automation.ErrorRecord]::new(
    $exception, 'LimitTooHigh', $category, $Limit)
$PSCmdlet.ThrowTerminatingError($errorRecord)
```

A caller's `catch [ValidationException]` and `catch [BaseModuleException]` both receive this error,
on PowerShell 7.6 and on Windows PowerShell 5.1. SEC-06 also applies to the values in an exception.

### Why the rules are written this way

Each statement below was measured on PowerShell 7.6 and Windows PowerShell 5.1.

- PowerShell suppresses `throw` when any caller up the call stack passed
  `-ErrorAction SilentlyContinue`, or `-ErrorAction Ignore` on PowerShell 7. The code then continues
  with the statement after the `throw`, and the function returns as if nothing failed. When a `try`
  encloses the call or the `throw`, the `catch` runs instead. PowerShell also does not suppress a
  bare `throw` that passes on an error raised with `-ErrorAction Stop`, as described under the table
  below. On Windows PowerShell 5.1, a command with `-ErrorAction Ignore` does not suppress a
  `throw`, and ends with the error
  `The value Ignore is not supported for an ActionPreference variable`.
- `Write-Error -ErrorAction Stop` ignores the caller's `-ErrorAction`. Unless the call passes
  `-ErrorRecord` or `-Exception`, it also replaces the original exception with a
  `WriteErrorException`.
- `$PSCmdlet.ThrowTerminatingError()` always ends the function, and the caller's `-ErrorAction` does
  not hide the error. The error ends only the statement that called the function. The caller
  continues at its next statement, unless that call is inside `try` or the caller's
  `$ErrorActionPreference` is `Stop`. `-ErrorAction Stop` on the call does not change this. That is
  why ERR-10 puts the calls inside `try` and ERR-01 sets `Stop` in scripts.
- A module function does not see the `$ErrorActionPreference` that the calling script sets. The
  exception is a script that runs in the global scope, as one does with `pwsh -File`. That is why
  ERR-12 and ERR-24 ask for an explicit `-ErrorAction Stop`.
- `$ErrorActionPreference = 'Stop'` at module scope turns every non-terminating error from the
  module's functions into a terminating one. A caller can then no longer continue past the failure
  of one item.
- Under `$ErrorActionPreference = 'Stop'`, `Write-Error` raises a terminating error. Statements that
  follow it in the same block do not run.

### What a calling script sees (ERR-01, ERR-10, ERR-11, ERR-24)

In this measurement, a module function fails in its `begin` block, in one of three ways. The script
that calls it is started with `-File`. The versions were PowerShell 7.7.1, PowerShell 7.6.11, and
Windows PowerShell 5.1:

| The calling script | `$PSCmdlet.ThrowTerminatingError()` | `throw $_` | `Write-Error -ErrorRecord $_ -ErrorAction Stop` |
| --- | --- | --- | --- |
| Has no `try` and sets no preference | Continues, exit code 0 | Ends, exit code 1 | Ends, exit code 1 |
| Passes `-ErrorAction Stop` | Continues, exit code 0 | Ends, exit code 1 | Ends, exit code 1 |
| Passes `-ErrorAction SilentlyContinue` | Continues, exit code 0 | Continues, and so does the function | Ends, exit code 1 |
| Sets `$ErrorActionPreference = 'Stop'` | Ends, exit code 1 | Ends, exit code 1 | Ends, exit code 1 |
| Makes the call inside `try` | `catch` runs | `catch` runs | `catch` runs |
| Makes the call twice in a loop | Both calls run | Ends at the first | Ends at the first |

`throw` with text or with an exception object behaves as `throw $_` does. So does a bare `throw` in
`catch`, with one exception. A bare `throw` that passes on an error raised with `-ErrorAction Stop`
behaves as the last column does. Such an error that no `catch` handles does so too. In both cases,
the script ends under `-ErrorAction SilentlyContinue` as well.

A cmdlet that raises a terminating error, as `ConvertFrom-Json` does for invalid text, behaves as
the first column does.

ERR-10 chooses the first column: the function fails as a cmdlet does, and the caller decides if the
script stops. The last column ends the calling script whatever the caller asked for. `-ErrorAction`
no longer works for the caller, and a loop ends at its first failure. That is why ERR-11 does not
permit that form, even with `-ErrorRecord`.

The first two rows are the price of that choice. A script that does not set
`$ErrorActionPreference = 'Stop'` continues after the failure and ends with exit code 0.
`-ErrorAction Stop` on the call does not change that. A script therefore needs both: the preference
for a terminating error (ERR-01), and `-ErrorAction Stop` for a non-terminating error of a module
command (ERR-24).

Text for callers does not offer `-ErrorAction Stop` as the way to make a failed command end a script
or fail a job step (ERR-24).

### Strict mode (ERR-02, ERR-03)

`Set-StrictMode` applies to the scope where it runs and to the scopes below it. At the top of a
`.psm1`, it therefore covers every function file that the module dot-sources. In a file that a
caller dot-sources, such as a function file or a test helper, it changes the mode of that caller
(ERR-02).

```powershell
Set-StrictMode -Version Latest

# Each line after the first is an error under strict mode
$settings = @{ Region = 'westeurope' }
$tier = $settings.Tier
$count = (Get-Item -LiteralPath $PSHOME).Count
$first = @()[0]
$total = $neverAssigned + 1

# Compliant equivalents
$tier = if ($settings.ContainsKey('Tier')) { $settings['Tier'] } else { 'standard' }
$count = @(Get-Item -LiteralPath $PSHOME).Count
$items = @(Get-ChildItem -LiteralPath $PSHOME -Filter '*.none')
$first = if ($items.Count -gt 0) { $items[0] } else { $null }
```

### Tolerating one expected failure (ERR-20)

```powershell
try {
    Remove-Item -LiteralPath $lockFilePath -ErrorAction Stop
} catch [System.Management.Automation.ItemNotFoundException] {
    # The lock file is already gone, which is the state this code wants.
    Write-Debug "No lock file at '$lockFilePath'."
}
```

A typed `catch` matches the exception that a failing .NET method call raised, and its base types. It
does so even though PowerShell wraps that exception in a `MethodInvocationException`.

### Reading the error in `catch` (ERR-21)

`$_` has what a report of the failure needs. `$_.Exception.Message` is the message, and
`$_.ScriptStackTrace` is the script stack trace. `$MyInvocation.MyCommand.Name` is the name of the
function that caught the error. You MUST NOT add `$PSBoundParameters` to these details (SEC-06).

### Releasing resources (ERR-22)

```powershell
$reader = $null
try {
    $reader = [System.IO.StreamReader]::new($fullPath)
    $firstLine = $reader.ReadLine()
} finally {
    if ($null -ne $reader) {
        $reader.Dispose()
    }
}
```

A COM object has no `Dispose()` method. Release it with `ReleaseComObject()`:

```powershell
$fileSystem = $null
try {
    $fileSystem = New-Object -ComObject 'Scripting.FileSystemObject'
    $folderExists = $fileSystem.FolderExists($folderPath)
} finally {
    if ($null -ne $fileSystem) {
        $null = [System.Runtime.InteropServices.Marshal]::ReleaseComObject($fileSystem)
    }
}
```

### Native executables (ERR-23)

With `$PSNativeCommandUseErrorActionPreference = $true` (PowerShell 7.4 and later), a non-zero exit
code raises an error that follows `$ErrorActionPreference`. The variable does not exist in Windows
PowerShell 5.1. Some tools also use a non-zero exit code for a normal result: `robocopy` returns
values up to 7 for normal outcomes. Thus an explicit check of `$LASTEXITCODE` is the portable form.

### Log files (ERR-30)

These rules send messages to the streams and add no logging module. A project that also wants log
files adds them with the `powershell-logging` skill, which uses the PSFramework module. The code of
that project calls `Write-PSFMessage` where these rules name `Write-Verbose`, `Write-Debug`, and
`Write-Warning`, and the message still reaches the stream. A project that requires PSFramework, in
its manifest or in a `#requires -Modules` line, made that choice. Do not change those calls back
(ERR-30).

### Messages in a loop (ERR-32)

PowerShell builds the message before `Write-Verbose` decides if it shows the message. This was
measured with 200,000 messages that were not shown. On PowerShell 7.6, they took 2.7 seconds without
the check and 0.5 seconds with it. On Windows PowerShell 5.1, they took 13.6 seconds and 0.5
seconds.

```powershell
foreach ($record in $records) {
    if ($VerbosePreference -ne 'SilentlyContinue') {
        Write-Verbose ('Processing record {0} of {1}.' -f $record.Index, $records.Count)
    }

    Convert-Record -InputObject $record
}
```

Inside an advanced function, `-Verbose` and `-Debug` set these preferences, so the check follows the
caller's switch. A message that is written a few times needs no check.

### Measuring an operation (ERR-40)

```powershell
function Measure-OperationPerformance {
    [CmdletBinding()]
    [OutputType([object])]
    param(
        [Parameter(Mandatory)]
        [scriptblock]$Operation,

        [Parameter(Mandatory)]
        [string]$OperationName
    )

    $stopwatch = [System.Diagnostics.Stopwatch]::StartNew()
    $memoryBefore = [System.GC]::GetTotalMemory($false)
    try {
        $result = & $Operation
    } catch {
        $PSCmdlet.ThrowTerminatingError($_)
    } finally {
        $stopwatch.Stop()
    }

    $memoryUsedMB = [math]::Round(([System.GC]::GetTotalMemory($false) - $memoryBefore) / 1MB, 2)
    Write-Verbose ('{0} took {1} ms and used {2} MB.' -f
        $OperationName, $stopwatch.Elapsed.TotalMilliseconds, $memoryUsedMB)
    $result
}
```

The wrapper passes on the output of the operation, and its failure, unchanged.

### Diagnostic data (ERR-41)

```powershell
$timestamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$diagnosticPath = Join-Path -Path $OutputPath -ChildPath "Diagnostic-$timestamp"
$null = New-Item -Path $diagnosticPath -ItemType Directory -Force
$dataFilePath = Join-Path -Path $diagnosticPath -ChildPath 'diagnostic-data.json'

$processName = (Get-Process -Id $PID).ProcessName
$diagnosticData = @{
    SystemInfo = Get-ComputerInfo | Select-Object -Property WindowsVersion, CsTotalPhysicalMemory
    PowerShellInfo = $PSVersionTable
    ModuleInfo = Get-Module | Select-Object -Property Name, Version
    PerformanceCounters = Get-Counter -Counter "\Process($processName)\Working Set"
}
$diagnosticData | ConvertTo-Json -Depth 10 |
    Set-Content -LiteralPath $dataFilePath -Encoding utf8
```

The sample ran on PowerShell 7.6 and Windows PowerShell 5.1. `Get-ComputerInfo` has no
`TotalPhysicalMemory` property. The figure is in `CsTotalPhysicalMemory`. The counter instance has
the name of the process, `pwsh` or `powershell`, so the sample reads it from the running process.
Export selected properties only (SEC-06). A whole `Get-ComputerInfo` object also names the user and
the computer.
