#requires -Version 7.6

<#
.SYNOPSIS
Builds the agent instruction files from the sources in the standards folder.

.DESCRIPTION
Reads standards/manifest.psd1, standards/core.md, the rule files under standards/rules, and the
skills under standards/skills. From them it writes the files that each coding agent reads:

- .github/copilot-instructions.md has the core.
- AGENTS.md refers to that file. GitHub Copilot loads AGENTS.md as well as its own file, so the core
  is in one file only. Install-CopilotStandards.ps1 writes the core to AGENTS.md for a project that
  does not use GitHub Copilot.
- .github/instructions/<Id>.instructions.md has each topic for GitHub Copilot.
- .claude/rules/powershell-standards/<Id>.md is the Claude Code rule for each topic. It has the same
  globs and imports the Copilot file, so the script writes no rule text twice. The rule with the name
  copilot-instructions.md in that folder imports the core.
- .github/skills, .claude/skills, and .agents/skills each receive every skill. In each skill, the
  file that an include directive names replaces the directive.

The script removes a file that it no longer produces from those locations when the name of the file
starts with 'powershell-'.

With -Check, the script writes nothing and removes nothing. It compares what it would write with the
files on disk, and fails when a file is out of date or stale.

.PARAMETER RepositoryRoot
Root folder of the repository. The default is the parent of the folder that contains this script.

.PARAMETER Check
Compares and does not write. Fails when the generated files do not match their sources.

.EXAMPLE
./Tools/Build-AgentInstructions.ps1

Builds each generated file again.

.EXAMPLE
./Tools/Build-AgentInstructions.ps1 -Check

Fails when a generated file differs from what the sources produce. Use this in CI.

.INPUTS
None.

.OUTPUTS
PowerShellStandards.GeneratedFile. One object for each generated file, with Path and Status
properties. Status is Current, Written, Removed, OutOfDate, or Stale.
#>
[CmdletBinding()]
[OutputType('PowerShellStandards.GeneratedFile')]
param(
    [Parameter()]
    [string]$RepositoryRoot = (Split-Path -Path $PSScriptRoot -Parent),

    [Parameter()]
    [switch]$Check
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'


function ConvertTo-LfText {
    <#
    .SYNOPSIS
    Converts text to LF line endings with exactly one trailing newline.

    .DESCRIPTION
    The script compares generated files as text, so this function makes the line endings uniform
    first. This keeps the comparison independent of how Git checked the files out.

    .PARAMETER Text
    The text to convert.

    .EXAMPLE
    ConvertTo-LfText -Text "one`r`ntwo"

    Returns the two lines separated by LF and followed by one LF.

    .INPUTS
    None.

    .OUTPUTS
    System.String.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Text
    )

    $lfText = $Text.Replace("`r`n", "`n").Replace("`r", "`n")
    $lfText.TrimEnd("`n") + "`n"
}


function Expand-IncludeDirective {
    <#
    .SYNOPSIS
    Replaces each include directive in Markdown text with the named file in a code fence.

    .DESCRIPTION
    A directive is a line of the form '<!-- include: relative/path -->'. The path is relative to
    the repository root. Including a real file keeps a sample in the instructions identical to
    code that the test suite runs.

    .PARAMETER Text
    Markdown text with LF line endings.

    .PARAMETER RootPath
    Absolute path of the repository root.

    .EXAMPLE
    Expand-IncludeDirective -Text $markdown -RootPath $RepositoryRoot

    Returns the Markdown with every include directive replaced.

    .INPUTS
    None.

    .OUTPUTS
    System.String.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [string]$Text,

        [Parameter(Mandatory)]
        [string]$RootPath
    )

    $languageByExtension = @{
        '.ps1' = 'powershell'
        '.psm1' = 'powershell'
        '.psd1' = 'powershell'
        '.yml' = 'yaml'
        '.yaml' = 'yaml'
    }

    $expanded = $Text
    foreach ($directive in [regex]::Matches($Text, '(?m)^<!-- include: (?<path>\S+) -->[ \t]*$')) {
        $includePath = Join-Path -Path $RootPath -ChildPath $directive.Groups['path'].Value
        try {
            $content = [System.IO.File]::ReadAllText($includePath)
        } catch {
            $PSCmdlet.ThrowTerminatingError($_)
        }

        $extension = [System.IO.Path]::GetExtension($includePath).ToLowerInvariant()
        $language = if ($languageByExtension.ContainsKey($extension)) {
            $languageByExtension[$extension]
        } else {
            'text'
        }
        $fence = if ($content.Contains('```')) { '````' } else { '```' }
        $block = $fence + $language + "`n" + (ConvertTo-LfText -Text $content) + $fence
        $expanded = $expanded.Replace($directive.Value, $block)
    }

    $expanded
}


function Get-RuleEntry {
    <#
    .SYNOPSIS
    Gets the numbered rules from the text of a rule file.

    .DESCRIPTION
    A rule is a list item that starts with an ID in bold, such as '- **ERR-10** ...'. The lines that
    follow it with an indentation of two spaces or more, or of a tab, belong to the same rule.
    Examples are the items of a nested list and their second lines. An empty line belongs to the
    rule when such a line comes next.
    A line with less indentation directly after a line of a rule is a terminating error. Markdown
    shows such a line as a part of the rule.

    .PARAMETER Text
    Markdown text of a rule file, with LF line endings.

    .EXAMPLE
    Get-RuleEntry -Text $ruleFileText

    Returns one object for each rule in the file.

    .INPUTS
    None.

    .OUTPUTS
    PowerShellStandards.RuleEntry. An object with Id and Text properties.
    #>
    [CmdletBinding()]
    [OutputType('PowerShellStandards.RuleEntry')]
    param(
        [Parameter(Mandatory)]
        [string]$Text
    )

    $ruleId = $null
    $ruleLines = [System.Collections.Generic.List[string]]::new()
    $emptyLineCount = 0

    # The extra line at the end closes a rule that is the last line of the text.
    foreach ($line in @($Text -split "`n") + '#') {
        if ($null -ne $ruleId -and $line.Trim() -eq '') {
            # The next line decides whether this one is inside the rule or after it.
            $emptyLineCount++
            continue
        }

        $startsRule = $line -match '^- \*\*(?<id>[A-Z]{3}-\d{2})\*\* '
        if ($null -ne $ruleId -and $line -match '^(?: {2}| ?\t)') {
            for (; $emptyLineCount -gt 0; $emptyLineCount--) {
                $ruleLines.Add('')
            }
            $ruleLines.Add($line)
            continue
        }

        # Text that directly follows a rule is a part of it in Markdown, whatever its indentation. Only
        # an empty line, the next item, or a heading ends the rule here.
        $ordinal = [System.StringComparison]::Ordinal
        $isOutside = ($emptyLineCount -gt 0 -or $line.StartsWith('- ', $ordinal) -or
            $line -match '^#{1,6}(?:\s|$)')
        if ($null -ne $ruleId -and -not $isOutside) {
            $problem = "Rule $ruleId continues on a line without an indentation of two spaces: '$line'."
            $message = "$problem Indent the line, or put an empty line before it to end the rule."
            $exception = [System.IO.InvalidDataException]::new($message)
            $category = [System.Management.Automation.ErrorCategory]::InvalidData
            $errorRecord = [System.Management.Automation.ErrorRecord]::new(
                $exception, 'RuleLineNotIndented', $category, $ruleId)
            $PSCmdlet.ThrowTerminatingError($errorRecord)
        }
        $emptyLineCount = 0

        if ($null -ne $ruleId) {
            [PSCustomObject]@{
                PSTypeName = 'PowerShellStandards.RuleEntry'
                Id = $ruleId
                Text = $ruleLines -join "`n"
            }
            $ruleId = $null
            $ruleLines.Clear()
        }

        if ($startsRule) {
            $ruleId = $Matches['id']
            $ruleLines.Add($line)
        }
    }
}


$manifestPath = Join-Path -Path $RepositoryRoot -ChildPath 'standards/manifest.psd1'
$manifest = Import-PowerShellDataFile -LiteralPath $manifestPath
$notice = @(
    "> Generated from $($manifest.Name) $($manifest.Version). Do not edit this file."
    '> Its source is the `standards` folder of that repository. `Tools/Build-AgentInstructions.ps1` rebuilds it.'
) -join "`n"

$claudeRuleFolder = '.claude/rules/powershell-standards'

# The body of a Claude Code rule that imports a file under .github instead of repeating it. The
# import path is relative to the rule file, which sits three folders below the repository root.
$newClaudeImport = {
    param([string]$Source)

    $lines = @(
        "@../../../$Source"
        ''
        ('Source of this rule: `{0}`, which GitHub Copilot reads as well.' -f $Source)
        'This file is generated by `Tools/Build-AgentInstructions.ps1`. Change the source under'
        '`standards/` instead of editing it.'
        ''
    )
    $lines -join "`n"
}

# Relative path of each generated file, mapped to its content. The dictionary compares the keys by
# their characters and not by the rules of a language (STY-24).
$generated = [System.Collections.Specialized.OrderedDictionary]::new([System.StringComparer]::OrdinalIgnoreCase)
$ruleTextById = @{}

foreach ($rule in $manifest.Rules) {
    if ($rule.Id -notlike 'powershell-*') {
        throw "Rule ID '$($rule.Id)' must start with 'powershell-'."
    }
    if ($rule.Description.Contains('"')) {
        throw "The description of rule '$($rule.Id)' must not contain a double quote."
    }

    $sourcePath = Join-Path -Path $RepositoryRoot -ChildPath "standards/rules/$($rule.Id).md"
    $source = ConvertTo-LfText -Text ([System.IO.File]::ReadAllText($sourcePath))
    if (-not $source.StartsWith('# ')) {
        throw "'$sourcePath' must start with a level-one heading."
    }

    foreach ($entry in Get-RuleEntry -Text $source) {
        if ($entry.Id -notlike "$($rule.Prefix)-*") {
            throw "Rule $($entry.Id) is in '$($rule.Id)', whose rules must start with '$($rule.Prefix)-'."
        }
        if ($ruleTextById.ContainsKey($entry.Id)) {
            $advice = 'Remove the copy, or give one of the rules another ID.'
            throw "Rule $($entry.Id) is defined more than once. $advice"
        }
        $ruleTextById[$entry.Id] = $entry.Text
    }

    $firstLineEnd = $source.IndexOf("`n")
    $body = $source.Substring(0, $firstLineEnd + 1) + "`n" + $notice + "`n" + $source.Substring($firstLineEnd + 1)
    $body = Expand-IncludeDirective -Text $body -RootPath $RepositoryRoot

    $applyTo = $rule.Globs -join ','
    $copilotHeader = "---`napplyTo: `"$applyTo`"`ndescription: `"$($rule.Description)`"`n---`n`n"
    $copilotFile = ".github/instructions/$($rule.Id).instructions.md"
    $generated[$copilotFile] = $copilotHeader + $body

    # A rule whose only glob is '**' gets no paths, so that Claude Code loads it when the session
    # starts instead of when a file is read.
    $claudeHeader = ''
    if ($applyTo -ne '**') {
        $pathLines = ($rule.Globs | ForEach-Object { "  - `"$_`"" }) -join "`n"
        $claudeHeader = "---`npaths:`n$pathLines`n---`n`n"
    }
    $generated["$claudeRuleFolder/$($rule.Id).md"] = $claudeHeader + (& $newClaudeImport -Source $copilotFile)
}

$corePath = Join-Path -Path $RepositoryRoot -ChildPath $manifest.Core
$core = ConvertTo-LfText -Text ([System.IO.File]::ReadAllText($corePath))
if (-not $core.StartsWith('# ')) {
    throw "'$corePath' must start with a level-one heading."
}

foreach ($directive in [regex]::Matches($core, '(?m)^<!-- rules: (?<ids>[A-Z0-9, -]+) -->[ \t]*$')) {
    $ruleIds = @($directive.Groups['ids'].Value -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    $ruleLines = foreach ($ruleId in $ruleIds) {
        if (-not $ruleTextById.ContainsKey($ruleId)) {
            throw "'$corePath' lists rule $ruleId, which no rule file defines. Correct the ID, or define the rule."
        }
        $ruleTextById[$ruleId]
    }
    $core = $core.Replace($directive.Value, ($ruleLines -join "`n"))
}

$firstLineEnd = $core.IndexOf("`n")
$core = $core.Substring(0, $firstLineEnd + 1) + "`n" + $notice + "`n" + $core.Substring($firstLineEnd + 1)
$core = Expand-IncludeDirective -Text $core -RootPath $RepositoryRoot

$generated['.github/copilot-instructions.md'] = $core

$pointerPath = Join-Path -Path $RepositoryRoot -ChildPath $manifest.Pointer
$pointer = ConvertTo-LfText -Text ([System.IO.File]::ReadAllText($pointerPath))
if (-not $pointer.StartsWith('# ')) {
    throw "'$pointerPath' must start with a level-one heading."
}
$firstLineEnd = $pointer.IndexOf("`n")
$pointer = $pointer.Substring(0, $firstLineEnd + 1) + "`n" + $notice + "`n" + $pointer.Substring($firstLineEnd + 1)

$generated['AGENTS.md'] = $pointer
$coreRule = "$claudeRuleFolder/copilot-instructions.md"
$generated[$coreRule] = & $newClaudeImport -Source '.github/copilot-instructions.md'

$skillFolders = '.github/skills', '.claude/skills', '.agents/skills'
foreach ($skill in $manifest.Skills) {
    if ($skill -cnotmatch '^powershell-[a-z0-9-]{1,53}$') {
        throw "Skill name '$skill' must be 'powershell-' followed by lowercase letters, digits, or hyphens."
    }

    $skillPath = Join-Path -Path $RepositoryRoot -ChildPath "standards/skills/$skill/SKILL.md"
    $skillText = ConvertTo-LfText -Text ([System.IO.File]::ReadAllText($skillPath))
    $skillText = Expand-IncludeDirective -Text $skillText -RootPath $RepositoryRoot
    foreach ($skillFolder in $skillFolders) {
        $generated["$skillFolder/$skill/SKILL.md"] = $skillText
    }
}

# Files under the managed locations that the sources no longer produce.
$managedPatterns = @(
    '.github/instructions/powershell-*.instructions.md'
    "$claudeRuleFolder/*.md"
    # Rules that an earlier layout wrote beside the folder
    '.claude/rules/powershell-*.md'
) + ($skillFolders | ForEach-Object { "$_/powershell-*/SKILL.md" })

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

# Each generated path, found without regard to case and mapped to itself. $testKnownFile decides
# for a listed path that differs from a generated one by case.
$generatedPaths = [System.Collections.Generic.Dictionary[string, string]]::new(
    [System.StringComparer]::OrdinalIgnoreCase)
foreach ($relativePath in $generated.Keys) {
    $generatedPaths[$relativePath] = $relativePath
}

$staleFiles = foreach ($pattern in $managedPatterns) {
    foreach ($filePath in & $findPatternFile -Root $RepositoryRoot -Pattern $pattern) {
        $relativePath = [System.IO.Path]::GetRelativePath($RepositoryRoot, $filePath).Replace('\', '/')
        $isGenerated = & $testKnownFile -Root $RepositoryRoot -RelativePath $relativePath -Known $generatedPaths
        if (-not $isGenerated) {
            $relativePath
        }
    }
}

$problemCount = 0
$utf8 = [System.Text.UTF8Encoding]::new($false)

foreach ($relativePath in $generated.Keys) {
    $fullPath = Join-Path -Path $RepositoryRoot -ChildPath $relativePath
    $expected = $generated[$relativePath]
    $actual = if (Test-Path -LiteralPath $fullPath) {
        ConvertTo-LfText -Text ([System.IO.File]::ReadAllText($fullPath))
    } else {
        $null
    }

    $status = 'Current'
    if (-not [string]::Equals($actual, $expected, [System.StringComparison]::Ordinal)) {
        if ($Check) {
            $status = 'OutOfDate'
            $problemCount++
        } else {
            $status = 'Written'
            $null = New-Item -Path (Split-Path -Path $fullPath -Parent) -ItemType Directory -Force
            [System.IO.File]::WriteAllText($fullPath, $expected, $utf8)
        }
    }

    [PSCustomObject]@{
        PSTypeName = 'PowerShellStandards.GeneratedFile'
        Path = $relativePath
        Status = $status
    }
}

foreach ($relativePath in $staleFiles) {
    $status = 'Removed'
    if ($Check) {
        $status = 'Stale'
        $problemCount++
    } else {
        Remove-Item -LiteralPath (Join-Path -Path $RepositoryRoot -ChildPath $relativePath)
    }

    [PSCustomObject]@{
        PSTypeName = 'PowerShellStandards.GeneratedFile'
        Path = $relativePath
        Status = $status
    }
}

if ($problemCount -gt 0) {
    throw "$problemCount generated file(s) do not match their sources. Run Tools/Build-AgentInstructions.ps1."
}
