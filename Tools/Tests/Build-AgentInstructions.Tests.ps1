#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeDiscovery {
    $repositoryRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
    $manifestPath = Join-Path -Path $repositoryRoot -ChildPath 'standards/manifest.psd1'
    $manifest = Import-PowerShellDataFile -LiteralPath $manifestPath

    $ruleCases = foreach ($rule in $manifest.Rules) {
        @{ RuleId = $rule.Id; Globs = $rule.Globs }
    }

    $skillCases = foreach ($skill in $manifest.Skills) {
        @{ SkillName = $skill }
    }

    $instructionFolder = Join-Path -Path $repositoryRoot -ChildPath '.github/instructions'
    $skillFolder = Join-Path -Path $repositoryRoot -ChildPath 'standards/skills'
    $markdownFiles = @(
        Get-ChildItem -LiteralPath $instructionFolder -Filter '*.md' -File -Recurse
        Get-Item -LiteralPath (Join-Path -Path $repositoryRoot -ChildPath '.github/copilot-instructions.md')
        Get-Item -LiteralPath (Join-Path -Path $repositoryRoot -ChildPath 'AGENTS.md')
        Get-ChildItem -LiteralPath $skillFolder -Filter 'SKILL.md' -File -Recurse
    )
    $markdownCases = foreach ($file in $markdownFiles) {
        @{
            RelativePath = $file.FullName.Substring($repositoryRoot.Length + 1).Replace('\', '/')
            FullPath = $file.FullName
        }
    }

    $evidenceFolder = Join-Path -Path $instructionFolder -ChildPath 'powershell-evidence'
    $evidenceCases = foreach ($file in Get-ChildItem -LiteralPath $evidenceFolder -File -Recurse) {
        @{
            RelativePath = $file.FullName.Substring($repositoryRoot.Length + 1).Replace('\', '/')
            RuleId = $file.BaseName
        }
    }

    # The samples of the project's own documents are copied as well, the README's first of all, so
    # the tests parse them, check their layout, and keep them ASCII like those of the instruction
    # files. The tests of file names and links stay with the instruction files, because they are
    # about what is installed in a consuming repository. PlatyPS generates the help Markdown under
    # docs, so the list omits it.
    $documentFiles = @(
        Get-Item -LiteralPath (Join-Path -Path $repositoryRoot -ChildPath 'README.md')
        Get-Item -LiteralPath (Join-Path -Path $repositoryRoot -ChildPath 'CONTRIBUTING.md')
        foreach ($folder in 'Templates', 'powershell-standards') {
            $folderPath = Join-Path -Path $repositoryRoot -ChildPath $folder
            Get-ChildItem -LiteralPath $folderPath -Filter 'README.md' -File -Recurse
        }
    )
    $sampleCases = @($markdownCases) + @(foreach ($file in $documentFiles) {
            @{
                RelativePath = $file.FullName.Substring($repositoryRoot.Length + 1).Replace('\', '/')
                FullPath = $file.FullName
            }
        })

    # The places where a test file imports the module under test: the samples, and the test files
    # that are installed or copied as a model.
    $testFiles = foreach ($folder in 'Templates', 'powershell-standards/Examples', 'standards/examples') {
        $folderPath = Join-Path -Path $repositoryRoot -ChildPath $folder
        Get-ChildItem -LiteralPath $folderPath -Filter '*.Tests.ps1' -File -Recurse
    }
    $importGuardCases = @($sampleCases) + @(foreach ($file in $testFiles) {
            @{
                RelativePath = $file.FullName.Substring($repositoryRoot.Length + 1).Replace('\', '/')
                FullPath = $file.FullName
            }
        })

    # The test files that are a model for a reader, the tests of this repository's own tools, and
    # the files whose PowerShell samples a reader copies.
    $toolTestPath = Join-Path -Path $repositoryRoot -ChildPath 'Tools/Tests'
    $toolTestFiles = Get-ChildItem -LiteralPath $toolTestPath -Filter '*.Tests.ps1' -File
    $callCountCases = @(foreach ($file in @($testFiles) + @($toolTestFiles)) {
            @{
                RelativePath = $file.FullName.Substring($repositoryRoot.Length + 1).Replace('\', '/')
                FullPath = $file.FullName
            }
        }) + @($sampleCases)

    # The files that give PSScriptAnalyzer a list of severities, in a sample or in a sentence: after
    # the -Severity parameter in any spelling, or under a Severity key. Pester fails the discovery
    # of this whole file for an empty -ForEach (TST-30), so when the last list leaves the
    # documents, the test that uses these cases goes with it.
    $severityCases = @($sampleCases | Where-Object {
            [System.IO.File]::ReadAllText($_.FullPath) -match
            '(?<![\w$.])-Severity[ \t]+\S|(?<![-.\w$])Severity[ \t]*=[ \t]*\S'
        })
}

BeforeAll {
    $repositoryRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
    $buildScript = Join-Path -Path $repositoryRoot -ChildPath 'Tools/Build-AgentInstructions.ps1'
    $manifestPath = Join-Path -Path $repositoryRoot -ChildPath 'standards/manifest.psd1'
    $manifest = Import-PowerShellDataFile -LiteralPath $manifestPath

    # Takes away, or gives back, the right to list a folder. Its files can still be opened by
    # name, so only a listing fails. Returns $false where no such folder can be made: for root on
    # Linux and macOS, which no file mode stops.
    $setListAccess = {
        param([string]$Folder, [switch]$Deny)

        if ($IsWindows) {
            $user = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name
            $change = if ($Deny) { @('/deny', "${user}:(RD)") } else { @('/remove:d', $user) }
            $null = & icacls $Folder @change
        } else {
            if ((& id -u) -eq '0') {
                return $false
            }
            $mode = if ($Deny) { '300' } else { '755' }
            $null = & chmod $mode $Folder
        }
        if ($LASTEXITCODE -ne 0) {
            throw "The access to '$Folder' could not be changed. Exit code $LASTEXITCODE."
        }
        $true
    }

    # Says whether a path matches a glob of the manifest. '**/' matches any number of folders,
    # including none, and '*' stays inside one segment.
    $testGlob = {
        param([string]$Path, [string]$Glob)

        $escaped = [regex]::Escape($Glob).Replace('\*\*/', '(.*/)?').Replace('\*\*', '.*')
        $Path -match ('^' + $escaped.Replace('\*', '[^/]*') + '$')
    }

    # Reads a file, given its path relative to a root folder.
    $readFile = {
        param([string]$Root, [string]$RelativePath)
        [System.IO.File]::ReadAllText((Join-Path -Path $Root -ChildPath $RelativePath))
    }

    # Returns the code fences of a Markdown text as objects with Language, Line, and Code.
    $getCodeFence = {
        param([string]$Text)

        $lines = $Text.Replace("`r`n", "`n").Split("`n")
        $fenceMarker = $null
        $language = $null
        $startLine = 0
        $codeLines = [System.Collections.Generic.List[string]]::new()

        for ($index = 0; $index -lt $lines.Count; $index++) {
            $line = $lines[$index]
            if ($null -eq $fenceMarker) {
                if ($line -match '^\s*(?<marker>`{3,})(?<language>[\w-]*)\s*$') {
                    $fenceMarker = $Matches['marker']
                    $language = $Matches['language']
                    $startLine = $index + 1
                    $codeLines.Clear()
                }
                continue
            }

            if ($line.Trim() -eq $fenceMarker) {
                [PSCustomObject]@{
                    Language = $language
                    Line = $startLine
                    Code = $codeLines -join "`n"
                }
                $fenceMarker = $null
                continue
            }

            $codeLines.Add($line)
        }
    }

    # Returns the PowerShell code of a file as objects with Line and Code: the whole text of a
    # script, and each PowerShell code fence of a Markdown file. Line is the line before the
    # first line of the code, so Line plus a line number inside the code is a line of the file.
    $getCodeUnit = {
        param([string]$FullPath)

        $text = [System.IO.File]::ReadAllText($FullPath).Replace("`r`n", "`n")
        if ($FullPath -like '*.ps1') {
            [PSCustomObject]@{ Line = 0; Code = $text }
        } else {
            & $getCodeFence -Text $text | Where-Object { $_.Language -eq 'powershell' }
        }
    }

    # Builds a minimal standards tree under a folder, for tests of the script's own behavior.
    $newFixtureRepository = {
        param([string]$Root, [string]$RuleText, [string]$CoreText, [string]$SkillText)

        $null = New-Item -Path (Join-Path -Path $Root -ChildPath 'standards/rules') -ItemType Directory -Force
        $manifestText = @'
@{
    Name = 'Fixture-Standards'
    Version = '0.0.1'
    Core = 'standards/core.md'
    Pointer = 'standards/pointer.md'
    Rules = @(
        @{
            Id = 'powershell-sample'
            Prefix = 'SMP'
            Description = 'Sample rules.'
            Globs = @('**/*.ps1', '**/*.psm1')
        }
    )
    Skills = @()
    Reference = @()
}
'@
        $utf8 = [System.Text.UTF8Encoding]::new($false)
        $fixtureFiles = @{
            'standards/manifest.psd1' = $manifestText
            'standards/rules/powershell-sample.md' = $RuleText
            'standards/core.md' = $CoreText
            'standards/pointer.md' = "# Pointer`n`nRead the core file.`n"
        }
        if ($SkillText) {
            $skillFolder = Join-Path -Path $Root -ChildPath 'standards/skills/powershell-sample-skill'
            $null = New-Item -Path $skillFolder -ItemType Directory -Force
            $listedSkill = "Skills = @('powershell-sample-skill')"
            $fixtureFiles['standards/manifest.psd1'] = $manifestText.Replace('Skills = @()', $listedSkill)
            $fixtureFiles['standards/skills/powershell-sample-skill/SKILL.md'] = $SkillText
        }
        foreach ($relativePath in $fixtureFiles.Keys) {
            $fullPath = Join-Path -Path $Root -ChildPath $relativePath
            [System.IO.File]::WriteAllText($fullPath, $fixtureFiles[$relativePath], $utf8)
        }
    }

    $sampleRuleText = @(
        '# Sample rules'
        ''
        '- **SMP-01** First rule, which continues'
        '  on a second line.'
        '- **SMP-02** Second rule.'
        ''
    ) -join "`n"
    $sampleCoreText = "# Core`n`n<!-- rules: SMP-02 -->`n"
}

Describe 'Generated instruction files' -Tag 'Unit' {
    It 'Match their sources' {
        $files = @(& $buildScript -RepositoryRoot $repositoryRoot -Check)

        $files | Should-All { $_.Status -eq 'Current' }
    }

    It 'Put the core rules in the Copilot file' {
        $core = & $readFile -Root $repositoryRoot -RelativePath '.github/copilot-instructions.md'

        $core | Should-MatchString '(?m)^- \*\*STY-02\*\* '
        $core | Should-MatchString '(?m)^- \*\*ERR-10\*\* '
    }

    # GitHub Copilot loads AGENTS.md as well as its own file, so a second copy would load twice.
    It 'Make AGENTS.md a pointer to the Copilot file that repeats no rule' {
        $pointerPath = Join-Path -Path $repositoryRoot -ChildPath 'AGENTS.md'
        $pointer = [System.IO.File]::ReadAllText($pointerPath)

        $pointer | Should-MatchString ([regex]::Escape('`.github/copilot-instructions.md`'))
        $pointer | Should-MatchString "Generated from $([regex]::Escape($manifest.Name))"
        $pointer | Should-NotMatchString '(?m)^- \*\*[A-Z]{3}-\d{2}\*\* '
        (Get-Item -LiteralPath $pointerPath).Length | Should-BeLessThanOrEqual 1000
    }

    It 'Make a Claude Code rule without paths import the core' {
        $relativePath = '.claude/rules/powershell-standards/copilot-instructions.md'
        $rule = (& $readFile -Root $repositoryRoot -RelativePath $relativePath).Replace("`r`n", "`n")

        $rule.StartsWith("@../../../.github/copilot-instructions.md`n") | Should-BeTrue
    }

    It 'Give the Copilot file for <RuleId> only applyTo and description front matter' -ForEach $ruleCases {
        $path = Join-Path -Path $repositoryRoot -ChildPath ".github/instructions/$RuleId.instructions.md"
        $lines = @(Get-Content -LiteralPath $path)
        $closingLine = [array]::IndexOf($lines, '---', 1)

        $lines[0] | Should-BeString '---'
        $closingLine | Should-Be 3
        $lines[1] | Should-BeString "applyTo: `"$($Globs -join ',')`""
        $lines[2] | Should-MatchString '^description: ".+"$'
    }

    # The Claude Code rule repeats no rule text: it carries the globs and imports the Copilot file.
    It 'Make the Claude Code rule for <RuleId> import the Copilot file under the same globs' -ForEach $ruleCases {
        $relativePath = ".claude/rules/powershell-standards/$RuleId.md"
        $rule = (& $readFile -Root $repositoryRoot -RelativePath $relativePath).Replace("`r`n", "`n")
        $copilotFile = ".github/instructions/$RuleId.instructions.md"

        # A rule that applies to every file has no paths, so that it loads when the session starts.
        $expectedStart = "@../../../$copilotFile`n"
        if (($Globs -join ',') -ne '**') {
            $pathLines = ($Globs | ForEach-Object { "  - `"$_`"" }) -join "`n"
            $expectedStart = "---`npaths:`n$pathLines`n---`n`n" + $expectedStart
        }

        $rule.StartsWith($expectedStart) | Should-BeTrue
        $rule | Should-NotMatchString '(?m)^- \*\*[A-Z]{3}-\d{2}\*\* '
        Test-Path -LiteralPath (Join-Path -Path $repositoryRoot -ChildPath $copilotFile) | Should-BeTrue
    }

    It 'Keep the core within 16,000 bytes' {
        $corePath = Join-Path -Path $repositoryRoot -ChildPath '.github/copilot-instructions.md'

        (Get-Item -LiteralPath $corePath).Length | Should-BeLessThanOrEqual 16000
    }

    It 'Keep what loads for <SamplePath> within <Budget> bytes' -ForEach @(
        @{ SamplePath = 'src/Get-Thing.ps1'; Budget = 185000; ExpectedRuleCount = 7 }
        @{ SamplePath = 'Tests/Get-Thing.Tests.ps1'; Budget = 217200; ExpectedRuleCount = 8 }
        @{ SamplePath = 'Module/Module.psm1'; Budget = 203700; ExpectedRuleCount = 8 }
    ) {
        $loadedPaths = [System.Collections.Generic.List[string]]::new()
        $loadedPaths.Add('.github/copilot-instructions.md')
        foreach ($rule in $manifest.Rules) {
            foreach ($glob in $rule.Globs) {
                if (& $testGlob -Path $SamplePath -Glob $glob) {
                    $loadedPaths.Add(".github/instructions/$($rule.Id).instructions.md")
                    break
                }
            }
        }

        $total = 0
        foreach ($loadedPath in $loadedPaths) {
            $total += (Get-Item -LiteralPath (Join-Path -Path $repositoryRoot -ChildPath $loadedPath)).Length
        }

        $loadedPaths | Should-BeCollection -Count ($ExpectedRuleCount + 1)
        $total | Should-BeLessThanOrEqual $Budget
    }

    It 'Give the skill <SkillName> a name that matches its folder and a usable description' -ForEach $skillCases {
        $text = & $readFile -Root $repositoryRoot -RelativePath ".github/skills/$SkillName/SKILL.md"
        $lines = $text.Replace("`r`n", "`n").Split("`n")
        $description = ($lines[2] -replace '^description: ', '')

        $lines[0] | Should-BeString '---'
        $lines[1] | Should-BeString "name: $SkillName"
        $lines[2] | Should-MatchString '^description: \S'
        $lines[3] | Should-BeString '---'
        $SkillName.Length | Should-BeLessThanOrEqual 64
        $description.Length | Should-BeLessThanOrEqual 1024
        $description | Should-MatchString 'Use when'
    }

    It 'Give every agent the same copy of the skill <SkillName>' -ForEach $skillCases {
        $copilotCopy = & $readFile -Root $repositoryRoot -RelativePath ".github/skills/$SkillName/SKILL.md"
        $claudeCopy = & $readFile -Root $repositoryRoot -RelativePath ".claude/skills/$SkillName/SKILL.md"
        $codexCopy = & $readFile -Root $repositoryRoot -RelativePath ".agents/skills/$SkillName/SKILL.md"

        $claudeCopy | Should-BeString $copilotCopy
        $codexCopy | Should-BeString $copilotCopy
        [string]::Equals($claudeCopy, $copilotCopy, [System.StringComparison]::Ordinal) | Should-BeTrue
        [string]::Equals($codexCopy, $copilotCopy, [System.StringComparison]::Ordinal) | Should-BeTrue
    }
}

Describe 'Evidence files' -Tag 'Unit' {
    It 'Has a heading for each rule that <RuleId> lists, and for no other rule' -ForEach $evidenceCases {
        $evidence = (& $readFile -Root $repositoryRoot -RelativePath $RelativePath).Replace("`r`n", "`n")
        $source = & $readFile -Root $repositoryRoot -RelativePath "standards/rules/$RuleId.md"

        $headingIds = @([regex]::Matches($evidence, '(?m)^## (?<ids>.+)$') |
                ForEach-Object { $_.Groups['ids'].Value -split ', ' })
        $pointer = ('full measurements for (?<ids>[A-Z0-9, and-]+) (is|are) in `' +
            [regex]::Escape($RelativePath) + '`')
        $match = [regex]::Match(($source -replace '\s+', ' '), $pointer)
        $listedIds = @([regex]::Matches($match.Groups['ids'].Value, '[A-Z]{3}-\d{2}') |
                ForEach-Object { $_.Value })
        $undefinedIds = @($headingIds | Where-Object { -not $source.Contains("- **$_** ") })

        $headingIds.Count | Should-BeGreaterThan 0
        $listedIds -join ', ' | Should-BeString ($headingIds -join ', ')
        $undefinedIds -join ', ' | Should-BeString ''
    }

    It 'Contains no rule in <RelativePath>' -ForEach $evidenceCases {
        $evidence = & $readFile -Root $repositoryRoot -RelativePath $RelativePath

        $evidence | Should-NotMatchString '(?m)^- \*\*[A-Z]{3}-\d{2}\*\* '
    }

    It 'Does not load <RelativePath> automatically' -ForEach $evidenceCases {
        # A rule whose glob is '**' loads in each session, and not because of the file that is open.
        $matchingGlobs = @($manifest.Rules.Globs | Where-Object { $_ -ne '**' } |
                Where-Object { & $testGlob -Path $RelativePath -Glob $_ })

        # GitHub Copilot loads a file with this ending, in subfolders as well.
        $RelativePath | Should-NotMatchString '\.instructions\.md$'
        $matchingGlobs -join ', ' | Should-BeString ''
    }

    It 'Installs the folder of the evidence files' {
        @($manifest.Reference) -ccontains '.github/instructions/powershell-evidence' | Should-BeTrue
    }
}

Describe 'Content of instruction files and documents' -Tag 'Unit' {
    It 'Has only PowerShell samples that parse in <RelativePath>' -ForEach $sampleCases {
        $text = [System.IO.File]::ReadAllText($FullPath).Replace("`r`n", "`n")
        $fences = @(& $getCodeFence -Text $text | Where-Object { $_.Language -eq 'powershell' })

        $failures = foreach ($fence in $fences) {
            $parseErrors = $null
            $null = [System.Management.Automation.Language.Parser]::ParseInput(
                $fence.Code, [ref]$null, [ref]$parseErrors)
            if ($parseErrors.Count -gt 0) {
                "line $($fence.Line): $($parseErrors[0].Message)"
            }
        }

        @($failures) -join '; ' | Should-BeString ''
    }

    It 'Reports a file that does not parse with each severity filter in <RelativePath>' -ForEach $severityCases {
        # A parse error has the severity ParseError, which a list of Error and Warning omits. The
        # test runs each list that a sample or a sentence gives the way the text gives it: after the
        # -Severity parameter, or under the Severity key of the settings. The test reads the list
        # bare, in quotes, and inside @(). A value that it cannot read, such as a variable, fails
        # the test, so that a list this test does not check is a decision and not an accident.
        $brokenFolder = Join-Path -Path $TestDrive -ChildPath 'broken'
        $null = New-Item -Path $brokenFolder -ItemType Directory -Force
        $brokenPath = Join-Path -Path $brokenFolder -ChildPath 'Get-Broken.ps1'
        Set-Content -LiteralPath $brokenPath -Value "function Get-Broken {`n    if (`$true) {" -Encoding ascii
        $text = [System.IO.File]::ReadAllText($FullPath)
        $forms = @(
            @{ Form = 'parameter'; Pattern = '(?<![\w$.])-Severity[ \t]+(?<value>\S[^\r\n]*)' }
            @{ Form = 'key'; Pattern = '(?<![-.\w$])Severity[ \t]*=[ \t]*(?<value>\S[^\r\n]*)' }
        )
        $itemPattern = '[''"]?(?<name>[A-Za-z]+)[''"]?'
        $listPattern = "^@?\(?\s*(?<items>$itemPattern(?:\s*,\s*$itemPattern)*)"

        $checked = 0
        $problems = foreach ($form in $forms) {
            foreach ($match in [regex]::Matches($text, $form.Pattern)) {
                $value = $match.Groups['value'].Value
                $list = [regex]::Match($value, $listPattern)
                if (-not $list.Success) {
                    "the $($form.Form) value '$value' cannot be read"
                    continue
                }

                $severity = @($list.Groups['name'].Captures | ForEach-Object { $_.Value })
                $analyzerParameters = @{ Path = $brokenFolder; Recurse = $true }
                if ($form.Form -eq 'key') {
                    $analyzerParameters['Settings'] = @{ Severity = $severity }
                } else {
                    $analyzerParameters['Severity'] = $severity
                }
                $findings = @(Invoke-ScriptAnalyzer @analyzerParameters)
                $checked++
                if (@($findings | Where-Object { "$($_.Severity)" -eq 'ParseError' }).Count -eq 0) {
                    "the $($form.Form) list '$($severity -join ', ')' reports no parse error"
                }
            }
        }

        $checked | Should-BeGreaterThan 0
        @($problems | Sort-Object -Unique) -join '; ' | Should-BeString ''
    }

    It 'Imports a module in a new process with the call of the MOD-11 sample' {
        # The test takes the call from the rule as it is written, and runs it on the example module.
        # A call that the child process cannot parse ends with exit code 1 and returns no name.
        $rulePath = Join-Path -Path $repositoryRoot -ChildPath 'standards/rules/powershell-modules.md'
        $ruleText = [System.IO.File]::ReadAllText($rulePath).Replace("`r`n", "`n")
        $callPattern = '(?ms)^\$exported = @\(& pwsh .*?^    \} -args \$manifestPath\)$'
        $call = [regex]::Match($ruleText, $callPattern)
        $examplePath = 'powershell-standards/Examples/Module-Structure-Example/ModuleExample.psd1'
        $manifestPath = Join-Path -Path $repositoryRoot -ChildPath $examplePath

        $call.Success | Should-BeTrue -Because 'the sample should contain the call'
        $exported = $null
        . ([scriptblock]::Create($call.Value))

        $LASTEXITCODE | Should-Be 0
        $expected = @((Import-PowerShellDataFile -LiteralPath $manifestPath).FunctionsToExport)
        $exported | Should-BeCollection $expected -IgnoreOrder
    }

    Context 'The path and file name samples of the security rules' {
        BeforeAll {
            # The setup takes the functions from the rule as it is written.
            $rulePath = Join-Path -Path $repositoryRoot -ChildPath 'standards/rules/powershell-security.md'
            $securityRuleText = [System.IO.File]::ReadAllText($rulePath).Replace("`r`n", "`n")
            foreach ($functionName in 'Test-PathInRoot', 'Protect-UserInput') {
                $sample = [regex]::Match($securityRuleText, "(?ms)^function $functionName \{.*?^\}$")
                if (-not $sample.Success) {
                    throw "The security rules contain no function $functionName."
                }
                . ([scriptblock]::Create($sample.Value))
            }

            $isWindowsHost = $PSVersionTable.PSVersion.Major -lt 6 -or $IsWindows
            $root = Join-Path -Path $TestDrive -ChildPath 'root'
            $outside = Join-Path -Path $TestDrive -ChildPath 'outside'
            $null = New-Item -Path (Join-Path -Path $root -ChildPath 'reports') -ItemType Directory
            $null = New-Item -Path $outside -ItemType Directory
            Set-Content -LiteralPath (Join-Path -Path $outside -ChildPath 'target.txt') -Value 'x' -Encoding ascii

            # The script block removes a link as a link, so that it does not empty the folder that
            # the link points to.
            $removeLink = {
                param([string]$LinkPath, [switch]$ToFile)

                if ($isWindowsHost -and -not $ToFile) {
                    [System.IO.Directory]::Delete($LinkPath)
                } else {
                    [System.IO.File]::Delete($LinkPath)
                }
            }
        }

        It 'Refuses a path through a link to a folder with the function of the SEC-12 sample' {
            # A comparison of the two paths as text answers that the path is inside the root, and
            # the file is then written outside it. A junction on Windows and a symbolic link
            # elsewhere need no elevation.
            $link = Join-Path -Path $root -ChildPath 'out'
            $linkType = if ($isWindowsHost) { 'Junction' } else { 'SymbolicLink' }
            $null = New-Item -Path $link -ItemType $linkType -Value $outside
            try {
                $throughLink = Join-Path -Path 'out' -ChildPath 'a.txt'
                $inFolder = Join-Path -Path 'reports' -ChildPath 'a.txt'
                $nothingThere = Join-Path -Path 'new' -ChildPath 'a.txt'
                $aboveRoot = Join-Path -Path (Join-Path -Path '..' -ChildPath 'outside') -ChildPath 'a.txt'

                Test-PathInRoot -Root $root -ChildPath $throughLink | Should-BeFalse
                Test-PathInRoot -Root $root -ChildPath $inFolder | Should-BeTrue
                Test-PathInRoot -Root $root -ChildPath $nothingThere | Should-BeTrue
                Test-PathInRoot -Root $root -ChildPath $aboveRoot | Should-BeFalse
            } finally {
                & $removeLink -LinkPath $link
            }
        }

        It 'Answers <Answer> without an error for <Place> with the function of the SEC-12 sample' -ForEach @(
            @{ Place = 'a relative path in a sibling'; Parts = '..', 'root2', 'b.txt'; Answer = $false }
            @{ Place = 'a full path in a sibling'; Base = '<parent>'; Parts = 'root2', 'b.txt'; Answer = $false }
            @{ Place = 'a full path above the root'; Base = '<parent>'; Parts = , 'secret.txt'; Answer = $false }
            @{ Place = 'a full path in the root'; Base = '<root>'; Parts = 'reports', 'b.txt'; Answer = $true }
        ) {
            # The name of the sibling folder starts with the name of the root. The root is compared
            # with the separator at its end: as text, '<parent>/root2/b.txt' starts with
            # '<parent>/root' too.
            $childPath = switch ($Base) {
                '<parent>' { Split-Path -Path $root -Parent }
                '<root>' { $root }
                default { $null }
            }
            foreach ($part in $Parts) {
                $childPath = if ($childPath) { Join-Path -Path $childPath -ChildPath $part } else { $part }
            }

            $output = @(Test-PathInRoot -Root $root -ChildPath $childPath -ErrorAction Continue 2>&1)

            $output | Should-BeCollection -Count 1
            $output[0] | Should-Be $Answer
        }

        It 'Refuses a symbolic link to a file with the function of the SEC-12 sample' {
            $link = Join-Path -Path $root -ChildPath 'link.txt'
            $target = Join-Path -Path $outside -ChildPath 'target.txt'
            try {
                $null = New-Item -Path $link -ItemType SymbolicLink -Value $target -ErrorAction Stop
            } catch {
                if (-not $isWindowsHost) {
                    # Linux and macOS need no right for the link, so a failure here is a failure.
                    throw
                }

                # Windows makes a symbolic link only for an elevated process or in Developer Mode.
                Set-ItResult -Skipped -Because 'this session may not make a symbolic link'
                return
            }

            try {
                Test-PathInRoot -Root $root -ChildPath 'link.txt' | Should-BeFalse
            } finally {
                & $removeLink -LinkPath $link -ToFile
            }
        }

        It 'Answers no and reports why for a path that it cannot resolve with the function of the SEC-12 sample' {
            # Without the outer try, the failed call ends only its statement and the function
            # goes on to answer that the path is inside the root.
            $output = @(Test-PathInRoot -Root $root -ChildPath "a$([char]0)b.txt" -ErrorAction Continue 2>&1)
            $errors = @($output | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] })
            $answers = @($output | Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] })

            $errors | Should-BeCollection -Count 1
            $answers | Should-BeCollection -Count 1
            $answers[0] | Should-BeFalse
        }

        It 'Refuses the root <RootForm>, which is not a full path, with the SEC-12 sample' -ForEach @(
            @{ RootForm = '.' }
            @{ RootForm = 'reports' }
            @{ RootForm = '<drive>:' }
            @{ RootForm = '<drive>:reports' }
            @{ RootForm = '<separator>' }
        ) {
            # '<drive>:' and '<separator>' are rooted paths on Windows, and still not full paths.
            # On Linux and macOS a single separator is the root folder, which is a full path.
            $separatorText = [string][System.IO.Path]::DirectorySeparatorChar
            if ($RootForm -like '<*' -and -not $isWindowsHost) {
                Set-ItResult -Skipped -Because 'a drive letter and a root without a drive are forms of Windows'
                return
            }

            $driveLetter = ([System.IO.Path]::GetPathRoot($root))[0]
            $rootText = $RootForm.Replace('<drive>', $driveLetter).Replace('<separator>', $separatorText)
            # The location and the process directory are both the allowed folder, so GetFullPath()
            # would resolve the relative forms to a folder in which the path exists.
            $processDirectory = [System.Environment]::CurrentDirectory
            Push-Location -LiteralPath $root
            [System.Environment]::CurrentDirectory = $root
            try {
                $inFolder = Join-Path -Path 'reports' -ChildPath 'a.txt'
                $output = @(Test-PathInRoot -Root $rootText -ChildPath $inFolder -ErrorAction Continue 2>&1)
            } finally {
                [System.Environment]::CurrentDirectory = $processDirectory
                Pop-Location
            }
            $errors = @($output | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] })
            $answers = @($output | Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] })

            $errors | Should-BeCollection -Count 1
            $errors[0].FullyQualifiedErrorId | Should-BeLikeString 'RootNotFullPath*'
            $answers | Should-BeCollection -Count 1
            $answers[0] | Should-BeFalse
        }

        It 'Refuses the child path <ChildForm>, which is rooted and not full, with the SEC-12 sample' -ForEach @(
            @{ ChildForm = '<drive>:a.txt' }
            @{ ChildForm = '<drive>:reports\a.txt' }
            @{ ChildForm = '\reports\a.txt' }
        ) {
            if (-not $isWindowsHost) {
                Set-ItResult -Skipped -Because 'a path that is rooted and not full is a form of Windows'
                return
            }

            $driveLetter = ([System.IO.Path]::GetPathRoot($root))[0]
            $childText = $ChildForm.Replace('<drive>', $driveLetter)
            # The process directory is the allowed folder, so GetFullPath() would resolve the path
            # into it, and the location is another folder, where a cmdlet would read the path.
            $processDirectory = [System.Environment]::CurrentDirectory
            Push-Location -LiteralPath $outside
            [System.Environment]::CurrentDirectory = $root
            try {
                $output = @(Test-PathInRoot -Root $root -ChildPath $childText -ErrorAction Continue 2>&1)
            } finally {
                [System.Environment]::CurrentDirectory = $processDirectory
                Pop-Location
            }
            $errors = @($output | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] })
            $answers = @($output | Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] })

            $errors | Should-BeCollection -Count 1
            $errors[0].FullyQualifiedErrorId | Should-BeLikeString 'ChildPathNotFullPath*'
            $answers | Should-BeCollection -Count 1
            $answers[0] | Should-BeFalse
        }

        It 'Takes the root written as <RootForm> as a full path with the SEC-12 sample' -ForEach @(
            @{ RootForm = '\\?\<root>' }
            @{ RootForm = '<root with forward slashes>' }
        ) {
            if (-not $isWindowsHost) {
                Set-ItResult -Skipped -Because 'both forms are forms of Windows'
                return
            }

            # '\\?\' before the path starts with two separators, as a UNC path does, and needs no share.
            $rootText = $RootForm.Replace('<root with forward slashes>', $root.Replace('\', '/'))
            $rootText = $rootText.Replace('<root>', $root)
            $inFolder = Join-Path -Path 'reports' -ChildPath 'a.txt'
            $output = @(Test-PathInRoot -Root $rootText -ChildPath $inFolder -ErrorAction Continue 2>&1)

            $output | Should-BeCollection -Count 1
            $output[0] | Should-BeTrue
        }

        It 'Takes a child path that is a full path with the SEC-12 sample' {
            $fullChild = Join-Path -Path (Join-Path -Path $root -ChildPath 'reports') -ChildPath 'a.txt'
            $output = @(Test-PathInRoot -Root $root -ChildPath $fullChild -ErrorAction Continue 2>&1)

            $output | Should-BeCollection -Count 1
            $output[0] | Should-BeTrue
        }

        It 'Takes the root of a drive or of the file system as a full path with the SEC-12 sample' {
            # The answer depends on the folders between that root and the test drive, where a
            # link can stand, so the test asserts only that the root itself is not refused.
            $driveRoot = [System.IO.Path]::GetPathRoot($root)
            $belowRoot = $root.Substring($driveRoot.Length)
            $output = @(Test-PathInRoot -Root $driveRoot -ChildPath $belowRoot -ErrorAction Continue 2>&1)
            $refusals = @($output | Where-Object {
                    $_ -is [System.Management.Automation.ErrorRecord] -and
                    $_.FullyQualifiedErrorId -like 'RootNotFullPath*'
                })
            $answers = @($output | Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] })

            $refusals.Count | Should-Be 0
            $answers | Should-BeCollection -Count 1
        }

        It 'Answers no for a link that it may not read with the function of the SEC-12 sample' {
            if (-not $isWindowsHost) {
                Set-ItResult -Skipped -Because 'the access rules are set with icacls'
                return
            }

            # The shortest guard. A terminating error from the function would end only the if
            # statement, and a caller without try would go on to read the file.
            $readGuarded = {
                param([string]$AllowedRoot, [string]$RelativePath)

                if (-not (Test-PathInRoot -Root $AllowedRoot -ChildPath $RelativePath -ErrorAction Continue)) {
                    return 'refused'
                }

                Get-Content -LiteralPath (Join-Path -Path $AllowedRoot -ChildPath $RelativePath) -Raw
            }

            $locked = Join-Path -Path $root -ChildPath 'locked'
            $link = Join-Path -Path $locked -ChildPath 'j'
            $null = New-Item -Path $locked -ItemType Directory
            $null = New-Item -Path $link -ItemType Junction -Value $outside
            $account = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name
            # The attributes of the junction cannot be read, and neither can the folder be listed,
            # which is the other way to learn them.
            $null = & icacls $link /deny "${account}:(RA)" /L
            $null = & icacls $locked /deny "${account}:(RD)"
            try {
                $canRead = $true
                try {
                    $null = [System.IO.File]::GetAttributes($link)
                } catch {
                    $canRead = $false
                }
                if ($canRead) {
                    Set-ItResult -Skipped -Because 'this session reads the attributes in spite of the rule'
                    return
                }

                $throughLink = Join-Path -Path (Join-Path -Path 'locked' -ChildPath 'j') -ChildPath 'target.txt'
                $output = @(Test-PathInRoot -Root $root -ChildPath $throughLink -ErrorAction Continue 2>&1)
                $errors = @($output | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] })
                $answers = @($output | Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] })
                $guardOutput = @(& $readGuarded -AllowedRoot $root -RelativePath $throughLink 2>&1)
                $guarded = @($guardOutput | Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] })

                $errors | Should-BeCollection -Count 1
                $answers | Should-BeCollection -Count 1
                $answers[0] | Should-BeFalse
                $guarded | Should-BeCollection @('refused')
            } finally {
                $null = & icacls $locked /remove:d $account
                $null = & icacls $link /remove:d $account /L
                & $removeLink -LinkPath $link
            }
        }

        It 'Accepts the file name <Name> with the function of the SEC-17 sample' -ForEach @(
            @{ Name = 'report.txt' }
            @{ Name = 'a.b.txt' }
            @{ Name = '.gitignore' }
            @{ Name = 'COM10' }
            @{ Name = 'console.log' }
        ) {
            Protect-UserInput -InputString $Name -InputType FileName | Should-Be $Name
        }

        It 'Refuses the file name <Description> with the function of the SEC-17 sample' -ForEach @(
            @{ Description = 'dir.'; Name = 'dir.' }
            @{ Description = 'file.txt and a space'; Name = 'file.txt ' }
            @{ Description = 'NUL'; Name = 'NUL' }
            @{ Description = 'nul.txt'; Name = 'nul.txt' }
            @{ Description = 'COM1'; Name = 'COM1' }
            @{ Description = 'con'; Name = 'con' }
            @{ Description = 'LPT1.log'; Name = 'LPT1.log' }
            @{ Description = 'COM and a superscript one'; Name = 'COM' + [char]0xB9 }
            @{ Description = 'LPT and a superscript three, with an extension'; Name = 'LPT' + [char]0xB3 + '.txt' }
        ) {
            { Protect-UserInput -InputString $Name -InputType FileName } |
                Should-Throw -FullyQualifiedErrorId 'InputRejected,Protect-UserInput'
        }

        It 'Checks the characters of a file name against the list of the platform' {
            # GetInvalidFileNameChars() returns the list of the platform that the code runs on, so
            # a colon is refused on Windows and is an ordinary character elsewhere.
            if ($isWindowsHost) {
                { Protect-UserInput -InputString 'a:b' -InputType FileName } |
                    Should-Throw -FullyQualifiedErrorId 'InputRejected,Protect-UserInput'
            } else {
                Protect-UserInput -InputString 'a:b' -InputType FileName | Should-Be 'a:b'
            }
        }

        It 'Has the same device names in both file name samples of SEC-17' {
            $helperPattern = [regex]::Match($securityRuleText, "(?m)^\s*\`$reservedName = '(?<pattern>[^']+)'$")
            $helperPattern.Success | Should-BeTrue -Because 'Protect-UserInput should contain the pattern'
            $inParameter = "`$_ -notmatch '$($helperPattern.Groups['pattern'].Value)'"

            $securityRuleText.Contains($inParameter) | Should-BeTrue -Because (
                'the ValidateScript sample should refuse the names that Protect-UserInput refuses')
        }
    }

    It 'Lays out every PowerShell sample as the shipped settings check in <RelativePath>' -ForEach $sampleCases {
        # The layout rules of the settings file that the installer gives a project, read from that
        # file so that the test follows it. A project that copies a sample must not fail the
        # layout gate that the same standards tell it to switch on.
        $settingsPath = Join-Path -Path $repositoryRoot -ChildPath 'PSScriptAnalyzerSettings.psd1'
        $shipped = Import-PowerShellDataFile -LiteralPath $settingsPath
        $settings = @{ IncludeRules = @($shipped['Rules'].Keys); Rules = $shipped['Rules'] }
        $text = [System.IO.File]::ReadAllText($FullPath).Replace("`r`n", "`n")
        $fences = @(& $getCodeFence -Text $text | Where-Object { $_.Language -eq 'powershell' })

        $failures = foreach ($fence in $fences) {
            # A sample inside a list item is indented as a whole. That indent is not part of it.
            $codeLines = $fence.Code.Split("`n")
            $margin = ($codeLines | Where-Object { $_.Trim() } |
                    ForEach-Object { $_.Length - $_.TrimStart().Length } |
                    Measure-Object -Minimum).Minimum
            $code = ($codeLines | ForEach-Object {
                    if ($_.Length -ge $margin) { $_.Substring($margin) } else { $_ }
                }) -join "`n"
            foreach ($finding in @(Invoke-ScriptAnalyzer -ScriptDefinition $code -Settings $settings)) {
                "line $($fence.Line + $finding.Line) $($finding.RuleName)"
            }
        }

        @($failures) -join '; ' | Should-BeString ''
    }

    It 'Imports a module under test by its folder in <RelativePath>' -ForEach $importGuardCases {
        # A guard whose condition asks Get-Module is satisfied by a copy that is not the code under
        # test: by any copy when it asks for the name, and by the source beside a second copy when
        # it looks for the source among the copies (TST-05). The guard of the rule reads the copies
        # into a variable first, so no condition of an if statement may call Get-Module, in any
        # spelling. A query with -ListAvailable asks what is installed, and the test leaves it
        # alone.
        $inCondition = foreach ($unit in & $getCodeUnit -FullPath $FullPath) {
            $ast = [System.Management.Automation.Language.Parser]::ParseInput(
                $unit.Code, [ref]$null, [ref]$null)
            $ifStatements = $ast.FindAll(
                { param($node) $node -is [System.Management.Automation.Language.IfStatementAst] }, $true)
            $clauses = foreach ($ifStatement in $ifStatements) {
                $ifStatement.Clauses
            }
            foreach ($clause in $clauses) {
                $calls = $clause.Item1.FindAll(
                    {
                        param($node)
                        $node -is [System.Management.Automation.Language.CommandAst] -and
                        $node.GetCommandName() -eq 'Get-Module'
                    }, $true)
                foreach ($call in $calls) {
                    if ($call.Extent.Text -notmatch '-ListAvailable') {
                        "line $($unit.Line + $call.Extent.StartLineNumber)"
                    }
                }
            }
        }

        @($inCondition | Sort-Object -Unique) -join '; ' | Should-BeString ''
    }

    It 'Counts every call beside a filtered call count in <RelativePath>' -ForEach $callCountCases {
        # A count with -ParameterFilter says nothing about the calls that do not match, so a test
        # that claims "the" call passes when a second one was made another way (TST-22). A filtered
        # count of one or more therefore stands beside a count of the same mock in the same test
        # that omits no call: one with -ExclusiveFilter, or one with -Times and -Exactly and no
        # filter. Without -Exactly a count means "at least". The same mock is the same command,
        # module, and scope. A count of zero claims nothing about other calls, and the test leaves
        # it alone. When the parameters of a count come from a splatted hashtable, the test reads
        # them from the hashtable that the file assigns to that variable. It reports the count when
        # the file assigns none. In a Markdown file the test reads each PowerShell sample by itself.
        # It does not read a count that stands outside an It block, as in a sample of one line.
        $isCommand = {
            param($node, $name)
            $node -is [System.Management.Automation.Language.CommandAst] -and $node.GetCommandName() -eq $name
        }
        $isTest = { param($node) & $isCommand $node 'It' }.GetNewClosure()
        $isCount = { param($node) & $isCommand $node 'Should-Invoke' }.GetNewClosure()
        $isAssignment = { param($node) $node -is [System.Management.Automation.Language.AssignmentStatementAst] }
        $isHashtable = { param($node) $node -is [System.Management.Automation.Language.HashtableAst] }
        $names = 'CommandName', 'ModuleName', 'Scope', 'Times', 'Exactly', 'ParameterFilter', 'ExclusiveFilter'

        $alone = foreach ($unit in & $getCodeUnit -FullPath $FullPath) {
            $ast = [System.Management.Automation.Language.Parser]::ParseInput($unit.Code, [ref]$null, [ref]$null)
            $assignments = $ast.FindAll($isAssignment, $true)
            foreach ($test in $ast.FindAll($isTest, $true)) {
                $counts = foreach ($call in $test.FindAll($isCount, $true)) {
                    $given = @{ Line = $call.Extent.StartLineNumber; Unread = $false }
                    $elements = $call.CommandElements
                    for ($index = 1; $index -lt $elements.Count; $index++) {
                        $element = $elements[$index]
                        if ($element -is [System.Management.Automation.Language.CommandParameterAst]) {
                            $name = $names | Where-Object { $_ -eq $element.ParameterName }
                            $value = $element.Argument
                            $takesNext = ($null -eq $value -and $element.ParameterName -ne 'Exactly' -and
                                $index + 1 -lt $elements.Count)
                            if ($takesNext) {
                                $index++
                                $value = $elements[$index]
                            }
                            if ($name) {
                                $given[$name] = 'True'
                                if ($null -ne $value) {
                                    $given[$name] = $value.Extent.Text.Trim('''"')
                                }
                            }
                            continue
                        }

                        $isSplat = ($element -is [System.Management.Automation.Language.VariableExpressionAst] -and
                            $element.Splatted)
                        if (-not $isSplat) {
                            # The first argument without a parameter name is the command.
                            if (-not $given.ContainsKey('CommandName')) {
                                $given['CommandName'] = $element.Extent.Text.Trim('''"')
                            }
                            continue
                        }

                        # The nearest assignment of a hashtable to the variable, above the call.
                        $variableText = '$' + $element.VariablePath.UserPath
                        $source = $assignments | Where-Object {
                            $_.Left.Extent.Text -eq $variableText -and
                            $_.Extent.StartOffset -lt $call.Extent.StartOffset
                        } | Select-Object -Last 1
                        $table = if ($source) { $source.Right.Find($isHashtable, $true) }
                        if (-not $table) {
                            $given.Unread = $true
                            continue
                        }

                        foreach ($pair in $table.KeyValuePairs) {
                            $name = $names | Where-Object { $_ -eq $pair.Item1.Extent.Text.Trim('''"') }
                            if ($name -and -not $given.ContainsKey($name)) {
                                $given[$name] = $pair.Item2.Extent.Text.Trim('''"')
                            }
                        }
                    }

                    $isExact = $given.ContainsKey('Times') -and $given['Exactly'] -in 'True', '$true'
                    [PSCustomObject]@{
                        Line = $given.Line
                        Unread = $given.Unread
                        Mock = "$($given['CommandName'])|$($given['ModuleName'])|$($given['Scope'])"
                        IsFiltered = $given.ContainsKey('ParameterFilter')
                        IsZero = $given['Times'] -eq '0'
                        IsWhole = ($given.ContainsKey('ExclusiveFilter') -or
                            ($isExact -and -not $given.ContainsKey('ParameterFilter')))
                    }
                }

                foreach ($count in $counts) {
                    if ($count.Unread) {
                        "line $($unit.Line + $count.Line): the splatted parameters were not found"
                        continue
                    }
                    if (-not $count.IsFiltered -or $count.IsZero) {
                        continue
                    }

                    $whole = @($counts | Where-Object { $_.IsWhole -and $_.Mock -eq $count.Mock })
                    if ($whole.Count -eq 0) {
                        "line $($unit.Line + $count.Line)"
                    }
                }
            }
        }

        @($alone) -join '; ' | Should-BeString ''
    }

    It 'Names only files that exist in <RelativePath>' -ForEach $markdownCases {
        $text = [System.IO.File]::ReadAllText($FullPath).Replace("`r`n", "`n")
        $mentioned = [regex]::Matches($text, '`(?<path>\.github/instructions/[\w./-]+\.md)`') |
            ForEach-Object { $_.Groups['path'].Value } |
            Sort-Object -Unique

        $missing = foreach ($mentionedPath in $mentioned) {
            if (-not (Test-Path -LiteralPath (Join-Path -Path $repositoryRoot -ChildPath $mentionedPath))) {
                $mentionedPath
            }
        }

        @($missing) -join ', ' | Should-BeString ''
    }

    It 'Links only to files that ship with the instructions in <RelativePath>' -ForEach $markdownCases {
        $text = [System.IO.File]::ReadAllText($FullPath).Replace("`r`n", "`n")
        $prose = $text
        foreach ($fence in & $getCodeFence -Text $text) {
            if ($fence.Code) {
                $prose = $prose.Replace($fence.Code, '')
            }
        }
        # Inline code can contain text that looks like a link, such as `[void](...)`.
        $prose = $prose -replace '`[^`\n]+`', ''
        $targets = [regex]::Matches($prose, '\]\((?<target>[^)#\s]+)(#[^)]*)?\)') |
            ForEach-Object { $_.Groups['target'].Value } |
            Where-Object { $_ -notmatch '^(https?:|mailto:)' } |
            Sort-Object -Unique

        $separator = [System.IO.Path]::DirectorySeparatorChar
        $shippedRoot = (Join-Path -Path $repositoryRoot -ChildPath '.github/instructions') + $separator
        $fileFolder = Split-Path -Path $FullPath -Parent
        $broken = foreach ($target in $targets) {
            $resolved = [System.IO.Path]::GetFullPath((Join-Path -Path $fileFolder -ChildPath $target))
            $isShipped = $resolved.StartsWith($shippedRoot, [System.StringComparison]::OrdinalIgnoreCase)
            if (-not $isShipped -or -not (Test-Path -LiteralPath $resolved)) {
                $target
            }
        }

        @($broken) -join ', ' | Should-BeString ''
    }

    It 'Has only ASCII PowerShell samples and no emoji in <RelativePath>' -ForEach $sampleCases {
        $text = [System.IO.File]::ReadAllText($FullPath).Replace("`r`n", "`n")
        $fences = @(& $getCodeFence -Text $text | Where-Object { $_.Language -eq 'powershell' })

        # Agents copy samples into source files, where non-ASCII characters break Windows PowerShell 5.1.
        $nonAsciiSamples = foreach ($fence in $fences) {
            if ($fence.Code -match '[^\x00-\x7F]') {
                "line $($fence.Line)"
            }
        }

        # Surrogate pairs, the symbol and dingbat blocks, and the emoji variation selector. The test
        # builds the pattern from character codes so that this file stays ASCII.
        $surrogatePair = '[{0}-{1}][{2}-{3}]' -f [char]0xD83C, [char]0xDBFF, [char]0xDC00, [char]0xDFFF
        $symbolBlocks = '[{0}-{1}]' -f [char]0x2600, [char]0x27BF
        $emojiPattern = "$surrogatePair|$symbolBlocks|$([char]0xFE0F)"
        $emojiCount = [regex]::Matches($text, $emojiPattern).Count

        @($nonAsciiSamples) -join ', ' | Should-BeString ''
        $emojiCount | Should-Be 0
    }
}

Describe 'Build-AgentInstructions.ps1' -Tag 'Unit' {
    BeforeEach {
        $fixtureRoot = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid().ToString('N'))
        & $newFixtureRepository -Root $fixtureRoot -RuleText $sampleRuleText -CoreText $sampleCoreText
    }

    It 'Writes a Copilot file, a Claude Code rule, and the three core files' {
        $files = @(& $buildScript -RepositoryRoot $fixtureRoot)
        $copilotFile = '.github/instructions/powershell-sample.instructions.md'
        $claudeFile = '.claude/rules/powershell-standards/powershell-sample.md'

        $files | Should-BeCollection -Count 5
        $files | Should-All { $_.Status -eq 'Written' }
        Test-Path -LiteralPath (Join-Path -Path $fixtureRoot -ChildPath $copilotFile) | Should-BeTrue
        Test-Path -LiteralPath (Join-Path -Path $fixtureRoot -ChildPath $claudeFile) | Should-BeTrue
    }

    It 'Copies a listed rule into the core and leaves out the others' {
        $null = & $buildScript -RepositoryRoot $fixtureRoot
        $core = & $readFile -Root $fixtureRoot -RelativePath '.github/copilot-instructions.md'

        $core | Should-MatchString '- \*\*SMP-02\*\* Second rule\.'
        $core | Should-NotMatchString 'SMP-01'
        $core | Should-MatchString 'Generated from Fixture-Standards 0\.0\.1'
    }

    It 'Writes the pointer to AGENTS.md, a rule that imports the core, and no CLAUDE.md' {
        $null = & $buildScript -RepositoryRoot $fixtureRoot
        $pointer = & $readFile -Root $fixtureRoot -RelativePath 'AGENTS.md'
        $coreRulePath = '.claude/rules/powershell-standards/copilot-instructions.md'
        $coreRule = & $readFile -Root $fixtureRoot -RelativePath $coreRulePath

        $pointer | Should-MatchString '(?s)^# Pointer\n\n> Generated from Fixture-Standards 0\.0\.1'
        $pointer | Should-MatchString 'Read the core file\.'
        $pointer | Should-NotMatchString 'SMP-0'
        $coreRule.StartsWith("@../../../.github/copilot-instructions.md`n") | Should-BeTrue
        Test-Path -LiteralPath (Join-Path -Path $fixtureRoot -ChildPath 'CLAUDE.md') | Should-BeFalse
    }

    It 'Fails when the pointer source does not start with a heading' {
        $pointerPath = Join-Path -Path $fixtureRoot -ChildPath 'standards/pointer.md'
        Set-Content -LiteralPath $pointerPath -Value 'No heading.' -Encoding ascii

        { & $buildScript -RepositoryRoot $fixtureRoot } |
            Should-Throw -ExceptionMessage '*must start with a level-one heading*'
    }

    It 'Keeps the whole nested list of a rule when it copies the rule into the core' {
        $ruleWithList = @(
            '- **SMP-01** First rule, when all of these are true:'
            ''
            '  - The first item, which continues'
            '    on a second line.'
            '  - The second item.'
            ''
            '  The end of the first rule.'
        )
        $secondRule = @('- **SMP-02** Second rule, which continues', '  on a second line.')
        $ruleText = @('# Sample rules', '') + $ruleWithList + @('') + $secondRule + @('', 'A note.')
        $root = Join-Path -Path $TestDrive -ChildPath 'nested-list'
        $fixture = @{
            Root = $root
            RuleText = ($ruleText -join "`n") + "`n"
            CoreText = "# Core`n`n<!-- rules: SMP-01, SMP-02 -->`n"
        }
        & $newFixtureRepository @fixture

        & $buildScript -RepositoryRoot $root | Out-Null
        $core = & $readFile -Root $root -RelativePath '.github/copilot-instructions.md'

        $expected = ($ruleWithList + $secondRule) -join "`n"
        $core.Replace("`r`n", "`n").TrimEnd().EndsWith("`n$expected") | Should-BeTrue
    }

    It 'Fails when a line of a rule has an indentation of <Count> spaces' -ForEach @(
        @{ Count = 0 }
        @{ Count = 1 }
    ) {
        $secondLine = (' ' * $Count) + 'with too little indentation.'
        $fixture = @{
            Root = Join-Path -Path $TestDrive -ChildPath "indentation-$Count"
            RuleText = "# Sample rules`n`n- **SMP-01** First rule, which continues`n$secondLine`n"
            CoreText = "# Core`n`n<!-- rules: SMP-01 -->`n"
        }
        & $newFixtureRepository @fixture

        $expected = ('Rule SMP-01 continues on a line without an indentation of two spaces*' +
            'Indent the line, or put an empty line before it to end the rule.')
        { & $buildScript -RepositoryRoot $fixture.Root } | Should-Throw -ExceptionMessage $expected
    }

    It 'Fails when a line of a rule starts with <Text>, which is not a heading' -ForEach @(
        @{ Text = '#148 for the reason.' }
        @{ Text = '####### seven number signs.' }
    ) {
        $ruleText = "# Sample rules`n`n- **SMP-01** First rule, see`n$Text`n"
        $coreText = "# Core`n`n<!-- rules: SMP-01 -->`n"
        & $newFixtureRepository -Root $fixtureRoot -RuleText $ruleText -CoreText $coreText

        $expected = ('Rule SMP-01 continues on a line without an indentation of two spaces*' +
            'Indent the line, or put an empty line before it to end the rule.')
        { & $buildScript -RepositoryRoot $fixtureRoot } | Should-Throw -ExceptionMessage $expected
    }

    It 'Keeps a line that has a tab as its indentation when it copies the rule into the core' {
        $rule = "- **SMP-01** First rule:`n`n`t- The first item."
        $fixture = @{
            Root = Join-Path -Path $TestDrive -ChildPath 'tab'
            RuleText = "# Sample rules`n`n$rule`n"
            CoreText = "# Core`n`n<!-- rules: SMP-01 -->`n"
        }
        & $newFixtureRepository @fixture

        & $buildScript -RepositoryRoot $fixture.Root | Out-Null
        $core = & $readFile -Root $fixture.Root -RelativePath '.github/copilot-instructions.md'

        $core.Replace("`r`n", "`n").TrimEnd().EndsWith("`n$rule") | Should-BeTrue
    }

    It 'Ends a rule at a heading when it copies the rule into the core' {
        $fixture = @{
            Root = Join-Path -Path $TestDrive -ChildPath 'heading'
            RuleText = "# Sample rules`n`n- **SMP-01** First rule.`n## Notes`n"
            CoreText = "# Core`n`n<!-- rules: SMP-01 -->`n"
        }
        & $newFixtureRepository @fixture

        & $buildScript -RepositoryRoot $fixture.Root | Out-Null
        $core = & $readFile -Root $fixture.Root -RelativePath '.github/copilot-instructions.md'

        $core.Replace("`r`n", "`n").TrimEnd().EndsWith("`n- **SMP-01** First rule.") | Should-BeTrue
    }

    It 'Keeps a rule''s continuation line when it copies the rule into the core' {
        $coreText = "# Core`n`n<!-- rules: SMP-01 -->`n"
        & $newFixtureRepository -Root $fixtureRoot -RuleText $sampleRuleText -CoreText $coreText

        $null = & $buildScript -RepositoryRoot $fixtureRoot
        $core = & $readFile -Root $fixtureRoot -RelativePath '.github/copilot-instructions.md'

        $core | Should-MatchString '(?s)First rule, which continues\n  on a second line\.'
    }

    It 'Reports every file as current on a second run' {
        $null = & $buildScript -RepositoryRoot $fixtureRoot
        $files = @(& $buildScript -RepositoryRoot $fixtureRoot -Check)

        $files | Should-BeCollection -Count 5
        $files | Should-All { $_.Status -eq 'Current' }
    }

    It 'Fails the check when a generated file was edited by hand' {
        $null = & $buildScript -RepositoryRoot $fixtureRoot
        $corePath = Join-Path -Path $fixtureRoot -ChildPath '.github/copilot-instructions.md'
        Add-Content -LiteralPath $corePath -Value 'edited' -Encoding ascii

        { & $buildScript -RepositoryRoot $fixtureRoot -Check } |
            Should-Throw -ExceptionMessage '*do not match their sources*'
    }

    It 'Fails the check when a generated file differs only by a soft hyphen' {
        # -cne takes the two texts as equal (STY-24), so the comparison has to be ordinal.
        $null = & $buildScript -RepositoryRoot $fixtureRoot
        $corePath = Join-Path -Path $fixtureRoot -ChildPath '.github/copilot-instructions.md'
        $coreText = [System.IO.File]::ReadAllText($corePath)
        $coreText.Length | Should-BeGreaterThan 3
        $editedText = $coreText.Insert($coreText.Length - 3, [string][char]0xAD)
        [System.IO.File]::WriteAllText($corePath, $editedText, [System.Text.UTF8Encoding]::new($false))

        { & $buildScript -RepositoryRoot $fixtureRoot -Check } |
            Should-Throw -ExceptionMessage '*do not match their sources*'
    }

    It 'Removes a generated file that the sources no longer produce' {
        $null = & $buildScript -RepositoryRoot $fixtureRoot
        $stalePath = Join-Path -Path $fixtureRoot -ChildPath '.claude/rules/powershell-retired.md'
        Set-Content -LiteralPath $stalePath -Value 'old' -Encoding ascii

        $files = @(& $buildScript -RepositoryRoot $fixtureRoot)

        @($files | Where-Object { $_.Status -eq 'Removed' }) | Should-BeCollection -Count 1
        Test-Path -LiteralPath $stalePath | Should-BeFalse
    }

    It 'Removes a file in a managed folder whose name only looks like the name of a generated file' {
        # The soft hyphen is a character that a hashtable of Windows PowerShell 5.1, and the
        # operators of every version, pass over.
        $files = @(& $buildScript -RepositoryRoot $fixtureRoot)
        $rulePattern = '.github/instructions/powershell-*.instructions.md'
        $generatedName = @($files.Path | Where-Object { $_ -like $rulePattern })[0]
        $alikeName = $generatedName.Replace('powershell-', "powershell-$([char]0xAD)")
        $alikePath = Join-Path -Path $fixtureRoot -ChildPath $alikeName
        Set-Content -LiteralPath $alikePath -Value 'old' -Encoding ascii

        $files = @(& $buildScript -RepositoryRoot $fixtureRoot)

        @($files | Where-Object { $_.Status -eq 'Removed' }).Path | Should-BeCollection @($alikeName)
        Test-Path -LiteralPath $alikePath | Should-BeFalse
        Test-Path -LiteralPath (Join-Path -Path $fixtureRoot -ChildPath $generatedName) | Should-BeTrue
    }

    It 'Keeps the files of a folder whose name only looks like the name of a managed one' {
        # -like takes the folder for .github/instructions, and the script then listed its files as
        # files of a managed location.
        $files = @(& $buildScript -RepositoryRoot $fixtureRoot)
        $rulePattern = '.github/instructions/powershell-*.instructions.md'
        $generatedLeaf = Split-Path -Path @($files.Path | Where-Object { $_ -like $rulePattern })[0] -Leaf
        $alikeFolder = Join-Path -Path $fixtureRoot -ChildPath ".github/instruc$([char]0xAD)tions"
        $null = New-Item -Path $alikeFolder -ItemType Directory
        $sameLeafPath = Join-Path -Path $alikeFolder -ChildPath $generatedLeaf
        $otherLeafPath = Join-Path -Path $alikeFolder -ChildPath 'powershell-own.instructions.md'
        Set-Content -LiteralPath $sameLeafPath -Value 'own' -Encoding ascii
        Set-Content -LiteralPath $otherLeafPath -Value 'own' -Encoding ascii

        $files = @(& $buildScript -RepositoryRoot $fixtureRoot)

        @($files | Where-Object { $_.Status -eq 'Removed' }) | Should-BeCollection -Count 0
        Test-Path -LiteralPath $sameLeafPath | Should-BeTrue
        Test-Path -LiteralPath $otherLeafPath | Should-BeTrue
    }

    It 'Keeps the file of a folder whose name only looks like one that the managed pattern names' {
        # With the soft hyphen inside the prefix, the folder is not one that 'powershell-*' names.
        # -like takes it for one.
        $null = & $buildScript -RepositoryRoot $fixtureRoot
        $alikeFolder = Join-Path -Path $fixtureRoot -ChildPath ".claude/skills/power$([char]0xAD)shell-own"
        $null = New-Item -Path $alikeFolder -ItemType Directory
        $alikePath = Join-Path -Path $alikeFolder -ChildPath 'SKILL.md'
        Set-Content -LiteralPath $alikePath -Value 'own' -Encoding ascii

        $files = @(& $buildScript -RepositoryRoot $fixtureRoot)

        @($files | Where-Object { $_.Status -eq 'Removed' }) | Should-BeCollection -Count 0
        Test-Path -LiteralPath $alikePath | Should-BeTrue
    }

    It 'Treats a name that differs by case in <Difference> as the file system does' -ForEach @(
        # Where the file system tells names apart by case, the first name is one that the pattern
        # 'powershell-*' names, and the second is not: its difference is in the text of the pattern.
        @{ Difference = 'the text that the asterisk stands for'; IsOwnedName = $true }
        @{ Difference = 'the text of the pattern'; IsOwnedName = $false }
    ) {
        $files = @(& $buildScript -RepositoryRoot $fixtureRoot)
        $rulePattern = '.github/instructions/powershell-*.instructions.md'
        $generatedName = @($files.Path | Where-Object { $_ -like $rulePattern })[0]
        $generatedPath = Join-Path -Path $fixtureRoot -ChildPath $generatedName
        $folderPath = Split-Path -Path $generatedPath -Parent
        $generatedLeaf = Split-Path -Path $generatedName -Leaf
        $otherCaseLeaf = $generatedLeaf.Replace('powershell-', 'Powershell-')
        if ($IsOwnedName) {
            $topic = $generatedLeaf.Substring(11, $generatedLeaf.Length - 11 - '.instructions.md'.Length)
            $otherCaseLeaf = 'powershell-' + $topic.ToUpperInvariant() + '.instructions.md'
        }
        $otherCasePath = Join-Path -Path $folderPath -ChildPath $otherCaseLeaf
        # Where the file system tells names apart by case, this makes a second file beside the
        # generated one. Elsewhere it writes into the generated file, which keeps its name.
        Set-Content -LiteralPath $otherCasePath -Value 'old' -Encoding ascii
        $ignoreCase = [System.StringComparison]::OrdinalIgnoreCase
        $spellings = @(Get-ChildItem -LiteralPath $folderPath -File |
                Where-Object { [string]::Equals($_.Name, $otherCaseLeaf, $ignoreCase) })
        $isSecondFile = $spellings.Count -eq 2
        if (-not $isSecondFile) {
            # The generated file under another spelling of its name.
            Rename-Item -LiteralPath $generatedPath -NewName $otherCaseLeaf
        }

        $files = @(& $buildScript -RepositoryRoot $fixtureRoot)
        $removed = @($files | Where-Object { $_.Status -eq 'Removed' })

        if ($isSecondFile -and $IsOwnedName) {
            $removed | Should-BeCollection -Count 1
            Test-Path -LiteralPath $otherCasePath | Should-BeFalse
        } else {
            # It is the generated file itself, or a file whose name the pattern does not name.
            $removed | Should-BeCollection -Count 0
            Test-Path -LiteralPath $otherCasePath | Should-BeTrue
        }
        Test-Path -LiteralPath $generatedPath | Should-BeTrue
    }

    It 'Fails the check when a stale generated file is present' {
        $null = & $buildScript -RepositoryRoot $fixtureRoot
        $stalePath = Join-Path -Path $fixtureRoot -ChildPath '.claude/rules/powershell-retired.md'
        Set-Content -LiteralPath $stalePath -Value 'old' -Encoding ascii

        { & $buildScript -RepositoryRoot $fixtureRoot -Check } |
            Should-Throw -ExceptionMessage '*do not match their sources*'
        Test-Path -LiteralPath $stalePath | Should-BeTrue
    }

    It 'Leaves a hidden file in a managed folder as it is' -Skip:(-not $IsWindows) {
        # On Windows a file can be hidden without a dot in its name. A wildcard path omitted such a
        # file, and the listing by folder does the same for a file under either kind of name.
        $null = & $buildScript -RepositoryRoot $fixtureRoot
        $hiddenPaths = foreach ($relativePath in @(
                '.claude/rules/powershell-retired.md'
                '.claude/skills/powershell-retired/SKILL.md'
            )) {
            $hiddenPath = Join-Path -Path $fixtureRoot -ChildPath $relativePath
            $null = New-Item -Path (Split-Path -Path $hiddenPath -Parent) -ItemType Directory -Force
            Set-Content -LiteralPath $hiddenPath -Value 'old' -Encoding ascii
            (Get-Item -LiteralPath $hiddenPath).Attributes = 'Hidden'
            $hiddenPath
        }

        $files = @(& $buildScript -RepositoryRoot $fixtureRoot)

        @($files | Where-Object { $_.Status -eq 'Removed' }) | Should-BeCollection -Count 0
        $hiddenPaths | Should-All { Test-Path -LiteralPath $_ }
    }

    It 'Fails the check when a managed folder cannot be listed' {
        $null = & $buildScript -RepositoryRoot $fixtureRoot
        $rulesFolder = Join-Path -Path $fixtureRoot -ChildPath '.claude/rules'
        Set-Content -LiteralPath (Join-Path -Path $rulesFolder -ChildPath 'powershell-retired.md') -Value 'old'
        if (-not (& $setListAccess -Folder $rulesFolder -Deny)) {
            Set-ItResult -Skipped -Because 'this user can list every folder'
            return
        }

        try {
            { & $buildScript -RepositoryRoot $fixtureRoot -Check } |
                Should-Throw -ExceptionType ([System.UnauthorizedAccessException])
        } finally {
            $null = & $setListAccess -Folder $rulesFolder
        }
    }

    It 'Expands an include directive into a code fence' {
        $includedPath = Join-Path -Path $fixtureRoot -ChildPath 'sample.ps1'
        Set-Content -LiteralPath $includedPath -Value "'included text'" -Encoding ascii
        $ruleText = $sampleRuleText + "`n<!-- include: sample.ps1 -->`n"
        & $newFixtureRepository -Root $fixtureRoot -RuleText $ruleText -CoreText $sampleCoreText

        $null = & $buildScript -RepositoryRoot $fixtureRoot
        $rulePath = '.github/instructions/powershell-sample.instructions.md'
        $rule = & $readFile -Root $fixtureRoot -RelativePath $rulePath

        $rule | Should-MatchString '(?s)```powershell\n''included text''\n```'
    }

    It 'Expands an include directive in a skill, in the copy for every agent' {
        $includedPath = Join-Path -Path $fixtureRoot -ChildPath 'sample.ps1'
        Set-Content -LiteralPath $includedPath -Value "'included text'" -Encoding ascii
        $skillText = "---`nname: powershell-sample-skill`n---`n`n# Sample`n`n<!-- include: sample.ps1 -->`n"
        $fixture = @{
            Root = $fixtureRoot
            RuleText = $sampleRuleText
            CoreText = $sampleCoreText
            SkillText = $skillText
        }
        & $newFixtureRepository @fixture

        $null = & $buildScript -RepositoryRoot $fixtureRoot
        $copies = foreach ($folder in '.github/skills', '.claude/skills', '.agents/skills') {
            & $readFile -Root $fixtureRoot -RelativePath "$folder/powershell-sample-skill/SKILL.md"
        }

        $copies | Should-BeCollection -Count 3
        $copies | Should-All { $_ -match '(?s)```powershell\n''included text''\n```' }
        $copies | Should-All { $_ -notmatch '<!-- include:' }
    }

    It 'Fails when an included file does not exist' {
        $ruleText = $sampleRuleText + "`n<!-- include: absent.ps1 -->`n"
        & $newFixtureRepository -Root $fixtureRoot -RuleText $ruleText -CoreText $sampleCoreText

        { & $buildScript -RepositoryRoot $fixtureRoot } | Should-Throw -ExceptionMessage '*absent.ps1*'
    }

    It 'Fails when <Problem>' -ForEach @(
        @{
            Problem = 'a rule ID is defined twice'
            RuleText = "# Sample rules`n`n- **SMP-01** One.`n- **SMP-01** One again.`n"
            CoreText = "# Core`n"
            Message = '*defined more than once. Remove the copy, or give one of the rules another ID.'
        }
        @{
            Problem = 'a rule uses another file''s prefix'
            RuleText = "# Sample rules`n`n- **ERR-01** Wrong prefix.`n"
            CoreText = "# Core`n"
            Message = "*must start with 'SMP-'*"
        }
        @{
            Problem = 'the core lists a rule that does not exist'
            RuleText = "# Sample rules`n`n- **SMP-01** One.`n"
            CoreText = "# Core`n`n<!-- rules: SMP-09 -->`n"
            Message = '*which no rule file defines. Correct the ID, or define the rule.'
        }
        @{
            Problem = 'a rule file does not start with a heading'
            RuleText = "- **SMP-01** One.`n"
            CoreText = "# Core`n"
            Message = '*must start with a level-one heading*'
        }
        @{
            Problem = 'the core does not start with a heading'
            RuleText = "# Sample rules`n`n- **SMP-01** One.`n"
            CoreText = "Core without a heading`n"
            Message = '*must start with a level-one heading*'
        }
    ) {
        & $newFixtureRepository -Root $fixtureRoot -RuleText $RuleText -CoreText $CoreText

        { & $buildScript -RepositoryRoot $fixtureRoot } | Should-Throw -ExceptionMessage $Message
    }
}
