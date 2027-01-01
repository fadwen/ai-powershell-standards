---
name: powershell-logging
description: Add logging to a PowerShell module, script, or project with PSFramework, or bring the logging that it already has into one standard form. Use when asked to add, set up, standardize, unify, or clean up logging or log files.
---

# Add or standardize logging with PSFramework

These standards write messages to the output streams and add no logging module (ERR-30). Use this skill
when a project also wants log files. The streams continue to work: a message that `Write-PSFMessage`
writes still reaches the verbose or warning stream of the caller.

Unless they are already loaded, read these files first:

- `.github/copilot-instructions.md`, or `AGENTS.md` when the repository has no such file
- `.github/instructions/powershell-error-handling.instructions.md`
- `.github/instructions/powershell-security.instructions.md`.

Each statement about PSFramework below was measured with PSFramework 1.15.479 on PowerShell 7.7.1,
PowerShell 7.6.11, and Windows PowerShell 5.1.

## Steps

1. Check that PSFramework loads, with `Import-Module -Name PSFramework`. When the import fails, stop.
   Report the failure. Continue only when the user then asks for the code without a loaded module.
   Do not look for a way around an application control policy. When the code runs on other
   computers, ask if they have such a policy.

   Without the module, you cannot run the script or a test that uses the real module. A module that
   has PSFramework in `RequiredModules` does not import, so none of its tests run. That part of the
   code is then untested.

   The assembly of PSFramework is not signed. Windows Smart App Control refuses the import with "An
   Application Control policy has blocked this file". Another application control policy can do the
   same.
2. Find the logging that the files in scope already have. Search for these:
   - `Write-Host`, `Write-Verbose`, `Write-Warning`, `Write-Debug`, and `Write-Information`.
   - `Write-PSFMessage`, `Stop-PSFFunction`, and `Set-PSFLoggingProvider`.
   - `Start-Transcript` and `Write-EventLog`.
   - Text that `Add-Content` or `Out-File` appends to a file.
   - Functions of the project whose name contains `Log`.
3. Choose the mode from what you found. Say which one applies:
   - **Add.** Nothing writes a log file. Add the standard form below.
   - **Standardize.** The code logs in one or more other ways. In step 5, replace them with the
     standard form.
4. Unless the project already says so, ask where the log files go and how long they are kept. Do not
   invent a path or a retention time.
5. Change the code that does the work. Then change the script that runs it. Then change the tests. The
   three sections with these names say how. In the mode "Standardize", also follow the section
   "Standardizing existing logging".
6. Run PSScriptAnalyzer and the tests. For a folder, pass `-Recurse` to PSScriptAnalyzer. Then run
   the script once. Read the log file that it wrote. When PSFramework did not load, omit the run of
   the script and the read of the log file. Still run PSScriptAnalyzer, and each unit test that can
   run without the module (see "The tests").

## Standardizing existing logging

1. List each way in which the code logs, with the number of places.
2. When the list has `Start-Transcript`, ask the user before you remove it. A transcript records console
   output that a log file does not record.
3. When the project has a logging function of its own, change its callers first. Remove the function
   only when nothing calls it.
4. Change code that already uses PSFramework to the standard form. Replace these:
   - Other levels.
   - `Stop-PSFFunction`.
   - A provider that a module sets up.
5. Replace each other way with the standard form.

For each message that you change, keep its meaning. Move the message to the level in the table below.

The one exception is a message that has the text of an exception. Replace that text with the type of the
exception, as the next section says. The log loses that detail on purpose (SEC-06). The caller still
gets it in the error.

## The code that does the work

A module or a function only writes messages. It MUST NOT enable, change, or disable a logging provider.
A module MUST NOT do so when it is imported (MOD-06). The script that runs the code decides where the
messages go.

| The code has, or means | Write |
| --- | --- |
| `Write-Verbose`, progress detail | `Write-PSFMessage -Level Verbose` |
| `Write-Debug`, diagnostics | `Write-PSFMessage -Level Debug` |
| `Write-Warning`, a condition that the caller needs to know about | `Write-PSFMessage -Level Warning` |
| `Write-Host` or `Write-Information` with status text | `Write-PSFMessage -Level Verbose` |
| A failure, in `catch` | `Write-PSFMessage -Level Error` with `3>$null` and the type of `$_.Exception` in the message, then the error as ERR-10 or ERR-13 says |

- Use only these four levels in a function or a module. PSFramework writes `Critical`, `Important`,
  `Host`, `Output`, and `Significant` directly to the console. The caller can neither capture nor silence
  them there (ERR-31). PSFramework has no level with the name `Information`.
- When the caller passes `-Verbose`, the caller sees each `Verbose` message. A `Warning` message follows
  `-WarningAction`. Each message goes to the log, also when it is not shown. This includes `Debug`.
- Logging does not replace error handling. `-Level Error` writes a warning and not an error, and it does
  not end the function. Log the failure. Then call `$PSCmdlet.WriteError()` or
  `$PSCmdlet.ThrowTerminatingError()`. You MUST NOT use `Stop-PSFFunction` or `-EnableException`.
- Discard the warning of the `Error` level with `3>$null` on that call. The caller then gets the failure
  once, as an error. Without `3>$null`, the caller also gets a warning, which
  `-ErrorAction SilentlyContinue` does not silence.
- Put the item that the code works on in `-Target`. Pass its name or ID, and not the whole object.
  Pass a path as the caller gave it, and do not resolve it first. The log then has only the text of
  the caller. A resolved path adds the user name for a path under a profile, also when the caller
  gave a relative path.
- Put a category in `-Tag`. Secrets and personal data MUST NOT go into the message, the target, the
  tags, or `-Data` (SEC-06).
- Do not pass `-ErrorRecord` for a failure. Name the type of the exception in the message instead. The
  caller still gets the whole error from `$PSCmdlet.WriteError($_)`.

  With `-ErrorRecord`, PSFramework adds the message of the exception to the logged message. The
  message of the exception can contain what SEC-06 prohibits. For example, the message of a file system error contains the
  resolved path, with the user name for a path under a profile. It does so even when the caller gave a
  relative path. This was measured with an access-denied folder on PowerShell 7.6.11 and Windows
  PowerShell 5.1.
- Do not write a message for each item of a large input. Write one for each step or batch. One call took
  between 16 microseconds and 1.5 milliseconds on the computers that were measured, also when the message
  was not shown.
- Declare the dependency:
  - In the manifest of a module, list `@{ ModuleName = 'PSFramework'; ModuleVersion = '1.15.479' }` in
    `RequiredModules`. Use the version that the project tested (MOD-04). An import of the module then
    loads PSFramework.
  - A script that has no manifest uses a `#requires -Modules` line. Write the same hashtable in that
    line, at the top of the script. The script then does not start without PSFramework.
  - Name PSFramework in the requirements of the README (RDM-02).
  - Install it at a fixed version in CI (CIC-02).

This function follows the form. It and the script below are files with tests in the standards
repository:

```powershell
function Get-FolderSize {
    <#
    .SYNOPSIS
    Gets the number of files in a folder and their total size.

    .DESCRIPTION
    Returns one object for each folder, with the count and the total length of the files directly in
    it. The function reports a folder that it cannot read as a non-terminating error, and still
    processes the remaining folders.

    The function writes its progress, its warnings, and its failures with Write-PSFMessage. A script
    that enabled a PSFramework logging provider gets them in its log. A caller still sees them on
    the verbose, warning, and error streams. The function requires the PSFramework module.

    .PARAMETER LiteralPath
    One or more folders to measure. Wildcard characters are not expanded.

    .EXAMPLE
    Get-FolderSize -LiteralPath './reports'

    Gets the file count and the total size of the reports folder.

    .EXAMPLE
    './reports', './archive' | Get-FolderSize

    Measures two folders, and takes the paths from the pipeline.

    .INPUTS
    System.String. You can pipe folder paths to this function.

    .OUTPUTS
    Example.FolderSize. An object with Path, FileCount, and TotalBytes properties.
    #>
    [CmdletBinding()]
    [OutputType('Example.FolderSize')]
    param(
        [Parameter(Mandatory, ValueFromPipeline)]
        [string[]]$LiteralPath
    )

    process {
        foreach ($item in $LiteralPath) {
            Write-PSFMessage -Level Verbose -Message "Measuring '$item'." -Target $item -Tag 'measure'

            try {
                $fullPath = Convert-Path -LiteralPath $item -ErrorAction Stop
                $files = @(Get-ChildItem -LiteralPath $fullPath -File -ErrorAction Stop)
            } catch {
                # The message of a file system error contains the resolved path, which can contain
                # the user name. The log gets the type of the exception, and the caller the whole
                # error.
                $failure = @{
                    Level = 'Error'
                    Message = "Could not measure '$item': $($_.Exception.GetType().Name)."
                    Target = $item
                    Tag = 'measure', 'failure'
                }
                # PSFramework writes this level to the warning stream as well. That warning is
                # discarded: the caller gets the failure once, as an error that -ErrorAction controls.
                Write-PSFMessage @failure 3>$null
                $PSCmdlet.WriteError($_)
                continue
            }

            $totalBytes = [long]0
            foreach ($file in $files) {
                $totalBytes += $file.Length
            }

            if ($files.Count -eq 0) {
                # The path as the caller gave it. The resolved path can contain the user name.
                $message = "'$item' contains no files."
                Write-PSFMessage -Level Warning -Message $message -Target $item -Tag 'measure'
            }

            [PSCustomObject]@{
                PSTypeName = 'Example.FolderSize'
                Path = $fullPath
                FileCount = $files.Count
                TotalBytes = $totalBytes
            }
        }
    }
}
```

## The script that runs the code

- Read `(Get-PSFLoggingProvider -Name filesystem).Enabled` first. Then disable the provider with the
  name `filesystem` for the run. It is on by default, and it writes to the
  profile of the account:
  - On PowerShell 7, it writes each message, also one that is not shown. The entry has the computer name,
    the path of the script, and the target.
  - On PowerShell 7 and on Windows PowerShell 5.1, it writes an XML file for each message that has
    `-ErrorRecord`. The file has the computer name and the script stack trace (SEC-06). On Windows
    PowerShell 5.1, it writes nothing for a message without `-ErrorRecord`.
- Restore the state of the provider. The provider belongs to the whole process, and other code in the
  same session can use it. When the state that you read first was enabled, enable the provider again
  in `finally`. The messages of the run did not reach the provider
  afterwards. PowerShell 7 creates an empty file in the profile when you enable the provider again.
- Enable one instance of the `logfile` provider, with these settings:
  - A full path (STY-31). `%Date%` in the file name gives one file for each day. It is the local date,
    also with `-UTC`. Thus a file can contain timestamps of two UTC dates.
  - `-FileType Json` with `-JsonCompress` and `-JsonNoComma`, so that each line is one JSON object.
    Without them, the file starts with a comma.
  - `-JsonString`, so that the level is a word. Without it, the level is a number.
  - `-Headers`, with the columns that the project wants. The default headers add the computer name and
    the user name to each line (SEC-06).
  - `-TimeFormat` and `-UTC`. The default timestamp has the format of the culture of the session.
  - `-LogRotatePath`, `-LogRetentionTime`, and `-LogRotateFilter`, to remove old log files. Set the
    filter to the names of the log files of the project. With the default filter, PSFramework removes
    each file in that folder that is older than the retention time.
- In `finally`, do these steps in this order:
  1. Call `Wait-PSFMessage`.
  2. Disable the instance.
  3. Restore the state of `filesystem`.

  Without the wait, one of 2,000 messages was missing from the file after the process ended. This
  occurred in 10 of 12 runs on a Windows 11 virtual machine. It was never the last message. With the
  wait, all 2,000 arrived in each run. When a process wrote only five messages, all five
  arrived without the wait as well.
- A message that the script itself writes has the module name `<Unknown>`. Its function name is the name
  of the script file. `-IncludeModules` limits an instance to the named modules, and omits those
  messages.
- To follow one run or one request through the log, put its ID in `-Data`, as in
  `-Data @{ CorrelationId = $correlationId }`. Add the header `'Data.CorrelationId as CorrelationId'`.
  PSFramework does not write `-Data` to the file unless a header names it.

```powershell
#requires -Version 7.6
#requires -Modules @{ ModuleName = 'PSFramework'; ModuleVersion = '1.15.479' }

<#
.SYNOPSIS
Measures folders and writes what happened to a log file.

.DESCRIPTION
Enables a PSFramework log file, measures each folder with Get-FolderSize, and writes the results to
the pipeline. The log is a file of JSON lines in the log folder, one file for each day, with
timestamps in UTC. The script removes its log files that are older than 30 days. PSFramework's own
log is off while the script runs, and has its earlier state again when the script ends.

The script stops at the first folder that it cannot measure. The failure is in the log file.

.PARAMETER LiteralPath
One or more folders to measure. Wildcard characters are not expanded.

.PARAMETER LogDirectory
Folder for the log files. The script creates it when it does not exist.

.EXAMPLE
./Invoke-FolderSizeReport.ps1 -LiteralPath './reports', './archive' -LogDirectory './logs'

Measures two folders and writes the log to the logs folder.

.INPUTS
None.

.OUTPUTS
Example.FolderSize. One object for each folder, with Path, FileCount, and TotalBytes properties.
#>
[CmdletBinding()]
[OutputType('Example.FolderSize')]
param(
    [Parameter(Mandatory)]
    [string[]]$LiteralPath,

    [Parameter(Mandatory)]
    [string]$LogDirectory
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

. (Join-Path -Path $PSScriptRoot -ChildPath 'Get-FolderSize.ps1')

$logFolder = $PSCmdlet.GetUnresolvedProviderPathFromPSPath($LogDirectory)
$null = New-Item -Path $logFolder -ItemType Directory -Force

# PSFramework's own log is on by default. It records every message, shown or not, in the profile
# of the account, with the computer name and the path of the script. It is off while this script
# runs. The setting belongs to the whole process, so it gets its state back at the end.
$ownLogWasEnabled = (Get-PSFLoggingProvider -Name filesystem).Enabled

$logFile = @{
    Name = 'logfile'
    InstanceName = 'FolderSizeReport'
    FilePath = Join-Path -Path $logFolder -ChildPath 'FolderSizeReport-%Date%.jsonl'
    FileType = 'Json'
    # With these two, every line of the file is one JSON object.
    JsonCompress = $true
    JsonNoComma = $true
    # Writes the level as a word. Without it the level is a number.
    JsonString = $true
    # The default headers add the computer name and the user name to every line.
    Headers = 'Timestamp', 'Level', 'ModuleName', 'FunctionName', 'Message', 'Tags', 'TargetObject'
    TimeFormat = 'yyyy-MM-ddTHH:mm:ss.fffZ'
    UTC = $true
    LogRotatePath = $logFolder
    # Without a filter, every file in the folder that is older than the retention time is removed.
    LogRotateFilter = 'FolderSizeReport-*.jsonl'
    LogRetentionTime = '30d'
    Enabled = $true
    Wait = $true
}

try {
    Set-PSFLoggingProvider -Name filesystem -Enabled $false -Wait
    Set-PSFLoggingProvider @logFile
    Write-PSFMessage -Level Verbose -Message "Measuring $($LiteralPath.Count) folder(s)." -Tag 'start'
    Get-FolderSize -LiteralPath $LiteralPath
} finally {
    # A message can be missing from the file when the process ends without this call.
    Wait-PSFMessage
    Set-PSFLoggingProvider -Name logfile -InstanceName 'FolderSizeReport' -Enabled $false -Wait
    if ($ownLogWasEnabled) {
        Set-PSFLoggingProvider -Name filesystem -Enabled $true -Wait
    }
}
```

## The tests

- In a unit test, replace `Write-PSFMessage` with a mock. Assert the messages that matter with
  `Should-Invoke -ParameterFilter`, by `$Level`, `$Message`, `$Target`, and `$Tag`. When the function is
  in a module, name the module in the mock (TST-21). When the test dot-sources the function file, do not
  name one. This mock replaces the mocks of `Write-Verbose` and `Write-Information` that TST-20 asks for.
- A mock needs the command to exist, not the module. A test that dot-sources the function file can
  thus run on a computer where PSFramework does not load. When `Write-PSFMessage` does not exist, define
  a stand-in function with that name in that test file, before the mock. The test file of the sample
  has such a stand-in. A module that has PSFramework in `RequiredModules` does not import without
  PSFramework, so its tests do not run there. The stand-in changes nothing for such a module.
- Assert a failure two times: the message with the level `Error`, and the error that the caller gets
  (TST-17).
- In an integration test, run the script with a log folder under `$TestDrive`. Read the file back line by
  line with `ConvertFrom-Json`. Also assert that the `filesystem` provider has the same state after the
  script as before it.
- That state does not show that the provider was off while the script ran. To show it, set
  `PSFramework.Logging.FileSystem.LogPath` to a folder under `$TestDrive` with `Set-PSFConfig`. Enable
  the provider, and run the script. Afterwards, give the setting and the provider their earlier values.
  The tests of the sample have the whole test.
- In that test, assert the same messages two times. Each one is in the log file of the script. No
  file in the folder under `$TestDrive` has one. The test then fails when the script does not disable
  the provider (TST-18). It can fail on PowerShell 7 only. On Windows PowerShell 5.1, the provider
  writes no file for the messages of this skill, which have no `-ErrorRecord`.
- On Windows PowerShell 5.1, assert the state of the provider at each message instead. This works on
  PowerShell 7 too. Enable the provider. Replace `Write-PSFMessage` with a mock that adds
  `(Get-PSFLoggingProvider -Name filesystem).Enabled` to a list, and run the script. Assert the number
  of states, and that each one is `$false`. When a module writes the messages, name the module in a
  second mock (TST-21).
- When a test writes a message but does not run the script, read
  `(Get-PSFLoggingProvider -Name filesystem).Enabled` in `BeforeAll`. Then disable the provider. In
  `AfterAll`, call `Wait-PSFMessage`. Then enable the provider again when it was enabled. Without the
  call, the provider writes the messages of the tests when it is enabled again.

## Report

When PSFramework did not load and the user asked you to continue, name each check that did not run.
Say plainly which part of the code is untested for that reason. Omit the line of the log file. Say these
things:

- Which mode applied, and what step 2 found.
- Which files you changed.
- Which logging you replaced or removed.
- Each status message that moved from `Write-Host` to the level `Verbose`. The console no longer shows
  such a message unless the caller passes `-Verbose`.
- Where the log files go.
- The results of PSScriptAnalyzer and the tests.
- One line of the log file that the script wrote, as a quote.
- That the project now depends on PSFramework, and that its assembly is not signed. Some organizations
  approve such a dependency before they use it.
