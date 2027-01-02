#requires -Version 5.1

<#
.SYNOPSIS
Installs the PowerShell standards into a project for GitHub Copilot, Claude Code, and Codex.

.DESCRIPTION
Copies the generated instruction files from this repository into the project at ProjectPath. To
update a project, run the script again. It replaces the files that the standards own, and removes
the files that the standards no longer produce.

The script always replaces the files that the standards own:

- The topic rules (.github/instructions/powershell-*.instructions.md).
- The Pester guides (.github/instructions/pester-supporting-docs) and the evidence files
  (.github/instructions/powershell-evidence).
- The Claude Code rules (.claude/rules/powershell-standards).
- The skills whose names start with 'powershell-'.

The script never replaces a file that a project can already have, unless this script installed the
file or -Force is given. These files are .github/copilot-instructions.md, AGENTS.md,
PSScriptAnalyzerSettings.psd1, and the sync workflow. When the script does not replace one, a
warning says so. The script never changes the CLAUDE.md of the project, because Claude Code loads
the standards from its rules folder.

The script writes each of the four files with a line that starts with 'Generated from'. It takes a
file that has the line for one that it installed. A project that changes its copy removes the line,
and the script then keeps the copy. In the analyzer settings and the sync workflow, the line is the
first line of the file, and the script looks for it only there.

A project that has the analyzer settings with that line gets each later version of them, with or
without IncludeAnalyzerSettings. The script replaces the sync workflow only when IncludeSyncWorkflow
is given. Without it, a warning says that the sync workflow of the project is not the current one.
The warning comes for a sync workflow without the line too, and then names -Force.

The script keeps four values of a sync workflow that is already there. They are STANDARDS_REPO,
STANDARDS_REF, and STANDARDS_AGENTS under env, and the cron line of the schedule. The script writes
them into the text that it installs. A copy that differs from the current one only in these values
is current.

In a new sync workflow, STANDARDS_AGENTS names the agents of this run. The sync workflow of a
project can name other agents than this run. The next sync then installs the files for the agents of
the workflow. A warning names both, and the script does not change the value.

.github/powershell-attribution.md lists the author details that agents write into new code. The
script creates it when it is missing, and never changes it afterwards, also not with -Force. Thus
the project can edit it freely. Its first content is the profile under
standards/attribution/profiles whose name is the GitHub owner of the project. When that owner has no
profile, the first content is the empty template.

The script installs the credential scan only when IncludeCredentialScan names a scanner. The scan is
three files:

- The scan script (.github/scripts/Invoke-CredentialScan.ps1).
- A workflow that runs it (.github/workflows/credential-scan.yml).
- The configuration of the chosen scanner, in the root of the project.

The scan script belongs to the standards. While the project has it, each later installation replaces
it, with or without the parameter. The workflow and the configuration belong to the project. The
script never replaces either of them when it is already there, also not with -Force. The workflow
names the version of the scanner and the hash of its archive, which the project chose.

The script installs the core rules in one file only, so that no agent loads them twice. It writes them to
.github/copilot-instructions.md, which GitHub Copilot reads and which a Claude Code rule imports.
GitHub Copilot also reads AGENTS.md, so AGENTS.md is then a short pointer to that file. When the
project uses only Codex, or has its own .github/copilot-instructions.md, AGENTS.md contains the
core.

.PARAMETER ProjectPath
Root folder of the project to install into. It must exist.

.PARAMETER Agent
The coding agents that the project uses. The default is all three, also on a later run in a project
that has the files of fewer agents. Thus give the same agents on each run. The script installs the topic
rules under .github/instructions for each choice, because the core file refers to them. The script
removes the files that an earlier installation wrote for an agent that is no longer in the list.

.PARAMETER IncludeAnalyzerSettings
Also installs PSScriptAnalyzerSettings.psd1, the settings that check the layout rules.

.PARAMETER IncludeSyncWorkflow
Also installs .github/workflows/sync-copilot-standards.yml. This scheduled workflow runs this
installation again from the standards repository, and opens a pull request when files change. It
installs for the agents that Agent names when the script writes the workflow for the first time.

.PARAMETER IncludeCredentialScan
Also installs a credential scan that runs the named scanner: betterleaks, gitleaks, or trufflehog.
The workflow runs on each pull request and on each push to main, so it uses the CI time of the
project from then on. Without this parameter, the script adds no scan. The script does not change
the scanner of a workflow that is already there. When that workflow runs another scanner, a warning
names both. To change the scanner, change the three values under env in the workflow.

.PARAMETER RemoveLegacyFiles
Removes the files that versions before 2.0 installed or mirrored:

- The earlier instruction files.
- The prompt files and their Claude Code commands.
- The mirrored powershell-standards folder.

Without this switch, a warning reports these files, and the script does not remove them.

.PARAMETER Owner
GitHub owner of the project, which selects the attribution profile. The default is the owner of the
origin remote of the project. The parameter has an effect only when the project has no attribution
file.

.PARAMETER Force
Replaces a file that the project already has, also when this script did not install it. The script
never replaces these files, also not with -Force:

- The attribution file (.github/powershell-attribution.md).
- The workflow of the credential scan (.github/workflows/credential-scan.yml).
- The configuration of the scanner (.betterleaks.toml, .gitleaks.toml, or .trufflehog-exclude.txt).

.EXAMPLE
./Tools/Install-CopilotStandards.ps1 -ProjectPath 'C:\Projects\MyModule'

Installs the standards for all three agents.

.EXAMPLE
./Tools/Install-CopilotStandards.ps1 -ProjectPath . -Agent Copilot -IncludeSyncWorkflow -WhatIf

Shows what an installation for GitHub Copilot with the sync workflow would change.

.EXAMPLE
./Tools/Install-CopilotStandards.ps1 -ProjectPath 'C:\Projects\MyModule' -IncludeCredentialScan gitleaks

Installs the standards for all three agents and a credential scan that runs gitleaks. In a project
that uses fewer agents, add -Agent with the same agents as in the first installation.

.INPUTS
None.

.OUTPUTS
PowerShellStandards.InstalledFile. One object for each file that the script considered, with Path
and Status properties. Status is Installed, Updated, Unchanged, Skipped, or Removed. The status of
an attribution file that the project already has is Unchanged.
#>
[Diagnostics.CodeAnalysis.SuppressMessageAttribute(
    'PSAvoidUsingPlainTextForPassword', 'IncludeCredentialScan',
    Justification = 'The value is the name of a scanner. The rule goes by the word Credential in the name.')]
[CmdletBinding(SupportsShouldProcess)]
[OutputType('PowerShellStandards.InstalledFile')]
param(
    [Parameter(Mandatory)]
    [string]$ProjectPath,

    [Parameter()]
    [ValidateSet('Copilot', 'ClaudeCode', 'Codex')]
    [string[]]$Agent = @('Copilot', 'ClaudeCode', 'Codex'),

    [Parameter()]
    [switch]$IncludeAnalyzerSettings,

    [Parameter()]
    [switch]$IncludeSyncWorkflow,

    [Parameter()]
    [ValidateSet('betterleaks', 'gitleaks', 'trufflehog')]
    [string]$IncludeCredentialScan,

    [Parameter()]
    [switch]$RemoveLegacyFiles,

    [Parameter()]
    [ValidatePattern('^[A-Za-z0-9][A-Za-z0-9-]{0,38}$')]
    [string]$Owner,

    [Parameter()]
    [switch]$Force
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$standardsRoot = Split-Path -Path $PSScriptRoot -Parent
$projectRoot = Convert-Path -LiteralPath $ProjectPath
if (-not (Test-Path -LiteralPath $projectRoot -PathType Container)) {
    throw "ProjectPath '$ProjectPath' is not a folder."
}

if ($projectRoot.TrimEnd('\', '/') -eq $standardsRoot.TrimEnd('\', '/')) {
    throw 'ProjectPath is the standards repository itself. Build-AgentInstructions.ps1 builds its files.'
}

$manifestPath = Join-Path -Path (Join-Path -Path $standardsRoot -ChildPath 'standards') -ChildPath 'manifest.psd1'
$manifest = Import-PowerShellDataFile -LiteralPath $manifestPath
$generatedMarker = "Generated from $($manifest.Name)"

# Each entry is a file to install: where it comes from, where it goes, and who owns the destination.
# The script always replaces 'Standards' files. It replaces 'Project' files only if it wrote them. It
# writes 'Seed' files only when they are missing.
$plan = [System.Collections.Generic.List[hashtable]]::new()

foreach ($rule in $manifest.Rules) {
    $relativePath = ".github/instructions/$($rule.Id).instructions.md"
    $plan.Add(@{ Source = $relativePath; Destination = $relativePath; Owner = 'Standards' })
}

foreach ($reference in $manifest.Reference) {
    $referencePath = Join-Path -Path $standardsRoot -ChildPath $reference
    if (-not (Test-Path -LiteralPath $referencePath -PathType Container)) {
        continue
    }
    foreach ($file in Get-ChildItem -LiteralPath $referencePath -File -Recurse) {
        $relativePath = $file.FullName.Substring($standardsRoot.Length).TrimStart('\', '/').Replace('\', '/')
        $plan.Add(@{ Source = $relativePath; Destination = $relativePath; Owner = 'Standards' })
    }
}

# True when the text of an always-loaded file shows that this script wrote it.
$coreFile = '.github/copilot-instructions.md'
$claudeRuleFolder = '.claude/rules/powershell-standards'
$testInstalledText = {
    param([string]$Text)

    $Text.Contains($generatedMarker)
}

# The analyzer settings and the sync workflow have the marker in their first line, and a project
# removes that line to keep its copy. The marker in a later line does not mark such a file: a
# project that takes the file over can say in a comment where the file came from.
$testMarkedFirstLine = {
    param([string]$Text)

    $firstLine = ($Text -split "`n", 2)[0]
    $firstLine.StartsWith("# $generatedMarker", [System.StringComparison]::Ordinal)
}

# The sync workflow tells the project to set the three values under env, and a project can change
# the schedule. The script writes the values of the project's copy into the current text before
# it compares the two and before it writes. A configured copy is then current, and an update
# keeps the configuration.
$syncSettingPattern = '(?m)^(?<name>  STANDARDS_(?:REPO|REF|AGENTS): |    - cron: )(?<value>[^\n]*)$'
$setSyncSetting = {
    param([string]$Text, [string]$ProjectText)

    $projectValues = @{}
    foreach ($setting in [regex]::Matches($ProjectText, $syncSettingPattern)) {
        $projectValues[$setting.Groups['name'].Value] = $setting.Groups['value'].Value
    }
    $keepValue = [System.Text.RegularExpressions.MatchEvaluator] {
        param($setting)

        $name = $setting.Groups['name'].Value
        if ($projectValues.ContainsKey($name)) {
            return $name + $projectValues[$name]
        }
        $setting.Value
    }
    [regex]::Replace($Text, $syncSettingPattern, $keepValue)
}

# The agents of this run, in the order and in the form of the sync workflow.
$agentNames = 'Copilot', 'ClaudeCode', 'Codex'
$agentList = @($agentNames | Where-Object { $Agent -contains $_ }) -join ','

# The agents that the text of a sync workflow names, in the same form. The result is empty when the
# text names none, or when one item of the value is not an agent. An expression of GitHub can have a
# list of agents as its default, and one item between two of its commas is then an agent.
$readSyncAgent = {
    param([string]$Text)

    $value = [regex]::Match($Text, '(?m)^  STANDARDS_AGENTS: (?<value>[^\n]*)$').Groups['value'].Value
    $value = ($value -replace '\s#.*$', '').Trim().Trim('"', "'")
    $names = @($value -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    if (@($names | Where-Object { $agentNames -notcontains $_ }).Count -gt 0) {
        return ''
    }
    @($agentNames | Where-Object { $names -contains $_ }) -join ','
}

# The script installs the core once. GitHub Copilot reads its own file and AGENTS.md, and the Claude
# Code rules import the Copilot file, so that file contains the core whenever either agent is
# selected and AGENTS.md then only points to it. The Copilot file cannot contain the core when the
# project wrote that file itself, or uses neither agent; AGENTS.md contains it then.
$copilotHoldsCore = $false
$skillFolders = [System.Collections.Generic.List[string]]::new()
if ($Agent -contains 'Copilot' -or $Agent -contains 'ClaudeCode') {
    $coreDestination = Join-Path -Path $projectRoot -ChildPath $coreFile
    $copilotHoldsCore = $true
    if (-not $Force -and (Test-Path -LiteralPath $coreDestination)) {
        $copilotHoldsCore = & $testInstalledText -Text ([System.IO.File]::ReadAllText($coreDestination))
    }
    $plan.Add(@{ Source = $coreFile; Destination = $coreFile; Owner = 'Project' })
}
if ($Agent -contains 'Copilot') {
    $skillFolders.Add('.github/skills')
}
if ($Agent -contains 'ClaudeCode') {
    foreach ($rule in $manifest.Rules) {
        $relativePath = "$claudeRuleFolder/$($rule.Id).md"
        $plan.Add(@{ Source = $relativePath; Destination = $relativePath; Owner = 'Standards' })
    }

    # The rule that loads the core at launch imports whichever file contains it.
    $coreRule = "$claudeRuleFolder/copilot-instructions.md"
    if ($copilotHoldsCore) {
        $plan.Add(@{ Source = $coreRule; Destination = $coreRule; Owner = 'Standards' })
    } else {
        $importLines = @(
            '@../../../AGENTS.md'
            ''
            'Source of this rule: `AGENTS.md`, which has the core rules in this project.'
            ''
        )
        $plan.Add(@{ Text = ($importLines -join "`n"); Destination = $coreRule; Owner = 'Standards' })
    }
    $skillFolders.Add('.claude/skills')
}
if ($Agent -contains 'Codex') {
    $skillFolders.Add('.agents/skills')
}
if ($Agent -contains 'Codex' -or ($Agent -contains 'ClaudeCode' -and -not $copilotHoldsCore)) {
    # In the standards repository AGENTS.md is the pointer and the Copilot file is the core.
    $agentsSource = if ($copilotHoldsCore) { 'AGENTS.md' } else { $coreFile }
    $plan.Add(@{ Source = $agentsSource; Destination = 'AGENTS.md'; Owner = 'Project' })
}

foreach ($skillFolder in $skillFolders) {
    foreach ($skill in $manifest.Skills) {
        $relativePath = "$skillFolder/$skill/SKILL.md"
        $plan.Add(@{ Source = $relativePath; Destination = $relativePath; Owner = 'Standards' })
    }
}

# The script writes the analyzer settings and the sync workflow with a notice that marks them as
# installed, so that a later run replaces a copy that the project did not change. A project that
# changes its copy removes the notice, and the copy is then the project's own. The notice names no
# version, so that a new version of the standards alone does not change the two files.
$optionalAdvice = 'The next update replaces this file. To keep a change of your own, remove this line.'
$optionalNotice = "# $generatedMarker. $optionalAdvice"
$optionalFiles = @(
    @{
        Source = 'PSScriptAnalyzerSettings.psd1'
        Destination = 'PSScriptAnalyzerSettings.psd1'
        Requested = [bool]$IncludeAnalyzerSettings
        # A project that has the settings keeps getting them, as it does the scan script.
        FollowsInstalledCopy = $true
        KeepsSettings = $false
        Switch = 'IncludeAnalyzerSettings'
    }
    @{
        Source = 'Templates/Workflows/sync-copilot-standards.yml'
        Destination = '.github/workflows/sync-copilot-standards.yml'
        Requested = [bool]$IncludeSyncWorkflow
        # The sync workflow runs this script without the switch. The pull request of the sync is
        # made with the token of the workflow run, and that token cannot change a workflow file.
        FollowsInstalledCopy = $false
        KeepsSettings = $true
        Switch = 'IncludeSyncWorkflow'
    }
)
foreach ($optionalFile in $optionalFiles) {
    $optionalPath = Join-Path -Path $projectRoot -ChildPath $optionalFile.Destination
    $projectText = $null
    if (Test-Path -LiteralPath $optionalPath -PathType Leaf) {
        $projectText = [System.IO.File]::ReadAllText($optionalPath).Replace("`r`n", "`n")
    }
    $isInstalledCopy = $null -ne $projectText -and (& $testMarkedFirstLine -Text $projectText)

    # The script compares each sync workflow of the project with the current one, also a copy
    # without the line: an earlier version of this script wrote none, and neither does a copy
    # made by hand. Analyzer settings without the line are the project's own and are not read.
    $isCompared = $isInstalledCopy -or ($null -ne $projectText -and -not $optionalFile.FollowsInstalledCopy)

    # A project that did not ask for the file and has no such copy needs nothing of it, so the
    # source is not read then.
    if (-not $optionalFile.Requested -and -not $isCompared) {
        continue
    }

    $optionalSourcePath = Join-Path -Path $standardsRoot -ChildPath $optionalFile.Source
    $optionalSourceText = [System.IO.File]::ReadAllText($optionalSourcePath).Replace("`r`n", "`n")
    if ($optionalFile.KeepsSettings) {
        $agentSetting = "  STANDARDS_AGENTS: $agentList"
        $optionalSourceText = & $setSyncSetting -Text $optionalSourceText -ProjectText $agentSetting
    }
    if ($optionalFile.KeepsSettings -and $null -ne $projectText) {
        $optionalSourceText = & $setSyncSetting -Text $optionalSourceText -ProjectText $projectText

        # The next sync installs for the agents of the workflow, and thus adds or removes the files
        # of each agent that only one of the two names. The project decides which one is right.
        $workflowAgents = & $readSyncAgent -Text $projectText
        $isSameList = [string]::Equals($workflowAgents, $agentList, [System.StringComparison]::Ordinal)
        if ($workflowAgents -and -not $isSameList) {
            $named = "'$($optionalFile.Destination)' names the agents $workflowAgents"
            $effect = 'The next sync installs the files for the agents of the workflow.'
            $advice = ('Change STANDARDS_AGENTS under env in it, ' +
                'or run this script again with its agents as -Agent.')
            Write-Warning "$named, and this run $agentList. $effect $advice"
        }
    }
    $optionalText = "$optionalNotice`n`n$optionalSourceText"
    if ($optionalFile.Requested -or ($optionalFile.FollowsInstalledCopy -and $isInstalledCopy)) {
        $plan.Add(@{
                Text = $optionalText
                Destination = $optionalFile.Destination
                Owner = 'Project'
                MarkedByFirstLine = $true
            })
        continue
    }

    # A copy without the line is current when it has the text of the template.
    $currentText = if ($isInstalledCopy) { $optionalText } else { $optionalSourceText }
    if (-not [string]::Equals($projectText, $currentText, [System.StringComparison]::Ordinal)) {
        $current = "$($manifest.Name) $($manifest.Version)"
        $outdated = "'$($optionalFile.Destination)' differs from the file of $current."
        # Without -Agent, the command would install the files of all agents.
        $command = "Run this script with -Agent $agentList -$($optionalFile.Switch)"
        $advice = if ($isInstalledCopy) {
            "$command to update it."
        } else {
            $missingLine = "It does not have the line '$generatedMarker'."
            "$missingLine $command -Force to replace it."
        }
        Write-Warning "$outdated It was left unchanged. $advice"
    }
}

# The script writes the scan script with a notice that marks it as installed, so that a later run
# replaces it. A project that has it keeps getting it, whether or not the parameter is given again:
# the sync workflow does not give it. Without the parameter, the script installs nothing else of the
# scan, because a workflow uses the project's CI time.
$scanScript = '.github/scripts/Invoke-CredentialScan.ps1'
$scanScriptPath = Join-Path -Path $projectRoot -ChildPath $scanScript
$hasScanScript = $false
if (Test-Path -LiteralPath $scanScriptPath -PathType Leaf) {
    $hasScanScript = & $testInstalledText -Text ([System.IO.File]::ReadAllText($scanScriptPath))
}
if ($IncludeCredentialScan -or $hasScanScript) {
    $scanSourcePath = Join-Path -Path $standardsRoot -ChildPath 'Tools/Invoke-CredentialScan.ps1'
    $scanSourceText = [System.IO.File]::ReadAllText($scanSourcePath).Replace("`r`n", "`n")
    $notice = "# $generatedMarker $($manifest.Version). Do not edit this file: the next update replaces it."
    $plan.Add(@{ Text = "$notice`n`n$scanSourceText"; Destination = $scanScript; Owner = 'Project' })
}
if ($IncludeCredentialScan) {
    $scanConfigurations = @{
        betterleaks = @{ Source = 'Templates/CredentialScan/betterleaks.toml'; Destination = '.betterleaks.toml' }
        gitleaks = @{ Source = 'Templates/CredentialScan/gitleaks.toml'; Destination = '.gitleaks.toml' }
        trufflehog = @{
            Source = 'Templates/CredentialScan/trufflehog-exclude.txt'
            Destination = '.trufflehog-exclude.txt'
        }
    }
    $scanConfiguration = $scanConfigurations[$IncludeCredentialScan]
    $plan.Add(@{
            Source = $scanConfiguration.Source
            Destination = $scanConfiguration.Destination
            Owner = 'Seed'
        })

    # The workflow names the version of the scanner and the hash of its archive for the runner,
    # so that the project decides when the scanner changes. The first values are the ones that
    # the scan script has.
    $versionPattern = "(?s)\n    $IncludeCredentialScan = @\{.*?Version = '(?<version>[^']+)'"
    $pinPattern = "$versionPattern.*?'linux_(?:x64|amd64)' = '(?<hash>[0-9a-f]{64})'"
    $pin = [regex]::Match($scanSourceText, $pinPattern)
    if (-not $pin.Success) {
        throw "The scan script has no version and no hash for $IncludeCredentialScan on a Linux runner."
    }
    $workflowSource = Join-Path -Path $standardsRoot -ChildPath 'Templates/Workflows/credential-scan.yml'
    $workflowText = [System.IO.File]::ReadAllText($workflowSource).Replace("`r`n", "`n")
    $workflowText = $workflowText.Replace('{{Scanner}}', $IncludeCredentialScan)
    $workflowText = $workflowText.Replace('{{Version}}', $pin.Groups['version'].Value)
    $workflowText = $workflowText.Replace('{{Sha256}}', $pin.Groups['hash'].Value)
    # The workflow is the project's from the first installation on, as the configuration is: a
    # later run never replaces the version and the hash that the project chose.
    $scanWorkflow = '.github/workflows/credential-scan.yml'
    $plan.Add(@{ Text = $workflowText; Destination = $scanWorkflow; Owner = 'Seed' })

    # The run thus does not change the scanner of a workflow that is there. A caller who names
    # another scanner is told so, because the project goes on running the one of the workflow.
    $scanWorkflowPath = Join-Path -Path $projectRoot -ChildPath $scanWorkflow
    if (Test-Path -LiteralPath $scanWorkflowPath -PathType Leaf) {
        $scannerPattern = '(?m)^\s*SCANNER:\s*[''"]?(?<name>[A-Za-z0-9_-]+)'
        $projectScanner = [regex]::Match([System.IO.File]::ReadAllText($scanWorkflowPath), $scannerPattern)
        $scannerName = $projectScanner.Groups['name'].Value
        $isSameScanner = [string]::Equals(
            $scannerName, $IncludeCredentialScan, [System.StringComparison]::OrdinalIgnoreCase)
        if ($projectScanner.Success -and -not $isSameScanner) {
            $asked = "-IncludeCredentialScan names $IncludeCredentialScan"
            $difference = "'$scanWorkflow' runs $scannerName, and $asked."
            $advice = 'To change the scanner, change SCANNER, SCANNER_VERSION, and SCANNER_SHA256 under env in it.'
            Write-Warning "$difference The workflow was left unchanged. $advice"
        }
    }
}

# The attribution file starts as the profile of the project's GitHub owner. GitHub owner names are
# letters, digits, and hyphens, which also keeps the name from reaching outside the profile folder.
$ownerPattern = '^[A-Za-z0-9][A-Za-z0-9-]{0,38}$'
$projectOwner = $Owner
if (-not $projectOwner -and (Get-Command -Name git -CommandType Application -ErrorAction SilentlyContinue)) {
    # --default makes git exit with 0 and write nothing to stderr when there is no origin remote.
    $originUrl = @(& git -C $projectRoot config --default '' --get remote.origin.url)
    if ($LASTEXITCODE -ne 0) {
        throw "git could not read the origin remote of '$projectRoot'. Exit code $LASTEXITCODE."
    }
    if ($originUrl.Count -gt 0 -and $originUrl[0] -match '[:/]([^/:]+)/[^/]+/?$') {
        $projectOwner = $Matches[1]
    }
}

$attributionSource = 'standards/attribution/template.md'
if ($projectOwner -match $ownerPattern) {
    $profileFolder = Join-Path -Path $standardsRoot -ChildPath 'standards/attribution/profiles'
    $ownerProfile = @(
        # A standards copy without profiles gives the template. A profile folder that the script
        # cannot list ends the script, so that a project does not get the template in place of its
        # owner's details without a word. -Filter would hide that failure on PowerShell 7.
        if (Test-Path -LiteralPath $profileFolder -PathType Container) {
            Get-ChildItem -LiteralPath $profileFolder -File -ErrorAction Stop |
                Where-Object { $_.Extension -eq '.md' -and $_.BaseName -eq $projectOwner }
        }
    )
    if ($ownerProfile.Count -gt 0) {
        $attributionSource = "standards/attribution/profiles/$($ownerProfile[0].Name)"
    }
}
Write-Verbose "Attribution file source: $attributionSource"
$plan.Add(@{ Source = $attributionSource; Destination = '.github/powershell-attribution.md'; Owner = 'Seed' })

# Each planned path, found without regard to case and mapped to itself. A relative path is a key
# that comes from a listing of the project, so the dictionary compares it by its characters and not
# by the rules of a language (STY-24): a file whose name only looks like a planned one is not
# planned. $testKnownFile decides for a path that differs from a planned one by case.
$plannedDestinations = [System.Collections.Generic.Dictionary[string, string]]::new(
    [System.StringComparer]::OrdinalIgnoreCase)
foreach ($entry in $plan) {
    $plannedDestinations[$entry.Destination] = $entry.Destination
}

foreach ($entry in $plan) {
    $destinationPath = Join-Path -Path $projectRoot -ChildPath $entry.Destination
    $hasText = $entry.ContainsKey('Text')
    if ($hasText) {
        $sourceText = $entry.Text
    } else {
        $sourcePath = Join-Path -Path $standardsRoot -ChildPath $entry.Source
        $sourceText = [System.IO.File]::ReadAllText($sourcePath).Replace("`r`n", "`n")
    }

    $status = 'Installed'
    if (Test-Path -LiteralPath $destinationPath) {
        $destinationText = [System.IO.File]::ReadAllText($destinationPath).Replace("`r`n", "`n")
        $installedByThisScript = if ($entry.ContainsKey('MarkedByFirstLine')) {
            & $testMarkedFirstLine -Text $destinationText
        } else {
            & $testInstalledText -Text $destinationText
        }

        $isSameText = [string]::Equals($destinationText, $sourceText, [System.StringComparison]::Ordinal)
        if ($entry.Owner -eq 'Seed' -or $isSameText) {
            $status = 'Unchanged'
        } elseif ($entry.Owner -eq 'Standards' -or $installedByThisScript -or $Force) {
            $status = 'Updated'
        } else {
            $status = 'Skipped'
        }
    }

    if ($status -eq 'Skipped') {
        $advice = switch ($entry.Destination) {
            'AGENTS.md' {
                if ($copilotHoldsCore) {
                    "Add a line to it that tells agents to read $coreFile before they work on PowerShell files."
                } else {
                    'Add a line to it that tells agents to read the files under .github/instructions first.'
                }
            }
            '.github/copilot-instructions.md' {
                'The topic rules under .github/instructions still load for matching files.'
            }
            default {
                'Compare it with the version in the standards repository.'
            }
        }
        # A file without the line can also be a copy that this script installed and the project
        # then made its own, so the warning says only what the script can see.
        $reason = "'$($entry.Destination)' already exists and does not have the line '$generatedMarker'."
        Write-Warning "$reason It was left unchanged. $advice Use -Force to replace it."
    }

    if ($status -in 'Installed', 'Updated') {
        if ($PSCmdlet.ShouldProcess($destinationPath, "Write file from $($manifest.Name) $($manifest.Version)")) {
            $destinationFolder = Split-Path -Path $destinationPath -Parent
            if (-not (Test-Path -LiteralPath $destinationFolder)) {
                $null = New-Item -Path $destinationFolder -ItemType Directory -Force
            }
            if ($hasText) {
                $utf8 = [System.Text.UTF8Encoding]::new($false)
                [System.IO.File]::WriteAllText($destinationPath, $sourceText, $utf8)
            } else {
                Copy-Item -LiteralPath $sourcePath -Destination $destinationPath -Force
            }
        }
    }

    [PSCustomObject]@{
        PSTypeName = 'PowerShellStandards.InstalledFile'
        Path = $entry.Destination
        Status = $status
    }
}

# Files in the locations the standards own that this installation no longer includes.
$ownedPatterns = [System.Collections.Generic.List[string]]::new()
$ownedPatterns.Add('.github/instructions/powershell-*.instructions.md')
$ownedPatterns.Add("$claudeRuleFolder/*.md")
foreach ($skillFolder in '.github/skills', '.claude/skills', '.agents/skills') {
    $ownedPatterns.Add("$skillFolder/powershell-*/SKILL.md")
}
foreach ($reference in $manifest.Reference) {
    if (Test-Path -LiteralPath (Join-Path -Path $standardsRoot -ChildPath $reference) -PathType Container) {
        $ownedPatterns.Add("$reference/*")
    }
}

$legacyInstructionNames = @(
    'analyze', 'architecturedesign', 'cicd', 'comments', 'community-standards', 'errorsandlogs'
    'module', 'pester', 'platyps', 'readme', 'securitycompliance', 'style-enforcement'
)
$legacyPromptNames = @(
    'code-analysis', 'create-module', 'create-test', 'create-workflow', 'new-function'
    'optimize-performance', 'performance-analysis', 'scaffold-project', 'security-review'
    'validate-standards'
)
$legacyPaths = @(
    foreach ($name in $legacyInstructionNames) {
        ".github/instructions/$name.instructions.md"
    }
    '.github/instructions/futureTODO.md'
    '.github/instructions/pull-requests.instructions.md'
    foreach ($name in $legacyPromptNames) {
        ".github/prompts/$name.prompt.md"
        ".claude/commands/powershell-standards/$name.md"
    }
    # Earlier versions mirrored the worked examples into this folder and replaced it on every sync.
    $mirroredExamples = Join-Path -Path $projectRoot -ChildPath 'powershell-standards'
    if (Test-Path -LiteralPath $mirroredExamples -PathType Container) {
        foreach ($file in Get-ChildItem -LiteralPath $mirroredExamples -File -Recurse) {
            $file.FullName.Substring($projectRoot.Length).TrimStart('\', '/').Replace('\', '/')
        }
    }
)

# Says whether an entry of a folder is the item that a name asks for, where the name is spelled as
# the standards spell it. The script block compares the two by their characters, and not by the
# rules of a language, which take a name with a soft hyphen in it for the name without (STY-24). An
# entry that differs from the name by case alone is that item only where the file system says so:
# the name as it is spelled exists in the folder, and no entry of the folder is spelled that way. An
# entry that is spelled that way is an item of its own, and the two are then two items. This asks
# the folder itself, since the platform does not say it: a Linux process can work on a file system
# that ignores case, and a macOS volume can tell names apart by it.
$testSpelling = {
    param(
        [string]$Folder,

        [string]$Name,

        [string]$Spelled
    )

    $ordinal = [System.StringComparison]::Ordinal
    if ([string]::Equals($Name, $Spelled, $ordinal)) {
        return $true
    }
    if (-not [string]::Equals($Name, $Spelled, [System.StringComparison]::OrdinalIgnoreCase)) {
        return $false
    }

    $ownEntries = @(Get-ChildItem -LiteralPath $Folder -Force -ErrorAction Stop |
            Where-Object { [string]::Equals($_.Name, $Spelled, $ordinal) })
    $ownEntries.Count -eq 0 -and (Test-Path -LiteralPath (Join-Path -Path $Folder -ChildPath $Spelled))
}

# Says whether a listed file is one of the files that the standards write. $Known maps each of
# their relative paths to itself without regard to case, which gives the path as the standards
# spell it. Each part of the listed path then has to be the item that this spelling asks for.
$testKnownFile = {
    param(
        [string]$Root,

        [string]$RelativePath,

        [System.Collections.Generic.Dictionary[string, string]]$Known
    )

    $spelledPath = $null
    if (-not $Known.TryGetValue($RelativePath, [ref]$spelledPath)) {
        return $false
    }

    $names = $RelativePath.Split('/')
    $spelledNames = $spelledPath.Split('/')
    $folder = $Root
    for ($index = 0; $index -lt $names.Count; $index++) {
        if (-not (& $testSpelling -Folder $folder -Name $names[$index] -Spelled $spelledNames[$index])) {
            return $false
        }
        $folder = Join-Path -Path $folder -ChildPath $names[$index]
    }

    $true
}

# Lists the files that a pattern such as 'folder/powershell-*/SKILL.md' names, one folder at a time.
# A folder that does not exist gives no files. A folder that the script cannot list ends the script,
# where Get-ChildItem with the pattern as its -Path, or with -Filter, gives no files and no error
# (STY-52). The listing omits hidden files, as a wildcard path omits them, so the script does not
# remove a file that someone hid. The listing finds a folder that the pattern names in full, hidden
# or not, which is how it reaches .github and .claude on Linux and macOS, where a leading dot hides
# an item. The asterisk is the only wildcard. The listing matches a name by its characters and not
# with -like, so it does not enter a folder whose name only looks like one of the pattern, and
# $testSpelling decides for a name that differs from the pattern by case.
$findPatternFile = {
    param(
        [string]$Root,

        [string]$Pattern
    )

    $options = ([System.Text.RegularExpressions.RegexOptions]::CultureInvariant -bor
        [System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor
        [System.Text.RegularExpressions.RegexOptions]::Singleline)
    $found = @($Root)
    $segments = $Pattern.Split('/')
    for ($index = 0; $index -lt $segments.Count; $index++) {
        $segment = $segments[$index]
        $isFolder = $index -lt $segments.Count - 1
        # The text between the asterisks, which a name contains as it is written here.
        $literals = $segment.Split('*')
        $expression = '\A' + (($literals | ForEach-Object { [regex]::Escape($_) }) -join '(.*)') + '\z'
        $nameExpression = [regex]::new($expression, $options)
        $listing = @{
            File = -not $isFolder
            Directory = $isFolder
            Force = $isFolder -and $literals.Count -eq 1
            ErrorAction = 'Stop'
        }
        $found = @(
            foreach ($folder in $found) {
                foreach ($entry in Get-ChildItem -LiteralPath $folder @listing) {
                    $match = $nameExpression.Match($entry.Name)
                    if (-not $match.Success) {
                        continue
                    }

                    # The name as the pattern spells it, with the text that each asterisk stands for.
                    $spelled = $literals[0]
                    for ($part = 1; $part -lt $literals.Count; $part++) {
                        $spelled += $match.Groups[$part].Value + $literals[$part]
                    }
                    if (& $testSpelling -Folder $folder -Name $entry.Name -Spelled $spelled) {
                        $entry.FullName
                    }
                }
            }
        )
    }

    $found
}

$obsoletePaths = [System.Collections.Generic.List[string]]::new()
foreach ($pattern in $ownedPatterns) {
    foreach ($filePath in & $findPatternFile -Root $projectRoot -Pattern $pattern) {
        $relativePath = $filePath.Substring($projectRoot.Length).TrimStart('\', '/').Replace('\', '/')
        $isPlanned = & $testKnownFile -Root $projectRoot -RelativePath $relativePath -Known $plannedDestinations
        if (-not $isPlanned) {
            $obsoletePaths.Add($relativePath)
        }
    }
}

# An always-loaded file that an earlier installation wrote and this one does not include. Leaving
# it in place would make an agent load the core twice, or load rules for an agent no longer used.
foreach ($relativePath in $coreFile, 'AGENTS.md') {
    $fullPath = Join-Path -Path $projectRoot -ChildPath $relativePath
    $isPlanned = $plannedDestinations.ContainsKey($relativePath)
    if ($isPlanned -or -not (Test-Path -LiteralPath $fullPath -PathType Leaf)) {
        continue
    }
    $existingText = [System.IO.File]::ReadAllText($fullPath).Replace("`r`n", "`n")
    if (& $testInstalledText -Text $existingText) {
        $obsoletePaths.Add($relativePath)
    }
}

$legacyFound = @(
    foreach ($legacyPath in $legacyPaths) {
        if (Test-Path -LiteralPath (Join-Path -Path $projectRoot -ChildPath $legacyPath)) {
            $legacyPath
        }
    }
)
if ($RemoveLegacyFiles) {
    foreach ($legacyPath in $legacyFound) {
        $obsoletePaths.Add($legacyPath)
    }
} elseif ($legacyFound.Count -gt 0) {
    $legacyList = $legacyFound -join ', '
    $legacyAdvice = 'They contradict the current rules. Run again with -RemoveLegacyFiles to remove them.'
    Write-Warning "Files from a version before 2.0 are still present: $legacyList. $legacyAdvice"
}

foreach ($obsoletePath in $obsoletePaths) {
    $fullPath = Join-Path -Path $projectRoot -ChildPath $obsoletePath
    if ($PSCmdlet.ShouldProcess($fullPath, 'Remove file that the standards no longer install')) {
        Remove-Item -LiteralPath $fullPath
    }

    [PSCustomObject]@{
        PSTypeName = 'PowerShellStandards.InstalledFile'
        Path = $obsoletePath
        Status = 'Removed'
    }
}
