#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    $repositoryRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
    $installScript = Join-Path -Path $repositoryRoot -ChildPath 'Tools/Install-CopilotStandards.ps1'
    $workflowTemplate = Join-Path -Path $repositoryRoot -ChildPath 'Templates/Workflows/sync-copilot-standards.yml'

    # Takes away, or gives back, the right to list a folder. Its files can still be opened by
    # name, so only a listing fails. Returns $false where no such folder can be made: for root on
    # Linux and macOS, which no file mode stops.
    $setListAccess = {
        param([string]$Folder, [switch]$Deny)

        # Windows PowerShell 5.1, which the installer supports, has no $IsWindows (VER-07).
        if ($PSVersionTable.PSVersion.Major -lt 6 -or $IsWindows) {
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

    # Full path of a file inside the project folder that the current test uses.
    $getProjectFile = {
        param([string]$RelativePath)
        Join-Path -Path $projectPath -ChildPath $RelativePath
    }

    # Whether a path inside the project folder exists.
    $testProjectFile = {
        param([string]$RelativePath)
        Test-Path -LiteralPath (Join-Path -Path $projectPath -ChildPath $RelativePath)
    }

    # Creates a file inside the project folder, with its parent folders, and returns its full path.
    $newProjectFile = {
        param([string]$RelativePath, [string]$Content)
        $fullPath = Join-Path -Path $projectPath -ChildPath $RelativePath
        $null = New-Item -Path (Split-Path -Path $fullPath -Parent) -ItemType Directory -Force
        Set-Content -LiteralPath $fullPath -Value $Content -Encoding ascii
        $fullPath
    }

    # The results that the installer reported for one path with one status.
    $selectResult = {
        param([object[]]$Files, [string]$Path, [string]$Status)
        @($Files | Where-Object { $_.Path -eq $Path -and $_.Status -eq $Status })
    }
}

Describe 'Install-CopilotStandards.ps1' -Tag 'Unit' {
    BeforeEach {
        # The script writes to disk, so every test gets its own project folder.
        $projectPath = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid().ToString('N'))
        $null = New-Item -Path $projectPath -ItemType Directory
    }

    Context 'With default parameters' {
        It 'Installs <RelativePath>' -ForEach @(
            @{ RelativePath = '.github/copilot-instructions.md' }
            @{ RelativePath = 'AGENTS.md' }
            @{ RelativePath = '.claude/rules/powershell-standards/copilot-instructions.md' }
            @{ RelativePath = '.github/instructions/powershell-style.instructions.md' }
            @{ RelativePath = '.github/instructions/pester-supporting-docs/assertion-guide.md' }
            @{ RelativePath = '.github/instructions/powershell-evidence/powershell-style.md' }
            @{ RelativePath = '.claude/rules/powershell-standards/powershell-style.md' }
            @{ RelativePath = '.github/skills/powershell-review/SKILL.md' }
            @{ RelativePath = '.claude/skills/powershell-review/SKILL.md' }
            @{ RelativePath = '.agents/skills/powershell-review/SKILL.md' }
        ) {
            $null = & $installScript -ProjectPath $projectPath

            & $testProjectFile -RelativePath $RelativePath | Should-BeTrue
        }

        It 'Reports every file as installed' {
            $files = @(& $installScript -ProjectPath $projectPath)

            $files.Count | Should-BeGreaterThan 40
            $files | Should-All { $_.Status -eq 'Installed' }
        }

        It 'Reports every file as unchanged on a second run' {
            $null = & $installScript -ProjectPath $projectPath
            $files = @(& $installScript -ProjectPath $projectPath)

            $files.Count | Should-BeGreaterThan 40
            $files | Should-All { $_.Status -eq 'Unchanged' }
        }

        It 'Installs neither the analyzer settings nor the sync workflow' {
            $null = & $installScript -ProjectPath $projectPath

            & $testProjectFile -RelativePath 'PSScriptAnalyzerSettings.psd1' | Should-BeFalse
            & $testProjectFile -RelativePath '.github/workflows' | Should-BeFalse
        }

        It 'Writes nothing when -WhatIf is given' {
            $null = & $installScript -ProjectPath $projectPath -WhatIf

            @(Get-ChildItem -LiteralPath $projectPath -Force).Count | Should-Be 0
        }

        It 'Writes the table that the README shows under the install command' {
            # The README shows the start and the end of the table and gives the number of rows. The
            # test compares the rows of the table with the output in their order, and the number
            # with the count.
            $readmePath = Join-Path -Path $repositoryRoot -ChildPath 'README.md'
            $readmeText = [System.IO.File]::ReadAllText($readmePath).Replace("`r`n", "`n")
            $section = [regex]::Match($readmeText, '(?s)\n## Install in a project\n(.*?)\n## ').Groups[1].Value
            $table = [regex]::Match($section, '(?s)```text\n(.*?)\n```').Groups[1].Value
            $shownRows = @($table -split '\n' | Where-Object { $_ -notmatch '^(Path|----|\.\.\.)' } |
                    ForEach-Object { ($_ -split '\s+') -join ' ' })
            # The sentence can be wrapped at any space, so the pattern takes a line break for a space.
            $countPattern = 'For\s+the\s+command\s+above,\s+it\s+writes\s+(\d+)\s+rows'
            $shownCount = [regex]::Match($section, $countPattern).Groups[1].Value

            $files = @(& $installScript -ProjectPath $projectPath)
            $rows = @($files | ForEach-Object { '{0} {1}' -f $_.Path, $_.Status })

            $shownRows | Should-BeCollection -Count 4
            $rows.Count | Should-Be ([int]$shownCount)
            $rows[0..1] -join '|' | Should-Be ($shownRows[0..1] -join '|')
            $rows[-2..-1] -join '|' | Should-Be ($shownRows[2..3] -join '|')
        }

        It 'Counts the skills in the README as the manifest lists them' {
            # The table "What is in it" writes the number as a word.
            $words = @(
                'One', 'Two', 'Three', 'Four', 'Five', 'Six', 'Seven', 'Eight', 'Nine', 'Ten'
                'Eleven', 'Twelve', 'Thirteen', 'Fourteen', 'Fifteen', 'Sixteen', 'Seventeen', 'Eighteen'
                'Nineteen', 'Twenty'
            )
            $readmePath = Join-Path -Path $repositoryRoot -ChildPath 'README.md'
            $readmeText = [System.IO.File]::ReadAllText($readmePath)
            $shownWord = [regex]::Match($readmeText, '\| Skills \| (\w+) procedures').Groups[1].Value
            $manifestPath = Join-Path -Path $repositoryRoot -ChildPath 'standards/manifest.psd1'
            $skills = @((Import-PowerShellDataFile -LiteralPath $manifestPath).Skills)

            $skills.Count | Should-BeGreaterThan 0
            $shownWord | Should-BeString $words[$skills.Count - 1] -CaseSensitive
        }

        It 'Shows only what changed with the filter that the README gives' {
            # The added line keeps the notice of the installer in the file, as an older copy has it.
            $null = & $installScript -ProjectPath $projectPath
            $agentsPath = & $getProjectFile -RelativePath 'AGENTS.md'
            Add-Content -LiteralPath $agentsPath -Value 'Stale line.' -Encoding ascii

            $changed = @(& $installScript -ProjectPath $projectPath |
                    Where-Object -Property Status -NE -Value 'Unchanged')

            $changed | Should-BeCollection -Count 1
            $changed[0].Path | Should-Be 'AGENTS.md'
            $changed[0].Status | Should-Be 'Updated'
        }

        It 'Updates an installed file that differs only by a soft hyphen' {
            # -ceq takes the two texts as equal (STY-24), so the comparison has to be ordinal.
            $null = & $installScript -ProjectPath $projectPath
            $agentsPath = & $getProjectFile -RelativePath 'AGENTS.md'
            $agentsText = [System.IO.File]::ReadAllText($agentsPath)
            $editedText = $agentsText.Insert($agentsText.Length - 3, [string][char]0xAD)
            [System.IO.File]::WriteAllText($agentsPath, $editedText, [System.Text.UTF8Encoding]::new($false))

            $changed = @(& $installScript -ProjectPath $projectPath |
                    Where-Object -Property Status -NE -Value 'Unchanged')

            $changed | Should-BeCollection -Count 1
            $changed[0].Path | Should-Be 'AGENTS.md'
            $changed[0].Status | Should-Be 'Updated'
            [System.IO.File]::ReadAllText($agentsPath).Contains([string][char]0xAD) | Should-BeFalse
        }

        It 'Fails when the project folder does not exist' {
            $missingPath = Join-Path -Path $projectPath -ChildPath 'absent'

            { & $installScript -ProjectPath $missingPath } |
                Should-Throw -ExceptionType ([System.Management.Automation.ItemNotFoundException])
        }
    }

    Context 'When only some agents are selected' {
        It 'Installs only the files that <Agent> reads' -ForEach @(
            @{
                Agent = 'Copilot'
                Present = @('.github/copilot-instructions.md', '.github/skills/powershell-review/SKILL.md')
                Absent = @('AGENTS.md', 'CLAUDE.md', '.claude', '.agents')
            }
            @{
                Agent = 'ClaudeCode'
                Present = @(
                    '.github/copilot-instructions.md'
                    '.claude/rules/powershell-standards/copilot-instructions.md'
                    '.claude/rules/powershell-standards/powershell-style.md'
                    '.claude/skills/powershell-review/SKILL.md'
                )
                Absent = @('AGENTS.md', 'CLAUDE.md', '.github/skills', '.agents')
            }
            @{
                Agent = 'Codex'
                Present = @('AGENTS.md', '.agents/skills/powershell-review/SKILL.md')
                Absent = @('.github/copilot-instructions.md', 'CLAUDE.md', '.claude', '.github/skills')
            }
        ) {
            $null = & $installScript -ProjectPath $projectPath -Agent $Agent

            $Present | Should-All { & $testProjectFile -RelativePath $_ }
            $Absent | Should-All { -not (& $testProjectFile -RelativePath $_) }
            # The core file points at the topic rules, so every agent needs them.
            $topicRule = '.github/instructions/powershell-style.instructions.md'
            & $testProjectFile -RelativePath $topicRule | Should-BeTrue
        }
    }

    Context 'The always-loaded core' {
        BeforeAll {
            $copilotFile = '.github/copilot-instructions.md'
            $coreRule = '.claude/rules/powershell-standards/copilot-instructions.md'

            # Whether a file in the project contains the core rules, as opposed to pointing to them.
            $testHoldsCore = {
                param([string]$RelativePath)
                $fullPath = Join-Path -Path $projectPath -ChildPath $RelativePath
                (Test-Path -LiteralPath $fullPath) -and
                [System.IO.File]::ReadAllText($fullPath) -match '(?m)^- \*\*STY-02\*\* '
            }
        }

        # GitHub Copilot loads both of these files, so the core must be in exactly one of them.
        It 'Is in one of the two files that GitHub Copilot loads when the agents are <Agent>' -ForEach @(
            @{ Agent = @('Copilot') }
            @{ Agent = @('ClaudeCode') }
            @{ Agent = @('Codex') }
            @{ Agent = @('Copilot', 'ClaudeCode') }
            @{ Agent = @('Copilot', 'Codex') }
            @{ Agent = @('ClaudeCode', 'Codex') }
            @{ Agent = @('Copilot', 'ClaudeCode', 'Codex') }
        ) {
            $null = & $installScript -ProjectPath $projectPath -Agent $Agent

            $holders = @($copilotFile, 'AGENTS.md' | Where-Object { & $testHoldsCore -RelativePath $_ })

            $holders | Should-BeCollection -Count 1
        }

        It 'Gives Claude Code rules whose imports all exist when the agents are <Agent>' -ForEach @(
            @{ Agent = @('ClaudeCode') }
            @{ Agent = @('Copilot', 'ClaudeCode') }
            @{ Agent = @('ClaudeCode', 'Codex') }
            @{ Agent = @('Copilot', 'ClaudeCode', 'Codex') }
        ) {
            $null = & $installScript -ProjectPath $projectPath -Agent $Agent
            $ruleFolder = & $getProjectFile -RelativePath '.claude/rules/powershell-standards'
            $rules = @(Get-ChildItem -LiteralPath $ruleFolder -Filter '*.md' -File)

            $unresolved = foreach ($rule in $rules) {
                $import = [regex]::Match([System.IO.File]::ReadAllText($rule.FullName), '(?m)^@(?<path>\S+)')
                $target = Join-Path -Path $rule.DirectoryName -ChildPath $import.Groups['path'].Value
                if (-not $import.Success -or -not (Test-Path -LiteralPath $target -PathType Leaf)) {
                    $rule.Name
                }
            }

            $rules.Count | Should-BeGreaterThan 10
            @($unresolved) -join ', ' | Should-BeString ''
            & $testHoldsCore -RelativePath $copilotFile | Should-BeTrue
        }

        It 'Makes AGENTS.md a pointer to the Copilot file when both are installed' {
            $null = & $installScript -ProjectPath $projectPath -Agent Copilot, Codex
            $pointer = [System.IO.File]::ReadAllText((& $getProjectFile -RelativePath 'AGENTS.md'))

            $pointer | Should-MatchString ([regex]::Escape('`.github/copilot-instructions.md`'))
            $pointer.Length | Should-BeLessThan 1000
        }

        It 'Installs no AGENTS.md for GitHub Copilot and Claude Code alone' {
            $null = & $installScript -ProjectPath $projectPath -Agent Copilot, ClaudeCode

            & $testProjectFile -RelativePath 'AGENTS.md' | Should-BeFalse
        }

        It 'Puts the core in AGENTS.md when the project wrote its own Copilot file' {
            $ownPath = & $newProjectFile -RelativePath $copilotFile -Content 'Project guidance.'

            $null = & $installScript -ProjectPath $projectPath -WarningAction SilentlyContinue
            $ruleText = [System.IO.File]::ReadAllText((& $getProjectFile -RelativePath $coreRule))

            (Get-Content -LiteralPath $ownPath -Raw).Trim() | Should-BeString 'Project guidance.'
            & $testHoldsCore -RelativePath 'AGENTS.md' | Should-BeTrue
            $ruleText | Should-MatchString '(?m)^@\.\./\.\./\.\./AGENTS\.md\r?$'
        }

        It 'Makes AGENTS.md a pointer when -Force replaces the project''s own Copilot file' {
            $null = & $newProjectFile -RelativePath $copilotFile -Content 'Project guidance.'

            $null = & $installScript -ProjectPath $projectPath -Force

            & $testHoldsCore -RelativePath $copilotFile | Should-BeTrue
            & $testHoldsCore -RelativePath 'AGENTS.md' | Should-BeFalse
        }

        It 'Moves the core to the Copilot file when GitHub Copilot is added later' {
            $null = & $installScript -ProjectPath $projectPath -Agent Codex

            $installParameters = @{
                ProjectPath = $projectPath
                WarningVariable = 'warnings'
                WarningAction = 'SilentlyContinue'
            }
            $files = @(& $installScript @installParameters)

            & $testHoldsCore -RelativePath $copilotFile | Should-BeTrue
            & $testHoldsCore -RelativePath 'AGENTS.md' | Should-BeFalse
            & $selectResult -Files $files -Path 'AGENTS.md' -Status 'Updated' | Should-BeCollection -Count 1
            @($warnings).Count | Should-Be 0
        }

        It 'Fails when a folder that the standards own cannot be listed' {
            $null = & $installScript -ProjectPath $projectPath
            $instructionFolder = & $getProjectFile -RelativePath '.github/instructions'
            $obsoletePath = Join-Path -Path $instructionFolder -ChildPath 'powershell-retired.instructions.md'
            Set-Content -LiteralPath $obsoletePath -Value 'old'
            if (-not (& $setListAccess -Folder $instructionFolder -Deny)) {
                Set-ItResult -Skipped -Because 'this user can list every folder'
                return
            }

            try {
                { & $installScript -ProjectPath $projectPath } |
                    Should-Throw -ExceptionType ([System.UnauthorizedAccessException])
            } finally {
                $null = & $setListAccess -Folder $instructionFolder
            }
        }

        It 'Removes the files of agents that are no longer selected' {
            $null = & $installScript -ProjectPath $projectPath

            $files = @(& $installScript -ProjectPath $projectPath -Agent Copilot)

            & $testProjectFile -RelativePath 'AGENTS.md' | Should-BeFalse
            & $testProjectFile -RelativePath $coreRule | Should-BeFalse
            & $selectResult -Files $files -Path 'AGENTS.md' -Status 'Removed' | Should-BeCollection -Count 1
            & $selectResult -Files $files -Path $coreRule -Status 'Removed' | Should-BeCollection -Count 1
        }

        It 'Moves the core to AGENTS.md when only Codex remains' {
            $null = & $installScript -ProjectPath $projectPath

            $files = @(& $installScript -ProjectPath $projectPath -Agent Codex)

            & $testProjectFile -RelativePath $copilotFile | Should-BeFalse
            & $testHoldsCore -RelativePath 'AGENTS.md' | Should-BeTrue
            & $selectResult -Files $files -Path $copilotFile -Status 'Removed' | Should-BeCollection -Count 1
        }

        It 'Keeps an AGENTS.md that the project wrote when no selected agent needs it' {
            $ownPath = & $newProjectFile -RelativePath 'AGENTS.md' -Content 'Project guidance.'

            $files = @(& $installScript -ProjectPath $projectPath -Agent Copilot)

            (Get-Content -LiteralPath $ownPath -Raw).Trim() | Should-BeString 'Project guidance.'
            @($files | Where-Object { $_.Path -eq 'AGENTS.md' }).Count | Should-Be 0
        }

        It 'Removes nothing when -WhatIf is given' {
            $null = & $installScript -ProjectPath $projectPath

            $null = & $installScript -ProjectPath $projectPath -Agent Copilot -WhatIf

            & $testProjectFile -RelativePath 'AGENTS.md' | Should-BeTrue
            & $testProjectFile -RelativePath $coreRule | Should-BeTrue
        }

        It 'Never creates or changes CLAUDE.md' {
            $null = & $installScript -ProjectPath $projectPath
            $createdByInstall = & $testProjectFile -RelativePath 'CLAUDE.md'
            $ownPath = & $newProjectFile -RelativePath 'CLAUDE.md' -Content 'Project guidance.'

            $files = @(& $installScript -ProjectPath $projectPath)

            $createdByInstall | Should-BeFalse
            (Get-Content -LiteralPath $ownPath -Raw).Trim() | Should-BeString 'Project guidance.'
            @($files | Where-Object { $_.Path -eq 'CLAUDE.md' }).Count | Should-Be 0
        }

        It 'Refuses to install into the standards repository itself' {
            { & $installScript -ProjectPath $repositoryRoot -WhatIf } |
                Should-Throw -ExceptionMessage '*standards repository itself*'
        }
    }

    Context 'When the project already has its own files' {
        It 'Leaves the project''s own <FileName> unchanged and warns' -ForEach @(
            @{ FileName = 'AGENTS.md' }
            @{ FileName = '.github/copilot-instructions.md' }
        ) {
            $ownPath = & $newProjectFile -RelativePath $FileName -Content 'Project guidance.'

            $installParameters = @{
                ProjectPath = $projectPath
                WarningVariable = 'warnings'
                WarningAction = 'SilentlyContinue'
            }
            $files = @(& $installScript @installParameters)

            (Get-Content -LiteralPath $ownPath -Raw).Trim() | Should-BeString 'Project guidance.'
            & $selectResult -Files $files -Path $FileName -Status 'Skipped' | Should-BeCollection -Count 1
            @($warnings | Where-Object { $_ -like "*'$FileName' already exists*" }) | Should-BeCollection -Count 1
        }

        It 'Replaces the project''s own AGENTS.md when -Force is given' {
            $ownPath = & $newProjectFile -RelativePath 'AGENTS.md' -Content 'Project guidance.'

            $files = @(& $installScript -ProjectPath $projectPath -Force)

            $installedText = Get-Content -LiteralPath $ownPath -Raw
            $installedText | Should-MatchString 'Generated from ai-powershell-standards'
            & $selectResult -Files $files -Path 'AGENTS.md' -Status 'Updated' | Should-BeCollection -Count 1
        }

        It 'Leaves an instruction file that the standards do not own' {
            $teamName = '.github/instructions/team.instructions.md'
            $teamPath = & $newProjectFile -RelativePath $teamName -Content 'Team rules.'

            $null = & $installScript -ProjectPath $projectPath

            (Get-Content -LiteralPath $teamPath -Raw).Trim() | Should-BeString 'Team rules.'
        }
    }

    Context 'When updating an earlier installation' {
        BeforeEach {
            $null = & $installScript -ProjectPath $projectPath
        }

        It 'Replaces <FileName> when an earlier installation wrote it' -ForEach @(
            @{ FileName = '.github/copilot-instructions.md' }
            @{ FileName = 'AGENTS.md' }
        ) {
            $filePath = & $getProjectFile -RelativePath $FileName
            Add-Content -LiteralPath $filePath -Value 'Stale line.' -Encoding ascii

            $files = @(& $installScript -ProjectPath $projectPath)

            Get-Content -LiteralPath $filePath -Raw | Should-NotMatchString 'Stale line\.'
            & $selectResult -Files $files -Path $FileName -Status 'Updated' | Should-BeCollection -Count 1
        }

        It 'Replaces a topic rule that was edited in the project' {
            $rulePath = & $getProjectFile -RelativePath '.github/instructions/powershell-style.instructions.md'
            Set-Content -LiteralPath $rulePath -Value 'Edited locally.' -Encoding ascii

            $null = & $installScript -ProjectPath $projectPath

            Get-Content -LiteralPath $rulePath -Raw | Should-MatchString 'STY-01'
        }

        It 'Removes a file in an owned location that the standards no longer install' {
            $retiredName = '.github/instructions/powershell-retired.instructions.md'
            $retiredPath = & $newProjectFile -RelativePath $retiredName -Content 'Old rule.'

            $files = @(& $installScript -ProjectPath $projectPath)

            Test-Path -LiteralPath $retiredPath | Should-BeFalse
            & $selectResult -Files $files -Path $retiredName -Status 'Removed' | Should-BeCollection -Count 1
        }

        It 'Removes a file in an owned location whose name only looks like the name of an installed file' {
            # The soft hyphen is a character that -contains passes over, so the file counted as one
            # that this installation writes, and the script left it in place.
            $installedName = '.github/instructions/powershell-style.instructions.md'
            $alikeName = $installedName.Replace('powershell-', "powershell-$([char]0xAD)")
            $alikePath = & $newProjectFile -RelativePath $alikeName -Content 'Old rule.'

            $files = @(& $installScript -ProjectPath $projectPath)

            Test-Path -LiteralPath $alikePath | Should-BeFalse
            & $selectResult -Files $files -Path $alikeName -Status 'Removed' | Should-BeCollection -Count 1
            $installedPath = & $getProjectFile -RelativePath $installedName
            Get-Content -LiteralPath $installedPath -Raw | Should-MatchString 'STY-01'
        }

        It 'Keeps the files of a folder whose name only looks like the name of an owned one' {
            # -like takes the folder for .github/instructions, and the script then listed its files
            # as files of a location that the standards own.
            $alikeFolder = ".github/instruc$([char]0xAD)tions"
            $plannedLeaf = 'powershell-style.instructions.md'
            $plannedPath = & $newProjectFile -RelativePath "$alikeFolder/$plannedLeaf" -Content 'Own rule.'
            $otherName = "$alikeFolder/powershell-own.instructions.md"
            $otherPath = & $newProjectFile -RelativePath $otherName -Content 'Own rule.'

            $files = @(& $installScript -ProjectPath $projectPath)

            @($files | Where-Object { $_.Status -eq 'Removed' }) | Should-BeCollection -Count 0
            Get-Content -LiteralPath $plannedPath -Raw | Should-MatchString 'Own rule\.'
            Test-Path -LiteralPath $otherPath | Should-BeTrue
        }

        It 'Keeps the file of a folder whose name only looks like one that the owned pattern names' {
            # With the soft hyphen inside the prefix, the folder is not one that 'powershell-*'
            # names. -like takes it for one.
            $alikeName = ".claude/skills/power$([char]0xAD)shell-own/SKILL.md"
            $alikePath = & $newProjectFile -RelativePath $alikeName -Content 'Own skill.'

            $files = @(& $installScript -ProjectPath $projectPath)

            @($files | Where-Object { $_.Status -eq 'Removed' }) | Should-BeCollection -Count 0
            Test-Path -LiteralPath $alikePath | Should-BeTrue
        }

        It 'Treats a name that differs by case in <Difference> as the file system does' -ForEach @(
            # Where the file system tells names apart by case, the first name is one that the pattern
            # 'powershell-*' names, and the second is not: its difference is in the text of the pattern.
            @{ Difference = 'the text that the asterisk stands for'; IsOwnedName = $true }
            @{ Difference = 'the text of the pattern'; IsOwnedName = $false }
        ) {
            $installedName = '.github/instructions/powershell-style.instructions.md'
            $otherCaseName = $installedName.Replace('powershell-', 'Powershell-')
            if ($IsOwnedName) {
                $otherCaseName = $installedName.Replace('-style', '-Style')
            }
            $otherCaseLeaf = Split-Path -Path $otherCaseName -Leaf
            $installedPath = & $getProjectFile -RelativePath $installedName
            $otherCasePath = Join-Path -Path $projectPath -ChildPath $otherCaseName
            # Where the file system tells names apart by case, this makes a second file beside the
            # installed one. Elsewhere it writes into the installed file, which keeps its name.
            Set-Content -LiteralPath $otherCasePath -Value 'Old rule.' -Encoding ascii
            $folderPath = Split-Path -Path $installedPath -Parent
            $ignoreCase = [System.StringComparison]::OrdinalIgnoreCase
            $spellings = @(Get-ChildItem -LiteralPath $folderPath -File |
                    Where-Object { [string]::Equals($_.Name, $otherCaseLeaf, $ignoreCase) })
            $isSecondFile = $spellings.Count -eq 2
            if (-not $isSecondFile) {
                # The installed file under another spelling of its name.
                Rename-Item -LiteralPath $installedPath -NewName $otherCaseLeaf
            }

            $files = @(& $installScript -ProjectPath $projectPath)
            $removed = @(& $selectResult -Files $files -Path $otherCaseName -Status 'Removed')

            if ($isSecondFile -and $IsOwnedName) {
                $removed | Should-BeCollection -Count 1
                Test-Path -LiteralPath $otherCasePath | Should-BeFalse
            } else {
                # It is the installed file itself, or a file whose name the pattern does not name.
                $removed | Should-BeCollection -Count 0
                Test-Path -LiteralPath $otherCasePath | Should-BeTrue
            }
            Get-Content -LiteralPath $installedPath -Raw | Should-MatchString 'STY-01'
        }

        It 'Removes another agent''s files when that agent is no longer selected' {
            $files = @(& $installScript -ProjectPath $projectPath -Agent Copilot)

            $claudeRule = '.claude/rules/powershell-standards/powershell-style.md'
            & $testProjectFile -RelativePath $claudeRule | Should-BeFalse
            & $testProjectFile -RelativePath '.agents/skills/powershell-review/SKILL.md' | Should-BeFalse
            @($files | Where-Object { $_.Status -eq 'Removed' }).Count | Should-BeGreaterThan 10
        }
    }

    Context 'When files from a version before 2.0 are present' {
        BeforeEach {
            $legacyRuleName = '.github/instructions/errorsandlogs.instructions.md'
            $legacyPromptName = '.github/prompts/new-function.prompt.md'
            $legacyRule = & $newProjectFile -RelativePath $legacyRuleName -Content 'Legacy content.'
            $legacyPrompt = & $newProjectFile -RelativePath $legacyPromptName -Content 'Legacy content.'
        }

        It 'Keeps them and warns by default' {
            $installParameters = @{
                ProjectPath = $projectPath
                WarningVariable = 'warnings'
                WarningAction = 'SilentlyContinue'
            }
            $null = & $installScript @installParameters

            Test-Path -LiteralPath $legacyRule | Should-BeTrue
            Test-Path -LiteralPath $legacyPrompt | Should-BeTrue
            @($warnings | Where-Object { $_ -like '*before 2.0*errorsandlogs*' }) | Should-BeCollection -Count 1
        }

        It 'Removes them when -RemoveLegacyFiles is given' {
            $files = @(& $installScript -ProjectPath $projectPath -RemoveLegacyFiles)

            Test-Path -LiteralPath $legacyRule | Should-BeFalse
            Test-Path -LiteralPath $legacyPrompt | Should-BeFalse
            @($files | Where-Object { $_.Status -eq 'Removed' }) | Should-BeCollection -Count 2
        }
    }

    Context 'The attribution file' {
        BeforeDiscovery {
            $hasGit = [bool](Get-Command -Name git -CommandType Application -ErrorAction SilentlyContinue)
        }

        BeforeAll {
            $attributionName = '.github/powershell-attribution.md'
            $attributionFolder = Join-Path -Path $repositoryRoot -ChildPath 'standards/attribution'

            # The text of a file, with line endings that do not depend on how git checked it out.
            $readText = {
                param([string]$LiteralPath)
                [System.IO.File]::ReadAllText($LiteralPath).Replace("`r`n", "`n")
            }
            $templateText = & $readText -LiteralPath (Join-Path -Path $attributionFolder -ChildPath 'template.md')
            $profilePath = Join-Path -Path $attributionFolder -ChildPath 'profiles/fadwen.md'
            $profileText = & $readText -LiteralPath $profilePath

            # The text of the attribution file in the project folder that the current test uses.
            $readAttribution = {
                & $readText -LiteralPath (& $getProjectFile -RelativePath $attributionName)
            }

            # Copies what the installer reads from the standards into a folder, with the installer
            # itself, so that a test can change the copy and leave the checkout as it is.
            $newStandardsCopy = {
                param([string]$Root)

                foreach ($folder in 'Tools', '.claude') {
                    $null = New-Item -Path (Join-Path -Path $Root -ChildPath $folder) -ItemType Directory -Force
                }
                $copies = @(
                    'standards', '.github', '.agents', 'AGENTS.md', '.claude/rules', '.claude/skills'
                    'Tools/Install-CopilotStandards.ps1'
                )
                foreach ($item in $copies) {
                    $copy = @{
                        LiteralPath = Join-Path -Path $repositoryRoot -ChildPath $item
                        Destination = Join-Path -Path $Root -ChildPath $item
                        Recurse = $true
                    }
                    Copy-Item @copy
                }
            }

            # Makes the project folder a git repository whose origin remote is the given URL.
            $setOrigin = {
                param([string]$Url)
                & git -C $projectPath init -q
                & git -C $projectPath remote add origin $Url
            }
        }

        BeforeEach {
            $standardsCopy = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid().ToString('N'))
        }

        It 'Installs the empty template when the project has no origin remote' {
            $files = @(& $installScript -ProjectPath $projectPath)

            $installedText = & $readAttribution
            $installedText | Should-BeString $templateText
            [string]::Equals($installedText, $templateText, [System.StringComparison]::Ordinal) | Should-BeTrue
            & $selectResult -Files $files -Path $attributionName -Status 'Installed' | Should-BeCollection -Count 1
        }

        It 'Installs the profile of the owner in the origin remote <Url>' -Skip:(-not $hasGit) -ForEach @(
            @{ Url = 'https://github.com/fadwen/example.git' }
            @{ Url = 'git@github.com:FADWEN/example' }
        ) {
            & $setOrigin -Url $Url

            $null = & $installScript -ProjectPath $projectPath

            $installedText = & $readAttribution
            $installedText | Should-BeString $profileText
            [string]::Equals($installedText, $profileText, [System.StringComparison]::Ordinal) | Should-BeTrue
        }

        It 'Installs the empty template for an owner without a profile' -Skip:(-not $hasGit) {
            & $setOrigin -Url 'https://github.com/someone-else/example.git'

            $null = & $installScript -ProjectPath $projectPath

            $installedText = & $readAttribution
            $installedText | Should-BeString $templateText
            [string]::Equals($installedText, $templateText, [System.StringComparison]::Ordinal) | Should-BeTrue
        }

        It 'Gives the template when the standards have no folder of profiles' {
            & $newStandardsCopy -Root $standardsCopy
            $copiedProfiles = Join-Path -Path $standardsCopy -ChildPath 'standards/attribution/profiles'
            Remove-Item -LiteralPath $copiedProfiles -Recurse -Force
            $copiedScript = Join-Path -Path $standardsCopy -ChildPath 'Tools/Install-CopilotStandards.ps1'

            $null = & $copiedScript -ProjectPath $projectPath -Owner 'fadwen'

            $installedText = & $readAttribution
            $installedText | Should-Be $templateText
            [string]::Equals($installedText, $templateText, [System.StringComparison]::Ordinal) | Should-BeTrue
        }

        It 'Fails when the folder of profiles cannot be listed' {
            & $newStandardsCopy -Root $standardsCopy
            $copiedProfiles = Join-Path -Path $standardsCopy -ChildPath 'standards/attribution/profiles'
            $copiedScript = Join-Path -Path $standardsCopy -ChildPath 'Tools/Install-CopilotStandards.ps1'
            if (-not (& $setListAccess -Folder $copiedProfiles -Deny)) {
                Set-ItResult -Skipped -Because 'this user can list every folder'
                return
            }

            try {
                { & $copiedScript -ProjectPath $projectPath -Owner 'fadwen' } |
                    Should-Throw -ExceptionType ([System.UnauthorizedAccessException])
            } finally {
                $null = & $setListAccess -Folder $copiedProfiles
            }
            & $testProjectFile -RelativePath $attributionName | Should-BeFalse
        }

        It 'Uses the owner given with -Owner instead of the origin remote' -Skip:(-not $hasGit) {
            & $setOrigin -Url 'https://github.com/someone-else/example.git'

            $null = & $installScript -ProjectPath $projectPath -Owner 'fadwen'

            $installedText = & $readAttribution
            $installedText | Should-BeString $profileText
            [string]::Equals($installedText, $profileText, [System.StringComparison]::Ordinal) | Should-BeTrue
        }

        It 'Rejects an owner that is not a GitHub name' {
            { & $installScript -ProjectPath $projectPath -Owner '../profiles' } |
                Should-Throw -FullyQualifiedErrorId 'ParameterArgumentValidationError,*'
        }

        It 'Keeps the project''s own attribution file, even with -Force, and does not warn' {
            $ownPath = & $newProjectFile -RelativePath $attributionName -Content '- Author: Project Author'

            $installParameters = @{
                ProjectPath = $projectPath
                Owner = 'fadwen'
                Force = $true
                WarningVariable = 'warnings'
                WarningAction = 'SilentlyContinue'
            }
            $files = @(& $installScript @installParameters)

            (Get-Content -LiteralPath $ownPath -Raw).Trim() | Should-BeString '- Author: Project Author'
            & $selectResult -Files $files -Path $attributionName -Status 'Unchanged' | Should-BeCollection -Count 1
            @($warnings | Where-Object { $_ -like '*powershell-attribution*' }) | Should-BeCollection -Count 0
        }

        It 'Keeps an attribution file that an earlier installation wrote and the project then edited' {
            $null = & $installScript -ProjectPath $projectPath
            $attributionPath = & $getProjectFile -RelativePath $attributionName
            Add-Content -LiteralPath $attributionPath -Value '- GitHub: https://github.com/example' -Encoding ascii

            $null = & $installScript -ProjectPath $projectPath -Force

            Get-Content -LiteralPath $attributionPath -Raw |
                Should-MatchString 'GitHub: https://github\.com/example'
        }

        It 'Keeps the attribution file when agents are dropped and legacy files are removed' {
            $null = & $installScript -ProjectPath $projectPath
            $files = @(& $installScript -ProjectPath $projectPath -Agent Codex -RemoveLegacyFiles)

            & $testProjectFile -RelativePath $attributionName | Should-BeTrue
            & $selectResult -Files $files -Path $attributionName -Status 'Removed' | Should-BeCollection -Count 0
        }
    }

    Context 'With the optional files' {
        BeforeAll {
            $syncWorkflow = '.github/workflows/sync-copilot-standards.yml'
            # The lines of the sync workflow that a project sets, each with a value that the
            # template does not have. A key is the start of the line.
            $projectValues = [ordered]@{
                '  STANDARDS_REPO: ' = '  STANDARDS_REPO: contoso/powershell-standards'
                '  STANDARDS_REF: ' = '  STANDARDS_REF: v2.1.0'
                '  STANDARDS_AGENTS: ' = '  STANDARDS_AGENTS: Copilot'
                '    - cron: ' = "    - cron: '30 4 * * 3'"
            }

            # Sets those values in the sync workflow of the project, and returns its path.
            $setProjectValue = {
                $workflowPath = Join-Path -Path $projectPath -ChildPath $syncWorkflow
                $changedLines = foreach ($line in [System.IO.File]::ReadAllLines($workflowPath)) {
                    $start = @($projectValues.Keys | Where-Object { $line.StartsWith($_) })
                    if ($start.Count -eq 1) { $projectValues[$start[0]] } else { $line }
                }
                [System.IO.File]::WriteAllLines($workflowPath, [string[]]$changedLines)
                $workflowPath
            }
        }

        It 'Installs the analyzer settings when asked' {
            $null = & $installScript -ProjectPath $projectPath -IncludeAnalyzerSettings
            $settingsPath = & $getProjectFile -RelativePath 'PSScriptAnalyzerSettings.psd1'
            $settings = Import-PowerShellDataFile -LiteralPath $settingsPath

            $settings.Rules.PSAvoidLongLines.MaximumLineLength | Should-Be 115
        }

        It 'Installs the sync workflow when asked' {
            $null = & $installScript -ProjectPath $projectPath -IncludeSyncWorkflow
            $workflowPath = & $getProjectFile -RelativePath '.github/workflows/sync-copilot-standards.yml'

            Get-Content -LiteralPath $workflowPath -Raw | Should-MatchString 'Install-CopilotStandards\.ps1'
        }

        It 'Writes a sync workflow that installs for <Expected> when -Agent is <Agents>' -ForEach @(
            @{ Agents = , 'Copilot'; Expected = 'Copilot' }
            @{ Agents = 'Codex', 'ClaudeCode'; Expected = 'ClaudeCode,Codex' }
            @{ Agents = 'copilot', 'ClaudeCode', 'Codex'; Expected = 'Copilot,ClaudeCode,Codex' }
        ) {
            $null = & $installScript -ProjectPath $projectPath -Agent $Agents -IncludeSyncWorkflow
            $workflowPath = & $getProjectFile -RelativePath $syncWorkflow
            $agentLines = @([System.IO.File]::ReadAllLines($workflowPath) |
                    Where-Object { $_ -match '^  STANDARDS_AGENTS:' })

            $agentLines | Should-BeCollection @("  STANDARDS_AGENTS: $Expected")

            # The next run of the workflow installs for the same agents, and has nothing to say.
            $quiet = @{ WarningVariable = 'warnings'; WarningAction = 'SilentlyContinue' }
            $files = @(& $installScript -ProjectPath $projectPath -Agent ($Expected -split ',') @quiet)
            @($files | Where-Object { $_.Status -ne 'Unchanged' }) | Should-BeCollection -Count 0
            @($warnings).Count | Should-Be 0
        }

        It 'Keeps the agents <Value> of the workflow for other ones in -Agent, with <Count> warnings' -ForEach @(
            @{ Value = 'Copilot'; Named = 'Copilot'; Count = 1 }
            @{ Value = '"ClaudeCode, Copilot" # our agents'; Named = 'Copilot,ClaudeCode'; Count = 1 }
            @{ Value = 'Codex, ClaudeCode, Copilot'; Named = ''; Count = 0 }
            @{ Value = '${{ vars.AGENTS }}'; Named = ''; Count = 0 }
            @{ Value = "`${{ vars.AGENTS || 'Copilot,ClaudeCode,Codex' }}"; Named = ''; Count = 0 }
            @{ Value = 'Copilot, Claude'; Named = ''; Count = 0 }
        ) {
            $null = & $installScript -ProjectPath $projectPath -IncludeSyncWorkflow
            $workflowPath = & $getProjectFile -RelativePath $syncWorkflow
            $agentLine = "  STANDARDS_AGENTS: $Value"
            $projectText = [System.IO.File]::ReadAllText($workflowPath)
            $projectText = $projectText.Replace('  STANDARDS_AGENTS: Copilot,ClaudeCode,Codex', $agentLine)
            [System.IO.File]::WriteAllText($workflowPath, $projectText)

            foreach ($optional in @{}, @{ IncludeSyncWorkflow = $true }) {
                $quiet = @{ WarningVariable = 'warnings'; WarningAction = 'SilentlyContinue' }
                $null = & $installScript -ProjectPath $projectPath @optional @quiet

                $expected = "*names the agents $Named, and this run Copilot,ClaudeCode,Codex.*"
                @($warnings) | Should-BeCollection -Count $Count
                @($warnings | Where-Object { "$_" -like $expected }) | Should-BeCollection -Count $Count
                [System.IO.File]::ReadAllText($workflowPath) | Should-BeString $projectText -CaseSensitive
            }
        }

        It 'Gives a sync workflow that names no agents the ones of -Agent when it replaces the file' {
            $null = & $newProjectFile -RelativePath $syncWorkflow -Content 'name: an earlier sync workflow'

            $null = & $installScript -ProjectPath $projectPath -Agent Codex -IncludeSyncWorkflow -Force
            $workflowText = [System.IO.File]::ReadAllText((& $getProjectFile -RelativePath $syncWorkflow))

            $workflowText | Should-MatchString '(?m)^  STANDARDS_AGENTS: Codex$'
        }

        It 'Does not replace a sync workflow the project has changed' {
            $workflowName = '.github/workflows/sync-copilot-standards.yml'
            $workflowPath = & $newProjectFile -RelativePath $workflowName -Content 'name: tuned by the project'

            $null = & $installScript -ProjectPath $projectPath -IncludeSyncWorkflow -WarningAction SilentlyContinue

            (Get-Content -LiteralPath $workflowPath -Raw).Trim() | Should-BeString 'name: tuned by the project'
        }

        It 'Writes <FileName> with the line that marks it as installed' -ForEach @(
            @{ FileName = 'PSScriptAnalyzerSettings.psd1' }
            @{ FileName = '.github/workflows/sync-copilot-standards.yml' }
        ) {
            $null = & $installScript -ProjectPath $projectPath -IncludeAnalyzerSettings -IncludeSyncWorkflow

            $firstLine = Get-Content -LiteralPath (& $getProjectFile -RelativePath $FileName) -TotalCount 1
            $firstLine | Should-BeLikeString '# Generated from ai-powershell-standards.*remove this line.'
        }

        It 'Replaces <FileName> that it installed when the text in the standards is another one' -ForEach @(
            @{ FileName = 'PSScriptAnalyzerSettings.psd1' }
            @{ FileName = '.github/workflows/sync-copilot-standards.yml' }
        ) {
            $optional = @{ IncludeAnalyzerSettings = $true; IncludeSyncWorkflow = $true }
            $null = & $installScript -ProjectPath $projectPath @optional
            $filePath = & $getProjectFile -RelativePath $FileName
            # For the script, an installed text that differs from the source is an earlier version.
            Add-Content -LiteralPath $filePath -Value '# Text of an earlier version.' -Encoding ascii

            $files = @(& $installScript -ProjectPath $projectPath @optional)

            (& $selectResult -Files $files -Path $FileName -Status 'Updated') | Should-BeCollection -Count 1
            Get-Content -LiteralPath $filePath -Raw | Should-NotMatchString 'earlier version'
        }

        It 'Keeps <FileName> and warns when the project removed the line' -ForEach @(
            @{ FileName = 'PSScriptAnalyzerSettings.psd1' }
            @{ FileName = '.github/workflows/sync-copilot-standards.yml' }
        ) {
            $optional = @{ IncludeAnalyzerSettings = $true; IncludeSyncWorkflow = $true }
            $null = & $installScript -ProjectPath $projectPath @optional
            $filePath = & $getProjectFile -RelativePath $FileName
            $ownLines = @(Get-Content -LiteralPath $filePath | Select-Object -Skip 1) + '# Changed by the project.'
            Set-Content -LiteralPath $filePath -Value $ownLines -Encoding ascii

            $quiet = @{ WarningVariable = 'warnings'; WarningAction = 'SilentlyContinue' }
            $files = @(& $installScript -ProjectPath $projectPath @optional @quiet)

            (& $selectResult -Files $files -Path $FileName -Status 'Skipped') | Should-BeCollection -Count 1
            Get-Content -LiteralPath $filePath -Raw | Should-MatchString 'Changed by the project\.'
            $expected = "*'$FileName' already exists and does not have the line*Use -Force to replace it."
            @($warnings | Where-Object { "$_" -like $expected }) | Should-BeCollection -Count 1
        }

        It 'Replaces analyzer settings that it installed on a later run without the switch' {
            $null = & $installScript -ProjectPath $projectPath -IncludeAnalyzerSettings
            $settingsName = 'PSScriptAnalyzerSettings.psd1'
            $settingsPath = & $getProjectFile -RelativePath $settingsName
            Add-Content -LiteralPath $settingsPath -Value '# Text of an earlier version.' -Encoding ascii

            $files = @(& $installScript -ProjectPath $projectPath)

            (& $selectResult -Files $files -Path $settingsName -Status 'Updated') | Should-BeCollection -Count 1
            Get-Content -LiteralPath $settingsPath -Raw | Should-NotMatchString 'earlier version'
        }

        It 'Keeps an installed sync workflow on a later run for <Names> without the switch, and warns' -ForEach @(
            @{ Names = 'Copilot,ClaudeCode,Codex' }
            @{ Names = 'Copilot' }
        ) {
            $agents = @{ Agent = $Names -split ',' }
            $null = & $installScript -ProjectPath $projectPath @agents -IncludeSyncWorkflow
            $workflowName = '.github/workflows/sync-copilot-standards.yml'
            $workflowPath = & $getProjectFile -RelativePath $workflowName
            Add-Content -LiteralPath $workflowPath -Value '# Text of an earlier version.' -Encoding ascii

            $quiet = @{ WarningVariable = 'warnings'; WarningAction = 'SilentlyContinue' }
            $files = @(& $installScript -ProjectPath $projectPath @agents @quiet)

            @($files | Where-Object { $_.Path -eq $workflowName }) | Should-BeCollection -Count 0
            Get-Content -LiteralPath $workflowPath -Raw | Should-MatchString 'earlier version'
            $command = "with -Agent $Names -IncludeSyncWorkflow to update it."
            $expected = "*'$workflowName' differs from the file of*$command"
            @($warnings | Where-Object { "$_" -like $expected }) | Should-BeCollection -Count 1
        }

        It 'Writes no warning for a sync workflow that is the current one' {
            $null = & $installScript -ProjectPath $projectPath -IncludeSyncWorkflow

            $quiet = @{ WarningVariable = 'warnings'; WarningAction = 'SilentlyContinue' }
            $null = & $installScript -ProjectPath $projectPath @quiet

            @($warnings).Count | Should-Be 0
        }

        It 'Writes no warning for a sync workflow that differs only in the values of the project' {
            $null = & $installScript -ProjectPath $projectPath -IncludeSyncWorkflow
            & $setProjectValue

            $quiet = @{ WarningVariable = 'warnings'; WarningAction = 'SilentlyContinue' }
            $null = & $installScript -ProjectPath $projectPath -Agent Copilot @quiet

            @($warnings).Count | Should-Be 0
        }

        It 'Keeps the values of the project when it updates the sync workflow' {
            $null = & $installScript -ProjectPath $projectPath -IncludeSyncWorkflow
            $workflowPath = & $setProjectValue
            Add-Content -LiteralPath $workflowPath -Value '# Text of an earlier version.' -Encoding ascii

            $files = @(& $installScript -ProjectPath $projectPath -Agent Copilot -IncludeSyncWorkflow)
            $workflowText = Get-Content -LiteralPath $workflowPath -Raw

            (& $selectResult -Files $files -Path $syncWorkflow -Status 'Updated') | Should-BeCollection -Count 1
            $workflowText | Should-NotMatchString 'earlier version'
            foreach ($line in $projectValues.Values) {
                $workflowText.Contains("$line`n") | Should-BeTrue -Because "the update keeps '$line'"
            }
            $workflowText | Should-NotMatchString 'STANDARDS_REF: main'
        }

        It 'Warns on a run for <Names> for a sync workflow without the line that differs' -ForEach @(
            @{ Names = 'Copilot,ClaudeCode,Codex' }
            @{ Names = 'Copilot' }
        ) {
            $agents = @{ Agent = $Names -split ',' }
            $olderText = (Get-Content -LiteralPath $workflowTemplate -Raw) + '# Text of an earlier version.'
            $workflowPath = & $newProjectFile -RelativePath $syncWorkflow -Content $olderText

            $quiet = @{ WarningVariable = 'warnings'; WarningAction = 'SilentlyContinue' }
            $files = @(& $installScript -ProjectPath $projectPath @agents @quiet)

            @($files | Where-Object { $_.Path -eq $syncWorkflow }) | Should-BeCollection -Count 0
            Get-Content -LiteralPath $workflowPath -Raw | Should-MatchString 'earlier version'
            $command = "with -Agent $Names -IncludeSyncWorkflow -Force to replace it."
            $expected = "*'$syncWorkflow' differs from the file of*$command"
            @($warnings | Where-Object { "$_" -like $expected }) | Should-BeCollection -Count 1
        }

        It 'Writes no warning for a copy of the template that has the values of the project' {
            $templateText = [System.IO.File]::ReadAllText($workflowTemplate)
            $workflowPath = Join-Path -Path $projectPath -ChildPath $syncWorkflow
            $null = New-Item -Path (Split-Path -Path $workflowPath -Parent) -ItemType Directory -Force
            [System.IO.File]::WriteAllText($workflowPath, $templateText)
            & $setProjectValue

            $quiet = @{ WarningVariable = 'warnings'; WarningAction = 'SilentlyContinue' }
            $null = & $installScript -ProjectPath $projectPath -Agent Copilot @quiet

            @($warnings).Count | Should-Be 0
        }

        It 'Replaces a sync workflow without the line with -Force, and keeps its values' {
            $olderText = (Get-Content -LiteralPath $workflowTemplate -Raw) + '# Text of an earlier version.'
            $null = & $newProjectFile -RelativePath $syncWorkflow -Content $olderText
            $workflowPath = & $setProjectValue

            # The workflow names one agent, and this run all three: the warning is the one for that.
            $quiet = @{ WarningVariable = 'warnings'; WarningAction = 'SilentlyContinue' }
            $files = @(& $installScript -ProjectPath $projectPath -IncludeSyncWorkflow -Force @quiet)
            $workflowText = Get-Content -LiteralPath $workflowPath -Raw
            @($warnings) | Should-BeCollection -Count 1
            "$($warnings[0])" | Should-BeLikeString '*names the agents Copilot, and this run*'

            (& $selectResult -Files $files -Path $syncWorkflow -Status 'Updated') | Should-BeCollection -Count 1
            $workflowText | Should-BeLikeString '# Generated from ai-powershell-standards.*'
            $workflowText | Should-NotMatchString 'earlier version'
            foreach ($line in $projectValues.Values) {
                $workflowText.Contains("$line`n") | Should-BeTrue -Because "the update keeps '$line'"
            }
        }

        It 'Keeps <FileName> that names the standards only in a later line' -ForEach @(
            @{ FileName = 'PSScriptAnalyzerSettings.psd1' }
            @{ FileName = '.github/workflows/sync-copilot-standards.yml' }
        ) {
            $optional = @{ IncludeAnalyzerSettings = $true; IncludeSyncWorkflow = $true }
            $null = & $installScript -ProjectPath $projectPath @optional
            $filePath = & $getProjectFile -RelativePath $FileName
            $ownComment = '# Our own file. It was once Generated from ai-powershell-standards.'
            $ownLines = @($ownComment) + @(Get-Content -LiteralPath $filePath | Select-Object -Skip 1)
            Set-Content -LiteralPath $filePath -Value $ownLines -Encoding ascii

            $quiet = @{ WarningVariable = 'warnings'; WarningAction = 'SilentlyContinue' }
            $files = @(& $installScript -ProjectPath $projectPath @optional @quiet)

            (& $selectResult -Files $files -Path $FileName -Status 'Skipped') | Should-BeCollection -Count 1
            Get-Content -LiteralPath $filePath -TotalCount 1 | Should-BeString $ownComment
        }

        It 'Does not replace analyzer settings that name the standards only in a later line' {
            $null = & $installScript -ProjectPath $projectPath -IncludeAnalyzerSettings
            $settingsName = 'PSScriptAnalyzerSettings.psd1'
            $settingsPath = & $getProjectFile -RelativePath $settingsName
            $ownComment = '# Our own rules. The file was once Generated from ai-powershell-standards.'
            $ownLines = @($ownComment) + @(Get-Content -LiteralPath $settingsPath | Select-Object -Skip 1)
            Set-Content -LiteralPath $settingsPath -Value $ownLines -Encoding ascii

            $files = @(& $installScript -ProjectPath $projectPath)

            @($files | Where-Object { $_.Path -eq $settingsName }) | Should-BeCollection -Count 0
            Get-Content -LiteralPath $settingsPath -TotalCount 1 | Should-BeString $ownComment
        }
    }

    Context 'The credential scan' {
        BeforeAll {
            $scanFiles = @(
                '.github/scripts/Invoke-CredentialScan.ps1'
                '.github/workflows/credential-scan.yml'
                '.betterleaks.toml'
                '.gitleaks.toml'
                '.trufflehog-exclude.txt'
            )
        }

        It 'Installs no file of the scan unless a scanner is named' {
            $files = @(& $installScript -ProjectPath $projectPath -IncludeSyncWorkflow -IncludeAnalyzerSettings)

            foreach ($scanFile in $scanFiles) {
                & $testProjectFile -RelativePath $scanFile | Should-BeFalse
            }
            @($files | Where-Object { $_.Path -in $scanFiles }).Count | Should-Be 0
        }

        It 'Installs the script, the workflow, and only <ConfigFile> for <Scanner>' -ForEach @(
            @{ Scanner = 'betterleaks'; ConfigFile = '.betterleaks.toml' }
            @{ Scanner = 'gitleaks'; ConfigFile = '.gitleaks.toml' }
            @{ Scanner = 'trufflehog'; ConfigFile = '.trufflehog-exclude.txt' }
        ) {
            $files = @(& $installScript -ProjectPath $projectPath -IncludeCredentialScan $Scanner)

            $expected = $scanFiles[0], $scanFiles[1], $ConfigFile
            foreach ($path in $expected) {
                (& $selectResult -Files $files -Path $path -Status 'Installed') | Should-BeCollection -Count 1
                & $testProjectFile -RelativePath $path | Should-BeTrue
            }
            $others = @($scanFiles | Where-Object { $_ -notin $expected })
            $others | Should-BeCollection -Count 2
            foreach ($path in $others) {
                & $testProjectFile -RelativePath $path | Should-BeFalse
            }
        }

        It 'Writes a workflow for <Scanner> that names a version and a hash, with every action pinned' -ForEach @(
            @{ Scanner = 'betterleaks' }
            @{ Scanner = 'gitleaks' }
            @{ Scanner = 'trufflehog' }
        ) {
            $null = & $installScript -ProjectPath $projectPath -IncludeCredentialScan $Scanner
            $workflowPath = & $getProjectFile -RelativePath '.github/workflows/credential-scan.yml'
            $workflowText = Get-Content -LiteralPath $workflowPath -Raw
            $actions = @([regex]::Matches($workflowText, '(?m)^\s*uses:\s*(?<action>\S+)') |
                    ForEach-Object { $_.Groups['action'].Value })

            $workflowText | Should-MatchString "(?m)^  SCANNER: '$Scanner'$"
            $workflowText | Should-MatchString "(?m)^  SCANNER_VERSION: '\d+\.\d+\.\d+'$"
            $workflowText | Should-MatchString "(?m)^  SCANNER_SHA256: '[0-9a-f]{64}'$"
            $workflowText | Should-NotMatchString '\{\{'
            $workflowText | Should-MatchString 'fetch-depth: 0'
            $workflowText | Should-MatchString '\./\.github/scripts/Invoke-CredentialScan\.ps1 @scan'
            $actions.Count | Should-BeGreaterThan 0
            $actions | Should-All { $_ -match '@[0-9a-f]{40}$' }
        }

        It 'Installs a script that parses, has its help, and says that it is installed' {
            $null = & $installScript -ProjectPath $projectPath -IncludeCredentialScan gitleaks
            $scriptPath = & $getProjectFile -RelativePath '.github/scripts/Invoke-CredentialScan.ps1'
            $parseErrors = $null
            $parser = [System.Management.Automation.Language.Parser]
            $null = $parser::ParseFile($scriptPath, [ref]$null, [ref]$parseErrors)

            @($parseErrors).Count | Should-Be 0
            $firstLine = Get-Content -LiteralPath $scriptPath -TotalCount 1
            $firstLine | Should-BeLikeString '# Generated from ai-powershell-standards*'
            (Get-Help -Name $scriptPath).Synopsis | Should-BeLikeString 'Scans a git repository for credentials*'
        }

        It 'Replaces the script on a later run without the parameter, and installs nothing else of the scan' {
            $null = & $installScript -ProjectPath $projectPath -IncludeCredentialScan gitleaks
            $scriptPath = & $getProjectFile -RelativePath '.github/scripts/Invoke-CredentialScan.ps1'
            Add-Content -LiteralPath $scriptPath -Value '# edited in the project'
            # A file whose name starts with a dot is hidden on Linux and macOS, and needs -Force there.
            Remove-Item -LiteralPath (& $getProjectFile -RelativePath '.gitleaks.toml') -Force
            Remove-Item -LiteralPath (& $getProjectFile -RelativePath '.github/workflows/credential-scan.yml')

            $files = @(& $installScript -ProjectPath $projectPath)

            (& $selectResult -Files $files -Path '.github/scripts/Invoke-CredentialScan.ps1' -Status 'Updated') |
                Should-BeCollection -Count 1
            Get-Content -LiteralPath $scriptPath -Raw | Should-NotMatchString 'edited in the project'
            & $testProjectFile -RelativePath '.gitleaks.toml' | Should-BeFalse
            & $testProjectFile -RelativePath '.github/workflows/credential-scan.yml' | Should-BeFalse
        }

        It 'Never replaces <FileName> that the project already has' -ForEach @(
            @{ FileName = '.betterleaks.toml'; Scanner = 'betterleaks' }
            @{ FileName = '.github/workflows/credential-scan.yml'; Scanner = 'betterleaks' }
            @{ FileName = '.gitleaks.toml'; Scanner = 'gitleaks' }
            @{ FileName = '.trufflehog-exclude.txt'; Scanner = 'trufflehog' }
        ) {
            $filePath = & $newProjectFile -RelativePath $FileName -Content '# tuned by the project'

            $install = @{ ProjectPath = $projectPath; IncludeCredentialScan = $Scanner }
            $null = & $installScript @install -WarningAction SilentlyContinue

            (Get-Content -LiteralPath $filePath -Raw).Trim() | Should-BeString '# tuned by the project'
        }

        It 'Keeps <FileName> that the project changed, with -Force too, and does not warn' -ForEach @(
            @{ FileName = '.betterleaks.toml'; Scanner = 'betterleaks' }
            @{ FileName = '.github/workflows/credential-scan.yml'; Scanner = 'betterleaks' }
            @{ FileName = '.gitleaks.toml'; Scanner = 'gitleaks' }
            @{ FileName = '.trufflehog-exclude.txt'; Scanner = 'trufflehog' }
        ) {
            $install = @{ ProjectPath = $projectPath; IncludeCredentialScan = $Scanner }
            $null = & $installScript @install
            $filePath = & $getProjectFile -RelativePath $FileName
            Add-Content -LiteralPath $filePath -Value '# Changed by the project.' -Encoding ascii

            $files = @(& $installScript @install -Force -WarningVariable warnings -WarningAction SilentlyContinue)

            (& $selectResult -Files $files -Path $FileName -Status 'Unchanged') | Should-BeCollection -Count 1
            Get-Content -LiteralPath $filePath -Raw | Should-MatchString 'Changed by the project\.'
            @($warnings | Where-Object { "$_" -like "*$FileName*" }) | Should-BeCollection -Count 0
        }

        It 'Warns when the workflow of the project runs another scanner than the one that is named' {
            $null = & $installScript -ProjectPath $projectPath -IncludeCredentialScan betterleaks
            $workflowName = '.github/workflows/credential-scan.yml'

            $other = @{ ProjectPath = $projectPath; IncludeCredentialScan = 'trufflehog'; Force = $true }
            $files = @(& $installScript @other -WarningVariable warnings -WarningAction SilentlyContinue)

            (& $selectResult -Files $files -Path $workflowName -Status 'Unchanged') | Should-BeCollection -Count 1
            $workflowText = Get-Content -LiteralPath (& $getProjectFile -RelativePath $workflowName) -Raw
            $workflowText | Should-MatchString "SCANNER: 'betterleaks'"
            $difference = "'$workflowName' runs betterleaks, and -IncludeCredentialScan names trufflehog."
            $expected = "$difference*SCANNER, SCANNER_VERSION, and SCANNER_SHA256*"
            @($warnings | Where-Object { "$_" -like $expected }) | Should-BeCollection -Count 1
        }

        It 'Leaves a script of that name that the project wrote itself, and warns' {
            $scriptName = '.github/scripts/Invoke-CredentialScan.ps1'
            $scriptPath = & $newProjectFile -RelativePath $scriptName -Content '# the project''s own scan'

            $install = @{ ProjectPath = $projectPath; IncludeCredentialScan = 'gitleaks' }
            $files = @(& $installScript @install -WarningVariable warnings -WarningAction SilentlyContinue)

            (& $selectResult -Files $files -Path $scriptName -Status 'Skipped') | Should-BeCollection -Count 1
            (Get-Content -LiteralPath $scriptPath -Raw).Trim() | Should-BeString '# the project''s own scan'
            @($warnings | Where-Object { "$_" -like "*$scriptName*" }).Count | Should-Be 1
        }

        It 'Writes nothing of the scan when -WhatIf is given' {
            $null = & $installScript -ProjectPath $projectPath -IncludeCredentialScan trufflehog -WhatIf

            foreach ($scanFile in $scanFiles) {
                & $testProjectFile -RelativePath $scanFile | Should-BeFalse
            }
        }

        It 'Rejects a scanner that the scan does not support' {
            { & $installScript -ProjectPath $projectPath -IncludeCredentialScan 'otherscanner' } |
                Should-Throw -ExceptionMessage '*IncludeCredentialScan*'
        }
    }

    Context 'The files that an update replaces' {
        It 'Replaces exactly the files that have a mark of the note of PRQ-33' {
            $rulePath = Join-Path -Path $repositoryRoot -ChildPath 'standards/rules/powershell-pull-requests.md'
            $ruleText = [System.IO.File]::ReadAllText($rulePath).Replace("`r`n", "`n")
            $note = [regex]::Match($ruleText, '(?s)\n\*\*PRQ-33\.\*\*(.*?)\n\*\*PRQ-').Groups[1].Value
            $note = $note -replace '\s+', ' '
            $notice = 'Generated from'
            $namePrefix = 'powershell-'
            $guideFolder = '.github/instructions/pester-supporting-docs/'
            $attributionFile = '.github/powershell-attribution.md'
            $ordinal = [System.StringComparison]::Ordinal
            # Contains() with a comparison is not in Windows PowerShell 5.1, and IndexOf() is.
            $testText = {
                param([string]$Text, [string]$Part)

                $Text.IndexOf($Part, $ordinal) -ge 0
            }

            # The note has each mark and each exception that this test goes by, as its whole text.
            # A part of a mark that the note loses, such as the folder in the path, thus fails here.
            $statements = @(
                'An update replaces an installed file that has one of these marks:'
                "- A `"$notice`" notice."
                "- A name, or a folder in its path, that starts with ``$namePrefix``."
                "- A path under ``$guideFolder``."
                "No update replaces ``$attributionFile``, or a file of the credential scan without a notice."
            )
            foreach ($statement in $statements) {
                & $testText -Text $note -Part $statement |
                    Should-BeTrue -Because "the note says '$statement'"
            }

            $install = @{
                ProjectPath = $projectPath
                IncludeAnalyzerSettings = $true
                IncludeSyncWorkflow = $true
                IncludeCredentialScan = 'betterleaks'
            }
            $installed = @(& $installScript @install)
            $marked = @(
                foreach ($file in $installed) {
                    $filePath = & $getProjectFile -RelativePath $file.Path
                    $hasNotice = & $testText -Text ([System.IO.File]::ReadAllText($filePath)) -Part $notice
                    $namedParts = @($file.Path -split '/' |
                            Where-Object { $_.StartsWith($namePrefix, $ordinal) })
                    $hasName = $namedParts.Count -gt 0
                    $isGuide = $file.Path.StartsWith($guideFolder, $ordinal)
                    if (($hasNotice -or $hasName -or $isGuide) -and $file.Path -cne $attributionFile) {
                        $file.Path
                    }
                    # For the installer, a file that differs from its source is an earlier version.
                    Add-Content -LiteralPath $filePath -Value 'Edited in the project.' -Encoding ascii
                }
            )

            $replaced = @(& $installScript @install | Where-Object -Property Status -EQ -Value 'Updated' |
                    ForEach-Object { $_.Path })
            $kept = @($installed | Where-Object { $_.Path -cnotin $replaced } | ForEach-Object { $_.Path } |
                    Sort-Object)

            @($replaced | Sort-Object) | Should-BeCollection @($marked | Sort-Object)
            $kept | Should-BeCollection @(
                '.betterleaks.toml'
                '.github/powershell-attribution.md'
                '.github/workflows/credential-scan.yml'
            )
        }
    }
}

Describe 'Install-CopilotStandards.ps1 on Windows PowerShell 5.1' -Tag 'Integration' {
    BeforeDiscovery {
        $hasWindowsPowerShell = [bool](Get-Command -Name 'powershell.exe' -ErrorAction SilentlyContinue)
    }

    It 'Installs the same files as it does on PowerShell 7' -Skip:(-not $hasWindowsPowerShell) {
        $projectPath = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid().ToString('N'))
        $null = New-Item -Path $projectPath -ItemType Directory
        $arguments = @(
            '-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass'
            '-File', $installScript, '-ProjectPath', $projectPath
        )

        $output = & powershell.exe @arguments
        $exitCode = $LASTEXITCODE

        $exitCode | Should-Be 0
        @($output).Count | Should-BeGreaterThan 40
        & $testProjectFile -RelativePath 'AGENTS.md' | Should-BeTrue
        & $testProjectFile -RelativePath '.claude/rules/powershell-standards/powershell-style.md' | Should-BeTrue
    }
}

Describe 'The listing of a pattern in the Tools scripts' -Tag 'Unit' {
    It 'Has the same <BlockName> in the installer and in the build script' -ForEach @(
        @{ BlockName = '$findPatternFile' }
        @{ BlockName = '$testSpelling' }
        @{ BlockName = '$testKnownFile' }
    ) {
        # Each script in Tools runs by itself, so the two have a copy. What the block does was
        # found by measurement, and a change to one copy alone would go unseen.
        $blocks = foreach ($name in 'Install-CopilotStandards.ps1', 'Build-AgentInstructions.ps1') {
            $scriptPath = Join-Path -Path $repositoryRoot -ChildPath "Tools/$name"
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($scriptPath, [ref]$null, [ref]$null)
            $assignment = $ast.Find({
                    param($node)
                    $node -is [System.Management.Automation.Language.AssignmentStatementAst] -and
                    $node.Left.Extent.Text -eq $BlockName
                }, $false)
            $assignment.Right.Extent.Text.Replace("`r`n", "`n")
        }

        $blocks | Should-BeCollection -Count 2
        $blocks[0] | Should-BeString $blocks[1]
        [string]::Equals($blocks[0], $blocks[1], [System.StringComparison]::Ordinal) | Should-BeTrue
    }
}

Describe 'Sync workflow template' -Tag 'Unit' {
    BeforeAll {
        $workflowText = Get-Content -LiteralPath $workflowTemplate -Raw
    }

    It 'Pins every action to a commit' {
        $actions = @([regex]::Matches($workflowText, '(?m)^\s*uses:\s*(?<action>\S+)') |
                ForEach-Object { $_.Groups['action'].Value })

        $actions.Count | Should-BeGreaterThan 0
        $actions | Should-All { $_ -match '@[0-9a-f]{40}$' }
    }

    It 'Installs with the installer script instead of copying folders' {
        $workflowText | Should-MatchString 'Tools/Install-CopilotStandards\.ps1 -ProjectPath \.'
        $workflowText | Should-NotMatchString 'rm -rf "\.github'
    }

    It 'Lets the project choose the reference to install from' {
        $workflowText | Should-MatchString '(?m)^\s*STANDARDS_REF: \S+'
        $workflowText | Should-MatchString 'ref: \$\{\{ env\.STANDARDS_REF \}\}'
    }

    It 'Puts the warnings of the installer into the pull request' {
        $workflowText | Should-MatchString '(?m)^            \$\{\{ steps\.install\.outputs\.warnings \}\}$'
    }

    Context 'The install step' {
        BeforeAll {
            # The step runs in a new process, as a job does, in a project that has a copy of the
            # standards in .standards. The step removes that copy at its end.
            $normalized = $workflowText.Replace("`r`n", "`n")
            $stepPattern = '(?s)\n        id: install\n        shell: pwsh\n        run: \|\n(?<body>.*?)\n\n'
            $stepBody = [regex]::Match($normalized, $stepPattern).Groups['body'].Value
            $stepLines = $stepBody -split "`n" | ForEach-Object { $_ -replace '^ {10}', '' }
            $stepPath = Join-Path -Path $TestDrive -ChildPath 'install-step.ps1'
            Set-Content -LiteralPath $stepPath -Value $stepLines -Encoding ascii
            $standardsItems = @(
                'standards', '.github', '.claude/rules', '.claude/skills', '.agents', 'Templates', 'AGENTS.md'
                'PSScriptAnalyzerSettings.psd1', 'Tools/Install-CopilotStandards.ps1'
            )

            $invokeStep = {
                param([string]$ProjectPath)

                $copyRoot = Join-Path -Path $ProjectPath -ChildPath '.standards'
                foreach ($item in $standardsItems) {
                    $target = Join-Path -Path $copyRoot -ChildPath $item
                    $null = New-Item -Path (Split-Path -Path $target -Parent) -ItemType Directory -Force
                    $source = Join-Path -Path $repositoryRoot -ChildPath $item
                    Copy-Item -LiteralPath $source -Destination $target -Recurse
                }
                $outputPath = Join-Path -Path $TestDrive -ChildPath "output-$([guid]::NewGuid().ToString('N')).txt"
                $savedAgents = $env:STANDARDS_AGENTS
                $savedOutput = $env:GITHUB_OUTPUT
                Push-Location -LiteralPath $ProjectPath
                try {
                    $env:STANDARDS_AGENTS = 'Copilot'
                    $env:GITHUB_OUTPUT = $outputPath
                    $pwshPath = (Get-Process -Id $PID).Path
                    $log = @(& $pwshPath -NoProfile -File $stepPath 2>&1 | ForEach-Object { "$_" })
                    $exitCode = $LASTEXITCODE
                } finally {
                    Pop-Location
                    $env:STANDARDS_AGENTS = $savedAgents
                    $env:GITHUB_OUTPUT = $savedOutput
                }

                [PSCustomObject]@{
                    ExitCode = $exitCode
                    Log = $log
                    Output = [System.IO.File]::ReadAllText($outputPath).Replace("`r`n", "`n")
                    HasCopy = Test-Path -LiteralPath $copyRoot
                }
            }
        }

        BeforeEach {
            $projectPath = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid().ToString('N'))
            $null = New-Item -Path $projectPath -ItemType Directory
        }

        It 'Writes a warning of the installer as an annotation and as an output' -Skip:($PSEdition -eq 'Desktop') {
            $syncWorkflow = '.github/workflows/sync-copilot-standards.yml'
            $null = & $newProjectFile -RelativePath $syncWorkflow -Content 'name: an earlier sync workflow'

            $run = & $invokeStep -ProjectPath $projectPath

            $run.ExitCode | Should-Be 0
            $run.HasCopy | Should-BeFalse
            $warningText = "'$syncWorkflow' differs from the file of*-IncludeSyncWorkflow -Force to replace it."
            @($run.Log | Where-Object { $_ -like "::warning title=PowerShell standards::$warningText" }) |
                Should-BeCollection -Count 1
            $run.Output | Should-MatchString '(?m)^version=\d+\.\d+\.\d+$'
            $valuePattern = '(?s)\nwarnings<<(?<end>\S+)\n(?<text>.*)\n\k<end>\n$'
            $value = [regex]::Match($run.Output, $valuePattern).Groups['text'].Value
            $valueLines = @($value -split "`n")
            $valueLines | Should-BeCollection -Count 3
            $valueLines[0] | Should-BeString 'The installer wrote these warnings:'
            $valueLines[2] | Should-BeLikeString "- $warningText"
        }

        It 'Writes an empty value when the installer wrote no warning' -Skip:($PSEdition -eq 'Desktop') {
            $run = & $invokeStep -ProjectPath $projectPath

            $run.ExitCode | Should-Be 0
            @($run.Log | Where-Object { $_ -like '::warning*' }) | Should-BeCollection -Count 0
            $run.Output | Should-MatchString '(?s)\nwarnings<<(?<end>\S+)\n\k<end>\n$'
        }
    }
}
