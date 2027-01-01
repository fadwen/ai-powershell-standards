#requires -Version 7.6
#requires -Modules PSScriptAnalyzer

<#
.SYNOPSIS
Checks PowerShell files against the rules of the PowerShell standards that a tool can check.

.DESCRIPTION
Runs PSScriptAnalyzer with the settings file of the standards. It then applies checks for rules that
PSScriptAnalyzer does not cover, and reads the parsed code for them. Each finding has the ID of the
rule that the code breaks, such as ERR-11. A reader can thus find the rule in the rule files.

A finding of a requirement has the severity Error. That includes a finding of PSScriptAnalyzer that
has the ID of such a rule, whatever severity PSScriptAnalyzer gives it. A finding of STY-03, which
says SHOULD NOT, and a finding of PSScriptAnalyzer that has no rule ID keep the severity of
PSScriptAnalyzer.

The script does not pass on these findings of PSScriptAnalyzer:

- PSMissingModuleManifestField, for a .psd1 file whose one statement is a hashtable without a key.
  PSScriptAnalyzer takes such a data file for a module manifest. Thus the script does not report an
  empty file that is meant as a manifest either.
- PSUseBOMForUnicodeEncodedFile, for a file that does not run on Windows PowerShell 5.1 (STY-36).
  A file runs on it when its own #requires line names the Desktop edition, or a version before 6
  and not the Core edition. A file whose own line names neither a version nor an edition takes the
  nearest declaration, in its folder or in a folder above:

  - A module manifest. It declares 5.1 when PowerShellVersion names a version before 6, or when
    CompatiblePSEditions has Desktop. A manifest that does not parse, or whose value for one of
    the two keys is not a constant, keeps the finding.
  - The #requires line of a script, read as the own line is.

  The search ends at the first folder that has a declaration, and at the root of a repository.
- PSAvoidUsingWMICmdlet, for a file that does not target PowerShell 7 (VER-06). A declaration
  excludes PowerShell 7 when it names the Desktop edition and not Core:
  #requires -PSEdition Desktop, or CompatiblePSEditions with Desktop alone. The exception is a
  declaration that also names a version from 6 on, which keeps the finding. A version before 6
  without an edition, in a #requires line or in a manifest, names the least version. It does not
  exclude PowerShell 7 and does not end the search. The search goes on in the folders above, to
  the first declaration that names or excludes PowerShell 7, or to the root of a repository.
- PSAvoidUsingComputerNameHardcoded, PSReviewUnusedParameter, and
  PSUseDeclaredVarsMoreThanAssignments, in a test file. Those rules report false findings there.

The additional checks cover these things:

- Functions without [CmdletBinding()] or without help (FUN-01, DOC-01).
- Version stamps in help (DOC-07).
- [OutputType([PSCustomObject])] (FUN-10).
- throw and Write-Error -ErrorAction Stop in advanced functions (ERR-11).
- A statement after the report in a catch (ERR-17).
- $Error[0] in catch (ERR-21).
- A test file that silences the errors of the command or script that it is named after (TST-19).
- $ErrorActionPreference set in a root module (ERR-02).
- Arrays that grow with += in a loop (STY-40).
- ArrayList (STY-41).
- Non-ASCII characters outside strings (STY-06).
- #requires for a version past its end of support (VER-05).
- Commands that exist only in Windows PowerShell, in a file that targets PowerShell 7 (VER-06).
  The script reports Send-MailMessage for each target.
- Retired platyPS commands (PLT-01).
- Literal secrets (SEC-01).
- A web request that sends a credential and follows redirects or links (SEC-09).
- A manifest that still has the placeholder GUID (MOD-03).

The check for TST-19 reads a call as it is written. It finds the command by its name, also after a
module prefix. It finds a script by a path that ends in its file name. The path can be on the call,
or assigned to the variable that the test calls. The check reads these forms of the preference:

- -ErrorAction, a prefix of it from -ErrorA on, and -EA.
- A hashtable that the test splats.

The value can be in quotes, a member of the enumeration, or a number. The check does not find these
things:

- A call through a wrapper function.
- A call in a test file that is not named after what it tests.
- A preference that comes from a variable or from -ForEach data.
- A key that a method adds to a splatted hashtable.
- $ErrorActionPreference set in the test.

In a test file with another name, the check lists a silent call only when an exception comment
is above it.

A comment of the form "# Exception to ERR-11: reason", directly above a line or at the end of it,
records a deliberate departure from a rule (DOC-22). The script then reports a finding of the
additional checks for that rule on that line with the severity Information. The message of the
finding has the reason, and the finding does not fail the script. Such a comment is itself a finding
in these cases:

- It gives no reason.
- It is not in that form.
- It names a rule that this script checks, and it excuses nothing.

A comment that names a security rule (SEC) excuses nothing. The finding keeps its severity, and the
comment is a finding as well. The comment does not excuse a finding of PSScriptAnalyzer. Suppress
such a finding with the attribute of PSScriptAnalyzer.

When Path is in a git checkout, a worktree, a clone, or a submodule inside Path is another
checkout. The script does not check its files, and a warning names its folder. To check it, give
that folder as Path.

A clean result does not prove that code follows every rule. Many rules need a reader.

.PARAMETER Path
File or folder to check. The script searches a folder recursively for .ps1, .psm1, and .psd1 files,
but not in another git checkout inside it.

.PARAMETER SettingsPath
PSScriptAnalyzer settings file. The default is PSScriptAnalyzerSettings.psd1 in the repository
that contains this script.

.PARAMETER ExcludeTests
Omits files with the name *.Tests.ps1 and files under a folder with the name Tests.

.PARAMETER PassThru
Returns the findings and does not fail. Without this switch, the script writes the findings, and
then fails when a finding has the severity Error or Warning.

.EXAMPLE
./Tools/Test-StandardsCompliance.ps1 -Path ./src

Checks each PowerShell file under src, and fails when a finding has the severity Error or Warning.

.EXAMPLE
./Tools/Test-StandardsCompliance.ps1 -Path ./src -PassThru | Group-Object -Property RuleId

Counts the findings for each rule without failing.

.INPUTS
None.

.OUTPUTS
PowerShellStandards.Finding. One object for each finding, with RuleId, Severity, File, Line,
Message, and Source properties. Source is PSScriptAnalyzer or Standards.
#>
using namespace System.Management.Automation.Language

[CmdletBinding()]
[OutputType('PowerShellStandards.Finding')]
param(
    [Parameter()]
    [string]$Path = '.',

    [Parameter()]
    [string]$SettingsPath,

    [Parameter()]
    [switch]$ExcludeTests,

    [Parameter()]
    [switch]$PassThru
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

if (-not $SettingsPath) {
    $repositoryRoot = Split-Path -Path $PSScriptRoot -Parent
    $SettingsPath = Join-Path -Path $repositoryRoot -ChildPath 'PSScriptAnalyzerSettings.psd1'
}
if (-not (Test-Path -LiteralPath $SettingsPath -PathType Leaf)) {
    throw "The PSScriptAnalyzer settings file '$SettingsPath' does not exist."
}

# Rules in the standards, and the PSScriptAnalyzer rules that enforce each of them.
$analyzerRulesByRuleId = @{
    'STY-01' = @('PSUseConsistentIndentation')
    'STY-02' = @('PSPlaceOpenBrace', 'PSPlaceCloseBrace')
    'STY-03' = @('PSAvoidLongLines')
    'STY-04' = @('PSUseConsistentWhitespace')
    'STY-05' = @('PSAvoidTrailingWhitespace')
    'STY-10' = @('PSUseApprovedVerbs', 'PSUseSingularNouns')
    'STY-13' = @('PSAvoidAssignmentToAutomaticVariable')
    'STY-14' = @('PSAvoidUsingCmdletAliases', 'PSAvoidUsingPositionalParameters')
    'STY-15' = @('PSUseCorrectCasing')
    'STY-20' = @('PSPossibleIncorrectComparisonWithNull')
    'STY-36' = @('PSUseBOMForUnicodeEncodedFile')
    'FUN-03' = @('PSAvoidGlobalVars')
    'FUN-30' = @('PSUseShouldProcessForStateChangingFunctions', 'PSShouldProcess')
    'ERR-20' = @('PSAvoidUsingEmptyCatchBlock')
    'ERR-31' = @('PSAvoidUsingWriteHost')
    'SEC-03' = @('PSAvoidUsingPlainTextForPassword', 'PSAvoidUsingUsernameAndPasswordParams')
    'SEC-04' = @('PSAvoidUsingConvertToSecureStringWithPlainText')
    'SEC-10' = @('PSAvoidUsingInvokeExpression')
    'VER-06' = @('PSAvoidUsingWMICmdlet')
}
# The rules of this map that say SHOULD or SHOULD NOT. Each other one is a requirement, and a
# finding of it has the severity Error.
$defaultRuleIds = @('STY-03')
$ruleIdByAnalyzerRule = @{}
foreach ($mappedRuleId in $analyzerRulesByRuleId.Keys) {
    foreach ($analyzerRule in $analyzerRulesByRuleId[$mappedRuleId]) {
        $ruleIdByAnalyzerRule[$analyzerRule] = $mappedRuleId
    }
}

# Pester assigns variables in one block and reads them in another, and test data often names
# computers, so these rules report false findings in test files.
$rulesExcludedInTests = @(
    'PSAvoidUsingComputerNameHardcoded'
    'PSReviewUnusedParameter'
    'PSUseDeclaredVarsMoreThanAssignments'
)

$windowsOnlyCommands = @(
    'Get-EventLog', 'Write-EventLog', 'New-EventLog', 'Clear-EventLog', 'Limit-EventLog'
    'Remove-EventLog', 'Show-EventLog', 'New-WebServiceProxy', 'Add-PSSnapin', 'Send-MailMessage'
)
$retiredPlatyPSCommands = @(
    'New-MarkdownHelp', 'Update-MarkdownHelp', 'Update-MarkdownHelpModule', 'New-ExternalHelp'
    'New-ExternalHelpCab', 'Get-HelpPreview'
)
$secretNamePattern = '(?i)(password|passwd|pwd|secret|apikey|api_key|token|connectionstring)$'
# A quoted string of three or more characters with no variable in it.
$literalStringPattern = '^(''[^'']{3,}''|"[^"$]{3,}")$'
$stringTokenKinds = @('StringLiteral', 'StringExpandable', 'HereStringLiteral', 'HereStringExpandable')
# The rules that the checks of this script report, as opposed to those of PSScriptAnalyzer. An
# exception comment for one of them is itself a finding when it excuses nothing. The script cannot
# check a comment for any other rule, and leaves it to a reader.
$rulesThisScriptChecks = @(
    'DOC-01', 'DOC-07', 'ERR-02', 'ERR-11', 'ERR-17', 'ERR-21', 'FUN-01', 'FUN-10', 'MOD-03', 'PLT-01'
    'SEC-01', 'SEC-09', 'STY-06', 'STY-07', 'STY-23', 'STY-40', 'STY-41', 'TST-19', 'VER-05', 'VER-06'
)
$exceptionPattern = '(?i)^#\s*exception\s+to\s+(?<id>[a-z]{3}-\d{2})\s*:(?<reason>.*)$'
# A comment that begins as an exception does, whether or not it goes on in that form.
$exceptionStartPattern = '(?i)^#\s*exception\s+to\s+[a-z]{3}-?\d{2}(?![\w-])'
$terminatingAdvice = 'Use $PSCmdlet.ThrowTerminatingError().'
$listAdvice = 'ArrayList is used. Use [System.Collections.Generic.List[T]].'

$resolvedPath = Convert-Path -LiteralPath $Path
$separator = [System.IO.Path]::DirectorySeparatorChar
$nestedCheckouts = @()
$files = @(
    if (Test-Path -LiteralPath $resolvedPath -PathType Leaf) {
        Get-Item -LiteralPath $resolvedPath
    } else {
        $nestedCheckoutScript = Join-Path -Path $PSScriptRoot -ChildPath 'Get-NestedCheckout.ps1'
        $nestedCheckouts = @(& $nestedCheckoutScript -Path $resolvedPath)
        $nestedPrefixes = @($nestedCheckouts | ForEach-Object { $_ + $separator })
        Get-ChildItem -LiteralPath $resolvedPath -Include '*.ps1', '*.psm1', '*.psd1' -File -Recurse |
            Where-Object { $_.FullName -notlike "*${separator}.git${separator}*" } |
            Where-Object {
                $candidatePath = $_.FullName
                -not $nestedPrefixes.Where({ $candidatePath.StartsWith($_, [System.StringComparison]::Ordinal) })
            }
    }
)

$isTestFile = {
    param([System.IO.FileInfo]$File)
    $File.Name -like '*.Tests.ps1' -or $File.FullName -like "*${separator}Tests${separator}*"
}

if ($ExcludeTests) {
    $files = @($files | Where-Object { -not (& $isTestFile -File $_) })
}

$leftOutText = ''
if ($nestedCheckouts.Count -gt 0) {
    $leftOutText = "The files of another git checkout are not checked: '$($nestedCheckouts -join "', '")'."
    Write-Warning $leftOutText
}

if ($files.Count -eq 0) {
    throw "No PowerShell files were found under '$resolvedPath'. Nothing was checked. $leftOutText".TrimEnd()
}

# PSScriptAnalyzer takes a data file whose hashtable has no key for a module manifest, and reports
# that ModuleVersion is missing. Such a file names no module, so the script does not report that
# finding.
$isEmptyDataFile = {
    param([string]$LiteralPath)

    $dataAst = [Parser]::ParseFile($LiteralPath, [ref]$null, [ref]$null)
    $tables = @($dataAst.FindAll({ param($node) $node -is [HashtableAst] }, $false))
    $tables.Count -eq 1 -and $tables[0].KeyValuePairs.Count -eq 0 -and $dataAst.EndBlock.Statements.Count -eq 1
}

# Two checks depend on the PowerShell that a file targets. STY-36 asks for a byte order mark only
# in a file that also runs on Windows PowerShell 5.1. VER-06 is about code that targets PowerShell
# 7. A file declares its target with its own #requires line. A file without one takes the nearest
# declaration, in its folder or in a folder above: a module manifest, or the #requires line of a
# script (VER-01, VER-02). A file for which nothing declares a target is for PowerShell 7.6
# (VER-01). Each answer below has two parts: WindowsPowerShell, which is $true when the code also
# runs on 5.1, and PowerShell7, which is $false only when the declaration names the Desktop
# edition and not Core.
#
# A version before 6 without an edition is the least version. Such a declaration, in a #requires
# line or in a manifest, does not say whether the code targets PowerShell 7. PowerShell7 is then
# $null, and the search for that part goes on in the folders above. A version from 6 on with the
# Desktop edition alone is a declaration that no PowerShell satisfies. The target is then not
# known, and the answer is both targets, which keeps each finding.

# Answers for #requires lines that declare a version or an edition, and nothing for lines that
# declare neither.
$getRequiresTarget = {
    param([ScriptRequirements]$Requirements)

    if ($null -eq $Requirements) {
        return
    }

    $version = $Requirements.RequiredPSVersion
    $editions = @($Requirements.RequiredPSEditions | Where-Object { $_ })
    if ($null -eq $version -and $editions.Count -eq 0) {
        return
    }

    $hasDesktop = $editions -contains 'Desktop'
    $hasCore = $editions -contains 'Core'
    $hasOldVersion = $null -ne $version -and $version.Major -lt 6
    $hasNewVersion = $null -ne $version -and $version.Major -ge 6
    $targetsPowerShell7 = $null
    if ($editions.Count -gt 0) {
        $targetsPowerShell7 = $hasCore -or $hasNewVersion
    } elseif (-not $hasOldVersion) {
        $targetsPowerShell7 = $true
    }
    [PSCustomObject]@{
        WindowsPowerShell = $hasDesktop -or (-not $hasCore -and $hasOldVersion)
        PowerShell7 = $targetsPowerShell7
    }
}

# Answers for a module manifest, and nothing for a data file that is not one. A manifest is a file
# whose one statement is a hashtable with a ModuleVersion key. The script block reads only the two
# keys that declare the target. It thus still reads a file that Import-PowerShellDataFile refuses
# for another key, or for a command such as ConvertFrom-StringData. When the file does not parse, or
# one of the two values is not a constant, the target is not known. The answer is then both targets,
# which keeps each finding.
$getManifestTarget = {
    param([string]$LiteralPath)

    $unknown = [PSCustomObject]@{ WindowsPowerShell = $true; PowerShell7 = $true }
    $parseErrors = $null
    $dataAst = [Parser]::ParseFile($LiteralPath, [ref]$null, [ref]$parseErrors)
    if ($parseErrors.Count -gt 0) {
        return $unknown
    }

    $table = $null
    $statements = @($dataAst.EndBlock?.Statements)
    if ($statements.Count -eq 1 -and $statements[0] -is [PipelineAst]) {
        $table = $statements[0].GetPureExpression() -as [HashtableAst]
    }
    if ($null -eq $table) {
        return
    }

    $valueByKey = [System.Collections.Generic.Dictionary[string, Ast]]::new(
        [System.StringComparer]::OrdinalIgnoreCase)
    foreach ($pair in $table.KeyValuePairs) {
        if ($pair.Item1 -is [StringConstantExpressionAst]) {
            $valueByKey[$pair.Item1.Value] = $pair.Item2
        }
    }
    if (-not $valueByKey.ContainsKey('ModuleVersion')) {
        return
    }

    $hasOldVersion = $false
    $hasNewVersion = $false
    $editions = @()
    foreach ($key in 'PowerShellVersion', 'CompatiblePSEditions') {
        if (-not $valueByKey.ContainsKey($key)) {
            continue
        }

        try {
            $value = $valueByKey[$key].GetPureExpression().SafeGetValue()
        } catch {
            # The value is not a constant, so the manifest can declare either target.
            return $unknown
        }

        $declaredVersion = $null
        if ($key -eq 'CompatiblePSEditions') {
            $editions = @($value)
        } elseif ([version]::TryParse([string]$value, [ref]$declaredVersion)) {
            $hasOldVersion = $declaredVersion.Major -lt 6
            $hasNewVersion = -not $hasOldVersion
        }
    }

    $hasDesktop = $editions -contains 'Desktop'
    $targetsPowerShell7 = $null
    if ($editions.Count -gt 0) {
        $targetsPowerShell7 = -not $hasDesktop -or $editions -contains 'Core' -or $hasNewVersion
    } elseif (-not $hasOldVersion) {
        $targetsPowerShell7 = $true
    }
    [PSCustomObject]@{
        WindowsPowerShell = $hasOldVersion -or $hasDesktop
        PowerShell7 = $targetsPowerShell7
    }
}

$getFileTarget = {
    param([string]$LiteralPath)

    # The own line decides each part that it names.
    $runsOnWindowsPowerShell = $null
    $targetsPowerShell7 = $null
    $fileAst = [Parser]::ParseFile($LiteralPath, [ref]$null, [ref]$null)
    $ownTarget = & $getRequiresTarget -Requirements $fileAst.ScriptRequirements
    if ($null -ne $ownTarget) {
        $runsOnWindowsPowerShell = $ownTarget.WindowsPowerShell
        $targetsPowerShell7 = $ownTarget.PowerShell7
    }

    # The file itself is among the scripts of its folder. Its own line adds nothing there: each
    # part that it names is already decided.
    $folder = [System.IO.Path]::GetDirectoryName([System.IO.Path]::GetFullPath($LiteralPath))
    while ($folder -and ($null -eq $runsOnWindowsPowerShell -or $null -eq $targetsPowerShell7)) {
        $targets = @(
            foreach ($candidate in [System.IO.Directory]::GetFiles($folder, '*.psd1')) {
                & $getManifestTarget -LiteralPath $candidate
            }
            foreach ($candidate in [System.IO.Directory]::GetFiles($folder, '*.ps1')) {
                $scriptAst = [Parser]::ParseFile($candidate, [ref]$null, [ref]$null)
                & $getRequiresTarget -Requirements $scriptAst.ScriptRequirements
            }
        )

        # The nearest folder with a declaration decides whether the file runs on 5.1. When its
        # declarations differ, the file has each target that one of them names.
        if ($targets.Count -gt 0 -and $null -eq $runsOnWindowsPowerShell) {
            $runsOnWindowsPowerShell = @($targets | Where-Object { $_.WindowsPowerShell }).Count -gt 0
        }

        # The nearest folder with a declaration that names or excludes PowerShell 7 decides that
        # part. A declaration that names it wins over one that excludes it.
        if (@($targets | Where-Object { $true -eq $_.PowerShell7 }).Count -gt 0) {
            $targetsPowerShell7 = $true
        } elseif (@($targets | Where-Object { $false -eq $_.PowerShell7 }).Count -gt 0) {
            $targetsPowerShell7 = $false
        }

        # The root of a repository is the last folder to look in.
        if (Test-Path -LiteralPath (Join-Path -Path $folder -ChildPath '.git')) {
            break
        }
        $folder = [System.IO.Path]::GetDirectoryName($folder)
    }

    # A file for which nothing declares a target is for PowerShell 7.6 (VER-01).
    [PSCustomObject]@{
        WindowsPowerShell = $true -eq $runsOnWindowsPowerShell
        PowerShell7 = $false -ne $targetsPowerShell7
    }
}

$blockingFindingCount = 0

foreach ($file in $files) {
    $filePath = $file.FullName

    # The target of the file. The script reads it once, and only when a finding depends on it.
    $fileTarget = $null

    # Each entry is the rule ID, the severity, the line, the message, and the source of a finding.
    $issues = [System.Collections.Generic.List[object[]]]::new()

    $analyzerParameters = @{
        Path = $filePath
        Settings = $SettingsPath
    }
    if (& $isTestFile -File $file) {
        $analyzerParameters['ExcludeRule'] = $rulesExcludedInTests
    }
    foreach ($record in Invoke-ScriptAnalyzer @analyzerParameters) {
        $ruleName = [string]$record.RuleName
        if ($ruleName -eq 'PSMissingModuleManifestField' -and (& $isEmptyDataFile -LiteralPath $filePath)) {
            continue
        }
        if ($ruleName -in 'PSUseBOMForUnicodeEncodedFile', 'PSAvoidUsingWMICmdlet') {
            if ($null -eq $fileTarget) {
                $fileTarget = & $getFileTarget -LiteralPath $filePath
            }
            $applies = $fileTarget.PowerShell7
            if ($ruleName -eq 'PSUseBOMForUnicodeEncodedFile') {
                $applies = $fileTarget.WindowsPowerShell
            }
            if (-not $applies) {
                continue
            }
        }
        $ruleId = $ruleName
        if ($ruleIdByAnalyzerRule.ContainsKey($ruleName)) {
            $ruleId = $ruleIdByAnalyzerRule[$ruleName]
        }
        $severity = [string]$record.Severity
        $isRequirement = $ruleIdByAnalyzerRule.ContainsKey($ruleName) -and $ruleId -notin $defaultRuleIds
        if ($severity -eq 'ParseError' -or $isRequirement) {
            $severity = 'Error'
        }
        $line = 0
        if ($null -ne $record.Line) {
            $line = [int]$record.Line
        }
        $issues.Add(@($ruleId, $severity, $line, "${ruleName}: $($record.Message)", 'PSScriptAnalyzer'))
    }

    $tokens = $null
    $parseErrors = $null
    $ast = [Parser]::ParseFile($filePath, [ref]$tokens, [ref]$parseErrors)

    # Functions, omitting class methods, which cannot be advanced functions.
    $functions = $ast.FindAll(
        { param($node) $node -is [FunctionDefinitionAst] -and $node.Parent -isnot [FunctionMemberAst] },
        $true)

    $advancedFunctionBodies = [System.Collections.Generic.List[object]]::new()
    foreach ($function in $functions) {
        $name = $function.Name
        $line = $function.Extent.StartLineNumber
        $paramBlock = $function.Body.ParamBlock

        $isAdvanced = $false
        if ($null -ne $paramBlock) {
            foreach ($attribute in $paramBlock.Attributes) {
                if ($attribute.TypeName.Name -eq 'CmdletBinding') {
                    $isAdvanced = $true
                }
                if ($attribute.TypeName.Name -ne 'OutputType') {
                    continue
                }
                $typeNames = foreach ($argument in $attribute.PositionalArguments) {
                    if ($argument -is [TypeExpressionAst]) {
                        $argument.TypeName.Name
                    }
                }
                if (@($typeNames) -contains 'PSCustomObject') {
                    $message = "'$name' declares [OutputType([PSCustomObject])]. Name the type instead."
                    $issues.Add(@('FUN-10', 'Error', $attribute.Extent.StartLineNumber, $message, 'Standards'))
                }
            }
        }

        if ($isAdvanced) {
            $advancedFunctionBodies.Add($function.Body)
        } else {
            $message = "Function '$name' has no [CmdletBinding()] attribute."
            $issues.Add(@('FUN-01', 'Error', $line, $message, 'Standards'))
        }

        $help = $function.GetHelpContent()
        if ($null -eq $help) {
            $message = "Function '$name' has no comment-based help that Get-Help can find."
            $issues.Add(@('DOC-01', 'Error', $line, $message, 'Standards'))
        } elseif ($help.Notes -match '(?im)^\s*(version|last\s+updated|date)\s*:') {
            $message = "The help of '$name' contains a version or date stamp."
            $issues.Add(@('DOC-07', 'Error', $line, $message, 'Standards'))
        }
    }

    # A statement belongs to an advanced function when the nearest script block around it is the
    # function's body. A nested script block, such as a ValidateScript argument, is not the function.
    $isInAdvancedFunction = {
        param($Node)
        $current = $Node.Parent
        while ($null -ne $current -and $current -isnot [ScriptBlockAst]) {
            $current = $current.Parent
        }
        $null -ne $current -and $advancedFunctionBodies.Contains($current)
    }

    # The name of an action preference as it is written in code: in quotes, as a member of the
    # enumeration, or as its number.
    $getActionName = {
        param([string]$Text)
        $name = $Text.Trim().Trim([char]40, [char]41).Trim().Trim([char]39, [char]34)
        $member = [regex]::Match($name, '::(?<name>[A-Za-z]+)$')
        if ($member.Success) {
            $name = $member.Groups['name'].Value
        } elseif ($name -match '^[0-6]$') {
            $name = ([System.Management.Automation.ActionPreference][int]$name).ToString()
        }
        $name
    }

    # The value that a command is given for its own -ErrorAction or -EA, or $null without one.
    # PowerShell binds every prefix of the parameter name from -ErrorA on.
    $ownErrorActionPattern = '^(ErrorA(c(t(i(on?)?)?)?)?|EA)$'
    $getOwnErrorAction = {
        param($Command)
        $elements = $Command.CommandElements
        for ($index = 0; $index -lt $elements.Count; $index++) {
            $element = $elements[$index]
            $isErrorAction = ($element -is [CommandParameterAst] -and
                $element.ParameterName -match $ownErrorActionPattern)
            if (-not $isErrorAction) {
                continue
            }
            $valueAst = $element.Argument
            if ($null -eq $valueAst -and $index + 1 -lt $elements.Count) {
                $valueAst = $elements[$index + 1]
            }
            if ($null -ne $valueAst) {
                return & $getActionName -Text $valueAst.Extent.Text
            }
        }
        return $null
    }

    foreach ($throwStatement in $ast.FindAll({ param($node) $node -is [ThrowStatementAst] }, $true)) {
        if (& $isInAdvancedFunction -Node $throwStatement) {
            $message = "throw is used in an advanced function. $terminatingAdvice"
            $issues.Add(@('ERR-11', 'Error', $throwStatement.Extent.StartLineNumber, $message, 'Standards'))
        }
    }

    foreach ($command in $ast.FindAll({ param($node) $node -is [CommandAst] }, $true)) {
        $commandName = $command.GetCommandName()
        if ($null -eq $commandName) {
            continue
        }
        $line = $command.Extent.StartLineNumber

        if ($windowsOnlyCommands -contains $commandName) {
            if ($null -eq $fileTarget) {
                $fileTarget = & $getFileTarget -LiteralPath $filePath
            }
            # VER-06 rules Send-MailMessage out of all new code, so it is a finding for each target.
            if ($fileTarget.PowerShell7 -or $commandName -eq 'Send-MailMessage') {
                $message = "$commandName is not part of PowerShell 7, or is obsolete there."
                $issues.Add(@('VER-06', 'Error', $line, $message, 'Standards'))
            }
        }
        if ($retiredPlatyPSCommands -contains $commandName) {
            $message = "$commandName belongs to the retired platyPS module. Use Microsoft.PowerShell.PlatyPS."
            $issues.Add(@('PLT-01', 'Error', $line, $message, 'Standards'))
        }
        if ($commandName -eq 'New-Object' -and $command.Extent.Text -match '(?i)Collections\.ArrayList') {
            $issues.Add(@('STY-41', 'Error', $line, $listAdvice, 'Standards'))
        }
        $formatArguments = @($command.CommandElements |
                Where-Object { $_ -is [CommandParameterAst] -and $_.ParameterName -eq 'f' })
        if ($formatArguments.Count -gt 0) {
            $advice = 'Put the format operator inside the parentheses.'
            $message = "'-f' is passed to $commandName as an argument. $advice"
            $issues.Add(@('STY-23', 'Error', $line, $message, 'Standards'))
        }
        if ($commandName -in 'Invoke-RestMethod', 'Invoke-WebRequest', 'irm', 'iwr') {
            # The check sees only a credential that the call passes by name. It does not see a
            # splatted call.
            $elements = $command.CommandElements
            $parameterNames = @($elements |
                    Where-Object { $_ -is [CommandParameterAst] } |
                    ForEach-Object { $_.ParameterName })
            $credentialNames = @($parameterNames |
                    Where-Object { $_ -in 'Authentication', 'Token', 'Credential', 'UseDefaultCredentials' })

            # The check reads the limit from the parameter and its value. A search of the call's
            # text would also find the words inside a string, such as an address.
            $hasLimit = $false
            $limitAst = $null
            for ($index = 0; $index -lt $elements.Count; $index++) {
                $element = $elements[$index]
                if ($element -isnot [CommandParameterAst] -or $element.ParameterName -ne 'MaximumRedirection') {
                    continue
                }
                $hasLimit = $true
                $limitAst = $element.Argument
                if ($null -eq $limitAst -and $index + 1 -lt $elements.Count) {
                    $limitAst = $elements[$index + 1]
                }
            }
            $limitIsNumber = $limitAst -is [ConstantExpressionAst] -and $limitAst.Value -is [int]
            $followsRedirects = -not $hasLimit -or ($limitIsNumber -and $limitAst.Value -gt 0)
            if ($credentialNames.Count -gt 0 -and $followsRedirects) {
                $message = "$commandName sends a credential and follows a redirect. Pass -MaximumRedirection 0."
                $issues.Add(@('SEC-09', 'Error', $line, $message, 'Standards'))
            } elseif ($credentialNames.Count -gt 0 -and -not $limitIsNumber) {
                # A limit in a variable can be 0, so this finding does not fail the check.
                $advice = 'Confirm that the limit is 0.'
                $message = "$commandName sends a credential, and its redirect limit is not a number. $advice"
                $issues.Add(@('SEC-09', 'Information', $line, $message, 'Standards'))
            }
            if ($credentialNames.Count -gt 0 -and $parameterNames -contains 'FollowRelLink') {
                $advice = 'Follow the links in the function.'
                $message = "$commandName -FollowRelLink asks for later pages without the credential. $advice"
                $issues.Add(@('SEC-09', 'Error', $line, $message, 'Standards'))
            }
            if ($parameterNames -contains 'PreserveAuthorizationOnRedirect') {
                $advice = 'It sends the credential to any host that a reply names.'
                $message = "$commandName is called with -PreserveAuthorizationOnRedirect. $advice"
                $issues.Add(@('SEC-09', 'Error', $line, $message, 'Standards'))
            }
        }
        if ($commandName -ne 'Write-Error' -or -not (& $isInAdvancedFunction -Node $command)) {
            continue
        }

        if ((& $getOwnErrorAction -Command $command) -eq 'Stop') {
            $message = "Write-Error -ErrorAction Stop is used in an advanced function. $terminatingAdvice"
            $issues.Add(@('ERR-11', 'Error', $line, $message, 'Standards'))
        }
    }

    $typeNodes = $ast.FindAll(
        { param($node) $node -is [TypeExpressionAst] -or $node -is [TypeConstraintAst] },
        $true)
    foreach ($typeNode in $typeNodes) {
        if ($typeNode.TypeName.FullName -match '(?i)(^|\.)ArrayList$') {
            $issues.Add(@('STY-41', 'Error', $typeNode.Extent.StartLineNumber, $listAdvice, 'Standards'))
        }
    }

    $reportedLines = [System.Collections.Generic.HashSet[int]]::new()
    foreach ($catchClause in $ast.FindAll({ param($node) $node -is [CatchClauseAst] }, $true)) {
        $errorIndexes = $catchClause.FindAll(
            {
                param($node)
                $node -is [IndexExpressionAst] -and
                $node.Target -is [VariableExpressionAst] -and
                $node.Target.VariablePath.UserPath -eq 'Error'
            },
            $true)
        foreach ($errorIndex in $errorIndexes) {
            $message = '$Error is indexed inside a catch block. Read the error from $_.'
            $issues.Add(@('ERR-21', 'Error', $errorIndex.Extent.StartLineNumber, $message, 'Standards'))
        }

        # A report ends the function when the caller asked to stop, so a statement that follows it
        # in the catch does not run for that caller. The walk goes from the report outward, block by
        # block, up to the catch itself, and looks at the statement that control reaches next. The
        # walk also follows a report in a script block that runs where it stands: the block of
        # ForEach-Object without -Parallel, the block of Where-Object, and a block that is called
        # with & or with a dot. The walk omits one in any other script block, because that block can
        # run somewhere else: assigned to a variable, or given to Start-Job, Invoke-Command, or an
        # event. Write-Error with its own -ErrorAction that does not stop is no such report: the
        # caller's preference does not reach it. The turn of that catch finds a report in a catch
        # inside this one again, and the check reports each line once.
        $reports = $catchClause.Body.FindAll(
            {
                param($node)
                ($node -is [CommandAst] -and $node.GetCommandName() -eq 'Write-Error' -and
                (& $getOwnErrorAction -Command $node) -notin 'Continue', 'SilentlyContinue', 'Ignore') -or
                ($node -is [InvokeMemberExpressionAst] -and
                $node.Member.Extent.Text -eq 'WriteError' -and
                $node.Expression.Extent.Text -eq '$PSCmdlet')
            },
            $true)
        foreach ($report in $reports) {
            $line = $report.Extent.StartLineNumber
            $hasStatementAfter = $false
            $current = $report
            while ($null -ne $current -and $current -ne $catchClause) {
                $block = $current.Parent
                if ($current -is [ScriptBlockAst]) {
                    $runsHere = $false
                    $owner = if ($block -is [ScriptBlockExpressionAst]) { $block.Parent } else { $null }
                    if ($owner -is [CommandAst]) {
                        $ownerName = $owner.GetCommandName()
                        $isParallel = @($owner.CommandElements | Where-Object {
                                $_ -is [CommandParameterAst] -and $_.ParameterName -match '^Pa'
                            }).Count -gt 0
                        $runsHere = ($owner.CommandElements[0] -eq $block -or
                            $ownerName -in 'Where-Object', '?', 'where' -or
                            ($ownerName -in 'ForEach-Object', '%', 'foreach' -and -not $isParallel))
                    }
                    if (-not $runsHere) {
                        break
                    }
                }

                $next = $null
                if ($block -is [StatementBlockAst] -or $block -is [NamedBlockAst]) {
                    $position = $block.Statements.IndexOf($current)
                    if ($position + 1 -lt $block.Statements.Count) {
                        $next = $block.Statements[$position + 1]
                    }
                }
                if ($null -eq $next) {
                    $current = $block
                    continue
                }

                # A statement that leaves is not one that follows the report. What follows is what
                # stands after the construct that it leaves, when that construct is inside the catch.
                # In a switch, continue goes to the next value, and after the last one control
                # falls out below the switch, as it does for break.
                $leftKinds = if ($next -is [ReturnStatementAst]) {
                    , [ScriptBlockAst]
                } elseif ($next -is [ContinueStatementAst] -or $next -is [BreakStatementAst]) {
                    [LoopStatementAst], [SwitchStatementAst]
                } else {
                    $null
                }
                if ($null -eq $leftKinds) {
                    $hasStatementAfter = $true
                    break
                }

                $landing = $block
                while ($landing -ne $catchClause -and -not ($leftKinds | Where-Object { $landing -is $_ })) {
                    $landing = $landing.Parent
                }
                $current = $landing
            }
            if ($hasStatementAfter -and $reportedLines.Add($line)) {
                $advice = 'It does not run when the caller asked to stop. Report last.'
                $message = "A statement follows the report of an error in a catch block. $advice"
                $issues.Add(@('ERR-17', 'Error', $line, $message, 'Standards'))
            }
        }
    }

    # The variable on the left of an assignment, with or without a type constraint in front of it.
    $getAssignedVariableName = {
        param($Assignment)
        $target = $Assignment.Left
        if ($target -is [ConvertExpressionAst]) {
            $target = $target.Child
        }
        if ($target -is [VariableExpressionAst]) {
            $target.VariablePath.UserPath
        }
    }

    $assignments = $ast.FindAll({ param($node) $node -is [AssignmentStatementAst] }, $true)
    $emptyArrayVariables = [System.Collections.Generic.HashSet[string]]::new(
        [System.StringComparer]::OrdinalIgnoreCase)

    # Silence on a call of the command under test hides the error that a test of a failure path is
    # there to see (TST-19). A test file is named after what it tests, so the check finds the call
    # by that name: a command, also after a module prefix, and a script by a path that ends in its
    # file name, written on the call or assigned to the variable that is invoked. The check keeps
    # every other silent call in a test file by its line, for an exception comment that stands above
    # one.
    $silentCallsByLine = @{}
    if ($file.Name -like '*.Tests.ps1') {
        $testedCommand = $file.Name.Substring(0, $file.Name.Length - '.Tests.ps1'.Length)
        $silentValues = @('SilentlyContinue', 'Ignore')
        $setupCommands = @('BeforeAll', 'BeforeEach', 'BeforeDiscovery')
        $pathSeparators = [char[]]@(92, 47)
        $quotes = @([char]39, [char]34)
        $orderedAssignments = @($assignments | Sort-Object -Property { $_.Extent.StartOffset })

        # The script block whose tests see what a statement assigns. A setup block counts as the
        # block around it, because its variables are there for the tests of that block.
        $getVisibleScope = {
            param($Node)
            $current = $Node.Parent
            while ($null -ne $current -and $current -isnot [ScriptBlockAst]) {
                $current = $current.Parent
            }
            if ($null -eq $current) {
                return $null
            }
            $owner = $current.Parent
            $isSetup = ($owner -is [ScriptBlockExpressionAst] -and $owner.Parent -is [CommandAst] -and
                $owner.Parent.GetCommandName() -in $setupCommands)
            if ($isSetup) {
                return & $getVisibleScope -Node $owner.Parent
            }
            $current
        }

        # Whether a call can see what an assignment before it assigned: the assignment stands in the
        # script block of the call or in one around it. The check therefore does not read a name
        # that another test reuses for another hashtable.
        $isSeenBy = {
            param($Assignment, $Call)
            if ($Assignment.Extent.StartOffset -ge $Call.Extent.StartOffset) {
                return $false
            }
            $scope = & $getVisibleScope -Node $Assignment
            $current = $Call
            while ($null -ne $current) {
                if ($current -eq $scope) {
                    return $true
                }
                $current = $current.Parent
            }
            $false
        }

        # The nearest assignment of a variable that a call can see, or $null.
        $findAssignment = {
            param([string]$Name, $Call)
            $nearest = $null
            foreach ($assignment in $orderedAssignments) {
                $assignedName = & $getAssignedVariableName -Assignment $assignment
                if ($assignedName -eq $Name -and (& $isSeenBy -Assignment $assignment -Call $Call)) {
                    $nearest = $assignment
                }
            }
            $nearest
        }

        # The ErrorAction that a splatted variable has at a call: the key of the hashtable that
        # the variable was assigned, and after it each assignment to that key by index or member.
        $getSplattedErrorAction = {
            param([string]$Name, $Call)
            $source = & $findAssignment -Name $Name -Call $Call
            if ($null -eq $source) {
                return $null
            }
            $value = $null
            $table = $source.Right.Find({ param($node) $node -is [HashtableAst] }, $false)
            if ($null -ne $table) {
                foreach ($pair in $table.KeyValuePairs) {
                    if ($pair.Item1.Extent.Text.Trim($quotes) -eq 'ErrorAction') {
                        $value = & $getActionName -Text $pair.Item2.Extent.Text
                    }
                }
            }
            foreach ($assignment in $orderedAssignments) {
                $isLater = ($assignment.Extent.StartOffset -gt $source.Extent.StartOffset -and
                    (& $isSeenBy -Assignment $assignment -Call $Call))
                if (-not $isLater) {
                    continue
                }
                $target = $assignment.Left
                $owner = $null
                $key = $null
                if ($target -is [IndexExpressionAst]) {
                    $owner = $target.Target
                    $key = $target.Index.Extent.Text.Trim($quotes)
                } elseif ($target -is [MemberExpressionAst]) {
                    $owner = $target.Expression
                    $key = $target.Member.Extent.Text.Trim($quotes)
                }
                $isKey = ($owner -is [VariableExpressionAst] -and $owner.VariablePath.UserPath -eq $Name -and
                    $key -eq 'ErrorAction')
                if ($isKey) {
                    $value = & $getActionName -Text $assignment.Right.Extent.Text
                }
            }
            $value
        }

        # The name that a call runs, without a module prefix, a folder, or the .ps1 extension.
        # A script is called by a path, which is a string on the call, an expression that contains
        # one, such as Join-Path, or a variable that was assigned one of the two.
        $isScriptPath = {
            param($node)
            $isString = ($node -is [StringConstantExpressionAst] -or
                $node -is [ExpandableStringExpressionAst])
            $isString -and $node.Value -like '*.ps1'
        }
        $getCalledName = {
            param($Call)
            $name = $Call.GetCommandName()
            if ($null -eq $name) {
                $pathSource = $Call.CommandElements[0]
                if ($pathSource -is [VariableExpressionAst]) {
                    $source = & $findAssignment -Name $pathSource.VariablePath.UserPath -Call $Call
                    $pathSource = if ($null -ne $source) { $source.Right } else { $null }
                }
                if ($null -ne $pathSource) {
                    $literal = $pathSource.Find($isScriptPath, $true)
                    if ($null -ne $literal) {
                        $name = $literal.Value
                    }
                }
            }
            if ($null -eq $name) {
                return $null
            }
            $leaf = $name.Split($pathSeparators)[-1]
            if ($leaf -like '*.ps1') {
                $leaf = $leaf.Substring(0, $leaf.Length - '.ps1'.Length)
            }
            $leaf
        }

        foreach ($command in $ast.FindAll({ param($node) $node -is [CommandAst] }, $true)) {
            $silentValue = $null
            $ownValue = & $getOwnErrorAction -Command $command
            if ($ownValue -in $silentValues) {
                $silentValue = "-ErrorAction $ownValue"
            }
            foreach ($element in $command.CommandElements) {
                if ($element -isnot [VariableExpressionAst] -or -not $element.Splatted) {
                    continue
                }
                $splattedValue = & $getSplattedErrorAction -Name $element.VariablePath.UserPath -Call $command
                if ($splattedValue -in $silentValues) {
                    $silentValue = "a splatted ErrorAction of $splattedValue"
                }
            }
            if ($null -eq $silentValue) {
                continue
            }

            # The finding stands on the first line of the statement that contains the call, which is
            # where an exception comment is written (DOC-22), also for a call that is piped to.
            # The body of @( ) and of $( ) is a statement block as well, and is part of the
            # statement around it.
            $statement = $command
            while ($null -ne $statement.Parent) {
                $parent = $statement.Parent
                $isBlock = $parent -is [NamedBlockAst] -or $parent -is [StatementBlockAst]
                $isInExpression = ($parent -is [StatementBlockAst] -and
                    ($parent.Parent -is [ArrayExpressionAst] -or $parent.Parent -is [SubExpressionAst]))
                if ($isBlock -and -not $isInExpression) {
                    break
                }
                $statement = $parent
            }
            $line = $statement.Extent.StartLineNumber
            $calledName = & $getCalledName -Call $command
            if ($testedCommand -like '*-*' -and $calledName -eq $testedCommand) {
                $advice = 'Pass Continue or Stop, so that the test sees the error.'
                $message = "The command under test, $testedCommand, is called with $silentValue. $advice"
                $issues.Add(@('TST-19', 'Error', $line, $message, 'Standards'))
            } elseif (-not $silentCallsByLine.ContainsKey($line)) {
                $silentCallsByLine[$line] = "A command is called with $silentValue in a test file."
            }
        }
    }

    foreach ($assignment in $assignments) {
        $variableName = & $getAssignedVariableName -Assignment $assignment
        if ($null -eq $variableName) {
            continue
        }
        $line = $assignment.Extent.StartLineNumber
        $isPlainAssignment = $assignment.Operator -eq [TokenKind]::Equals
        $rightText = $assignment.Right.Extent.Text.Trim()

        if ($isPlainAssignment -and $rightText -match '^@\(\s*\)$') {
            $null = $emptyArrayVariables.Add($variableName)
        }
        if ($file.Extension -eq '.psm1' -and $variableName -eq 'ErrorActionPreference') {
            $issues.Add(@('ERR-02', 'Error', $line, 'A root module sets $ErrorActionPreference.', 'Standards'))
        }
        $isSecretName = $variableName -match $secretNamePattern
        if ($isPlainAssignment -and $isSecretName -and $rightText -match $literalStringPattern) {
            $message = "A literal value is assigned to `$$variableName."
            $issues.Add(@('SEC-01', 'Error', $line, $message, 'Standards'))
        }
    }

    foreach ($assignment in $assignments) {
        if ($assignment.Operator -ne [TokenKind]::PlusEquals) {
            continue
        }
        $variableName = & $getAssignedVariableName -Assignment $assignment
        if ($null -eq $variableName -or -not $emptyArrayVariables.Contains($variableName)) {
            continue
        }
        $current = $assignment.Parent
        while ($null -ne $current -and $current -isnot [LoopStatementAst]) {
            $current = $current.Parent
        }
        if ($null -ne $current) {
            $message = "The array `$$variableName is grown with += inside a loop."
            $issues.Add(@('STY-40', 'Error', $assignment.Extent.StartLineNumber, $message, 'Standards'))
        }
    }

    foreach ($hashtable in $ast.FindAll({ param($node) $node -is [HashtableAst] }, $true)) {
        foreach ($pair in $hashtable.KeyValuePairs) {
            $keyText = $pair.Item1.Extent.Text.Trim('''"')
            $valueText = $pair.Item2.Extent.Text.Trim()
            if ($keyText -match $secretNamePattern -and $valueText -match $literalStringPattern) {
                $message = "A literal value is assigned to the key '$keyText'."
                $issues.Add(@('SEC-01', 'Error', $pair.Item1.Extent.StartLineNumber, $message, 'Standards'))
            }
        }
    }

    foreach ($token in $tokens) {
        if ($stringTokenKinds -notcontains [string]$token.Kind -and $token.Text -match '[^\x00-\x7F]') {
            $message = 'A non-ASCII character appears outside a string literal.'
            $issues.Add(@('STY-06', 'Error', $token.Extent.StartLineNumber, $message, 'Standards'))
        }
    }

    # STY-07: two blank lines around a top-level function, and no run of blank lines inside one.
    # Lines inside a multi-line string are data, not layout, so the check omits them.
    $sourceLines = [System.IO.File]::ReadAllLines($filePath)
    $stringLines = [System.Collections.Generic.HashSet[int]]::new()
    foreach ($token in $tokens) {
        if ($stringTokenKinds -contains [string]$token.Kind) {
            for ($number = $token.Extent.StartLineNumber; $number -le $token.Extent.EndLineNumber; $number++) {
                $null = $stringLines.Add($number)
            }
        }
    }
    $isBlank = { param([int]$Number) [string]::IsNullOrWhiteSpace($sourceLines[$Number - 1]) }

    $topLevelFunctions = @($functions | Where-Object {
            $_.Parent -is [NamedBlockAst] -and $null -eq $_.Parent.Parent.Parent
        })
    # A comment directly above a function belongs to it, so the function starts at that comment.
    $functionStarts = @{}
    foreach ($function in $topLevelFunctions) {
        $start = $function.Extent.StartLineNumber
        while ($start -gt 1 -and $sourceLines[$start - 2] -match '^\s*#') {
            $start--
        }
        $functionStarts[$start] = $function
    }

    foreach ($start in $functionStarts.Keys) {
        $function = $functionStarts[$start]
        $blankBefore = 0
        while ($start - $blankBefore -gt 1 -and (& $isBlank -Number ($start - $blankBefore - 1))) {
            $blankBefore++
        }
        if ($start - $blankBefore -gt 1 -and $blankBefore -ne 2) {
            $message = "Put two blank lines before the function $($function.Name)."
            $issues.Add(@('STY-07', 'Error', $start, $message, 'Standards'))
        }

        $end = $function.Extent.EndLineNumber
        $next = $end + 1
        while ($next -le $sourceLines.Count -and (& $isBlank -Number $next)) {
            $next++
        }
        $followedByCode = $next -le $sourceLines.Count -and -not $functionStarts.ContainsKey($next)
        if ($followedByCode -and $next - $end - 1 -ne 2) {
            $message = "Put two blank lines after the function $($function.Name)."
            $issues.Add(@('STY-07', 'Error', $end, $message, 'Standards'))
        }

        for ($number = $function.Extent.StartLineNumber + 1; $number -lt $end; $number++) {
            $isRun = (& $isBlank -Number $number) -and (& $isBlank -Number ($number + 1))
            if ($isRun -and -not $stringLines.Contains($number) -and -not $stringLines.Contains($number + 1)) {
                $message = "Use at most one blank line between statements inside $($function.Name)."
                $issues.Add(@('STY-07', 'Error', $number, $message, 'Standards'))
                break
            }
        }
    }

    if ($file.Extension -eq '.psd1') {
        foreach ($hashtable in $ast.FindAll({ param($node) $node -is [HashtableAst] }, $true)) {
            foreach ($pair in $hashtable.KeyValuePairs) {
                $isGuidKey = $pair.Item1.Extent.Text.Trim('''"') -eq 'GUID'
                if ($isGuidKey -and $pair.Item2.Extent.Text -match '0{8}-0{4}-0{4}-0{4}-0{12}') {
                    $message = 'The manifest GUID is the all-zero placeholder. Generate one with New-Guid.'
                    $issues.Add(@('MOD-03', 'Error', $pair.Item1.Extent.StartLineNumber, $message, 'Standards'))
                }
            }
        }
    }

    $requiredVersion = $ast.ScriptRequirements?.RequiredPSVersion
    if ($null -ne $requiredVersion) {
        $isSeven = $requiredVersion.Major -eq 7
        if ($requiredVersion.Major -eq 6 -or ($isSeven -and $requiredVersion.Minor -lt 6)) {
            $message = "#requires -Version $requiredVersion names a version that is past its end of support."
            $issues.Add(@('VER-05', 'Error', 1, $message, 'Standards'))
        }
    }

    # Recorded exceptions (DOC-22). A comment that stands alone belongs to the first line after the
    # comment lines that follow it, so the reason can run over several lines. A comment at the
    # end of a line belongs to that line.
    $standaloneComments = @{}
    $lineComments = [System.Collections.Generic.List[object]]::new()
    foreach ($token in $tokens) {
        if ($token.Kind -ne [TokenKind]::Comment -or -not $token.Text.StartsWith('#')) {
            continue
        }
        $commentLine = $token.Extent.StartLineNumber
        $textBefore = $sourceLines[$commentLine - 1].Substring(0, $token.Extent.StartColumnNumber - 1)
        $isStandalone = [string]::IsNullOrWhiteSpace($textBefore)
        if ($isStandalone) {
            $standaloneComments[$commentLine] = $token.Text
        }
        $lineComments.Add(@{ Line = $commentLine; Text = $token.Text; IsStandalone = $isStandalone })
    }

    foreach ($comment in $lineComments) {
        $marker = [regex]::Match($comment.Text, $exceptionPattern)
        if (-not $marker.Success) {
            if ([regex]::IsMatch($comment.Text, $exceptionStartPattern)) {
                $form = '# Exception to <rule ID>: <reason>'
                $message = "The comment begins as an exception does but is not in the form '$form'."
                $issues.Add(@('DOC-22', 'Warning', $comment.Line, "$message It excuses nothing.", 'Standards'))
            }
            continue
        }
        $exceptedRuleId = $marker.Groups['id'].Value.ToUpperInvariant()
        if ($exceptedRuleId -like 'SEC-*') {
            # A comment is what an agent with a failing check is tempted to add, and here it would
            # let a literal secret pass. A security finding therefore keeps its severity.
            $message = "A comment cannot excuse a security rule. A finding of $exceptedRuleId stays as it is."
            $issues.Add(@('DOC-22', 'Error', $comment.Line, $message, 'Standards'))
            continue
        }
        $reason = $marker.Groups['reason'].Value.Trim()
        $targetLine = $comment.Line
        if ($comment.IsStandalone) {
            $targetLine++
            while ($standaloneComments.ContainsKey($targetLine)) {
                $continuation = $standaloneComments[$targetLine]
                if (-not [regex]::IsMatch($continuation, $exceptionPattern)) {
                    $reason = ($reason + ' ' + $continuation.TrimStart('#').Trim()).Trim()
                }
                $targetLine++
            }
        }

        if (-not $reason) {
            $message = "The exception to $exceptedRuleId gives no reason."
            $issues.Add(@('DOC-22', 'Error', $comment.Line, $message, 'Standards'))
            continue
        }

        $isUsed = $false
        foreach ($issue in $issues) {
            $isExcused = ($issue[4] -eq 'Standards' -and $issue[0] -eq $exceptedRuleId -and
                $issue[2] -eq $targetLine -and $issue[1] -ne 'Information')
            if ($isExcused) {
                $issue[1] = 'Information'
                $issue[3] = "Recorded exception: $reason | $($issue[3])"
                $isUsed = $true
            }
        }
        if (-not $isUsed -and $exceptedRuleId -eq 'TST-19' -and $silentCallsByLine.ContainsKey($targetLine)) {
            # In a test file that is not named after the command, no finding stands on the call. The
            # comment still records a decision about it, so the script lists it and does not report
            # it.
            $message = "Recorded exception: $reason | $($silentCallsByLine[$targetLine])"
            $issues.Add(@('TST-19', 'Information', $targetLine, $message, 'Standards'))
            $isUsed = $true
        }
        if (-not $isUsed -and $rulesThisScriptChecks -contains $exceptedRuleId) {
            $advice = 'Remove the comment, or put it directly above the line it is for.'
            $message = "The exception to $exceptedRuleId excuses nothing on line $targetLine. $advice"
            $issues.Add(@('DOC-22', 'Warning', $comment.Line, $message, 'Standards'))
        }
    }

    foreach ($issue in $issues | Sort-Object -Property { $_[2] }, { $_[0] }) {
        if ($issue[1] -in 'Error', 'Warning') {
            $blockingFindingCount++
        }

        [PSCustomObject]@{
            PSTypeName = 'PowerShellStandards.Finding'
            RuleId = $issue[0]
            Severity = $issue[1]
            File = $filePath
            Line = $issue[2]
            Message = $issue[3]
            Source = $issue[4]
        }
    }
}

if ($blockingFindingCount -gt 0 -and -not $PassThru) {
    throw "$blockingFindingCount finding(s) with severity Error or Warning in $($files.Count) file(s)."
}
