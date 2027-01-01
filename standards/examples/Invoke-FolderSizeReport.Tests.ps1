#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeDiscovery {
    # These tests write through the real PSFramework module. Its assembly is not signed, so an
    # application control policy such as Windows Smart App Control refuses to load it. The tests
    # are skipped where that happens, and those of the script also where PowerShell is older than
    # the 7.6 that the script requires.
    $frameworkLoads = $true
    try {
        $importParameters = @{
            Name = 'PSFramework'
            MinimumVersion = '1.15.479'
            ErrorAction = 'Stop'
            WarningAction = 'SilentlyContinue'
        }
        Import-Module @importParameters
    } catch {
        $frameworkLoads = $false
    }
    $canRun = $frameworkLoads -and $PSVersionTable.PSVersion -ge [version]'7.6'
}

BeforeAll {
    $scriptPath = Join-Path -Path $PSScriptRoot -ChildPath 'Invoke-FolderSizeReport.ps1'

    # Returns the lines of the one log file in a folder, without empty lines.
    $readLogLine = {
        param([string]$Folder)
        $logFiles = @(Get-ChildItem -LiteralPath $Folder -Filter 'FolderSizeReport-*.jsonl' -File)
        if ($logFiles.Count -ne 1) {
            throw "Expected one log file in '$Folder' and found $($logFiles.Count)."
        }
        Get-Content -LiteralPath $logFiles[0].FullName | Where-Object { $_.Trim() }
    }

    # Gives PSFramework's own log the state that a block of tests read before it disabled the log.
    # A message that was written while the log was off is still in the queue of PSFramework, and
    # the log writes it when it is enabled again. Wait-PSFMessage empties the queue first.
    $restoreOwnLog = {
        param([bool]$WasEnabled)

        Wait-PSFMessage
        if ($WasEnabled) {
            Set-PSFLoggingProvider -Name filesystem -Enabled $true -Wait
        }
    }
}

Describe 'Get-FolderSize with the PSFramework module' -Tag 'Integration' -Skip:(-not $frameworkLoads) {
    BeforeAll {
        # A message written here would otherwise go to PSFramework's own log, in the profile of the
        # account that runs the tests. The provider belongs to the whole process, so AfterAll gives
        # it back the state it had.
        $ownLogWasEnabled = (Get-PSFLoggingProvider -Name filesystem).Enabled
        Set-PSFLoggingProvider -Name filesystem -Enabled $false -Wait

        . (Join-Path -Path $PSScriptRoot -ChildPath 'Get-FolderSize.ps1')

        $reportFolder = Join-Path -Path $TestDrive -ChildPath 'reports'
        $missingFolder = Join-Path -Path $TestDrive -ChildPath 'absent'
        $null = New-Item -Path $reportFolder -ItemType Directory
        $firstFile = Join-Path -Path $reportFolder -ChildPath 'first.txt'
        Set-Content -LiteralPath $firstFile -Value 'abc' -NoNewline -Encoding ascii
    }

    AfterAll {
        & $restoreOwnLog -WasEnabled $ownLogWasEnabled
    }

    It 'Gives the caller nothing for a failure under -ErrorAction SilentlyContinue' {
        # Exception to TST-19: this test asserts what a caller who asked for silence receives,
        # which is nothing on any stream. The next test sees the error.
        $output = @(Get-FolderSize -LiteralPath $missingFolder -ErrorAction SilentlyContinue *>&1)

        $output.Count | Should-Be 0
    }

    It 'Gives the caller one error and no warning for a failure' {
        $output = @(Get-FolderSize -LiteralPath $missingFolder -ErrorAction Continue *>&1)

        $output | Should-BeCollection -Count 1
        $output[0] | Should-HaveType ([System.Management.Automation.ErrorRecord])
    }

    It 'Shows a verbose message when the caller passes -Verbose' {
        $output = @(Get-FolderSize -LiteralPath $reportFolder -Verbose 4>&1)
        $messages = @($output | Where-Object { $_ -is [System.Management.Automation.VerboseRecord] })

        $messages | Should-BeCollection -Count 1
        $messages[0].Message | Should-BeLikeString "*Measuring '*'."
    }
}

Describe 'Invoke-FolderSizeReport.ps1' -Tag 'Integration' -Skip:(-not $canRun) {
    BeforeAll {
        # A message that a test writes itself would otherwise go to PSFramework's own log, in the
        # profile of the account that runs the tests. The provider belongs to the whole process, so
        # AfterAll gives it back the state it had.
        $ownLogWasEnabled = (Get-PSFLoggingProvider -Name filesystem).Enabled
        Set-PSFLoggingProvider -Name filesystem -Enabled $false -Wait

        $reportFolder = Join-Path -Path $TestDrive -ChildPath 'reports'
        $emptyFolder = Join-Path -Path $TestDrive -ChildPath 'empty'
        $missingFolder = Join-Path -Path $TestDrive -ChildPath 'absent'
        $null = New-Item -Path $reportFolder, $emptyFolder -ItemType Directory
        $firstFile = Join-Path -Path $reportFolder -ChildPath 'first.txt'
        Set-Content -LiteralPath $firstFile -Value 'abc' -NoNewline -Encoding ascii
    }

    AfterAll {
        & $restoreOwnLog -WasEnabled $ownLogWasEnabled
    }

    Context 'When every folder can be measured' {
        BeforeAll {
            $logFolder = Join-Path -Path $TestDrive -ChildPath 'logs'
            $result = @(& $scriptPath -LiteralPath $reportFolder, $emptyFolder -LogDirectory $logFolder 3>$null)
            $lines = @(& $readLogLine -Folder $logFolder)
            $rows = @($lines | ForEach-Object { $_ | ConvertFrom-Json })
        }

        It 'Returns one object for each folder' {
            $result | Should-BeCollection -Count 2
            $result[0] | Should-HaveType 'Example.FolderSize'
            $result[0].FileCount | Should-Be 1
        }

        It 'Names the log file after the script and the day' {
            $logFiles = @(Get-ChildItem -LiteralPath $logFolder -File)

            $logFiles | Should-BeCollection -Count 1
            $logFiles[0].Name | Should-MatchString '^FolderSizeReport-\d{4}-\d{2}-\d{2}\.jsonl$'
        }

        It 'Writes every message as one line that is a JSON object' {
            $lines | Should-BeCollection -Count 4
            $rows | Should-BeCollection -Count 4
        }

        It 'Writes only the chosen columns, without the computer name and the user name' {
            $names = $rows[0].PSObject.Properties.Name -join ','

            $names | Should-Be 'Timestamp,Level,ModuleName,FunctionName,Message,Tags,TargetObject'
        }

        It 'Writes the timestamp in UTC' {
            $lines | Should-All { $_ -match '"Timestamp":"\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z"' }
        }

        It 'Writes the level as a word and names the function that wrote the message' {
            $warnings = @($rows | Where-Object { $_.Level -eq 'Warning' })
            $verbose = @($rows | Where-Object { $_.Level -eq 'Verbose' })

            $warnings | Should-BeCollection -Count 1
            $warnings[0].FunctionName | Should-Be 'Get-FolderSize'
            $warnings[0].TargetObject | Should-Be $emptyFolder
            $verbose | Should-BeCollection -Count 3
        }

        It 'Names the script as the writer of its own message' {
            $own = @($rows | Where-Object { $_.Message -eq 'Measuring 2 folder(s).' })

            $own | Should-BeCollection -Count 1
            $own[0].FunctionName | Should-Be 'Invoke-FolderSizeReport.ps1'
            $own[0].Tags | Should-Be 'start'
        }

        It 'Leaves PSFramework''s own log off when it was off' {
            (Get-PSFLoggingProvider -Name filesystem).Enabled | Should-BeFalse
        }

        It 'Turns its log file off when it ends' {
            Write-PSFMessage -Level Verbose -Message 'Written after the script ended.'
            Wait-PSFMessage

            $text = (& $readLogLine -Folder $logFolder) -join "`n"

            $text.Contains('Written after the script ended.') | Should-BeFalse
        }
    }

    Context 'When a folder cannot be measured' {
        BeforeAll {
            $failedLogFolder = Join-Path -Path $TestDrive -ChildPath 'failed-logs'
            $thrown = $null
            try {
                $null = & $scriptPath -LiteralPath $missingFolder, $reportFolder -LogDirectory $failedLogFolder
            } catch {
                # The test asserts the error, so it is kept here and not passed on.
                $thrown = $_
            }
            $failedRows = @(& $readLogLine -Folder $failedLogFolder | ForEach-Object { $_ | ConvertFrom-Json })
        }

        It 'Stops with the error of that folder' {
            $thrown | Should-NotBeNull
            $thrown.Exception | Should-HaveType ([System.Management.Automation.ItemNotFoundException])
        }

        It 'Has the failure in the log file, with the level Error and the folder as the target' {
            $failures = @($failedRows | Where-Object { $_.Level -eq 'Error' })

            $failures | Should-BeCollection -Count 1
            $failures[0].TargetObject | Should-Be $missingFolder
            $failures[0].Message | Should-Be "Could not measure '$missingFolder': ItemNotFoundException."
            $failures[0].Tags | Should-Be 'measure,failure'
        }

        It 'Does not measure the folder after the one that failed' {
            $later = @($failedRows | Where-Object { $_.TargetObject -eq $reportFolder })

            $later.Count | Should-Be 0
        }
    }

    Context 'When PSFramework''s own log is on' {
        BeforeAll {
            $ownLogFolder = Join-Path -Path $TestDrive -ChildPath 'own-log-on'
            # PSFramework's own log goes to a folder of this test while it is on, so that the test
            # can read what the script let through, and nothing goes to the profile of the account.
            $ownLogTarget = Join-Path -Path $TestDrive -ChildPath 'own-log-target'
            $null = New-Item -Path $ownLogTarget -ItemType Directory
            $ownLogSetting = 'PSFramework.Logging.FileSystem.LogPath'
            $savedOwnLogPath = Get-PSFConfigValue -FullName $ownLogSetting
            Set-PSFConfig -FullName $ownLogSetting -Value $ownLogTarget
            Set-PSFLoggingProvider -Name filesystem -Enabled $true -Wait
            try {
                $null = & $scriptPath -LiteralPath $reportFolder -LogDirectory $ownLogFolder
                $enabledAfterRun = (Get-PSFLoggingProvider -Name filesystem).Enabled

                try {
                    $null = & $scriptPath -LiteralPath $missingFolder -LogDirectory $ownLogFolder
                } catch [System.Management.Automation.ItemNotFoundException] {
                    # The script is meant to fail here. The test is about the state it leaves.
                    $enabledAfterFailure = (Get-PSFLoggingProvider -Name filesystem).Enabled
                }
                Wait-PSFMessage
            } finally {
                # Back to the state that this Describe block keeps while its tests run.
                Set-PSFLoggingProvider -Name filesystem -Enabled $false -Wait
                Set-PSFConfig -FullName $ownLogSetting -Value $savedOwnLogPath
            }
            $ownLogText = @(Get-ChildItem -LiteralPath $ownLogTarget -File -Recurse |
                    ForEach-Object { Get-Content -LiteralPath $_.FullName -Raw }) -join "`n"
            $scriptLogText = (& $readLogLine -Folder $ownLogFolder) -join "`n"
        }

        It 'Turns it on again after a run' {
            $enabledAfterRun | Should-BeTrue
        }

        It 'Turns it on again after a run that failed' {
            $enabledAfterFailure | Should-BeTrue
        }

        It 'Keeps the messages of both runs out of it' {
            # The state after a run is the same whether or not the script turned the log off. Only
            # what the log received while the script ran shows that it was off.
            $scriptLogText.Contains('Measuring 1 folder(s).') | Should-BeTrue
            $scriptLogText.Contains('Could not measure') | Should-BeTrue
            $ownLogText.Contains('Measuring 1 folder(s).') | Should-BeFalse
            $ownLogText.Contains('Could not measure') | Should-BeFalse
        }

        It 'Has it off at each message that the script and its function write' {
            # The files of the own log do not show this on Windows PowerShell 5.1, which writes none
            # for these messages. The state at each message shows it on each version.
            $states = [System.Collections.Generic.List[bool]]::new()
            Mock -CommandName Write-PSFMessage -MockWith {
                $states.Add((Get-PSFLoggingProvider -Name filesystem).Enabled)
            }
            $stateLogFolder = Join-Path -Path $TestDrive -ChildPath 'state-logs'
            Set-PSFLoggingProvider -Name filesystem -Enabled $true -Wait
            try {
                $null = & $scriptPath -LiteralPath $reportFolder -LogDirectory $stateLogFolder
            } finally {
                Set-PSFLoggingProvider -Name filesystem -Enabled $false -Wait
            }

            $states | Should-BeCollection @($false, $false)
        }
    }

    Context 'When the script runs in its own process' {
        It 'Has every message in the file after the process has ended' {
            $processLogFolder = Join-Path -Path $TestDrive -ChildPath 'process-logs'
            $shellPath = (Get-Process -Id $PID).Path
            $arguments = @(
                '-NoProfile', '-File', $scriptPath,
                '-LiteralPath', $reportFolder, '-LogDirectory', $processLogFolder
            )

            $null = & $shellPath @arguments
            $exitCode = $LASTEXITCODE
            $processRows = @(& $readLogLine -Folder $processLogFolder)

            $exitCode | Should-Be 0
            $processRows | Should-BeCollection -Count 2
        }
    }
}

Describe 'PSFramework''s own log after a block of tests' -Tag 'Integration' -Skip:(-not $frameworkLoads) {
    BeforeAll {
        # The own log goes to a folder of this test, so that the test can read what it received.
        $ownLogTarget = Join-Path -Path $TestDrive -ChildPath 'own-log-after-tests'
        $null = New-Item -Path $ownLogTarget -ItemType Directory
        $ownLogSetting = 'PSFramework.Logging.FileSystem.LogPath'
        $savedOwnLogPath = Get-PSFConfigValue -FullName $ownLogSetting
        $ownLogWasEnabled = (Get-PSFLoggingProvider -Name filesystem).Enabled
        Set-PSFConfig -FullName $ownLogSetting -Value $ownLogTarget
        try {
            # What a block of tests does: it disables the log, writes, and restores a log that was on.
            Set-PSFLoggingProvider -Name filesystem -Enabled $false -Wait
            Write-PSFMessage -Level Verbose -Message 'Written while the own log was off.'
            try {
                $null = Get-Item -LiteralPath (Join-Path -Path $ownLogTarget -ChildPath 'absent') -ErrorAction Stop
            } catch [System.Management.Automation.ItemNotFoundException] {
                # Windows PowerShell 5.1 writes only a message with an error record to the own log, so
                # this message has one. The code of the sample does not pass -ErrorRecord.
                Write-PSFMessage -Level Error -Message 'Failed while the own log was off.' -ErrorRecord $_ 3>$null
            }
            & $restoreOwnLog -WasEnabled $true
            # The log is on now. It gets the time to write what was left in the queue.
            Start-Sleep -Seconds 2
            Wait-PSFMessage
        } finally {
            Set-PSFLoggingProvider -Name filesystem -Enabled $false -Wait
            Set-PSFConfig -FullName $ownLogSetting -Value $savedOwnLogPath
            if ($ownLogWasEnabled) {
                Set-PSFLoggingProvider -Name filesystem -Enabled $true -Wait
            }
        }
        $ownLogText = @(Get-ChildItem -LiteralPath $ownLogTarget -File -Recurse |
                ForEach-Object { Get-Content -LiteralPath $_.FullName -Raw }) -join "`n"
    }

    It 'Has no message that a test wrote while the log was off' {
        $ownLogText.Contains('Written while the own log was off.') | Should-BeFalse
        $ownLogText.Contains('Failed while the own log was off.') | Should-BeFalse
    }
}

Describe 'The logging examples in CI' -Tag 'Integration' {
    It 'Have PSFramework available, so that they are not skipped' -Skip:($env:GITHUB_ACTIONS -ne 'true') {
        @(Get-Module -Name PSFramework -ListAvailable) | Should-NotBeNull
    }
}
