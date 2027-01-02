#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeDiscovery {
    $hasGit = [bool](Get-Command -Name git -CommandType Application -ErrorAction SilentlyContinue)
    $scannerCases = @(
        @{ Scanner = 'betterleaks' }
        @{ Scanner = 'gitleaks' }
        @{ Scanner = 'trufflehog' }
    )

    # In CI, the script downloads the real scanners and the tests run them. On a developer's
    # computer that is a choice: set CREDENTIAL_SCAN_INTEGRATION to 1.
    $inCi = $env:GITHUB_ACTIONS -eq 'true'
    $runRealScanners = $hasGit -and ($inCi -or $env:CREDENTIAL_SCAN_INTEGRATION -eq '1')

    # The workflow that the installer writes names the hash of the archive for a Linux runner.
    $processor = [System.Runtime.InteropServices.RuntimeInformation]::OSArchitecture.ToString()
    $onLinuxX64 = $IsLinux -and $processor -eq 'X64'
}

BeforeAll {
    $repositoryRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
    $scanScript = Join-Path -Path $repositoryRoot -ChildPath 'Tools/Invoke-CredentialScan.ps1'

    # The form of each scanner's output, and the rules that its probe has to report.
    $scannerFacts = @{
        betterleaks = @{ Family = 'better'; ProbeRules = 'generic-password', 'stripe-access-token' }
        gitleaks = @{ Family = 'leaks'; ProbeRules = 'github-pat', 'stripe-access-token' }
        trufflehog = @{ Family = 'hog'; ProbeRules = 'Github', 'Stripe' }
    }

    # A value that the stand-in gives as the raw text of a trufflehog finding. The script must
    # never write it.
    $rawValue = 'RAW-VALUE-THAT-MUST-NOT-APPEAR'

    # Runs git in a folder. The identity of the commits of a fixture comes from the environment
    # of this process, not from any git configuration.
    $invokeGit = {
        param([string]$Path, [string[]]$Arguments)

        $output = & git -C $Path @Arguments 2>&1 | ForEach-Object { "$_" }
        if ($LASTEXITCODE -ne 0) {
            throw "git $($Arguments -join ' ') failed in '$Path': $($output -join ' ')"
        }
    }

    # Writes a file in a repository and commits it.
    $addCommit = {
        param([string]$Path, [string]$FileName, [string[]]$Lines, [string]$Message)

        Set-Content -LiteralPath (Join-Path -Path $Path -ChildPath $FileName) -Value $Lines -Encoding ascii
        & $invokeGit -Path $Path -Arguments 'add', '-A'
        & $invokeGit -Path $Path -Arguments 'commit', '--quiet', '-m', $Message
    }

    # Creates a repository with one commit and returns its path.
    $newRepository = {
        $path = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid().ToString('N'))
        $null = New-Item -Path $path -ItemType Directory
        & $invokeGit -Path $path -Arguments 'init', '--quiet', '--initial-branch', 'main'
        & $addCommit -Path $path -FileName 'README.md' -Lines '# Fixture' -Message 'first'
        $path
    }

    # betterleaks names a value by its SHA-256. The stand-in has no value, so this script block
    # makes the fingerprint of a finding from its place.
    $getValueFingerprint = {
        param([string]$Text)

        $digest = [System.Security.Cryptography.SHA256]::HashData([System.Text.Encoding]::UTF8.GetBytes($Text))
        [System.Convert]::ToHexString($digest).ToLowerInvariant()
    }

    # One finding in the form that a scenario has.
    $newItem = {
        param([string]$Rule, [string]$File, [int]$Line, [string]$Commit)

        $fingerprint = "$($File):$($Rule):$Line"
        if ($Commit) {
            $fingerprint = "$($Commit):$fingerprint"
        }
        @{
            Rule = $Rule; File = $File; Line = $Line; Commit = $Commit; Fingerprint = $fingerprint
            ValueFingerprint = & $getValueFingerprint -Text $fingerprint
        }
    }

    # The scenario of a scan by a scanner that finds the probe and nothing else.
    $newScenario = {
        param([string]$Scanner)

        $facts = $scannerFacts[$Scanner]
        @{
            Family = $facts.Family
            RawValue = $rawValue
            Probe = @($facts.ProbeRules | ForEach-Object { & $newItem -Rule $_ -File 'probe.txt' -Line 1 })
            History = @()
            Files = @()
            Plain = @{ History = $null; Files = $null; ExitCode = $null }
            ExitCode = @{ Probe = $null; History = $null; Files = $null }
            # What the report of betterleaks says of a scan, and whether a report is written.
            State = 'complete'
            NoReport = $false
        }
    }

    # Writes a stand-in for a scanner and returns its path. It is a PowerShell script, so that it
    # runs on every system: it records how it was called, writes the findings that its scenario
    # names in the form of the scanner, and ends with the exit code of the scanner.
    $newStandIn = {
        param([hashtable]$Scenario)

        $folder = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid().ToString('N'))
        $null = New-Item -Path $folder -ItemType Directory
        $scenarioPath = Join-Path -Path $folder -ChildPath 'scenario.json'
        $Scenario | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $scenarioPath
        $standIn = @'
$folder = $PSScriptRoot
$scenario = Get-Content -LiteralPath (Join-Path -Path $folder -ChildPath 'scenario.json') -Raw | ConvertFrom-Json
$isProbe = (Split-Path -Path (Get-Location).Path -Leaf) -eq 'probe'
$source = if ($isProbe) { 'Probe' } elseif ($args[0] -eq 'git') { 'History' } else { 'Files' }
$excludeIndex = [array]::IndexOf($args, '--exclude-paths')
$excludeLines = if ($excludeIndex -ge 0) { @(Get-Content -LiteralPath $args[$excludeIndex + 1]) } else { @() }
# The stand-in records only the name before each value of the probe, not the value.
$probeNames = @()
if ($isProbe) {
    $probeNames = @(Get-Content -LiteralPath 'probe.txt' | ForEach-Object { ($_ -split '[:=]')[0].Trim() })
}
$configIndex = [array]::IndexOf($args, '--config')
$configName = if ($configIndex -ge 0) { Split-Path -Path $args[$configIndex + 1] -Leaf } else { '' }
$call = [ordered]@{
    Source = $source; Arguments = @($args); ExcludeLines = $excludeLines; ProbeNames = $probeNames
    Configuration = $configName
    Environment = @(Get-ChildItem -Path 'Env:BETTERLEAKS_*', 'Env:GITLEAKS_*' | ForEach-Object { $_.Name })
}
$callsPath = Join-Path -Path $folder -ChildPath 'calls.jsonl'
$call | ConvertTo-Json -Depth 4 -Compress | Add-Content -LiteralPath $callsPath

$items = @($scenario.$source)
$override = $scenario.ExitCode.$source
# A scan with the configuration that contains only the built-in rules is the second scan, which
# measures the configuration of the project. It reports what the scenario names under Plain.
if ($configName -eq 'built-in-rules.toml' -and $null -ne $scenario.Plain.$source) {
    $items = @($scenario.Plain.$source)
    $override = $scenario.Plain.ExitCode
}
if ($null -ne $override) {
    'the scanner could not run'
    exit $override
}

if ($scenario.Family -eq 'better') {
    if ($scenario.NoReport) {
        exit 0
    }
    $reportPath = $args[[array]::IndexOf($args, '--output') + 1]
    $found = @($items | ForEach-Object {
            $attributes = [ordered]@{ resource = 'fs.content' }
            $path = "./$($_.File)"
            if ($_.Commit) {
                $attributes = [ordered]@{ 'git.sha' = $_.Commit; resource = 'git.patch_content' }
                $path = $_.File
            }
            [ordered]@{
                rule_id = $_.Rule
                match = [ordered]@{ full = 'REDACTED'; value = 'REDACTED'; fingerprint = $_.ValueFingerprint }
                attributes = $attributes
                location = [ordered]@{ path = $path; start_line = $_.Line }
            }
        })
    $report = [ordered]@{ schema_version = '1'; findings = $found; scan = @{ state = $scenario.State } }
    ConvertTo-Json -InputObject $report -Depth 6 | Set-Content -LiteralPath $reportPath
    exit $(if ($items.Count -gt 0) { 3 } else { 0 })
}

if ($scenario.Family -eq 'leaks') {
    $reportPath = $args[[array]::IndexOf($args, '--report-path') + 1]
    $report = @($items | ForEach-Object {
            [ordered]@{
                RuleID = $_.Rule; File = $_.File; StartLine = $_.Line; Commit = $_.Commit
                Secret = 'REDACTED'; Fingerprint = $_.Fingerprint
            }
        })
    ConvertTo-Json -InputObject $report -Depth 4 | Set-Content -LiteralPath $reportPath
    exit $(if ($items.Count -gt 0) { 3 } else { 0 })
}

'{"level":"info-0","msg":"running source"}'
foreach ($item in $items) {
    $place = [ordered]@{ file = $item.File; line = $item.Line }
    if ($item.Commit) {
        $place.commit = $item.Commit
        $data = @{ Git = $place }
    } else {
        $data = @{ Filesystem = $place }
    }
    $finding = @{ SourceMetadata = @{ Data = $data }; DetectorName = $item.Rule; Raw = $scenario.RawValue }
    $finding | ConvertTo-Json -Depth 6 -Compress
}
exit $(if ($items.Count -gt 0) { 183 } else { 0 })
'@
        $path = Join-Path -Path $folder -ChildPath 'scanner.ps1'
        Set-Content -LiteralPath $path -Value $standIn -Encoding ascii
        $path
    }

    # The calls that a stand-in recorded.
    $getCalls = {
        param([string]$StandInPath)

        $callsPath = Join-Path -Path (Split-Path -Path $StandInPath -Parent) -ChildPath 'calls.jsonl'
        @(Get-Content -LiteralPath $callsPath | ForEach-Object { $_ | ConvertFrom-Json })
    }

    # Runs the scan and returns what it wrote and the error that ended it, if any.
    $invokeScan = {
        param([hashtable]$Parameters)

        $findings = [System.Collections.Generic.List[object]]::new()
        $leftOutPlaces = [System.Collections.Generic.List[string]]::new()
        $problem = $null
        $scanWarnings = $null
        $streams = @{ WarningVariable = 'scanWarnings'; WarningAction = 'SilentlyContinue'; Verbose = $true }
        try {
            # With -Verbose the scan names each place that a configuration omits.
            & $scanScript @Parameters @streams 4>&1 | ForEach-Object {
                if ($_ -isnot [System.Management.Automation.VerboseRecord]) {
                    $findings.Add($_)
                } elseif ($_.Message -like 'Omitted by *') {
                    $leftOutPlaces.Add($_.Message)
                }
            }
        } catch {
            $problem = $_
        }

        @{
            Findings = $findings.ToArray()
            Problem = $problem
            Warnings = @($scanWarnings | ForEach-Object { "$_" })
            LeftOutPlaces = $leftOutPlaces.ToArray()
        }
    }

    # Runs the scan of a repository with a stand-in for the scanner.
    $invokeStandInScan = {
        param([string]$Scanner, [string]$Repository, [string]$StandIn)

        & $invokeScan -Parameters @{ Scanner = $Scanner; RepositoryPath = $Repository; ScannerPath = $StandIn }
    }

    # Puts environment variables back as a table of names and values has them. The script block
    # removes a name whose value is $null: [System.Environment]::SetEnvironmentVariable() with $null
    # leaves a variable with an empty value on PowerShell 7.6.
    $restoreEnvironment = {
        param([hashtable]$Saved)

        foreach ($name in $Saved.Keys) {
            if ($null -eq $Saved[$name]) {
                Remove-Item -LiteralPath "Env:$name" -ErrorAction SilentlyContinue
            } else {
                Set-Item -LiteralPath "Env:$name" -Value $Saved[$name]
            }
        }
    }

    $identityNames = 'GIT_AUTHOR_NAME', 'GIT_AUTHOR_EMAIL', 'GIT_COMMITTER_NAME', 'GIT_COMMITTER_EMAIL'
    $savedIdentity = @{}
    foreach ($name in $identityNames) {
        $savedIdentity[$name] = [System.Environment]::GetEnvironmentVariable($name)
    }
    $env:GIT_AUTHOR_NAME = 'Fixture'
    $env:GIT_AUTHOR_EMAIL = 'fixture@example.invalid'
    $env:GIT_COMMITTER_NAME = 'Fixture'
    $env:GIT_COMMITTER_EMAIL = 'fixture@example.invalid'
}

AfterAll {
    & $restoreEnvironment -Saved $savedIdentity
}

Describe 'Invoke-CredentialScan.ps1' -Tag 'Unit' -Skip:(-not $hasGit) {
    Context 'When the scan finds nothing in the repository' {
        It 'Writes only that nothing is left out, and does not fail, for <Scanner>' -ForEach $scannerCases {
            $repository = & $newRepository
            $standIn = & $newStandIn -Scenario (& $newScenario -Scanner $Scanner)

            $result = & $invokeStandInScan -Scanner $Scanner -Repository $repository -StandIn $standIn

            $result.Problem | Should-BeNull
            $result.Findings.Count | Should-Be 0
            $result.Warnings | Should-BeCollection -Count 1
            $result.Warnings[0] | Should-Be 'Omitted from this scan: nothing.'
        }

        It 'Scans the probe, then the history, then the files for <Scanner>' -ForEach $scannerCases {
            $repository = & $newRepository
            $standIn = & $newStandIn -Scenario (& $newScenario -Scanner $Scanner)

            $null = & $invokeStandInScan -Scanner $Scanner -Repository $repository -StandIn $standIn
            $calls = & $getCalls -StandInPath $standIn

            $calls | Should-BeCollection -Count 3
            $calls[0].Source | Should-Be 'Probe'
            $calls[1].Source | Should-Be 'History'
            $calls[2].Source | Should-Be 'Files'
        }

        It 'Plants four values of each form in the probe' {
            # A scanner omits a random value now and then, so one value of a form is a probe that
            # fails at random.
            $repository = & $newRepository
            $standIn = & $newStandIn -Scenario (& $newScenario -Scanner 'trufflehog')

            $null = & $invokeStandInScan -Scanner 'trufflehog' -Repository $repository -StandIn $standIn
            $names = @((& $getCalls -StandInPath $standIn)[0].ProbeNames)

            $names | Should-BeCollection -Count 12
            $counts = @($names | Group-Object | Sort-Object -Property Name |
                    ForEach-Object { "$($_.Name) $($_.Count)" })
            $counts | Should-BeCollection -Count 3
            $counts[0] | Should-Be 'key 4'
            $counts[1] | Should-Be 'password 4'
            $counts[2] | Should-Be 'token 4'
        }

        It 'Gives <Scanner> the option <Required> and not <Forbidden>' -ForEach @(
            # A value stays out of the output, and none is sent to a service.
            @{ Scanner = 'betterleaks'; Required = '--redact'; Forbidden = '--validate' }
            @{ Scanner = 'betterleaks'; Required = '--validate=false'; Forbidden = '--analyze' }
            @{ Scanner = 'betterleaks'; Required = '--analyze=false'; Forbidden = '--status' }
            @{ Scanner = 'gitleaks'; Required = '--redact'; Forbidden = '--verbose' }
            @{ Scanner = 'trufflehog'; Required = '--no-verification'; Forbidden = '--results' }
            # A finding has another exit code than a failure.
            @{ Scanner = 'betterleaks'; Required = '--exit-code'; Forbidden = '--verbose' }
            @{ Scanner = 'gitleaks'; Required = '--exit-code'; Forbidden = '--validation' }
            # A marker on a line does not omit the line.
            @{ Scanner = 'betterleaks'; Required = '--no-allow-signatures'; Forbidden = '--allow-signature' }
            @{ Scanner = 'gitleaks'; Required = '--ignore-gitleaks-allow'; Forbidden = '--enable-rule' }
            @{ Scanner = 'trufflehog'; Required = '--no-ignore-tag'; Forbidden = '--no-no-ignore-tag' }
            @{ Scanner = 'trufflehog'; Required = '--fail'; Forbidden = '--github-actions' }
            @{ Scanner = 'trufflehog'; Required = '--fail-on-scan-errors'; Forbidden = '--no-fail' }
        ) {
            $repository = & $newRepository
            $standIn = & $newStandIn -Scenario (& $newScenario -Scanner $Scanner)

            $null = & $invokeStandInScan -Scanner $Scanner -Repository $repository -StandIn $standIn
            $calls = & $getCalls -StandInPath $standIn

            $calls | Should-All { $_.Arguments -contains $Required }
            $calls | Should-All { $_.Arguments -notcontains $Forbidden }
        }

        It 'Asks betterleaks for what a merge commit added, in the scan of the history only' {
            # betterleaks 2 reads the patch of a merge commit only with --include merges.
            $repository = & $newRepository
            $standIn = & $newStandIn -Scenario (& $newScenario -Scanner 'betterleaks')

            $null = & $invokeStandInScan -Scanner 'betterleaks' -Repository $repository -StandIn $standIn
            $calls = & $getCalls -StandInPath $standIn

            $history = @($calls[1].Arguments)
            $history[0] | Should-Be 'git'
            $history[[array]::IndexOf($history, '--include') + 1] | Should-Be 'merges'
            @($calls[0].Arguments) -contains '--include' | Should-BeFalse
            @($calls[2].Arguments) -contains '--include' | Should-BeFalse
        }

        It 'Gives betterleaks every item of the repository but .git in the scan of the files' {
            # betterleaks 2 reads a .git folder as files, and has no option that omits a path.
            $repository = & $newRepository
            $null = New-Item -Path (Join-Path -Path $repository -ChildPath 'src') -ItemType Directory
            Set-Content -LiteralPath (Join-Path -Path $repository -ChildPath '.hidden') -Value 'x' -Encoding ascii
            $standIn = & $newStandIn -Scenario (& $newScenario -Scanner 'betterleaks')

            $null = & $invokeStandInScan -Scanner 'betterleaks' -Repository $repository -StandIn $standIn
            $files = @((& $getCalls -StandInPath $standIn)[2].Arguments)

            $files[0] | Should-Be 'fs'
            $targets = @($files[1..3] | Sort-Object)
            $targets -join ' ' | Should-Be './.hidden ./README.md ./src'
            $files[4] | Should-Be '--exit-code'
        }

        It 'Does not run the file scan of betterleaks in a repository that contains nothing but .git' {
            # Without a path betterleaks would scan the folder, .git included.
            $repository = & $newRepository
            Remove-Item -LiteralPath (Join-Path -Path $repository -ChildPath 'README.md')
            $standIn = & $newStandIn -Scenario (& $newScenario -Scanner 'betterleaks')

            $result = & $invokeStandInScan -Scanner 'betterleaks' -Repository $repository -StandIn $standIn
            $sources = @((& $getCalls -StandInPath $standIn) | ForEach-Object { $_.Source })

            $result.Problem | Should-BeNull
            $sources -join ',' | Should-Be 'Probe,History'
        }

        It 'Runs <Scanner> without the environment variables that it reads, and puts them back' -ForEach @(
            @{
                Scanner = 'betterleaks'
                Names = 'BETTERLEAKS_CONFIG', 'BETTERLEAKS_IGNORE_FILE', 'BETTERLEAKS_VALIDATE'
            }
            @{ Scanner = 'gitleaks'; Names = 'GITLEAKS_CONFIG', 'GITLEAKS_CONFIG_TOML' }
        ) {
            # A configuration or an ignore file that reaches the scanner this way is in no count of
            # the scan.
            $repository = & $newRepository
            $standIn = & $newStandIn -Scenario (& $newScenario -Scanner $Scanner)
            $saved = @{}
            foreach ($name in $Names) {
                $saved[$name] = [System.Environment]::GetEnvironmentVariable($name)
                Set-Item -LiteralPath "Env:$name" -Value "set-by-the-test-$name"
            }
            try {
                $result = & $invokeStandInScan -Scanner $Scanner -Repository $repository -StandIn $standIn
                $after = @($Names | ForEach-Object { [System.Environment]::GetEnvironmentVariable($_) })
            } finally {
                & $restoreEnvironment -Saved $saved
            }
            $calls = & $getCalls -StandInPath $standIn

            $result.Problem | Should-BeNull
            $calls | Should-BeCollection -Count 3
            # The script takes away the variables of the scanner that runs, and no others.
            $prefix = "$($Scanner.ToUpperInvariant())_*"
            $calls | Should-All { @($_.Environment | Where-Object { $_ -like $prefix }).Count -eq 0 }
            $after -join ',' | Should-Be (($Names | ForEach-Object { "set-by-the-test-$_" }) -join ',')
        }

        It 'Fails for gitleaks when IgnorePath names a file and the root has a .gitleaksignore too' {
            # gitleaks applies both files, and the scan counts the entries of one.
            $repository = & $newRepository
            $rootIgnorePath = Join-Path -Path $repository -ChildPath '.gitleaksignore'
            Set-Content -LiteralPath $rootIgnorePath -Value 'old.txt:generic-api-key:1' -Encoding ascii
            $otherIgnorePath = Join-Path -Path $TestDrive -ChildPath "$([guid]::NewGuid().ToString('N')).txt"
            Set-Content -LiteralPath $otherIgnorePath -Value '# Nothing is left out.' -Encoding ascii
            $standIn = & $newStandIn -Scenario (& $newScenario -Scanner 'gitleaks')
            $parameters = @{ Scanner = 'gitleaks'; RepositoryPath = $repository; ScannerPath = $standIn }
            $parameters['IgnorePath'] = $otherIgnorePath

            $result = & $invokeScan -Parameters $parameters
            $callsPath = Join-Path -Path (Split-Path -Path $standIn -Parent) -ChildPath 'calls.jsonl'

            # The message names the file in the root two times: as the file that gitleaks applies, and
            # as the file whose entries the scan would not count.
            $expected = '*gitleaks also applies*.gitleaksignore*would not count what*.gitleaksignore* omits.*'
            $result.Problem.Exception.Message | Should-BeLikeString $expected
            Test-Path -LiteralPath $callsPath | Should-BeFalse
        }

        It 'Runs <Scanner> when IgnorePath names <Case>' -ForEach @(
            @{ Scanner = 'gitleaks'; Case = 'the file in the root itself'; RootFile = $true; InRoot = $true }
            @{ Scanner = 'gitleaks'; Case = 'a file, with none in the root'; RootFile = $false; InRoot = $false }
            @{ Scanner = 'betterleaks'; Case = 'a file, with one in the root'; RootFile = $true; InRoot = $false }
        ) {
            # betterleaks never loads an ignore file by itself, so its root file is not applied.
            $repository = & $newRepository
            $name = ".${Scanner}ignore"
            $rootIgnorePath = Join-Path -Path $repository -ChildPath $name
            if ($RootFile) {
                Set-Content -LiteralPath $rootIgnorePath -Value '# Nothing is left out.' -Encoding ascii
            }
            $otherIgnorePath = Join-Path -Path $TestDrive -ChildPath "$([guid]::NewGuid().ToString('N')).txt"
            Set-Content -LiteralPath $otherIgnorePath -Value '# Nothing is left out.' -Encoding ascii
            $standIn = & $newStandIn -Scenario (& $newScenario -Scanner $Scanner)
            $parameters = @{ Scanner = $Scanner; RepositoryPath = $repository; ScannerPath = $standIn }
            $parameters['IgnorePath'] = if ($InRoot) { $rootIgnorePath } else { $otherIgnorePath }

            $result = & $invokeScan -Parameters $parameters

            $result.Problem | Should-BeNull
        }

        It 'Scans the repository that contains the script when no path is given' {
            $repository = & $newRepository
            $scriptFolder = Join-Path -Path $repository -ChildPath '.github/scripts'
            $null = New-Item -Path $scriptFolder -ItemType Directory
            $copy = Join-Path -Path $scriptFolder -ChildPath 'Invoke-CredentialScan.ps1'
            Copy-Item -LiteralPath $scanScript -Destination $copy
            $standIn = & $newStandIn -Scenario (& $newScenario -Scanner 'gitleaks')

            $streams = @{ WarningVariable = 'copyWarnings'; WarningAction = 'SilentlyContinue' }
            $null = & $copy -Scanner gitleaks -ScannerPath $standIn @streams

            (& $getCalls -StandInPath $standIn) | Should-BeCollection -Count 3
            @($copyWarnings | ForEach-Object { "$_" }) -join '; ' | Should-Be 'Omitted from this scan: nothing.'
        }
    }

    Context 'When the scan reports a value' {
        It 'Writes one object for each finding of <Scanner> and then fails' -ForEach $scannerCases {
            $repository = & $newRepository
            $rules = $scannerFacts[$Scanner].ProbeRules
            $commit = 'a' * 40
            $scenario = & $newScenario -Scanner $Scanner
            $scenario.History = @(& $newItem -Rule $rules[0] -File 'old.txt' -Line 3 -Commit $commit)
            $scenario.Files = @(& $newItem -Rule $rules[1] -File 'now.txt' -Line 7)
            $standIn = & $newStandIn -Scenario $scenario

            $result = & $invokeStandInScan -Scanner $Scanner -Repository $repository -StandIn $standIn

            $result.Findings | Should-BeCollection -Count 2
            $result.Findings[0] | Should-HaveType 'PowerShellStandards.CredentialFinding'
            $result.Findings[0].Scanner | Should-Be $Scanner
            $result.Findings[0].Source | Should-Be 'History'
            $result.Findings[0].Rule | Should-Be $rules[0]
            $result.Findings[0].File | Should-Be 'old.txt'
            $result.Findings[0].Line | Should-Be 3
            $result.Findings[0].Commit | Should-Be $commit
            # The fingerprint is the line that the ignore file of the scanner takes: a place for
            # gitleaks and trufflehog, and the SHA-256 of the value for betterleaks.
            $oldFingerprint = "$($commit):old.txt:$($rules[0]):3"
            $nowFingerprint = "now.txt:$($rules[1]):7"
            if ($Scanner -eq 'betterleaks') {
                $oldFingerprint = & $getValueFingerprint -Text $oldFingerprint
                $nowFingerprint = & $getValueFingerprint -Text $nowFingerprint
            }
            $result.Findings[0].Fingerprint | Should-Be $oldFingerprint
            $result.Findings[1].Source | Should-Be 'Files'
            $result.Findings[1].File | Should-Be 'now.txt'
            $result.Findings[1].Commit | Should-BeEmptyString
            $result.Findings[1].Fingerprint | Should-Be $nowFingerprint
            $result.Problem.Exception.Message | Should-BeLikeString "*$Scanner reported 2 value(s)*"
            $result.Problem.Exception.Message | Should-BeLikeString "*Fingerprint: $nowFingerprint*"
        }

        It 'Never writes the value that trufflehog found' {
            $repository = & $newRepository
            $scenario = & $newScenario -Scanner 'trufflehog'
            $scenario.Files = @(& $newItem -Rule 'Github' -File 'now.txt' -Line 7)
            $standIn = & $newStandIn -Scenario $scenario

            $result = & $invokeStandInScan -Scanner 'trufflehog' -Repository $repository -StandIn $standIn

            $result.Findings | Should-BeCollection -Count 1
            ($result.Findings | ConvertTo-Json -Depth 4) | Should-NotBeLikeString "*$rawValue*"
            $result.Problem.Exception.Message | Should-NotBeLikeString "*$rawValue*"
        }
    }

    Context 'When the scan cannot be trusted' {
        It 'Fails when <Scanner> finds only one value of the probe' -ForEach $scannerCases {
            $repository = & $newRepository
            $rules = $scannerFacts[$Scanner].ProbeRules
            $scenario = & $newScenario -Scanner $Scanner
            $scenario.Probe = @(& $newItem -Rule $rules[0] -File 'probe.txt' -Line 1)
            $standIn = & $newStandIn -Scenario $scenario

            $result = & $invokeStandInScan -Scanner $Scanner -Repository $repository -StandIn $standIn

            $result.Problem.Exception.Message | Should-BeLikeString "*probe reported $($rules[0])*has to report*"
            (& $getCalls -StandInPath $standIn) | Should-BeCollection -Count 1
        }

        It 'Fails when the probe finds nothing at all' {
            $repository = & $newRepository
            $scenario = & $newScenario -Scanner 'trufflehog'
            $scenario.Probe = @()
            $standIn = & $newStandIn -Scenario $scenario

            $result = & $invokeStandInScan -Scanner 'trufflehog' -Repository $repository -StandIn $standIn

            $result.Problem.Exception.Message | Should-BeLikeString '*probe reported nothing*'
        }

        It 'Fails when <Scanner> cannot scan the <Source>, and still runs the other scan' -ForEach @(
            @{ Scanner = 'gitleaks'; Source = 'History' }
            @{ Scanner = 'gitleaks'; Source = 'Files' }
            @{ Scanner = 'trufflehog'; Source = 'History' }
            @{ Scanner = 'betterleaks'; Source = 'Files' }
        ) {
            $repository = & $newRepository
            $scenario = & $newScenario -Scanner $Scanner
            $scenario.ExitCode[$Source] = 1
            $standIn = & $newStandIn -Scenario $scenario

            $result = & $invokeStandInScan -Scanner $Scanner -Repository $repository -StandIn $standIn

            $expected = "*scan of the $($Source.ToLowerInvariant()) failed. Exit code 1*"
            $result.Problem.Exception.Message | Should-BeLikeString $expected
            (& $getCalls -StandInPath $standIn) | Should-BeCollection -Count 3
            # What a failed scan omits is not known, so the script does not say that the scan
            # omitted nothing.
            $result.Warnings.Count | Should-Be 0
        }

        It 'Fails when the scanner cannot scan the probe' {
            $repository = & $newRepository
            $scenario = & $newScenario -Scanner 'gitleaks'
            $scenario.ExitCode.Probe = 1
            $standIn = & $newStandIn -Scenario $scenario

            $result = & $invokeStandInScan -Scanner 'gitleaks' -Repository $repository -StandIn $standIn

            $expected = '*scan of the probe failed. Exit code 1*'
            $result.Problem.Exception.Message | Should-BeLikeString $expected
        }

        It 'Fails when <Scanner> ends as for a finding and none can be read in its <Where>' -ForEach @(
            @{ Scanner = 'betterleaks'; Source = 'History'; ExitCode = 3; Where = 'report' }
            @{ Scanner = 'gitleaks'; Source = 'Files'; ExitCode = 3; Where = 'report' }
            @{ Scanner = 'trufflehog'; Source = 'History'; ExitCode = 183; Where = 'output' }
        ) {
            $repository = & $newRepository
            $scenario = & $newScenario -Scanner $Scanner
            $scenario.ExitCode[$Source] = $ExitCode
            $standIn = & $newStandIn -Scenario $scenario

            $result = & $invokeStandInScan -Scanner $Scanner -Repository $repository -StandIn $standIn

            $word = $Source.ToLowerInvariant()
            $expected = "*scan of the $word failed*exit code for a finding*$Where has none*"
            $result.Problem.Exception.Message | Should-BeLikeString $expected
            $result.Findings.Count | Should-Be 0
        }

        It 'Fails when the report of betterleaks says that the scan is incomplete' {
            $repository = & $newRepository
            $scenario = & $newScenario -Scanner 'betterleaks'
            $scenario.State = 'incomplete'
            $standIn = & $newStandIn -Scenario $scenario

            $result = & $invokeStandInScan -Scanner 'betterleaks' -Repository $repository -StandIn $standIn

            $expected = "*scan of the probe failed*state of the scan as 'incomplete'*"
            $result.Problem.Exception.Message | Should-BeLikeString $expected
        }

        It 'Fails when betterleaks ends without a finding and without a report' {
            $repository = & $newRepository
            $scenario = & $newScenario -Scanner 'betterleaks'
            $scenario.NoReport = $true
            $standIn = & $newStandIn -Scenario $scenario

            $result = & $invokeStandInScan -Scanner 'betterleaks' -Repository $repository -StandIn $standIn

            $result.Problem.Exception.Message | Should-BeLikeString '*scan of the probe failed*wrote no report*'
        }

        It 'Fails on a clone that does not have the whole history' {
            $repository = & $newRepository
            & $addCommit -Path $repository -FileName 'second.txt' -Lines 'second' -Message 'second'
            $shallow = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid().ToString('N'))
            $source = 'file://' + $repository.Replace('\', '/')
            & $invokeGit -Path $TestDrive -Arguments 'clone', '--quiet', '--depth', '1', $source, $shallow
            $standIn = & $newStandIn -Scenario (& $newScenario -Scanner 'gitleaks')

            $result = & $invokeStandInScan -Scanner 'gitleaks' -Repository $shallow -StandIn $standIn

            $expected = '*does not have the whole history*fetch-depth: 0*'
            $result.Problem.Exception.Message | Should-BeLikeString $expected
        }

        It 'Fails for a folder that is not in a repository' {
            $folder = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid().ToString('N'))
            $null = New-Item -Path $folder -ItemType Directory
            $standIn = & $newStandIn -Scenario (& $newScenario -Scanner 'gitleaks')

            $result = & $invokeStandInScan -Scanner 'gitleaks' -Repository $folder -StandIn $standIn

            $expected = '*git gave no work tree to scan for*Give a folder in the work tree*git wrote: ?*'
            $result.Problem.Exception.Message | Should-BeLikeString $expected
        }

        It 'Says what git wrote for a repository that has no work tree' {
            $bare = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid().ToString('N'))
            & $invokeGit -Path $TestDrive -Arguments 'init', '--quiet', '--bare', $bare
            $standIn = & $newStandIn -Scenario (& $newScenario -Scanner 'gitleaks')

            $result = & $invokeStandInScan -Scanner 'gitleaks' -Repository $bare -StandIn $standIn

            # The folder is a repository, so the message must not say that it is none. The line of git
            # names the work tree, which is the cause.
            $result.Problem.Exception.Message | Should-BeLikeString '*git gave no work tree to scan for*'
            $result.Problem.Exception.Message | Should-BeLikeString '*or correct what git reports. git wrote: ?*'
            $result.Problem.Exception.Message | Should-NotBeLikeString '*not inside a git repository*'
        }

        It 'Says what to do when git is not installed' {
            $repository = & $newRepository
            $standIn = & $newStandIn -Scenario (& $newScenario -Scanner 'gitleaks')
            $emptyFolder = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid().ToString('N'))
            $null = New-Item -Path $emptyFolder -ItemType Directory
            $savedPath = $env:PATH
            try {
                $env:PATH = $emptyFolder
                $result = & $invokeStandInScan -Scanner 'gitleaks' -Repository $repository -StandIn $standIn
            } finally {
                $env:PATH = $savedPath
            }

            $expected = 'git was not found.*Install git, or add its folder to PATH.'
            $result.Problem.Exception.Message | Should-BeLikeString $expected
        }
    }

    Context 'The configuration and the ignore file' {
        It 'Passes <ConfigFile> and <IgnoreFile> of the repository to <Scanner>' -ForEach @(
            @{
                Scanner = 'betterleaks'
                ConfigFile = '.betterleaks.toml'
                IgnoreFile = '.betterleaksignore'
                IgnoreOption = '--ignore-file'
            }
            @{
                Scanner = 'gitleaks'
                ConfigFile = '.gitleaks.toml'
                IgnoreFile = '.gitleaksignore'
                IgnoreOption = '--gitleaks-ignore-path'
            }
        ) {
            $repository = & $newRepository
            $configPath = Join-Path -Path $repository -ChildPath $ConfigFile
            $ignorePath = Join-Path -Path $repository -ChildPath $IgnoreFile
            Set-Content -LiteralPath $configPath -Value '[extend]', 'useDefault = true' -Encoding ascii
            Set-Content -LiteralPath $ignorePath -Value '# nothing' -Encoding ascii
            $standIn = & $newStandIn -Scenario (& $newScenario -Scanner $Scanner)

            $null = & $invokeStandInScan -Scanner $Scanner -Repository $repository -StandIn $standIn
            $calls = & $getCalls -StandInPath $standIn

            $calls | Should-BeCollection -Count 3
            foreach ($call in $calls) {
                $arguments = @($call.Arguments)
                $givenConfig = $arguments[[array]::IndexOf($arguments, '--config') + 1]
                $givenIgnore = $arguments[[array]::IndexOf($arguments, $IgnoreOption) + 1]
                $givenConfig | Should-Be (Convert-Path -LiteralPath $configPath)
                $givenIgnore | Should-Be (Convert-Path -LiteralPath $ignorePath)
            }
        }

        It 'Passes neither option to <Scanner> when the repository has neither file' -ForEach @(
            @{ Scanner = 'betterleaks'; IgnoreOption = '--ignore-file' }
            @{ Scanner = 'gitleaks'; IgnoreOption = '--gitleaks-ignore-path' }
        ) {
            $repository = & $newRepository
            $standIn = & $newStandIn -Scenario (& $newScenario -Scanner $Scanner)

            $null = & $invokeStandInScan -Scanner $Scanner -Repository $repository -StandIn $standIn
            $calls = & $getCalls -StandInPath $standIn

            $calls | Should-All { $_.Arguments -notcontains '--config' }
            $calls | Should-All { $_.Arguments -notcontains $IgnoreOption }
        }

        It 'Fails for <Entry> in .betterleaksignore, which betterleaks does not read' -ForEach @(
            @{ Entry = 'a fingerprint of betterleaks 1'; Line = ('a' * 40) + ':old.txt:generic-password:3' }
            @{ Entry = 'a digest with a prefix'; Line = 'sha256:' + ('a' * 64) }
            @{ Entry = 'a digest with a comment after it'; Line = ('a' * 64) + ' # a test password' }
            @{ Entry = 'a digest that is too short'; Line = 'a' * 63 }
        ) {
            # betterleaks 2 passes over such a line with a warning, and the finding that the line
            # was written for comes back.
            $repository = & $newRepository
            $ignorePath = Join-Path -Path $repository -ChildPath '.betterleaksignore'
            Set-Content -LiteralPath $ignorePath -Value '# Read', ('b' * 64), $Line -Encoding ascii
            $standIn = & $newStandIn -Scenario (& $newScenario -Scanner 'betterleaks')

            $result = & $invokeStandInScan -Scanner 'betterleaks' -Repository $repository -StandIn $standIn
            $callsPath = Join-Path -Path (Split-Path -Path $standIn -Parent) -ChildPath 'calls.jsonl'

            $expected = '*betterleaks does not read line 3 of .betterleaksignore*SHA-256 of a value*'
            $result.Problem.Exception.Message | Should-BeLikeString $expected
            Test-Path -LiteralPath $callsPath | Should-BeFalse
        }

        It 'Reads a digest in capital letters in .betterleaksignore' {
            $repository = & $newRepository
            $ignorePath = Join-Path -Path $repository -ChildPath '.betterleaksignore'
            Set-Content -LiteralPath $ignorePath -Value ('AB' * 32) -Encoding ascii
            $standIn = & $newStandIn -Scenario (& $newScenario -Scanner 'betterleaks')

            $result = & $invokeStandInScan -Scanner 'betterleaks' -Repository $repository -StandIn $standIn

            $result.Problem | Should-BeNull
        }

        It 'Fails when the <Parameter> that the caller names does not exist' -ForEach @(
            @{ Parameter = 'ConfigPath'; Word = 'configuration' }
            @{ Parameter = 'IgnorePath'; Word = 'ignore' }
        ) {
            $repository = & $newRepository
            $standIn = & $newStandIn -Scenario (& $newScenario -Scanner 'gitleaks')
            $parameters = @{ Scanner = 'gitleaks'; RepositoryPath = $repository; ScannerPath = $standIn }
            $parameters[$Parameter] = Join-Path -Path $repository -ChildPath 'absent.file'

            $result = & $invokeScan -Parameters $parameters

            $result.Problem.Exception.Message | Should-BeLikeString "*The $Word file*does not exist*"
        }

        It 'Leaves the .git folder and the paths of the project out of every trufflehog scan' {
            $repository = & $newRepository
            $excludePath = Join-Path -Path $repository -ChildPath '.trufflehog-exclude.txt'
            Set-Content -LiteralPath $excludePath -Value '# Generated output', '^out/', '' -Encoding ascii
            $standIn = & $newStandIn -Scenario (& $newScenario -Scanner 'trufflehog')

            $null = & $invokeStandInScan -Scanner 'trufflehog' -Repository $repository -StandIn $standIn
            $calls = & $getCalls -StandInPath $standIn

            $calls | Should-BeCollection -Count 3
            foreach ($call in $calls) {
                $lines = @($call.ExcludeLines)
                $lines | Should-BeCollection -Count 2
                '.git/config' | Should-MatchString $lines[0]
                'src/.git/config' | Should-MatchString $lines[0]
                'src/legit/config' | Should-NotMatchString $lines[0]
                $lines[1] | Should-Be '^out/'
            }
        }

        It 'Leaves out a finding of trufflehog whose fingerprint is in .trufflehogignore' {
            $repository = & $newRepository
            $commit = 'b' * 40
            $ignorePath = Join-Path -Path $repository -ChildPath '.trufflehogignore'
            $ignoreLines = '# A placeholder in a test', "$($commit):old.txt:Github:3"
            Set-Content -LiteralPath $ignorePath -Value $ignoreLines -Encoding ascii
            $scenario = & $newScenario -Scanner 'trufflehog'
            $scenario.History = @(
                & $newItem -Rule 'Github' -File 'old.txt' -Line 3 -Commit $commit
                & $newItem -Rule 'Stripe' -File 'old.txt' -Line 4 -Commit $commit
            )
            $standIn = & $newStandIn -Scenario $scenario

            $result = & $invokeStandInScan -Scanner 'trufflehog' -Repository $repository -StandIn $standIn

            $result.Findings | Should-BeCollection -Count 1
            $result.Findings[0].Fingerprint | Should-Be "$($commit):old.txt:Stripe:4"
        }

        It 'Gives a trufflehog finding in a file its path from the root of the repository' {
            $repository = & $newRepository
            $absolute = Join-Path -Path (Convert-Path -LiteralPath $repository) -ChildPath 'src/now.txt'
            $scenario = & $newScenario -Scanner 'trufflehog'
            $scenario.Files = @(
                & $newItem -Rule 'Github' -File $absolute -Line 7
                & $newItem -Rule 'Stripe' -File './other.txt' -Line 2
            )
            $standIn = & $newStandIn -Scenario $scenario

            $result = & $invokeStandInScan -Scanner 'trufflehog' -Repository $repository -StandIn $standIn

            $result.Findings | Should-BeCollection -Count 2
            $result.Findings[0].Fingerprint | Should-Be 'src/now.txt:Github:7'
            $result.Findings[1].Fingerprint | Should-Be 'other.txt:Stripe:2'
        }
    }

    Context 'What the project leaves out of the scan' {
        It 'Leaves nothing out when <Scanner> has no ignore file and no configuration' -ForEach $scannerCases {
            $repository = & $newRepository
            $standIn = & $newStandIn -Scenario (& $newScenario -Scanner $Scanner)

            $result = & $invokeStandInScan -Scanner $Scanner -Repository $repository -StandIn $standIn

            $result.Warnings | Should-BeCollection -Count 1
            $result.Warnings[0] | Should-Be 'Omitted from this scan: nothing.'
        }

        It 'Leaves out what <Scanner> reports in a worktree inside the repository' -ForEach $scannerCases {
            $repository = & $newRepository
            $worktree = 'worktree', 'add', '--quiet', '--detach', '.claude/worktrees/one'
            & $invokeGit -Path $repository -Arguments $worktree
            $scenario = & $newScenario -Scanner $Scanner
            $scenario.Files = @(& $newItem -Rule 'github-pat' -File '.claude/worktrees/one/README.md' -Line 1)
            $standIn = & $newStandIn -Scenario $scenario

            $result = & $invokeStandInScan -Scanner $Scanner -Repository $repository -StandIn $standIn

            $result.Problem | Should-BeNull
            $result.Findings | Should-BeCollection -Count 0
            $result.Warnings | Should-BeCollection -Count 1
            $expected = 'Omitted from this scan: the files of the worktree(s) in .claude/worktrees/one,*'
            $result.Warnings[0] | Should-BeLikeString $expected
        }

        It 'Leaves out what <Scanner> reports in a worktree whose branch has a commit' -ForEach $scannerCases {
            $repository = & $newRepository
            $worktree = 'worktree', 'add', '--quiet', '-b', 'topic', '.claude/worktrees/one'
            & $invokeGit -Path $repository -Arguments $worktree
            $worktreePath = Join-Path -Path $repository -ChildPath '.claude/worktrees/one'
            & $addCommit -Path $worktreePath -FileName 'notes.txt' -Lines 'notes' -Message 'in the worktree'
            $scenario = & $newScenario -Scanner $Scanner
            $scenario.Files = @(& $newItem -Rule 'github-pat' -File '.claude/worktrees/one/notes.txt' -Line 1)
            $standIn = & $newStandIn -Scenario $scenario

            $result = & $invokeStandInScan -Scanner $Scanner -Repository $repository -StandIn $standIn

            $result.Problem | Should-BeNull
            $result.Findings | Should-BeCollection -Count 0
            $result.Warnings[0] | Should-BeLikeString '*the files of the worktree(s) in .claude/worktrees/one,*'
        }

        It 'Still reports what <Scanner> finds in a worktree whose commit is in no branch' -ForEach $scannerCases {
            # Only the HEAD of this worktree reaches its commit. A scanner that reads a clone of
            # the repository does not get that commit, so the file scan keeps the folder.
            $repository = & $newRepository
            $worktree = 'worktree', 'add', '--quiet', '--detach', '.claude/worktrees/one'
            & $invokeGit -Path $repository -Arguments $worktree
            $worktreePath = Join-Path -Path $repository -ChildPath '.claude/worktrees/one'
            & $addCommit -Path $worktreePath -FileName 'notes.txt' -Lines 'notes' -Message 'in the worktree'
            $scenario = & $newScenario -Scanner $Scanner
            $scenario.Files = @(& $newItem -Rule 'github-pat' -File '.claude/worktrees/one/notes.txt' -Line 1)
            $standIn = & $newStandIn -Scenario $scenario

            $result = & $invokeStandInScan -Scanner $Scanner -Repository $repository -StandIn $standIn

            $result.Findings | Should-BeCollection -Count 1
            $result.Findings[0].File | Should-Be '.claude/worktrees/one/notes.txt'
            $result.Problem.Exception.Message | Should-BeLikeString "*$Scanner reported 1 value(s)*"
            $result.Warnings | Should-All { $_ -notlike '*worktree*' }
        }

        It 'Leaves out what <Scanner> reports in a worktree whose commit a tag has' -ForEach $scannerCases {
            $repository = & $newRepository
            $worktree = 'worktree', 'add', '--quiet', '--detach', '.claude/worktrees/one'
            & $invokeGit -Path $repository -Arguments $worktree
            $worktreePath = Join-Path -Path $repository -ChildPath '.claude/worktrees/one'
            & $addCommit -Path $worktreePath -FileName 'notes.txt' -Lines 'notes' -Message 'in the worktree'
            & $invokeGit -Path $worktreePath -Arguments 'tag', 'kept'
            $scenario = & $newScenario -Scanner $Scanner
            $scenario.Files = @(& $newItem -Rule 'github-pat' -File '.claude/worktrees/one/notes.txt' -Line 1)
            $standIn = & $newStandIn -Scenario $scenario

            $result = & $invokeStandInScan -Scanner $Scanner -Repository $repository -StandIn $standIn

            $result.Problem | Should-BeNull
            $result.Findings | Should-BeCollection -Count 0
        }

        It 'Still reports what <Scanner> finds in a folder that was a worktree' -ForEach $scannerCases {
            # git lists a worktree until it is pruned, also after its folder was deleted.
            $repository = & $newRepository
            & $invokeGit -Path $repository -Arguments 'worktree', 'add', '--quiet', '--detach', 'work/two'
            $folder = Join-Path -Path $repository -ChildPath 'work/two'
            Remove-Item -LiteralPath $folder -Recurse -Force
            $null = New-Item -Path $folder -ItemType Directory
            $notesPath = Join-Path -Path $folder -ChildPath 'notes.txt'
            Set-Content -LiteralPath $notesPath -Value 'notes' -Encoding ascii
            $scenario = & $newScenario -Scanner $Scanner
            $scenario.Files = @(& $newItem -Rule 'github-pat' -File 'work/two/notes.txt' -Line 1)
            $standIn = & $newStandIn -Scenario $scenario

            $result = & $invokeStandInScan -Scanner $Scanner -Repository $repository -StandIn $standIn

            $result.Findings | Should-BeCollection -Count 1
            $result.Findings[0].File | Should-Be 'work/two/notes.txt'
            $result.Warnings | Should-All { $_ -notlike '*work/two*' }
        }

        It 'Still reports what <Scanner> finds in a folder that was a locked worktree' -ForEach $scannerCases {
            # git does not mark a locked worktree as prunable after its folder was deleted.
            $repository = & $newRepository
            & $invokeGit -Path $repository -Arguments 'worktree', 'add', '--quiet', '-b', 'topic', 'work/two'
            & $invokeGit -Path $repository -Arguments 'worktree', 'lock', 'work/two'
            $folder = Join-Path -Path $repository -ChildPath 'work/two'
            Remove-Item -LiteralPath $folder -Recurse -Force
            $null = New-Item -Path $folder -ItemType Directory
            $scenario = & $newScenario -Scanner $Scanner
            $scenario.Files = @(& $newItem -Rule 'github-pat' -File 'work/two/notes.txt' -Line 1)
            $standIn = & $newStandIn -Scenario $scenario

            $result = & $invokeStandInScan -Scanner $Scanner -Repository $repository -StandIn $standIn

            $result.Findings | Should-BeCollection -Count 1
            $result.Findings[0].File | Should-Be 'work/two/notes.txt'
            $result.Warnings | Should-All { $_ -notlike '*work/two*' }
        }

        It 'Still reports what <Scanner> finds in a clone in the place of a worktree' -ForEach $scannerCases {
            # git lists the deleted worktree as an ordinary one, because the clone has a .git item.
            $repository = & $newRepository
            & $invokeGit -Path $repository -Arguments 'worktree', 'add', '--quiet', '-b', 'topic', 'work/two'
            $folder = Join-Path -Path $repository -ChildPath 'work/two'
            Remove-Item -LiteralPath $folder -Recurse -Force
            $null = New-Item -Path $folder -ItemType Directory
            & $invokeGit -Path $folder -Arguments 'init', '--quiet', '--initial-branch', 'main'
            $scenario = & $newScenario -Scanner $Scanner
            $scenario.Files = @(& $newItem -Rule 'github-pat' -File 'work/two/notes.txt' -Line 1)
            $standIn = & $newStandIn -Scenario $scenario

            $result = & $invokeStandInScan -Scanner $Scanner -Repository $repository -StandIn $standIn

            $result.Findings | Should-BeCollection -Count 1
            $result.Findings[0].File | Should-Be 'work/two/notes.txt'
            $result.Warnings | Should-All { $_ -notlike '*work/two*' }
        }

        It 'Does not take a warning of git for a branch, with <Scanner>' -ForEach $scannerCases {
            # git writes a warning for the broken ref and ends with exit code 0.
            $repository = & $newRepository
            & $invokeGit -Path $repository -Arguments 'worktree', 'add', '--quiet', '--detach', 'work/one'
            $worktreePath = Join-Path -Path $repository -ChildPath 'work/one'
            & $addCommit -Path $worktreePath -FileName 'notes.txt' -Lines 'notes' -Message 'in the worktree'
            $brokenRef = Join-Path -Path $repository -ChildPath '.git/refs/heads/broken'
            Set-Content -LiteralPath $brokenRef -Value 'no commit ID' -Encoding ascii
            $scenario = & $newScenario -Scanner $Scanner
            $scenario.Files = @(& $newItem -Rule 'github-pat' -File 'work/one/notes.txt' -Line 1)
            $standIn = & $newStandIn -Scenario $scenario

            $result = & $invokeStandInScan -Scanner $Scanner -Repository $repository -StandIn $standIn

            $result.Findings | Should-BeCollection -Count 1
            $result.Findings[0].File | Should-Be 'work/one/notes.txt'
            $result.Warnings | Should-All { $_ -notlike '*worktree*' }
        }

        It 'Lets the nearest checkout decide inside a worktree, with <Scanner>' -ForEach $scannerCases {
            # The worktree on a branch is left out. Inside it are a worktree with a commit that no
            # branch has, a folder that was a worktree, and a clone. These stay in the scan.
            $repository = & $newRepository
            $outer = Join-Path -Path $repository -ChildPath 'work/one'
            & $invokeGit -Path $repository -Arguments 'worktree', 'add', '--quiet', '-b', 'topic', 'work/one'
            foreach ($name in 'inner', 'deleted') {
                $worktree = 'worktree', 'add', '--quiet', '--detach', "work/one/$name"
                & $invokeGit -Path $repository -Arguments $worktree
            }
            $inner = Join-Path -Path $outer -ChildPath 'inner'
            & $addCommit -Path $inner -FileName 'notes.txt' -Lines 'notes' -Message 'in the inner worktree'
            $deleted = Join-Path -Path $outer -ChildPath 'deleted'
            Remove-Item -LiteralPath $deleted -Recurse -Force
            $null = New-Item -Path $deleted -ItemType Directory
            $clone = Join-Path -Path $outer -ChildPath 'vendor/other'
            $null = New-Item -Path $clone -ItemType Directory
            & $invokeGit -Path $clone -Arguments 'init', '--quiet', '--initial-branch', 'main'
            $scenario = & $newScenario -Scanner $Scanner
            $scenario.Files = @(
                & $newItem -Rule 'github-pat' -File 'work/one/README.md' -Line 1
                & $newItem -Rule 'github-pat' -File 'work/one/docs/notes.txt' -Line 2
                & $newItem -Rule 'github-pat' -File 'work/one/inner/notes.txt' -Line 3
                & $newItem -Rule 'github-pat' -File 'work/one/deleted/notes.txt' -Line 4
                & $newItem -Rule 'github-pat' -File 'work/one/vendor/other/src/notes.txt' -Line 5
            )
            $standIn = & $newStandIn -Scenario $scenario

            $result = & $invokeStandInScan -Scanner $Scanner -Repository $repository -StandIn $standIn

            $reported = @($result.Findings | ForEach-Object { $_.File } | Sort-Object)
            $expected = @(
                'work/one/deleted/notes.txt', 'work/one/inner/notes.txt', 'work/one/vendor/other/src/notes.txt'
            )
            $reported | Should-BeCollection $expected
            $result.Warnings[0] | Should-BeLikeString '*the files of the worktree(s) in work/one,*'
        }

        It 'Still reports what <Scanner> finds beside a worktree' -ForEach $scannerCases {
            # One of the two files is in a folder whose name starts as the name of the worktree.
            $repository = & $newRepository
            & $invokeGit -Path $repository -Arguments 'worktree', 'add', '--quiet', '--detach', 'work/one'
            $scenario = & $newScenario -Scanner $Scanner
            $scenario.Files = @(
                & $newItem -Rule 'github-pat' -File 'work/one/README.md' -Line 1
                & $newItem -Rule 'github-pat' -File 'work/one-more/notes.txt' -Line 2
                & $newItem -Rule 'github-pat' -File 'README.md' -Line 3
            )
            $standIn = & $newStandIn -Scenario $scenario

            $result = & $invokeStandInScan -Scanner $Scanner -Repository $repository -StandIn $standIn

            $reported = @($result.Findings | ForEach-Object { $_.File } | Sort-Object)
            $reported | Should-BeCollection @('README.md', 'work/one-more/notes.txt')
            $result.Problem.Exception.Message | Should-BeLikeString "*$Scanner reported 2 value(s)*"
        }

        It 'Still reports what <Scanner> finds in a clone inside the repository' -ForEach $scannerCases {
            $repository = & $newRepository
            $clone = Join-Path -Path $repository -ChildPath 'vendor/other'
            $null = New-Item -Path $clone -ItemType Directory
            & $invokeGit -Path $clone -Arguments 'init', '--quiet', '--initial-branch', 'main'
            & $addCommit -Path $clone -FileName 'notes.txt' -Lines 'notes' -Message 'first'
            $scenario = & $newScenario -Scanner $Scanner
            $scenario.Files = @(& $newItem -Rule 'github-pat' -File 'vendor/other/notes.txt' -Line 1)
            $standIn = & $newStandIn -Scenario $scenario

            $result = & $invokeStandInScan -Scanner $Scanner -Repository $repository -StandIn $standIn

            $result.Findings | Should-BeCollection -Count 1
            $result.Findings[0].File | Should-Be 'vendor/other/notes.txt'
            $result.Problem.Exception.Message | Should-BeLikeString "*$Scanner reported 1 value(s)*"
        }

        It 'Fails in a repository with a worktree when <Scanner> ends as for a finding and writes none' -ForEach @(
            @{ Scanner = 'gitleaks'; ExitCode = 3 }
            @{ Scanner = 'trufflehog'; ExitCode = 183 }
        ) {
            # The script leaves the findings below a worktree out only after it read them. A
            # scanner that ends as for a finding and writes none still fails the scan.
            $repository = & $newRepository
            $worktree = 'worktree', 'add', '--quiet', '--detach', '.claude/worktrees/one'
            & $invokeGit -Path $repository -Arguments $worktree
            $scenario = & $newScenario -Scanner $Scanner
            $scenario.ExitCode.Files = $ExitCode
            $standIn = & $newStandIn -Scenario $scenario

            $result = & $invokeStandInScan -Scanner $Scanner -Repository $repository -StandIn $standIn

            $result.Problem.Exception.Message | Should-BeLikeString '*The scan of the files failed.*'
        }

        It 'Says how many fingerprints <IgnoreFile> names' -ForEach @(
            @{ Scanner = 'betterleaks'; IgnoreFile = '.betterleaksignore'; Entries = ('a' * 64), ('b' * 64) }
            @{
                Scanner = 'gitleaks'
                IgnoreFile = '.gitleaksignore'
                Entries = 'old.txt:github-pat:3', 'now.txt:stripe-access-token:7'
            }
        ) {
            $repository = & $newRepository
            $ignorePath = Join-Path -Path $repository -ChildPath $IgnoreFile
            $ignoreLines = '# Placeholders in tests', $Entries[0], '', $Entries[1]
            Set-Content -LiteralPath $ignorePath -Value $ignoreLines -Encoding ascii
            $standIn = & $newStandIn -Scenario (& $newScenario -Scanner $Scanner)

            $result = & $invokeStandInScan -Scanner $Scanner -Repository $repository -StandIn $standIn

            $result.Problem | Should-BeNull
            $result.Warnings | Should-BeCollection -Count 1
            $result.Warnings[0] | Should-BeLikeString "Omitted from this scan:*2 fingerprint(s) in $IgnoreFile*"
        }

        It 'Scans twice with the default configuration of betterleaks, and leaves nothing out' {
            $repository = & $newRepository
            $templatePath = Join-Path -Path $repositoryRoot -ChildPath 'Templates/CredentialScan/betterleaks.toml'
            $configPath = Join-Path -Path $repository -ChildPath '.betterleaks.toml'
            Copy-Item -LiteralPath $templatePath -Destination $configPath
            $standIn = & $newStandIn -Scenario (& $newScenario -Scanner 'betterleaks')

            $result = & $invokeStandInScan -Scanner 'betterleaks' -Repository $repository -StandIn $standIn
            $calls = & $getCalls -StandInPath $standIn

            $result.Problem | Should-BeNull
            $result.Warnings | Should-BeCollection -Count 1
            $result.Warnings[0] | Should-Be 'Omitted from this scan: nothing.'
            $calls | Should-BeCollection -Count 5
        }

        It 'Scans once with the default configuration of <Scanner>, which leaves nothing out' -ForEach @(
            @{ Scanner = 'gitleaks'; Template = 'gitleaks.toml' }
            @{ Scanner = 'trufflehog'; Template = 'trufflehog-exclude.txt' }
        ) {
            $repository = & $newRepository
            $templatePath = Join-Path -Path $repositoryRoot -ChildPath "Templates/CredentialScan/$Template"
            Copy-Item -LiteralPath $templatePath -Destination (Join-Path -Path $repository -ChildPath ".$Template")
            $standIn = & $newStandIn -Scenario (& $newScenario -Scanner $Scanner)

            $result = & $invokeStandInScan -Scanner $Scanner -Repository $repository -StandIn $standIn

            $result.Warnings | Should-BeCollection -Count 1
            $result.Warnings[0] | Should-Be 'Omitted from this scan: nothing.'
            (& $getCalls -StandInPath $standIn) | Should-BeCollection -Count 3
        }

        It 'Counts by rule the places that <Scanner> reports only without its configuration' -ForEach @(
            @{ Scanner = 'betterleaks' }
            @{ Scanner = 'gitleaks' }
        ) {
            $repository = & $newRepository
            $configName = ".$Scanner.toml"
            $configLines = '[extend]', 'useDefault = true', "disabledRules = ['aws-access-token']"
            $configPath = Join-Path -Path $repository -ChildPath $configName
            Set-Content -LiteralPath $configPath -Value $configLines -Encoding ascii
            $commit = 'c' * 40
            $scenario = & $newScenario -Scanner $Scanner
            $scenario.Plain.History = @(
                & $newItem -Rule 'github-pat' -File 'old.txt' -Line 3 -Commit $commit
                & $newItem -Rule 'aws-access-token' -File 'leak.txt' -Line 1 -Commit $commit
            )
            $scenario.Plain.Files = @(& $newItem -Rule 'aws-access-token' -File 'leak.txt' -Line 1)
            $standIn = & $newStandIn -Scenario $scenario

            $result = & $invokeStandInScan -Scanner $Scanner -Repository $repository -StandIn $standIn
            $calls = & $getCalls -StandInPath $standIn

            $result.Problem | Should-BeNull
            $result.Findings.Count | Should-Be 0
            $result.Warnings | Should-BeCollection -Count 1
            $byRule = '2 by aws-access-token, 1 by github-pat'
            $expected = "3 place(s) that $Scanner reports without $configName, $byRule"
            $result.Warnings[0] | Should-Be "Omitted from this scan: $expected."
            $calls | Should-BeCollection -Count 5
            $order = @($calls | ForEach-Object { '{0} with {1}' -f $_.Source, $_.Configuration })
            $own = "with $configName"
            $builtIn = 'with built-in-rules.toml'
            $order -join ', ' | Should-Be "Probe $own, History $own, History $builtIn, Files $own, Files $builtIn"
        }

        It 'Does not count a place that another rule still reports under the configuration' {
            $repository = & $newRepository
            $configPath = Join-Path -Path $repository -ChildPath '.gitleaks.toml'
            $configLines = '[extend]', 'useDefault = true', "disabledRules = ['github-pat']"
            Set-Content -LiteralPath $configPath -Value $configLines -Encoding ascii
            $commit = 'c' * 40
            $scenario = & $newScenario -Scanner 'gitleaks'
            $scenario.History = @(& $newItem -Rule 'generic-api-key' -File 'old.txt' -Line 3 -Commit $commit)
            $scenario.Plain.History = @(& $newItem -Rule 'github-pat' -File 'old.txt' -Line 3 -Commit $commit)
            $standIn = & $newStandIn -Scenario $scenario

            $result = & $invokeStandInScan -Scanner 'gitleaks' -Repository $repository -StandIn $standIn

            $result.Findings | Should-BeCollection -Count 1
            $result.Warnings | Should-BeCollection -Count 1
            $result.Warnings[0] | Should-Be 'Omitted from this scan: nothing.'
        }

        It 'Names each place that the configuration leaves out when -Verbose is given' {
            $repository = & $newRepository
            $configPath = Join-Path -Path $repository -ChildPath '.gitleaks.toml'
            Set-Content -LiteralPath $configPath -Value '[[allowlists]]', "paths = ['''leak''']" -Encoding ascii
            $scenario = & $newScenario -Scanner 'gitleaks'
            $scenario.Plain.Files = @(& $newItem -Rule 'aws-access-token' -File 'leak.txt' -Line 7)
            $standIn = & $newStandIn -Scenario $scenario

            $result = & $invokeStandInScan -Scanner 'gitleaks' -Repository $repository -StandIn $standIn

            $expected = 'Omitted by .gitleaks.toml: Files, aws-access-token in leak.txt, line 7.'
            $result.LeftOutPlaces | Should-BeCollection -Count 1
            $result.LeftOutPlaces[0] | Should-Be $expected
        }

        It 'Scans twice when the configuration contains <Spelling>' -ForEach @(
            @{ Spelling = 'a quoted key'; Lines = '[extend]', "`"disabledRules`" = ['a-rule']" }
            @{ Spelling = 'a header with spaces'; Lines = '[ extend ]', 'useDefault = true' }
            @{ Spelling = 'a rule under a header with spaces'; Lines = '[extend]', '[[ rules ]]' }
            @{ Spelling = 'a dotted key'; Lines = 'extend.useDefault = true', "extend.disabledRules = ['a-rule']" }
            @{ Spelling = 'an inline table'; Lines = @('extend = { useDefault = true }') }
            @{ Spelling = 'a comment after a setting'; Lines = '[extend]', 'useDefault = true # built in' }
            @{ Spelling = 'a title over several lines'; Lines = "title = '''", "'''", '[extend]' }
            @{ Spelling = 'a setting that no scanner knows'; Lines = '[extend]', 'useDefault = true', 'other = 1' }
        ) {
            $repository = & $newRepository
            $configPath = Join-Path -Path $repository -ChildPath '.gitleaks.toml'
            Set-Content -LiteralPath $configPath -Value $Lines -Encoding ascii
            $standIn = & $newStandIn -Scenario (& $newScenario -Scanner 'gitleaks')

            $null = & $invokeStandInScan -Scanner 'gitleaks' -Repository $repository -StandIn $standIn

            (& $getCalls -StandInPath $standIn) | Should-BeCollection -Count 5
        }

        It 'Scans once when the configuration contains only <Content>' -ForEach @(
            @{ Content = 'comments and blank lines'; Lines = '# A comment', '', '  # [[allowlists]]' }
            @{
                Content = 'a title and the built-in rules'
                Lines = '# Scan', 'title = "Credential scan"', '', '[extend]', '    useDefault = true'
            }
        ) {
            $repository = & $newRepository
            $configPath = Join-Path -Path $repository -ChildPath '.gitleaks.toml'
            Set-Content -LiteralPath $configPath -Value $Lines -Encoding ascii
            $standIn = & $newStandIn -Scenario (& $newScenario -Scanner 'gitleaks')

            $null = & $invokeStandInScan -Scanner 'gitleaks' -Repository $repository -StandIn $standIn

            (& $getCalls -StandInPath $standIn) | Should-BeCollection -Count 3
        }

        It 'Fails when the scan without the configuration cannot run' {
            $repository = & $newRepository
            $configPath = Join-Path -Path $repository -ChildPath '.gitleaks.toml'
            Set-Content -LiteralPath $configPath -Value '[[allowlists]]', "paths = ['''leak''']" -Encoding ascii
            $scenario = & $newScenario -Scanner 'gitleaks'
            $scenario.Plain.History = @()
            $scenario.Plain.Files = @()
            $scenario.Plain.ExitCode = 1
            $standIn = & $newStandIn -Scenario $scenario

            $result = & $invokeStandInScan -Scanner 'gitleaks' -Repository $repository -StandIn $standIn

            $message = $result.Problem.Exception.Message
            $message | Should-BeLikeString '*The scan of the history without the configuration failed*'
            $message | Should-BeLikeString '*The scan of the files without the configuration failed*'
            $result.Warnings.Count | Should-Be 0
        }

        It 'Writes no count of what .trufflehogignore leaves out when a scan of trufflehog failed' {
            $repository = & $newRepository
            $ignorePath = Join-Path -Path $repository -ChildPath '.trufflehogignore'
            Set-Content -LiteralPath $ignorePath -Value 'old.txt:Github:3' -Encoding ascii
            $scenario = & $newScenario -Scanner 'trufflehog'
            $scenario.Files = @(& $newItem -Rule 'Github' -File 'old.txt' -Line 3)
            $scenario.ExitCode.History = 1
            $standIn = & $newStandIn -Scenario $scenario

            $result = & $invokeStandInScan -Scanner 'trufflehog' -Repository $repository -StandIn $standIn

            $result.Problem.Exception.Message | Should-BeLikeString '*scan of the history failed. Exit code 1*'
            $result.Warnings.Count | Should-Be 0
        }

        It 'Says how many findings of trufflehog the ignore list left out, and how many paths are left out' {
            $repository = & $newRepository
            $commit = 'c' * 40
            $ignorePath = Join-Path -Path $repository -ChildPath '.trufflehogignore'
            $ignoreLines = "$($commit):old.txt:Github:3", 'never.txt:Stripe:1'
            Set-Content -LiteralPath $ignorePath -Value $ignoreLines -Encoding ascii
            $excludePath = Join-Path -Path $repository -ChildPath '.trufflehog-exclude.txt'
            Set-Content -LiteralPath $excludePath -Value '# Generated output', '^out/' -Encoding ascii
            $scenario = & $newScenario -Scanner 'trufflehog'
            $scenario.History = @(& $newItem -Rule 'Github' -File 'old.txt' -Line 3 -Commit $commit)
            $standIn = & $newStandIn -Scenario $scenario

            $result = & $invokeStandInScan -Scanner 'trufflehog' -Repository $repository -StandIn $standIn

            $result.Problem | Should-BeNull
            $result.Warnings | Should-BeCollection -Count 1
            $result.Warnings[0] | Should-BeLikeString '*1 finding(s) whose fingerprint is in .trufflehogignore*'
            $result.Warnings[0] | Should-BeLikeString '*1 pattern(s) in .trufflehog-exclude.txt*'
        }

        It 'Does not count a fingerprint of .trufflehogignore that matches no finding' {
            $repository = & $newRepository
            $ignorePath = Join-Path -Path $repository -ChildPath '.trufflehogignore'
            Set-Content -LiteralPath $ignorePath -Value 'never.txt:Stripe:1' -Encoding ascii
            $standIn = & $newStandIn -Scenario (& $newScenario -Scanner 'trufflehog')

            $result = & $invokeStandInScan -Scanner 'trufflehog' -Repository $repository -StandIn $standIn

            $result.Warnings | Should-BeCollection -Count 1
            $result.Warnings[0] | Should-Be 'Omitted from this scan: nothing.'
        }

        It 'Leaves no exit code of <Scanner> behind when the scan passes over <LeftOut>' -ForEach @(
            @{ Scanner = 'gitleaks'; LeftOut = 'what the configuration leaves out' }
            @{ Scanner = 'trufflehog'; LeftOut = 'a finding of the ignore list' }
        ) {
            # A job step ends with the exit code of the last program that it ran. The last program
            # of a scan that passes can be a scanner that ended with the exit code for a finding.
            $repository = & $newRepository
            $scenario = & $newScenario -Scanner $Scanner
            if ($Scanner -eq 'gitleaks') {
                $configPath = Join-Path -Path $repository -ChildPath '.gitleaks.toml'
                $configLines = '[[allowlists]]', "paths = ['''leak''']"
                Set-Content -LiteralPath $configPath -Value $configLines -Encoding ascii
                $scenario.Plain.Files = @(& $newItem -Rule 'aws-access-token' -File 'leak.txt' -Line 7)
            } else {
                $ignorePath = Join-Path -Path $repository -ChildPath '.trufflehogignore'
                Set-Content -LiteralPath $ignorePath -Value 'leak.txt:Stripe:7' -Encoding ascii
                $scenario.Files = @(& $newItem -Rule 'Stripe' -File 'leak.txt' -Line 7)
            }
            $standIn = & $newStandIn -Scenario $scenario

            $result = & $invokeStandInScan -Scanner $Scanner -Repository $repository -StandIn $standIn
            $exitCodeLeft = $LASTEXITCODE

            $result.Problem | Should-BeNull
            $result.Warnings | Should-BeCollection -Count 1
            $exitCodeLeft | Should-Be 0
        }
    }

    Context 'The exception for PowerShell in the default configuration of betterleaks' {
        BeforeAll {
            # The filter of the template has three patterns, each between backticks: one for the
            # path of a PowerShell file, one for an unquoted value, and one for a static member of a
            # type. The test tries the second on the text that betterleaks 2.0.3 gives as the match
            # of its rule, and the third on what it gives as the value.
            $templatePath = Join-Path -Path $repositoryRoot -ChildPath 'Templates/CredentialScan/betterleaks.toml'
            $templateText = Get-Content -LiteralPath $templatePath -Raw
            $filterMatch = [regex]::Match($templateText, "(?s)\nfilter = '''(?<filter>.*?)'''")
            $filterText = $filterMatch.Groups['filter'].Value
            $patternMatches = [regex]::Matches($filterText, '`(?<pattern>[^`]+)`')
            $patterns = @($patternMatches | ForEach-Object { $_.Groups['pattern'].Value })
        }

        It 'Has three patterns, and applies them to one rule' {
            $patterns | Should-BeCollection -Count 3
            $filterText.TrimStart().StartsWith('finding["rule_id"] == "generic-password" && (') | Should-BeTrue
        }

        It 'Takes <Path> for a PowerShell file: <Expected>' -ForEach @(
            @{ Path = 'Public/Get-Thing.ps1'; Expected = $true }
            @{ Path = 'Module.PSM1'; Expected = $true }
            @{ Path = 'Module.psd1'; Expected = $true }
            @{ Path = 'docs/Guide.md'; Expected = $false }
            @{ Path = 'script.ps1.txt'; Expected = $false }
        ) {
            [regex]::IsMatch($Path, $patterns[0]) | Should-Be $Expected
        }

        It 'Excepts the value <Value>, a static member of a type: <Expected>' -ForEach @(
            @{ Value = '[System.Security.SecureString]::new()'; Expected = $true }
            @{ Value = '[guid]::NewGuid().ToString()'; Expected = $true }
            @{ Value = '[byte[]]::new(32)'; Expected = $true }
            @{ Value = '[brackets]'; Expected = $false }
            @{ Value = 'x[System.String]::Empty'; Expected = $false }
        ) {
            [regex]::IsMatch($Value, $patterns[2]) | Should-Be $Expected
        }

        It 'Excepts <Text>, which is an expression' -ForEach @(
            @{ Text = 'password = [System.Security.SecureString]::new()' }
            @{ Text = 'Password = $plainText' }
            @{ Text = 'password=Get-Secret' }
        ) {
            [regex]::IsMatch($Text, $patterns[1]) | Should-BeTrue
        }

        It 'Does not except <Text>, which is a string literal' -ForEach @(
            @{ Text = "password = 'qwerty'" }
            @{ Text = 'password = "qwerty"' }
            @{ Text = "Password = 'Summer2026!'" }
            @{ Text = "password='Summer2026!'" }
            @{ Text = "password =  'Summer2026!'" }
        ) {
            [regex]::IsMatch($Text, $patterns[1]) | Should-BeFalse
        }
    }

    Context 'The version of the scanner' {
        It 'Fails when <Given> is given without the other' -ForEach @(
            @{ Given = 'Version'; Value = '8.30.1' }
            @{ Given = 'Sha256'; Value = 'a' * 64 }
        ) {
            $repository = & $newRepository
            $parameters = @{ Scanner = 'gitleaks'; RepositoryPath = $repository }
            $parameters[$Given] = $Value

            $result = & $invokeScan -Parameters $parameters

            $result.Problem.Exception.Message | Should-BeLikeString '*Version and Sha256 belong together*'
        }

        It 'Refuses <Version> of <Scanner>, which has another major version' -ForEach @(
            @{ Scanner = 'betterleaks'; Version = '1.10.1' }
            @{ Scanner = 'betterleaks'; Version = '3.0.0' }
            @{ Scanner = 'gitleaks'; Version = '9.0.0' }
            @{ Scanner = 'trufflehog'; Version = '4.0.0' }
        ) {
            $repository = & $newRepository
            $parameters = @{ Scanner = $Scanner; RepositoryPath = $repository; Version = $Version }
            $parameters['Sha256'] = 'a' * 64

            $result = & $invokeScan -Parameters $parameters

            $expected = '*has another major version*Change the version and the hash together*'
            $result.Problem.Exception.Message | Should-BeLikeString $expected
        }

        It 'Names the three files that change together for betterleaks 1, before it reads the ignore file' {
            # Every project that moves from betterleaks 1 has lines of that version in its ignore
            # file. The error for such a line would send it into two more failures.
            $repository = & $newRepository
            $ignorePath = Join-Path -Path $repository -ChildPath '.betterleaksignore'
            $oldLine = ('a' * 40) + ':old.txt:generic-password:3'
            Set-Content -LiteralPath $ignorePath -Value $oldLine -Encoding ascii
            $parameters = @{ Scanner = 'betterleaks'; RepositoryPath = $repository; Version = '1.10.1' }
            $parameters['Sha256'] = 'a' * 64

            $result = & $invokeScan -Parameters $parameters

            $message = $result.Problem.Exception.Message
            $message | Should-BeLikeString '*has another major version*'
            $message | Should-BeLikeString '*.betterleaks.toml nor the .betterleaksignore*credential-scan skill*'
            $message | Should-NotBeLikeString '*does not read line*'
        }

        It 'Leaves the files of betterleaks out of the error for <Version> of <Scanner>' -ForEach @(
            @{ Scanner = 'betterleaks'; Version = '3.0.0' }
            @{ Scanner = 'gitleaks'; Version = '9.0.0' }
        ) {
            $repository = & $newRepository
            $parameters = @{ Scanner = $Scanner; RepositoryPath = $repository; Version = $Version }
            $parameters['Sha256'] = 'a' * 64

            $result = & $invokeScan -Parameters $parameters

            $result.Problem.Exception.Message | Should-NotBeLikeString '*betterleaksignore*'
        }

        It 'Has a SHA-256 for six archives of <Scanner>' -ForEach $scannerCases {
            $text = Get-Content -LiteralPath $scanScript -Raw
            $block = [regex]::Match($text, "(?s)\n    $Scanner = @\{.*?\n    \}").Value
            $hashPattern = "'(?:linux|darwin|windows)_[a-z0-9]+' = '(?<hash>[0-9a-f]{64})'"
            $hashes = @([regex]::Matches($block, $hashPattern) | ForEach-Object { $_.Groups['hash'].Value })

            $hashes | Should-BeCollection -Count 6
            @($hashes | Sort-Object -Unique) | Should-BeCollection -Count 6
        }
    }
}

Describe 'Invoke-CredentialScan.ps1 with the real scanners' -Tag 'Integration' -Skip:(-not $runRealScanners) {
    BeforeAll {
        # A value in the form of a key, put together from parts so that this file contains none.
        # Every third character is a digit, so that no word fits in. trufflehog 3.101.0 does not
        # report a value that contains a word such as code or user, in any letter case: it omitted
        # up to 6 of 1,500 random values, and none of 3,000 values that this script block builds.
        $newKey = {
            param([string]$Kind)

            $letters = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz'
            $characters = foreach ($index in 1..36) {
                $from = if ($index % 3 -eq 0) { '0123456789' } else { $letters }
                $from[[System.Security.Cryptography.RandomNumberGenerator]::GetInt32($from.Length)]
            }
            $random = -join $characters
            if ($Kind -eq 'stripe') {
                'key: ' + 'sk_' + 'live_' + $random.Substring(0, 32)
            } else {
                'token: ' + 'gh' + 'p_' + $random.Substring(0, 36)
            }
        }

        # A repository with a value that a later commit removed, and one that a merge commit added.
        $newLeakyRepository = {
            $path = & $newRepository
            & $addCommit -Path $path -FileName 'old.txt' -Lines (& $newKey -Kind 'stripe') -Message 'add a value'
            & $invokeGit -Path $path -Arguments 'rm', '--quiet', 'old.txt'
            & $invokeGit -Path $path -Arguments 'commit', '--quiet', '-m', 'remove the value'
            & $invokeGit -Path $path -Arguments 'switch', '--quiet', '-c', 'side'
            & $addCommit -Path $path -FileName 'side.txt' -Lines 'side' -Message 'side'
            & $invokeGit -Path $path -Arguments 'switch', '--quiet', 'main'
            & $addCommit -Path $path -FileName 'main.txt' -Lines 'main' -Message 'main'
            & $invokeGit -Path $path -Arguments 'merge', '--quiet', '--no-ff', '--no-commit', 'side'
            $token = & $newKey -Kind 'github'
            & $addCommit -Path $path -FileName 'merged.txt' -Lines $token -Message 'merge, and add a value'
            $path
        }

        # A repository in which a value stands on a line that ends with a marker of a scanner, in
        # a file that a commit removed and in a file that is still there.
        $newMarkedRepository = {
            param([string]$Marker)

            $path = & $newRepository
            $oldLine = "$(& $newKey -Kind 'github') # $Marker"
            & $addCommit -Path $path -FileName 'old.txt' -Lines $oldLine -Message 'add a marked value'
            & $invokeGit -Path $path -Arguments 'rm', '--quiet', 'old.txt'
            & $invokeGit -Path $path -Arguments 'commit', '--quiet', '-m', 'remove the value'
            $nowLine = "$(& $newKey -Kind 'github') # $Marker"
            & $addCommit -Path $path -FileName 'now.txt' -Lines $nowLine -Message 'add another'
            $path
        }

        # A repository whose PowerShell names a password, in a script and in a Markdown code block.
        $newPowerShellRepository = {
            param([string]$ScriptLine)

            $path = & $newRepository
            $fence = '`' * 3
            $guide = '# Guide', '', "$($fence)powershell", $ScriptLine, $fence
            Set-Content -LiteralPath (Join-Path -Path $path -ChildPath 'Guide.md') -Value $guide -Encoding ascii
            & $addCommit -Path $path -FileName 'Sample.ps1' -Lines $ScriptLine -Message 'sample'
            $path
        }

        # The script downloads each scanner once, and the tests use the scanner from its folder on
        # the test drive afterwards. The download happens here and not in a test: Pester removes
        # what a Context wrote to the test drive when the Context ends, and the tests run in a
        # shuffled order.
        $cleanRepository = & $newRepository
        $executables = @{}
        foreach ($name in 'betterleaks', 'gitleaks', 'trufflehog') {
            $toolFolder = Join-Path -Path $TestDrive -ChildPath "tool-$name"
            $download = @{ Scanner = $name; RepositoryPath = $cleanRepository; ToolPath = $toolFolder }
            $null = & $scanScript @download -WarningAction SilentlyContinue
            $fileName = if ($IsWindows) { "$name.exe" } else { $name }
            $executables[$name] = Join-Path -Path $toolFolder -ChildPath $fileName
        }

        # Runs the scan of a repository with a scanner that the script downloaded.
        $invokeRealScan = {
            param([string]$Scanner, [string]$Repository)

            $executable = $executables[$Scanner]
            $parameters = @{ Scanner = $Scanner; RepositoryPath = $Repository; ScannerPath = $executable }
            $result = & $invokeScan -Parameters $parameters
            # A scan that could not run fails the test with its own message.
            if ($result.Problem -and $result.Problem.Exception.Message -notlike '*can be credentials*') {
                throw $result.Problem
            }

            $result
        }

        # Copies the default configuration of a scanner into a repository.
        $templateFolder = Join-Path -Path $repositoryRoot -ChildPath 'Templates/CredentialScan'
        $addTemplate = {
            param([string]$Repository, [string]$Template, [string]$ConfigFile)

            $templatePath = Join-Path -Path $templateFolder -ChildPath $Template
            Copy-Item -LiteralPath $templatePath -Destination (Join-Path -Path $Repository -ChildPath $ConfigFile)
        }
    }

    Context 'The download' {
        It 'Has downloaded <Scanner> after its hash matched, and finds nothing in a clean repository' -ForEach @(
            @{ Scanner = 'betterleaks' }
            @{ Scanner = 'gitleaks' }
            @{ Scanner = 'trufflehog' }
        ) {
            $result = & $invokeRealScan -Scanner $Scanner -Repository $cleanRepository

            Test-Path -LiteralPath $executables[$Scanner] -PathType Leaf | Should-BeTrue
            $result.Problem | Should-BeNull
            $result.Findings.Count | Should-Be 0
            $result.Warnings | Should-BeCollection -Count 1
            $result.Warnings[0] | Should-Be 'Omitted from this scan: nothing.'
        }

        It 'Refuses an archive of <Scanner> whose hash is not the expected one' -ForEach @(
            @{ Scanner = 'betterleaks'; Version = '2.0.3' }
            @{ Scanner = 'gitleaks'; Version = '8.30.1' }
        ) {
            $repository = & $newRepository
            $toolFolder = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid().ToString('N'))
            $parameters = @{
                Scanner = $Scanner
                RepositoryPath = $repository
                Version = $Version
                Sha256 = 'a' * 64
                ToolPath = $toolFolder
            }

            $result = & $invokeScan -Parameters $parameters

            $result.Problem.Exception.Message | Should-BeLikeString '*The SHA-256 of*Nothing was unpacked*'
            @(Get-ChildItem -LiteralPath $toolFolder -File).Count | Should-Be 0
        }

        It 'Scans with the pin that the installer writes for <Scanner>' -Skip:(-not $onLinuxX64) -ForEach @(
            @{ Scanner = 'betterleaks' }
            @{ Scanner = 'gitleaks' }
            @{ Scanner = 'trufflehog' }
        ) {
            $project = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid().ToString('N'))
            $null = New-Item -Path $project -ItemType Directory
            $installScript = Join-Path -Path $repositoryRoot -ChildPath 'Tools/Install-CopilotStandards.ps1'
            $null = & $installScript -ProjectPath $project -IncludeCredentialScan $Scanner
            $workflowPath = Join-Path -Path $project -ChildPath '.github/workflows/credential-scan.yml'
            $workflowText = Get-Content -LiteralPath $workflowPath -Raw
            $versionMatch = [regex]::Match($workflowText, "SCANNER_VERSION: '(?<value>[^']+)'")
            $hashMatch = [regex]::Match($workflowText, "SCANNER_SHA256: '(?<value>[^']+)'")
            $parameters = @{
                Scanner = $Scanner
                RepositoryPath = & $newRepository
                Version = $versionMatch.Groups['value'].Value
                Sha256 = $hashMatch.Groups['value'].Value
            }

            $result = & $invokeScan -Parameters $parameters

            $result.Problem | Should-BeNull
        }
    }

    Context 'What the installer writes' {
        It 'Contains nothing that <Scanner> reports, the workflow with its pin included' -ForEach @(
            @{ Scanner = 'betterleaks' }
            @{ Scanner = 'gitleaks' }
            @{ Scanner = 'trufflehog' }
        ) {
            # The project gets the rules, the skills, the script, the workflow, and the
            # configuration. A finding in one of them would fail the first scan of every project.
            $project = & $newRepository
            $installScript = Join-Path -Path $repositoryRoot -ChildPath 'Tools/Install-CopilotStandards.ps1'
            $null = & $installScript -ProjectPath $project -IncludeCredentialScan $Scanner
            & $invokeGit -Path $project -Arguments 'add', '-A'
            & $invokeGit -Path $project -Arguments 'commit', '--quiet', '-m', 'install the standards'
            $workflowPath = Join-Path -Path $project -ChildPath '.github/workflows/credential-scan.yml'

            $result = & $invokeRealScan -Scanner $Scanner -Repository $project

            Get-Content -LiteralPath $workflowPath -Raw | Should-MatchString "SCANNER_SHA256: '[0-9a-f]{64}'"
            $result.Problem | Should-BeNull
            $result.Findings.Count | Should-Be 0
        }
    }

    Context 'A repository that contains values' {
        It 'Finds with <Scanner> what a commit removed and what a merge added' -ForEach @(
            # Only betterleaks reads in the history what the merge commit itself added.
            @{ Scanner = 'betterleaks'; HistoryFiles = 'merged.txt,old.txt' }
            @{ Scanner = 'gitleaks'; HistoryFiles = 'old.txt' }
            @{ Scanner = 'trufflehog'; HistoryFiles = 'old.txt' }
        ) {
            $repository = & $newLeakyRepository

            $result = & $invokeRealScan -Scanner $Scanner -Repository $repository

            $history = @($result.Findings | Where-Object { $_.Source -eq 'History' } | Sort-Object -Property File)
            $files = @($result.Findings | Where-Object { $_.Source -eq 'Files' })
            @($history | ForEach-Object { $_.File }) -join ',' | Should-Be $HistoryFiles
            $history | Should-All { $_.Commit -match '^[0-9a-f]{40}$' }
            $files | Should-BeCollection -Count 1
            $files[0].File | Should-Be 'merged.txt'
            $count = $history.Count + 1
            $result.Problem.Exception.Message | Should-BeLikeString "*$Scanner reported $count value(s)*"
        }

        It 'Gives the value of a finding of betterleaks one fingerprint, in the history and in the files' {
            $repository = & $newLeakyRepository

            $result = & $invokeRealScan -Scanner 'betterleaks' -Repository $repository

            $merged = @($result.Findings | Where-Object { $_.File -eq 'merged.txt' })
            $merged | Should-BeCollection -Count 2
            $merged[0].Fingerprint | Should-MatchString '^[0-9a-f]{64}$'
            $merged[1].Fingerprint | Should-Be $merged[0].Fingerprint
        }

        It 'Does not report with betterleaks what the .git folder contains as files' {
            # A loose object of git contains the text of a commit. The file scan of betterleaks 2
            # reads such a file when it is given the folder.
            $repository = & $newLeakyRepository

            $result = & $invokeRealScan -Scanner 'betterleaks' -Repository $repository

            $result.Findings | Should-All { $_.File -notlike '.git/*' }
        }

        It 'Passes with <Scanner> once the fingerprints are in <IgnoreFile>' -ForEach @(
            @{ Scanner = 'betterleaks'; IgnoreFile = '.betterleaksignore'; Count = 3 }
            @{ Scanner = 'gitleaks'; IgnoreFile = '.gitleaksignore'; Count = 2 }
            @{ Scanner = 'trufflehog'; IgnoreFile = '.trufflehogignore'; Count = 2 }
        ) {
            $repository = & $newLeakyRepository
            $first = & $invokeRealScan -Scanner $Scanner -Repository $repository
            $ignorePath = Join-Path -Path $repository -ChildPath $IgnoreFile
            $fingerprints = @($first.Findings | ForEach-Object { $_.Fingerprint } | Sort-Object -Unique)
            Set-Content -LiteralPath $ignorePath -Value $fingerprints -Encoding ascii

            $second = & $invokeRealScan -Scanner $Scanner -Repository $repository

            $first.Findings | Should-BeCollection -Count $Count
            $fingerprints | Should-BeCollection -Count 2
            $second.Problem | Should-BeNull
            $second.Findings.Count | Should-Be 0
            $second.Warnings | Should-BeCollection -Count 1
            $second.Warnings[0] | Should-BeLikeString "Omitted from this scan:*$IgnoreFile*"
        }

        It 'Passes with <Scanner> when a worktree inside the repository has the files again' -ForEach @(
            @{ Scanner = 'betterleaks'; IgnoreFile = '.betterleaksignore' }
            @{ Scanner = 'gitleaks'; IgnoreFile = '.gitleaksignore' }
            @{ Scanner = 'trufflehog'; IgnoreFile = '.trufflehogignore' }
        ) {
            # The worktree has merged.txt a second time, at a path that no fingerprint of gitleaks
            # or of trufflehog names.
            $repository = & $newLeakyRepository
            $first = & $invokeRealScan -Scanner $Scanner -Repository $repository
            $ignorePath = Join-Path -Path $repository -ChildPath $IgnoreFile
            $fingerprints = @($first.Findings | ForEach-Object { $_.Fingerprint } | Sort-Object -Unique)
            Set-Content -LiteralPath $ignorePath -Value $fingerprints -Encoding ascii
            $worktree = 'worktree', 'add', '--quiet', '--detach', '.claude/worktrees/one'
            & $invokeGit -Path $repository -Arguments $worktree

            $second = & $invokeRealScan -Scanner $Scanner -Repository $repository

            $second.Problem | Should-BeNull
            $second.Findings.Count | Should-Be 0
            $second.Warnings | Should-BeCollection -Count 1
            $second.Warnings[0] | Should-BeLikeString '*the files of the worktree(s) in .claude/worktrees/one,*'
        }

        It 'Finds with <Scanner> in the history what a worktree on a branch committed' -ForEach @(
            @{ Scanner = 'betterleaks' }
            @{ Scanner = 'gitleaks' }
            @{ Scanner = 'trufflehog' }
        ) {
            # The file scan leaves this worktree out because the history scan reads its branch.
            # Only the worktree has the value, so the one finding shows that it does.
            $repository = & $newRepository
            $worktree = 'worktree', 'add', '--quiet', '-b', 'topic', '.claude/worktrees/one'
            & $invokeGit -Path $repository -Arguments $worktree
            $worktreePath = Join-Path -Path $repository -ChildPath '.claude/worktrees/one'
            $token = & $newKey -Kind 'github'
            & $addCommit -Path $worktreePath -FileName 'topic.txt' -Lines $token -Message 'add a value'

            $result = & $invokeRealScan -Scanner $Scanner -Repository $repository

            $result.Findings | Should-BeCollection -Count 1
            $result.Findings[0].Source | Should-Be 'History'
            $result.Findings[0].File | Should-Be 'topic.txt'
            $result.Problem.Exception.Message | Should-BeLikeString "*$Scanner reported 1 value(s)*"
        }

        It 'Finds with <Scanner> in the files what a worktree without a branch committed' -ForEach @(
            @{ Scanner = 'betterleaks' }
            @{ Scanner = 'gitleaks' }
            @{ Scanner = 'trufflehog' }
        ) {
            # Only the HEAD of the worktree reaches this commit, and not each scanner reads it in
            # the history. The file scan thus keeps the folder, and reports the value there.
            $repository = & $newRepository
            $worktree = 'worktree', 'add', '--quiet', '--detach', '.claude/worktrees/one'
            & $invokeGit -Path $repository -Arguments $worktree
            $worktreePath = Join-Path -Path $repository -ChildPath '.claude/worktrees/one'
            $token = & $newKey -Kind 'github'
            & $addCommit -Path $worktreePath -FileName 'topic.txt' -Lines $token -Message 'add a value'

            $result = & $invokeRealScan -Scanner $Scanner -Repository $repository

            $files = @($result.Findings | Where-Object { $_.Source -eq 'Files' })
            $files | Should-BeCollection -Count 1
            $files[0].File | Should-Be '.claude/worktrees/one/topic.txt'
            $result.Warnings | Should-All { $_ -notlike '*worktree*' }
        }
    }

    Context 'A configuration that leaves a value out' {
        BeforeAll {
            # A value that a rule outside the probe reports. It stands alone on its line, so that no
            # generic rule reports the line once that rule is off.
            $newOtherValue = {
                param([string]$Rule)

                if ($Rule -eq 'aws-access-token') {
                    # Sixteen different characters, so that the value is random enough for the rule.
                    $tail = 'BCDEFGHJLMNOPQRSTUVWXYZ234567'.ToCharArray() | Get-Random -Count 16
                    'AK' + 'IA' + (-join $tail)
                } else {
                    (& $newKey -Kind 'github') -replace '^token: ', ''
                }
            }

            # A configuration that keeps the built-in rules and omits the value in one way. A rule
            # that takes the place of a built-in one has a pattern that its own text does not match:
            # betterleaks 2 scans the configuration in the repository as any other file. The last
            # four are other spellings of the same settings, which TOML allows. gitleaks omits a
            # path with an allowlist, and betterleaks 2 with a prefilter.
            $newConfiguration = {
                param([string]$Setting, [string]$Rule, [string]$Scanner)

                $leaveOutPath = '[[allowlists]]', "paths = ['''leak\.txt''']"
                if ($Scanner -eq 'betterleaks') {
                    $leaveOutPath = @("prefilter = '''matchesAny(attributes[`"path`"], [``leak\.txt``])'''")
                }

                $extend = '[extend]', 'useDefault = true'
                switch ($Setting) {
                    'disabledRules' {
                        $extend + "disabledRules = ['$Rule']"
                    }
                    'a rule of the same name' {
                        $extend + '', '[[rules]]', "id = '$Rule'", "regex = '''never-there-[z]{4}'''"
                    }
                    'an extended file' {
                        $basePath = Join-Path -Path $TestDrive -ChildPath "$([guid]::NewGuid().ToString('N')).toml"
                        $baseLines = if ($Scanner -eq 'betterleaks') {
                            $leaveOutPath + '' + $extend
                        } else {
                            $extend + '' + $leaveOutPath
                        }
                        Set-Content -LiteralPath $basePath -Value $baseLines -Encoding ascii
                        '[extend]', "path = '$($basePath.Replace('\', '/'))'"
                    }
                    'a filter' {
                        @("filter = '''containsAny(finding[`"secret`"], [`"ghp_`"])'''") + '' + $extend
                    }
                    'a prefilter' {
                        $leaveOutPath + '' + $extend
                    }
                    'disabledRules as a quoted key' {
                        $extend + "`"disabledRules`" = ['$Rule']"
                    }
                    'a header with spaces and a key in single quotes' {
                        '[ extend ]', 'useDefault = true', "'disabledRules' = ['$Rule']"
                    }
                    'a rule of the same name under a header with spaces' {
                        $extend + '', '[[ rules ]]', "id = '$Rule'", "regex = '''never-there-[z]{4}'''"
                    }
                    'an exception under a header with spaces' {
                        $extend + '', '[[ allowlists ]]', "paths = ['''leak\.txt''']"
                    }
                }
            }
        }

        It 'Passes with <Scanner> under <Setting>, and says what is left out' -ForEach @(
            @{ Scanner = 'gitleaks'; Rule = 'aws-access-token'; Setting = 'disabledRules' }
            @{ Scanner = 'gitleaks'; Rule = 'aws-access-token'; Setting = 'a rule of the same name' }
            @{ Scanner = 'gitleaks'; Rule = 'aws-access-token'; Setting = 'an extended file' }
            @{ Scanner = 'gitleaks'; Rule = 'aws-access-token'; Setting = 'disabledRules as a quoted key' }
            @{
                Scanner = 'gitleaks'
                Rule = 'aws-access-token'
                Setting = 'a header with spaces and a key in single quotes'
            }
            @{
                Scanner = 'gitleaks'
                Rule = 'aws-access-token'
                Setting = 'a rule of the same name under a header with spaces'
            }
            @{
                Scanner = 'gitleaks'
                Rule = 'aws-access-token'
                Setting = 'an exception under a header with spaces'
            }
            @{ Scanner = 'betterleaks'; Rule = 'github-pat'; Setting = 'disabledRules' }
            @{ Scanner = 'betterleaks'; Rule = 'github-pat'; Setting = 'a rule of the same name' }
            @{ Scanner = 'betterleaks'; Rule = 'github-pat'; Setting = 'an extended file' }
            @{ Scanner = 'betterleaks'; Rule = 'github-pat'; Setting = 'a filter' }
            @{ Scanner = 'betterleaks'; Rule = 'github-pat'; Setting = 'disabledRules as a quoted key' }
            @{
                Scanner = 'betterleaks'
                Rule = 'github-pat'
                Setting = 'a header with spaces and a key in single quotes'
            }
            @{
                Scanner = 'betterleaks'
                Rule = 'github-pat'
                Setting = 'a rule of the same name under a header with spaces'
            }
            @{ Scanner = 'betterleaks'; Rule = 'github-pat'; Setting = 'a prefilter' }
        ) {
            $repository = & $newRepository
            $value = & $newOtherValue -Rule $Rule
            & $addCommit -Path $repository -FileName 'leak.txt' -Lines $value -Message 'add a value'
            $first = & $invokeRealScan -Scanner $Scanner -Repository $repository
            $configName = ".$Scanner.toml"
            $configLines = & $newConfiguration -Setting $Setting -Rule $Rule -Scanner $Scanner
            $configPath = Join-Path -Path $repository -ChildPath $configName
            Set-Content -LiteralPath $configPath -Value $configLines -Encoding ascii

            $second = & $invokeRealScan -Scanner $Scanner -Repository $repository

            $first.Findings | Should-BeCollection -Count 2
            $firstRules = @($first.Findings | ForEach-Object { $_.Rule } | Sort-Object -Unique)
            $firstRules -join ',' | Should-Be $Rule
            $second.Problem | Should-BeNull
            $second.Findings.Count | Should-Be 0
            $second.Warnings | Should-BeCollection -Count 1
            $expected = "2 place(s) that $Scanner reports without $configName, 2 by $Rule"
            $second.Warnings[0] | Should-Be "Omitted from this scan: $expected."
        }

        It 'Fails with <Scanner> when the configuration switches off a rule of the probe' -ForEach @(
            @{ Scanner = 'betterleaks' }
            @{ Scanner = 'gitleaks' }
        ) {
            $repository = & $newRepository
            $configPath = Join-Path -Path $repository -ChildPath ".$Scanner.toml"
            $configLines = '[extend]', 'useDefault = true', "disabledRules = ['stripe-access-token']"
            Set-Content -LiteralPath $configPath -Value $configLines -Encoding ascii
            $executable = $executables[$Scanner]
            $parameters = @{ Scanner = $Scanner; RepositoryPath = $repository; ScannerPath = $executable }

            $result = & $invokeScan -Parameters $parameters

            $message = $result.Problem.Exception.Message
            $message | Should-BeLikeString '*The scan of the probe reported*It has to report*stripe-access-token*'
        }
    }

    Context 'A line that a marker or an environment variable would leave out' {
        It 'Reports with <Scanner> a value on a line with the marker <Marker>' -ForEach @(
            @{ Scanner = 'betterleaks'; Marker = 'betterleaks:allow' }
            @{ Scanner = 'betterleaks'; Marker = 'gitleaks:allow' }
            @{ Scanner = 'gitleaks'; Marker = 'gitleaks:allow' }
            @{ Scanner = 'trufflehog'; Marker = 'trufflehog:ignore' }
        ) {
            $repository = & $newMarkedRepository -Marker $Marker

            $result = & $invokeRealScan -Scanner $Scanner -Repository $repository

            $history = @($result.Findings | Where-Object { $_.Source -eq 'History' } | ForEach-Object { $_.File })
            $files = @($result.Findings | Where-Object { $_.Source -eq 'Files' } | ForEach-Object { $_.File })
            @($history | Sort-Object -Unique) -join ',' | Should-Be 'now.txt,old.txt'
            $files -join ',' | Should-Be 'now.txt'
        }

        It 'Passes over a line with its marker when gitleaks runs by itself, and reports it when asked' {
            $repository = & $newMarkedRepository -Marker 'gitleaks:allow'
            $reportPath = Join-Path -Path $TestDrive -ChildPath "$([guid]::NewGuid().ToString('N')).json"
            $options = '--exit-code', '3', '--redact', '--no-banner', '--log-level', 'error'
            $options += '--report-format', 'json', '--report-path', $reportPath

            $null = & $executables['gitleaks'] git $repository @options 2>&1
            $alone = $LASTEXITCODE
            $null = & $executables['gitleaks'] git $repository @options --ignore-gitleaks-allow 2>&1
            $asked = $LASTEXITCODE

            $alone | Should-Be 0
            $asked | Should-Be 3
        }

        It 'Applies the root .gitleaksignore when gitleaks <Command> is given another ignore file' -ForEach @(
            @{ Command = 'git' }
            @{ Command = 'dir' }
        ) {
            # This is why the script refuses that pair of files.
            $repository = & $newLeakyRepository
            $first = & $invokeRealScan -Scanner 'gitleaks' -Repository $repository
            $fingerprints = @($first.Findings | ForEach-Object { $_.Fingerprint } | Sort-Object -Unique)
            $otherIgnorePath = Join-Path -Path $TestDrive -ChildPath "$([guid]::NewGuid().ToString('N')).txt"
            Set-Content -LiteralPath $otherIgnorePath -Value '# Nothing is left out.' -Encoding ascii
            $options = '--exit-code', '3', '--redact', '--no-banner', '--log-level', 'error'
            $options += '--gitleaks-ignore-path', $otherIgnorePath

            Push-Location -LiteralPath $repository
            try {
                $null = & $executables['gitleaks'] $Command . @options 2>&1
                $without = $LASTEXITCODE
                Set-Content -LiteralPath '.gitleaksignore' -Value $fingerprints -Encoding ascii
                $null = & $executables['gitleaks'] $Command . @options 2>&1
                $withRootFile = $LASTEXITCODE
            } finally {
                Pop-Location
            }

            $fingerprints.Count | Should-BeGreaterThan 0
            $without | Should-Be 3
            $withRootFile | Should-Be 0
        }

        It 'Takes a configuration for gitleaks from <Variable> by itself, which the script takes away' -ForEach @(
            @{ Variable = 'GITLEAKS_CONFIG' }
            @{ Variable = 'GITLEAKS_CONFIG_TOML' }
        ) {
            # A configuration without rules reports nothing when it is loaded. The repository has
            # no .gitleaks.toml, so the script gives gitleaks no configuration.
            $repository = & $newLeakyRepository
            $configPath = Join-Path -Path $TestDrive -ChildPath "$([guid]::NewGuid().ToString('N')).toml"
            Set-Content -LiteralPath $configPath -Value "title = 'no rules'" -Encoding ascii
            $value = if ($Variable -eq 'GITLEAKS_CONFIG') { $configPath } else { "title = 'no rules'" }
            $saved = @{ $Variable = [System.Environment]::GetEnvironmentVariable($Variable) }
            Set-Item -LiteralPath "Env:$Variable" -Value $value
            try {
                $options = '--exit-code', '3', '--redact', '--no-banner', '--log-level', 'error'
                $null = & $executables['gitleaks'] git $repository @options 2>&1
                $alone = $LASTEXITCODE
                $result = & $invokeRealScan -Scanner 'gitleaks' -Repository $repository
            } finally {
                & $restoreEnvironment -Saved $saved
            }

            $alone | Should-Be 0
            $result.Findings | Should-BeCollection -Count 2
        }
    }

    Context 'What betterleaks does by itself' {
        # The script is written around these facts, and the rules state them. They belong to the
        # version of the scanner, so these tests measure a new version before the script trusts it.
        BeforeAll {
            # Runs betterleaks without the script and returns its exit code, the paths of its
            # findings, and what it wrote.
            $invokeBetterleaks = {
                param([string]$WorkingDirectory, [string[]]$Arguments)

                $reportPath = Join-Path -Path $TestDrive -ChildPath "$([guid]::NewGuid().ToString('N')).json"
                $options = '--exit-code', '3', '--redact', '--silent', '--log-level', 'error'
                $allArguments = @($Arguments) + $options + @('--output', $reportPath)
                Push-Location -LiteralPath $WorkingDirectory
                try {
                    $lines = @(& $executables['betterleaks'] @allArguments 2>&1 | ForEach-Object { "$_" })
                    $exitCode = $LASTEXITCODE
                } finally {
                    Pop-Location
                }

                $paths = @()
                if (Test-Path -LiteralPath $reportPath) {
                    $report = Get-Content -LiteralPath $reportPath -Raw | ConvertFrom-Json
                    $paths = @($report.findings | ForEach-Object { [string]$_.location.path })
                }
                @{ ExitCode = $exitCode; Paths = $paths; Text = $lines -join ' ' }
            }
        }

        It 'Ends with exit code 1 for a folder that does not exist' {
            $repository = & $newRepository

            $result = & $invokeBetterleaks -WorkingDirectory $repository -Arguments 'fs', './absent'

            $result.ExitCode | Should-Be 1
            $result.Paths.Count | Should-Be 0
        }

        It 'Ends with an error for a configuration of betterleaks 1, which contains an allowlist' {
            $repository = & $newRepository
            $configPath = Join-Path -Path $TestDrive -ChildPath "$([guid]::NewGuid().ToString('N')).toml"
            $configLines = '[extend]', 'useDefault = true', '', '[[allowlists]]', "paths = ['''leak''']"
            Set-Content -LiteralPath $configPath -Value $configLines -Encoding ascii

            $arguments = 'fs', './README.md', '--config', $configPath
            $result = & $invokeBetterleaks -WorkingDirectory $repository -Arguments $arguments

            $result.ExitCode | Should-Be 1
            $result.Text | Should-BeLikeString '*unknown configuration fields: allowlists*'
        }

        It 'Reads what a merge commit added only with --include merges' {
            $repository = & $newLeakyRepository

            $without = & $invokeBetterleaks -WorkingDirectory $repository -Arguments 'git', '.'
            $with = & $invokeBetterleaks -WorkingDirectory $repository -Arguments 'git', '.', '--include', 'merges'

            $without.ExitCode | Should-Be 3
            @($without.Paths | Sort-Object) -join ',' | Should-Be 'old.txt'
            @($with.Paths | Sort-Object) -join ',' | Should-Be 'merged.txt,old.txt'
        }

        It 'Reads the .git folder as files when it is given the folder that contains it' {
            $repository = & $newLeakyRepository

            $result = & $invokeBetterleaks -WorkingDirectory $repository -Arguments 'fs', '.'

            $result.ExitCode | Should-Be 3
            @($result.Paths | Where-Object { $_ -like '*.git/*' }).Count | Should-BeGreaterThan 0
        }

        It 'Passes over a line of its ignore file that is not a digest, and still reports the value' {
            $repository = & $newLeakyRepository
            $ignorePath = Join-Path -Path $TestDrive -ChildPath "$([guid]::NewGuid().ToString('N')).txt"
            Set-Content -LiteralPath $ignorePath -Value 'merged.txt:github-pat:1' -Encoding ascii

            $arguments = 'fs', './merged.txt', '--ignore-file', $ignorePath
            $result = & $invokeBetterleaks -WorkingDirectory $repository -Arguments $arguments

            $result.ExitCode | Should-Be 3
            $result.Text | Should-BeLikeString '*entry ignored*'
        }

        It 'Reads a digest in its ignore file <Form>' -ForEach @(
            @{ Form = 'in lower case'; Before = ''; After = ''; Upper = $false }
            @{ Form = 'in capital letters'; Before = ''; After = ''; Upper = $true }
            @{ Form = 'with spaces around it'; Before = '   '; After = '  '; Upper = $false }
            @{ Form = 'with tabs around it'; Before = "`t"; After = "`t"; Upper = $false }
        ) {
            # The script accepts these forms in .betterleaksignore, so betterleaks has to read them.
            $repository = & $newLeakyRepository
            $first = & $invokeRealScan -Scanner 'betterleaks' -Repository $repository
            $digests = @($first.Findings | ForEach-Object { $_.Fingerprint } | Sort-Object -Unique)
            $entries = foreach ($digest in $digests) {
                $text = if ($Upper) { $digest.ToUpperInvariant() } else { $digest }
                $Before + $text + $After
            }
            $ignorePath = Join-Path -Path $TestDrive -ChildPath "$([guid]::NewGuid().ToString('N')).txt"
            Set-Content -LiteralPath $ignorePath -Value $entries -Encoding ascii

            $arguments = 'fs', './merged.txt', '--ignore-file', $ignorePath
            $result = & $invokeBetterleaks -WorkingDirectory $repository -Arguments $arguments

            $digests.Count | Should-BeGreaterThan 0
            $result.ExitCode | Should-Be 0
            $result.Paths.Count | Should-Be 0
        }

        It 'Reads no configuration and no ignore file from the folder that it scans' {
            $repository = & $newLeakyRepository
            $first = & $invokeRealScan -Scanner 'betterleaks' -Repository $repository
            $fingerprints = @($first.Findings | ForEach-Object { $_.Fingerprint } | Sort-Object -Unique)
            $ignorePath = Join-Path -Path $repository -ChildPath '.betterleaksignore'
            Set-Content -LiteralPath $ignorePath -Value $fingerprints -Encoding ascii
            # A configuration without rules reports nothing when it is loaded.
            $configPath = Join-Path -Path $repository -ChildPath '.betterleaks.toml'
            Set-Content -LiteralPath $configPath -Value "title = 'no rules'" -Encoding ascii

            $result = & $invokeBetterleaks -WorkingDirectory $repository -Arguments 'fs', './merged.txt'
            $given = 'fs', './merged.txt', '--config', $configPath
            $withConfiguration = & $invokeBetterleaks -WorkingDirectory $repository -Arguments $given

            $result.ExitCode | Should-Be 3
            $withConfiguration.ExitCode | Should-Be 0
        }

        It 'Passes over a line with the marker <Marker> by itself, in the files and in the history' -ForEach @(
            @{ Marker = 'betterleaks:allow' }
            @{ Marker = 'gitleaks:allow' }
        ) {
            $repository = & $newMarkedRepository -Marker $Marker

            $files = & $invokeBetterleaks -WorkingDirectory $repository -Arguments 'fs', './now.txt'
            $history = & $invokeBetterleaks -WorkingDirectory $repository -Arguments 'git', '.'
            $given = 'git', '.', '--no-allow-signatures'
            $withOption = & $invokeBetterleaks -WorkingDirectory $repository -Arguments $given

            $files.ExitCode | Should-Be 0
            $history.ExitCode | Should-Be 0
            @($withOption.Paths | Sort-Object) -join ',' | Should-Be 'now.txt,old.txt'
        }

        It 'Takes an ignore file from an environment variable, which the script takes away' {
            $repository = & $newLeakyRepository
            $first = & $invokeRealScan -Scanner 'betterleaks' -Repository $repository
            $fingerprints = @($first.Findings | ForEach-Object { $_.Fingerprint } | Sort-Object -Unique)
            $ignorePath = Join-Path -Path $TestDrive -ChildPath "$([guid]::NewGuid().ToString('N')).txt"
            Set-Content -LiteralPath $ignorePath -Value $fingerprints -Encoding ascii
            $variable = 'BETTERLEAKS_IGNORE_FILE'
            $saved = @{ $variable = [System.Environment]::GetEnvironmentVariable($variable) }
            $env:BETTERLEAKS_IGNORE_FILE = $ignorePath
            try {
                $alone = & $invokeBetterleaks -WorkingDirectory $repository -Arguments 'fs', './merged.txt'
                $second = & $invokeRealScan -Scanner 'betterleaks' -Repository $repository
            } finally {
                & $restoreEnvironment -Saved $saved
            }

            $alone.ExitCode | Should-Be 0
            $second.Findings | Should-BeCollection -Count $first.Findings.Count
            $second.Warnings.Count | Should-Be 1
            $second.Warnings[0] | Should-Be 'Omitted from this scan: nothing.'
        }
    }

    Context 'What trufflehog does by itself' {
        # As for betterleaks, the rules state these facts, and they belong to the version of the
        # scanner. These tests measure a new version before the pin moves to it.
        BeforeAll {
            # Runs trufflehog without the script and returns its exit code, the files and the values
            # of its findings, and what it wrote.
            $invokeTrufflehog = {
                param([string[]]$Arguments)

                $options = '--no-verification', '--no-update', '--json', '--fail'
                $lines = @(& $executables['trufflehog'] @Arguments @options 2>$null | ForEach-Object { "$_" })
                $exitCode = $LASTEXITCODE
                $findings = @($lines | Where-Object { $_ -like '{*' } | ConvertFrom-Json |
                        Where-Object { $_.PSObject.Properties['DetectorName'] })
                $files = foreach ($finding in $findings) {
                    $data = $finding.SourceMetadata.Data
                    $place = if ($data.PSObject.Properties['Git']) { $data.Git } else { $data.Filesystem }
                    $place.file.Replace('\', '/')
                }
                @{
                    ExitCode = $exitCode
                    Files = @($files | Sort-Object -Unique)
                    Values = @($findings | ForEach-Object { $_.Raw } | Sort-Object -Unique -CaseSensitive)
                    Text = $lines -join ' '
                }
            }

            # The number of lines whose value a result has. The number of values in the result is
            # not that number: trufflehog reads a long file in parts, and a key of Stripe has no
            # fixed length, so a part that ends inside a key gives a shorter value as well.
            $countReported = {
                param([hashtable]$Result, [string[]]$Lines)

                $reported = [System.Collections.Generic.HashSet[string]]::new(
                    [string[]]$Result.Values, [System.StringComparer]::Ordinal)
                @($Lines | Where-Object { $reported.Contains(($_ -split ' ')[1]) }).Count
            }

            # The address of a repository as trufflehog takes it.
            $getGitTarget = { param([string]$Repository) 'file://' + $Repository.Replace('\', '/') }

            # Writes lines to a file on the test drive and returns its path.
            $newValueFile = {
                param([string[]]$Lines)

                $path = Join-Path -Path $TestDrive -ChildPath "$([guid]::NewGuid().ToString('N')).txt"
                [System.IO.File]::WriteAllLines($path, $Lines)
                $path
            }
        }

        It 'Ends with exit code 0 and no finding for a folder that does not exist' {
            $absent = Join-Path -Path $TestDrive -ChildPath 'absent'

            $result = & $invokeTrufflehog -Arguments 'filesystem', $absent

            $result.ExitCode | Should-Be 0
            $result.Files.Count | Should-Be 0
        }

        It 'Reads a removed value in the history, and not what a merge commit added' {
            $repository = & $newLeakyRepository

            $result = & $invokeTrufflehog -Arguments 'git', (& $getGitTarget -Repository $repository)

            $result.ExitCode | Should-Be 183
            $result.Files -join ',' | Should-Be 'old.txt'
        }

        It 'Reads in the history a branch that was never merged and a commit that only a tag contains' {
            $repository = & $newRepository
            foreach ($name in 'unmerged', 'tagged') {
                $token = & $newKey -Kind 'github'
                & $invokeGit -Path $repository -Arguments 'switch', '--quiet', '-c', $name, 'main'
                & $addCommit -Path $repository -FileName "$name.txt" -Lines $token -Message $name
            }
            & $invokeGit -Path $repository -Arguments 'tag', 'only-here'
            & $invokeGit -Path $repository -Arguments 'switch', '--quiet', 'main'
            & $invokeGit -Path $repository -Arguments 'branch', '--quiet', '-D', 'tagged'

            $result = & $invokeTrufflehog -Arguments 'git', (& $getGitTarget -Repository $repository)

            $result.Files -join ',' | Should-Be 'tagged.txt,unmerged.txt'
        }

        It 'Passes over a line with its marker, and reports it when asked' {
            $target = & $getGitTarget -Repository (& $newMarkedRepository -Marker 'trufflehog:ignore')

            $alone = & $invokeTrufflehog -Arguments 'git', $target
            $asked = & $invokeTrufflehog -Arguments 'git', $target, '--no-ignore-tag'

            $alone.ExitCode | Should-Be 0
            $asked.ExitCode | Should-Be 183
            $asked.Files -join ',' | Should-Be 'now.txt,old.txt'
        }

        It 'Reads the .git folder as files when it is given the folder that contains it' {
            $repository = & $newLeakyRepository

            $result = & $invokeTrufflehog -Arguments 'filesystem', $repository

            $result.ExitCode | Should-Be 183
            @($result.Files | Where-Object { $_ -like '*/.git/*' }).Count | Should-BeGreaterThan 0
        }

        It 'Writes the value that it finds into its output, as text and as JSON' {
            $line = & $newKey -Kind 'github'
            $value = ($line -split ' ')[1]
            $path = & $newValueFile -Lines $line

            $json = & $invokeTrufflehog -Arguments 'filesystem', $path
            $options = '--no-verification', '--no-update'
            $text = @(& $executables['trufflehog'] filesystem $path @options 2>$null) -join ' '

            # The assertions compare a result and not the text, so that a failure writes no value.
            $json.Text.Contains($value) | Should-BeTrue -Because 'the JSON output has the value'
            $text.Contains($value) | Should-BeTrue -Because 'the text output has the value'
        }

        It 'Filters 100 values in the form of a <Kind> key for each of six words that they contain' -ForEach @(
            @{ Kind = 'github' }
            @{ Kind = 'stripe' }
        ) {
            $groups = foreach ($word in 'code', 'CODE', 'user', 'User', 'hash', 'hAsH') {
                $wordLines = foreach ($index in 1..100) {
                    $line = & $newKey -Kind $Kind
                    $line.Substring(0, $line.Length - 12) + $word + $line.Substring($line.Length - 8)
                }
                @{ Word = $word; Lines = $wordLines }
            }
            # One value without a word shows that the scan read the file.
            $control = & $newKey -Kind $Kind
            $path = & $newValueFile -Lines (@($control) + @($groups | ForEach-Object { $_.Lines }))
            $getCounts = {
                param([hashtable]$Result)

                @($groups | ForEach-Object {
                        "$($_.Word) $(& $countReported -Result $Result -Lines $_.Lines)"
                    }) -join ', '
            }
            $everyResult = '--results=verified,unverified,unknown,filtered_unverified'

            $result = & $invokeTrufflehog -Arguments 'filesystem', $path
            $withFiltered = & $invokeTrufflehog -Arguments 'filesystem', $path, $everyResult

            & $countReported -Result $result -Lines $control | Should-Be 1
            & $getCounts -Result $result | Should-Be 'code 0, CODE 0, user 0, User 0, hash 0, hAsH 0'
            $expected = 'code 100, CODE 100, user 100, User 100, hash 100, hAsH 100'
            & $getCounts -Result $withFiltered | Should-Be $expected
        }

        It 'Reports each of 1,500 values in the form of a <Kind> key in which no word fits' -ForEach @(
            @{ Kind = 'github' }
            @{ Kind = 'stripe' }
        ) {
            $lines = foreach ($index in 1..1500) { & $newKey -Kind $Kind }

            $result = & $invokeTrufflehog -Arguments 'filesystem', (& $newValueFile -Lines $lines)

            & $countReported -Result $result -Lines $lines | Should-Be 1500
        }

        It 'Does not report <Form> after a name such as $password' -ForEach @(
            @{ Form = 'a quoted word'; Value = 'qwerty' }
            @{ Form = 'a quoted random value'; Value = $null }
        ) {
            # 20 random values stand for the random form, because a scanner can report only some.
            $lines = foreach ($index in 1..20) {
                $text = if ($Value) { $Value } else { [guid]::NewGuid().ToString('N') }
                "`$password = '$text'"
            }
            # One key that it reports shows that the scan read the file.
            $control = & $newKey -Kind 'github'

            $result = & $invokeTrufflehog -Arguments 'filesystem', (& $newValueFile -Lines (@($control) + $lines))

            $result.ExitCode | Should-Be 183
            $result.Values.Count | Should-Be 1
            & $countReported -Result $result -Lines $control | Should-Be 1
        }
    }

    Context 'FAULT ONE, a scanner that reads nothing' {
        # As for betterleaks, the rules state these facts, and they belong to the version of the
        # scanner. These tests measure a new version before the pin moves to it.
        BeforeAll {
            # Runs trufflehog without the script and returns its exit code, the files and the values
            # of its findings, and what it wrote.
            $invokeTrufflehog = {
                param([string[]]$Arguments)

                $options = '--no-verification', '--no-update', '--json', '--fail'
                $isAbsent = $Arguments[1] -like '*absent'
                $Arguments = 'filesystem', (Join-Path -Path $TestDrive -ChildPath 'nothing-here')
                if ($isAbsent) { $Arguments[1] = & $newValueFile -Lines (& $newKey -Kind 'github') }
                $lines = @(& $executables['trufflehog'] @Arguments @options 2>$null | ForEach-Object { "$_" })
                $exitCode = $LASTEXITCODE
                $findings = @($lines | Where-Object { $_ -like '{*' } | ConvertFrom-Json |
                        Where-Object { $_.PSObject.Properties['DetectorName'] })
                $files = foreach ($finding in $findings) {
                    $data = $finding.SourceMetadata.Data
                    $place = if ($data.PSObject.Properties['Git']) { $data.Git } else { $data.Filesystem }
                    $place.file.Replace('\', '/')
                }
                @{
                    ExitCode = $exitCode
                    Files = @($files | Sort-Object -Unique)
                    Values = @($findings | ForEach-Object { $_.Raw } | Sort-Object -Unique -CaseSensitive)
                    Text = $lines -join ' '
                }
            }

            # The number of lines whose value a result has. The number of values in the result is
            # not that number: trufflehog reads a long file in parts, and a key of Stripe has no
            # fixed length, so a part that ends inside a key gives a shorter value as well.
            $countReported = {
                param([hashtable]$Result, [string[]]$Lines)

                $reported = [System.Collections.Generic.HashSet[string]]::new(
                    [string[]]$Result.Values, [System.StringComparer]::Ordinal)
                @($Lines | Where-Object { $reported.Contains(($_ -split ' ')[1]) }).Count
            }

            # The address of a repository as trufflehog takes it.
            $getGitTarget = { param([string]$Repository) 'file://' + $Repository.Replace('\', '/') }

            # Writes lines to a file on the test drive and returns its path.
            $newValueFile = {
                param([string[]]$Lines)

                $path = Join-Path -Path $TestDrive -ChildPath "$([guid]::NewGuid().ToString('N')).txt"
                [System.IO.File]::WriteAllLines($path, $Lines)
                $path
            }
        }

        It 'Ends with exit code 0 and no finding for a folder that does not exist' {
            $absent = Join-Path -Path $TestDrive -ChildPath 'absent'

            $result = & $invokeTrufflehog -Arguments 'filesystem', $absent

            $result.ExitCode | Should-Be 0
            $result.Files.Count | Should-Be 0
        }

        It 'Reads a removed value in the history, and not what a merge commit added' {
            $repository = & $newLeakyRepository

            $result = & $invokeTrufflehog -Arguments 'git', (& $getGitTarget -Repository $repository)

            $result.ExitCode | Should-Be 183
            $result.Files -join ',' | Should-Be 'old.txt'
        }

        It 'Reads in the history a branch that was never merged and a commit that only a tag contains' {
            $repository = & $newRepository
            foreach ($name in 'unmerged', 'tagged') {
                $token = & $newKey -Kind 'github'
                & $invokeGit -Path $repository -Arguments 'switch', '--quiet', '-c', $name, 'main'
                & $addCommit -Path $repository -FileName "$name.txt" -Lines $token -Message $name
            }
            & $invokeGit -Path $repository -Arguments 'tag', 'only-here'
            & $invokeGit -Path $repository -Arguments 'switch', '--quiet', 'main'
            & $invokeGit -Path $repository -Arguments 'branch', '--quiet', '-D', 'tagged'

            $result = & $invokeTrufflehog -Arguments 'git', (& $getGitTarget -Repository $repository)

            $result.Files -join ',' | Should-Be 'tagged.txt,unmerged.txt'
        }

        It 'Passes over a line with its marker, and reports it when asked' {
            $target = & $getGitTarget -Repository (& $newMarkedRepository -Marker 'trufflehog:ignore')

            $alone = & $invokeTrufflehog -Arguments 'git', $target
            $asked = & $invokeTrufflehog -Arguments 'git', $target, '--no-ignore-tag'

            $alone.ExitCode | Should-Be 0
            $asked.ExitCode | Should-Be 183
            $asked.Files -join ',' | Should-Be 'now.txt,old.txt'
        }

        It 'Reads the .git folder as files when it is given the folder that contains it' {
            $repository = & $newLeakyRepository

            $result = & $invokeTrufflehog -Arguments 'filesystem', $repository

            $result.ExitCode | Should-Be 183
            @($result.Files | Where-Object { $_ -like '*/.git/*' }).Count | Should-BeGreaterThan 0
        }

        It 'Writes the value that it finds into its output, as text and as JSON' {
            $line = & $newKey -Kind 'github'
            $value = ($line -split ' ')[1]
            $path = & $newValueFile -Lines $line

            $json = & $invokeTrufflehog -Arguments 'filesystem', $path
            $options = '--no-verification', '--no-update'
            $text = @(& $executables['trufflehog'] filesystem $path @options 2>$null) -join ' '

            # The assertions compare a result and not the text, so that a failure writes no value.
            $json.Text.Contains($value) | Should-BeTrue -Because 'the JSON output has the value'
            $text.Contains($value) | Should-BeTrue -Because 'the text output has the value'
        }

        It 'Filters 100 values in the form of a <Kind> key for each of six words that they contain' -ForEach @(
            @{ Kind = 'github' }
            @{ Kind = 'stripe' }
        ) {
            $groups = foreach ($word in 'code', 'CODE', 'user', 'User', 'hash', 'hAsH') {
                $wordLines = foreach ($index in 1..100) {
                    $line = & $newKey -Kind $Kind
                    $line.Substring(0, $line.Length - 12) + $word + $line.Substring($line.Length - 8)
                }
                @{ Word = $word; Lines = $wordLines }
            }
            # One value without a word shows that the scan read the file.
            $control = & $newKey -Kind $Kind
            $path = & $newValueFile -Lines (@($control) + @($groups | ForEach-Object { $_.Lines }))
            $getCounts = {
                param([hashtable]$Result)

                @($groups | ForEach-Object {
                        "$($_.Word) $(& $countReported -Result $Result -Lines $_.Lines)"
                    }) -join ', '
            }
            $everyResult = '--results=verified,unverified,unknown,filtered_unverified'

            $result = & $invokeTrufflehog -Arguments 'filesystem', $path
            $withFiltered = & $invokeTrufflehog -Arguments 'filesystem', $path, $everyResult

            & $countReported -Result $result -Lines $control | Should-Be 1
            & $getCounts -Result $result | Should-Be 'code 0, CODE 0, user 0, User 0, hash 0, hAsH 0'
            $expected = 'code 100, CODE 100, user 100, User 100, hash 100, hAsH 100'
            & $getCounts -Result $withFiltered | Should-Be $expected
        }

        It 'Reports each of 1,500 values in the form of a <Kind> key in which no word fits' -ForEach @(
            @{ Kind = 'github' }
            @{ Kind = 'stripe' }
        ) {
            $lines = foreach ($index in 1..1500) { & $newKey -Kind $Kind }

            $result = & $invokeTrufflehog -Arguments 'filesystem', (& $newValueFile -Lines $lines)

            & $countReported -Result $result -Lines $lines | Should-Be 1500
        }

        It 'Does not report <Form> after a name such as $password' -ForEach @(
            @{ Form = 'a quoted word'; Value = 'qwerty' }
            @{ Form = 'a quoted random value'; Value = $null }
        ) {
            # 20 random values stand for the random form, because a scanner can report only some.
            $lines = foreach ($index in 1..20) {
                $text = if ($Value) { $Value } else { [guid]::NewGuid().ToString('N') }
                "`$password = '$text'"
            }
            # One key that it reports shows that the scan read the file.
            $control = & $newKey -Kind 'github'

            $result = & $invokeTrufflehog -Arguments 'filesystem', (& $newValueFile -Lines (@($control) + $lines))

            $result.ExitCode | Should-Be 183
            $result.Values.Count | Should-Be 1
            & $countReported -Result $result -Lines $control | Should-Be 1
        }
    }

    Context 'FAULT TWO, another input' {
        # As for betterleaks, the rules state these facts, and they belong to the version of the
        # scanner. These tests measure a new version before the pin moves to it.
        BeforeAll {
            # Runs trufflehog without the script and returns its exit code, the files and the values
            # of its findings, and what it wrote.
            $invokeTrufflehog = {
                param([string[]]$Arguments)

                $options = '--no-verification', '--no-update', '--json', '--fail'
                $lines = @(& $executables['trufflehog'] @Arguments @options 2>$null | ForEach-Object { "$_" })
                $exitCode = $LASTEXITCODE
                $findings = @($lines | Where-Object { $_ -like '{*' } | ConvertFrom-Json |
                        Where-Object { $_.PSObject.Properties['DetectorName'] })
                $files = foreach ($finding in $findings) {
                    $data = $finding.SourceMetadata.Data
                    $place = if ($data.PSObject.Properties['Git']) { $data.Git } else { $data.Filesystem }
                    $place.file.Replace('\', '/')
                }
                @{
                    ExitCode = $exitCode
                    Files = @($files | Sort-Object -Unique)
                    Values = @($findings | ForEach-Object { $_.Raw } | Sort-Object -Unique -CaseSensitive)
                    Text = $lines -join ' '
                }
            }

            # The number of lines whose value a result has. The number of values in the result is
            # not that number: trufflehog reads a long file in parts, and a key of Stripe has no
            # fixed length, so a part that ends inside a key gives a shorter value as well.
            $countReported = {
                param([hashtable]$Result, [string[]]$Lines)

                $reported = [System.Collections.Generic.HashSet[string]]::new(
                    [string[]]$Result.Values, [System.StringComparer]::Ordinal)
                @($Lines | Where-Object { $reported.Contains(($_ -split ' ')[1]) }).Count
            }

            # The address of a repository as trufflehog takes it.
            $getGitTarget = { param([string]$Repository) 'file://' + $Repository.Replace('\', '/') }

            # Writes lines to a file on the test drive and returns its path.
            $newValueFile = {
                param([string[]]$Lines)

                $path = Join-Path -Path $TestDrive -ChildPath "$([guid]::NewGuid().ToString('N')).txt"
                [System.IO.File]::WriteAllLines($path, $Lines)
                $path
            }
        }

        It 'Ends with exit code 0 and no finding for a folder that does not exist' {
            $absent = Join-Path -Path $TestDrive -ChildPath 'absent'

            $null = New-Item -Path $absent -ItemType Directory
            Set-Content -LiteralPath (Join-Path -Path $absent -ChildPath 'a.txt') -Value (& $newKey -Kind 'github')
            $result = & $invokeTrufflehog -Arguments 'filesystem', $absent

            $result.ExitCode | Should-Be 0
            $result.Files.Count | Should-Be 0
        }

        It 'Reads a removed value in the history, and not what a merge commit added' {
            $repository = & $newLeakyRepository
            & $addCommit -Path $repository -FileName 'plain.txt' -Lines (& $newKey -Kind 'github') -Message 'plain'

            $result = & $invokeTrufflehog -Arguments 'git', (& $getGitTarget -Repository $repository)

            $result.ExitCode | Should-Be 183
            $result.Files -join ',' | Should-Be 'old.txt'
        }

        It 'Reads in the history a branch that was never merged and a commit that only a tag contains' {
            $repository = & $newRepository
            foreach ($name in 'unmerged', 'tagged') {
                $token = & $newKey -Kind 'github'
                & $invokeGit -Path $repository -Arguments 'switch', '--quiet', '-c', $name, 'main'
                & $addCommit -Path $repository -FileName "$name.txt" -Lines $token -Message $name
            }
            & $invokeGit -Path $repository -Arguments 'switch', '--quiet', 'main'
            & $invokeGit -Path $repository -Arguments 'branch', '--quiet', '-D', 'tagged'

            $result = & $invokeTrufflehog -Arguments 'git', (& $getGitTarget -Repository $repository)

            $result.Files -join ',' | Should-Be 'tagged.txt,unmerged.txt'
        }

        It 'Passes over a line with its marker, and reports it when asked' {
            $target = & $getGitTarget -Repository (& $newMarkedRepository -Marker 'another:marker')

            $alone = & $invokeTrufflehog -Arguments 'git', $target
            $asked = & $invokeTrufflehog -Arguments 'git', $target, '--no-ignore-tag'

            $alone.ExitCode | Should-Be 0
            $asked.ExitCode | Should-Be 183
            $asked.Files -join ',' | Should-Be 'now.txt,old.txt'
        }

        It 'Reads the .git folder as files when it is given the folder that contains it' {
            $repository = & $newLeakyRepository
            Remove-Item -LiteralPath (Join-Path -Path $repository -ChildPath '.git') -Recurse -Force

            $result = & $invokeTrufflehog -Arguments 'filesystem', $repository

            $result.ExitCode | Should-Be 183
            @($result.Files | Where-Object { $_ -like '*/.git/*' }).Count | Should-BeGreaterThan 0
        }

        It 'Writes the value that it finds into its output, as text and as JSON' {
            $line = & $newKey -Kind 'github'
            $line = $line.Substring(0, $line.Length - 12) + 'code' + $line.Substring($line.Length - 8)
            $value = ($line -split ' ')[1]
            $path = & $newValueFile -Lines $line

            $json = & $invokeTrufflehog -Arguments 'filesystem', $path
            $options = '--no-verification', '--no-update'
            $text = @(& $executables['trufflehog'] filesystem $path @options 2>$null) -join ' '

            # The assertions compare a result and not the text, so that a failure writes no value.
            $json.Text.Contains($value) | Should-BeTrue -Because 'the JSON output has the value'
            $text.Contains($value) | Should-BeTrue -Because 'the text output has the value'
        }

        It 'Filters 100 values in the form of a <Kind> key for each of six words that they contain' -ForEach @(
            @{ Kind = 'github' }
            @{ Kind = 'stripe' }
        ) {
            $groups = foreach ($word in 'code', 'CODE', 'user', 'User', 'hash', 'hAsH') {
                $wordLines = foreach ($index in 1..100) {
                    $line = & $newKey -Kind $Kind
                    $line.Substring(0, $line.Length - 12) + 'Xq7Z' + $line.Substring($line.Length - 8)
                }
                @{ Word = $word; Lines = $wordLines }
            }
            # One value without a word shows that the scan read the file.
            $control = & $newKey -Kind $Kind
            $path = & $newValueFile -Lines (@($control) + @($groups | ForEach-Object { $_.Lines }))
            $getCounts = {
                param([hashtable]$Result)

                @($groups | ForEach-Object {
                        "$($_.Word) $(& $countReported -Result $Result -Lines $_.Lines)"
                    }) -join ', '
            }
            $everyResult = '--results=verified,unverified,unknown,filtered_unverified'

            $result = & $invokeTrufflehog -Arguments 'filesystem', $path
            $withFiltered = & $invokeTrufflehog -Arguments 'filesystem', $path, $everyResult

            & $countReported -Result $result -Lines $control | Should-Be 1
            & $getCounts -Result $result | Should-Be 'code 0, CODE 0, user 0, User 0, hash 0, hAsH 0'
            $expected = 'code 100, CODE 100, user 100, User 100, hash 100, hAsH 100'
            & $getCounts -Result $withFiltered | Should-Be $expected
        }

        It 'Reports each of 1,500 values in the form of a <Kind> key in which no word fits' -ForEach @(
            @{ Kind = 'github' }
            @{ Kind = 'stripe' }
        ) {
            $lines = foreach ($index in 1..1500) { & $newKey -Kind $Kind }
            $lines[7] = $lines[7].Substring(0, $lines[7].Length - 12) + 'code' + $lines[7].Substring($lines[7].Length - 8)

            $result = & $invokeTrufflehog -Arguments 'filesystem', (& $newValueFile -Lines $lines)

            & $countReported -Result $result -Lines $lines | Should-Be 1500
        }

        It 'Does not report <Form> after a name such as $password' -ForEach @(
            @{ Form = 'a quoted word'; Value = 'qwerty' }
            @{ Form = 'a quoted random value'; Value = $null }
        ) {
            # 20 random values stand for the random form, because a scanner can report only some.
            $lines = foreach ($index in 1..20) {
                $text = if ($Value) { $Value } else { [guid]::NewGuid().ToString('N') }
                "`$password = '$((& $newKey -Kind 'github').Substring(7))'"
            }
            # One key that it reports shows that the scan read the file.
            $control = & $newKey -Kind 'github'

            $result = & $invokeTrufflehog -Arguments 'filesystem', (& $newValueFile -Lines (@($control) + $lines))

            $result.ExitCode | Should-Be 183
            $result.Values.Count | Should-Be 1
            & $countReported -Result $result -Lines $control | Should-Be 1
        }
    }

    Context 'The default configurations' {
        It 'Still finds both values with <Scanner> when <Template> is in the repository' -ForEach @(
            @{ Scanner = 'betterleaks'; Template = 'betterleaks.toml'; ConfigFile = '.betterleaks.toml' }
            @{ Scanner = 'gitleaks'; Template = 'gitleaks.toml'; ConfigFile = '.gitleaks.toml' }
            @{
                Scanner = 'trufflehog'
                Template = 'trufflehog-exclude.txt'
                ConfigFile = '.trufflehog-exclude.txt'
            }
        ) {
            $repository = & $newLeakyRepository
            & $addTemplate -Repository $repository -Template $Template -ConfigFile $ConfigFile

            $result = & $invokeRealScan -Scanner $Scanner -Repository $repository

            $reportedFiles = @($result.Findings | ForEach-Object { $_.File } | Sort-Object -Unique)
            $reportedFiles -join ',' | Should-Be 'merged.txt,old.txt'
        }

        It 'Reports an empty secure string with betterleaks, and no longer with its default configuration' {
            $line = '$password = [System.Security.SecureString]::new()'
            $repository = & $newPowerShellRepository -ScriptLine $line

            $without = & $invokeRealScan -Scanner 'betterleaks' -Repository $repository
            & $addTemplate -Repository $repository -Template 'betterleaks.toml' -ConfigFile '.betterleaks.toml'
            $with = & $invokeRealScan -Scanner 'betterleaks' -Repository $repository

            $without.Findings | Should-BeCollection -Count 4
            $without.Findings | Should-All { $_.Rule -eq 'generic-password' }
            $reportedFiles = @($without.Findings | ForEach-Object { $_.File } | Sort-Object -Unique)
            $reportedFiles -join ',' | Should-Be 'Guide.md,Sample.ps1'
            $with.Problem | Should-BeNull
            $with.Findings.Count | Should-Be 0
            # The fifth place is in the configuration itself, whose comment quotes the expression.
            $expected = '5 place(s) that betterleaks reports without .betterleaks.toml, 5 by generic-password'
            $with.Warnings | Should-BeCollection -Count 1
            $with.Warnings[0] | Should-Be "Omitted from this scan: $expected."
            $leftOutFiles = @($with.LeftOutPlaces | ForEach-Object { ($_ -split ' in |, line ')[1] } | Sort-Object)
            $leftOutFiles -join ',' | Should-Be '.betterleaks.toml,Guide.md,Guide.md,Sample.ps1,Sample.ps1'
        }

        It 'Still reports a quoted password with betterleaks under its default configuration' {
            $line = "`$password = '$([guid]::NewGuid().ToString('N'))'"
            $repository = & $newPowerShellRepository -ScriptLine $line
            & $addTemplate -Repository $repository -Template 'betterleaks.toml' -ConfigFile '.betterleaks.toml'

            $result = & $invokeRealScan -Scanner 'betterleaks' -Repository $repository

            $result.Findings | Should-BeCollection -Count 4
            $result.Findings | Should-All { $_.Rule -eq 'generic-password' }
        }

        It 'Does not report an empty secure string with <Scanner>, which needs no exception for it' -ForEach @(
            @{ Scanner = 'gitleaks' }
            @{ Scanner = 'trufflehog' }
        ) {
            $line = '$password = [System.Security.SecureString]::new()'
            $repository = & $newPowerShellRepository -ScriptLine $line

            $result = & $invokeRealScan -Scanner $Scanner -Repository $repository

            $result.Problem | Should-BeNull
            $result.Findings.Count | Should-Be 0
        }
    }
}

Describe 'The credential scan of this repository' -Tag 'Unit' {
    BeforeDiscovery {
        $workflowCases = @(
            @{ Workflow = 'credential-scan.yml'; Scanner = 'betterleaks'; HashKey = 'linux_x64' }
            @{ Workflow = 'credential-scan-monthly.yml'; Scanner = 'trufflehog'; HashKey = 'linux_amd64' }
        )
    }

    BeforeAll {
        $workflowFolder = Join-Path -Path $repositoryRoot -ChildPath '.github/workflows'
        $scriptText = Get-Content -LiteralPath $scanScript -Raw
    }

    It 'Pins every action of <Workflow> to a commit and checks out the whole history' -ForEach $workflowCases {
        $workflowText = Get-Content -LiteralPath (Join-Path -Path $workflowFolder -ChildPath $Workflow) -Raw
        $actions = @([regex]::Matches($workflowText, '(?m)^\s*uses:\s*(?<action>\S+)') |
                ForEach-Object { $_.Groups['action'].Value })

        $actions.Count | Should-BeGreaterThan 0
        $actions | Should-All { $_ -match '@[0-9a-f]{40}$' }
        $workflowText | Should-MatchString 'fetch-depth: 0'
    }

    It 'Pins <Scanner> in <Workflow> to the version and the hash that the script has' -ForEach $workflowCases {
        $workflowText = Get-Content -LiteralPath (Join-Path -Path $workflowFolder -ChildPath $Workflow) -Raw
        $block = [regex]::Match($scriptText, "(?s)\n    $Scanner = @\{.*?\n    \}").Value
        $heldVersion = [regex]::Match($block, "Version = '(?<value>[^']+)'").Groups['value'].Value
        $heldHash = [regex]::Match($block, "'$HashKey' = '(?<value>[0-9a-f]{64})'").Groups['value'].Value
        $versionMatch = [regex]::Match($workflowText, "SCANNER_VERSION: '(?<value>[^']+)'")
        $hashMatch = [regex]::Match($workflowText, "SCANNER_SHA256: '(?<value>[^']+)'")

        $heldVersion | Should-MatchString '^\d+\.\d+\.\d+$'
        $versionMatch.Groups['value'].Value | Should-Be $heldVersion
        $hashMatch.Groups['value'].Value | Should-Be $heldHash
        $workflowText | Should-MatchString "Scanner = '$Scanner'"
    }

    It 'Scans with the configuration that the standards install, and measures it' -Skip:(-not $hasGit) {
        # A setting that is added to that file omits something here and in every project that
        # installs the file. Each run scans a second time with the built-in rules alone, so its
        # warning counts what the file omits, however the setting is spelled.
        $configOption = "ConfigPath = './Templates/CredentialScan/betterleaks.toml'"
        $workflowPath = Join-Path -Path $workflowFolder -ChildPath 'credential-scan.yml'
        $standIn = & $newStandIn -Scenario (& $newScenario -Scanner 'betterleaks')
        $parameters = @{
            Scanner = 'betterleaks'
            RepositoryPath = & $newRepository
            ScannerPath = $standIn
            ConfigPath = Join-Path -Path $repositoryRoot -ChildPath 'Templates/CredentialScan/betterleaks.toml'
        }

        $result = & $invokeScan -Parameters $parameters
        $configurations = @((& $getCalls -StandInPath $standIn) | ForEach-Object { $_.Configuration })

        Get-Content -LiteralPath $workflowPath -Raw | Should-MatchString ([regex]::Escape($configOption))
        $result.Problem | Should-BeNull
        $own = 'betterleaks.toml'
        $configurations -join ',' | Should-Be "$own,$own,built-in-rules.toml,$own,built-in-rules.toml"
    }

    It 'Scans with a default configuration whose content is the one that was read' {
        # What this file says is omitted from the scan of this repository and of every project that
        # installs the file. The warning of a run counts only what the file omits from the
        # repository as it is that day, and it is a line in a log. So this test pins the content: a
        # change to the file, however it is spelled, fails here until the value below is changed in
        # the same pull request, where a reader sees it beside the change. The line endings of a
        # checkout do not count.
        $templatePath = Join-Path -Path $repositoryRoot -ChildPath 'Templates/CredentialScan/betterleaks.toml'
        $text = [System.IO.File]::ReadAllText($templatePath).Replace("`r`n", "`n")
        $digest = [System.Security.Cryptography.SHA256]::HashData([System.Text.Encoding]::UTF8.GetBytes($text))
        $contentSha256 = [System.Convert]::ToHexString($digest).ToLowerInvariant()

        $whatToDo = 'read what the credential scan then writes after "Omitted from this scan"'
        $reason = "the default configuration of betterleaks changed: $whatToDo, and pin the new content"
        $readSha256 = '877f0d1d34730c33cd7077326fe873908545da93f6b9ea619064e5e0e55d971c'
        $contentSha256 | Should-Be $readSha256 -Because $reason
    }

    It 'Reports the required check from a job that no filter and no condition leaves out' {
        # The ruleset for main requires the check by the name of the job. A filter on the pull
        # request trigger leaves a pull request without the check, and a job that an if: skips
        # counts as passed.
        $workflowPath = Join-Path -Path $workflowFolder -ChildPath 'credential-scan.yml'
        $workflowText = Get-Content -LiteralPath $workflowPath -Raw
        $settings = @($workflowText -split '\r?\n' | Where-Object { $_ -notmatch '^\s*#' })
        $conditions = @($settings | Where-Object { $_ -match '^\s*(?:if|paths|paths-ignore|branches-ignore):' })

        $workflowText | Should-MatchString '(?m)^    name: Credential scan\r?$'
        $workflowText | Should-MatchString '(?m)^  pull_request:\r?\n  push:\r?\n    branches: \[main\]\r?$'
        $conditions.Count | Should-Be 0
    }

    It 'Lets only the job that opens an issue write, and only issues, in the monthly workflow' {
        $workflowPath = Join-Path -Path $workflowFolder -ChildPath 'credential-scan-monthly.yml'
        $workflowText = Get-Content -LiteralPath $workflowPath -Raw
        $settings = @($workflowText -split '\r?\n' | Where-Object { $_ -notmatch '^\s*#' })
        $writes = @($settings | Where-Object { $_ -match ':\s*write\s*$' })
        $report = [regex]::Match($workflowText, '(?s)\n  report:.*').Value
        $scan = $workflowText.Substring(0, $workflowText.Length - $report.Length)

        $workflowText | Should-MatchString '(?m)^permissions:\r?\n  contents: read\r?$'
        $writes | Should-BeCollection -Count 1
        $writes[0].Trim() | Should-Be 'issues: write'
        $scan | Should-NotMatchString 'issues: write'
        $report | Should-MatchString 'needs: credentials'
        $report | Should-MatchString 'if: \$\{\{ failure\(\) \}\}'
        # It checks nothing out and runs no scanner, so it contains no action and no script of the
        # scan.
        $report | Should-NotMatchString 'uses:|Invoke-CredentialScan'
    }

    It 'Lists only fingerprints of <Of>, each under a comment, in <IgnoreFile>' -ForEach @(
        @{ IgnoreFile = '.betterleaksignore'; Of = 'a value'; Form = '^[0-9a-f]{64}$' }
        @{ IgnoreFile = '.trufflehogignore'; Of = 'a commit'; Form = '^[0-9a-f]{40}:[^:]+:[A-Za-z-]+:\d+$' }
    ) {
        $lines = @(Get-Content -LiteralPath (Join-Path -Path $repositoryRoot -ChildPath $IgnoreFile))
        $entries = @($lines | Where-Object { $_.Trim() -and -not $_.StartsWith('#') })
        $commentCount = @($lines | Where-Object { $_.StartsWith('#') }).Count

        $entries.Count | Should-BeGreaterThan 0
        $entries | Should-All { $_ -cmatch $Form }
        @($entries | Sort-Object -Unique) | Should-BeCollection -Count $entries.Count
        $commentCount | Should-BeGreaterThan 0
    }
}
