#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeDiscovery {
    $helpBlock = @'
    <#
    .SYNOPSIS
    Gets a thing.

    .DESCRIPTION
    Gets a thing.

    .EXAMPLE
    Get-Thing

    Gets a thing.

    .INPUTS
    None.

    .OUTPUTS
    System.String.
    #>
'@

    # Code that breaks exactly the named rule. Each fixture is otherwise written to the standards.
    $violationCases = @(
        @{
            RuleId = 'FUN-01'
            Reason = 'a function has no CmdletBinding attribute'
            FileName = 'Fixture.ps1'
            Code = "function Get-Thing {`n$helpBlock`n    param()`n`n    'thing'`n}"
        }
        @{
            RuleId = 'DOC-01'
            Reason = 'a function has no help'
            FileName = 'Fixture.ps1'
            Code = "function Get-Thing {`n    [CmdletBinding()]`n    param()`n`n    'thing'`n}"
        }
        @{
            RuleId = 'DOC-07'
            Reason = 'help carries a version stamp'
            FileName = 'Fixture.ps1'
            Code = @'
function Get-Thing {
    <#
    .SYNOPSIS
    Gets a thing.

    .NOTES
    Version: 1.0.0
    #>
    [CmdletBinding()]
    param()

    'thing'
}
'@
        }
        @{
            RuleId = 'FUN-10'
            Reason = 'the output type is PSCustomObject'
            FileName = 'Fixture.ps1'
            Code = @(
                'function Get-Thing {'
                $helpBlock
                '    [CmdletBinding()]'
                '    [OutputType([PSCustomObject])]'
                '    param()'
                ''
                "    'thing'"
                '}'
            ) -join "`n"
        }
        @{
            RuleId = 'ERR-11'
            Reason = 'an advanced function uses throw'
            FileName = 'Fixture.ps1'
            Code = "function Get-Thing {`n$helpBlock`n    [CmdletBinding()]`n    param()`n`n    throw 'failed'`n}"
        }
        @{
            RuleId = 'ERR-11'
            Reason = 'an advanced function uses Write-Error -ErrorAction Stop'
            FileName = 'Fixture.ps1'
            Code = @(
                'function Get-Thing {'
                $helpBlock
                '    [CmdletBinding()]'
                '    param()'
                ''
                "    Write-Error -Message 'failed' -ErrorAction Stop"
                '}'
            ) -join "`n"
        }
        @{
            RuleId = 'ERR-21'
            Reason = 'a catch block reads $Error[0]'
            FileName = 'Fixture.ps1'
            Code = @(
                'try {'
                '    Get-Item -LiteralPath $PSHOME -ErrorAction Stop'
                '} catch {'
                '    Write-Warning $Error[0].Exception.Message'
                '}'
            ) -join "`n"
        }
        @{
            RuleId = 'ERR-17'
            Reason = 'a statement follows $PSCmdlet.WriteError() in a catch block'
            FileName = 'Fixture.ps1'
            Code = @(
                'function Get-Thing {'
                $helpBlock
                '    [CmdletBinding()]'
                '    param()'
                ''
                '    try {'
                '        $null = Get-Item -LiteralPath $PSHOME -ErrorAction Stop'
                '    } catch {'
                '        $PSCmdlet.WriteError($_)'
                "        Write-Verbose 'Cleaning up.'"
                '    }'
                '}'
            ) -join "`n"
        }
        @{
            RuleId = 'ERR-17'
            Reason = 'a statement follows a block that contains Write-Error in a catch block'
            FileName = 'Fixture.ps1'
            Code = @(
                'try {'
                '    $null = Get-Item -LiteralPath $PSHOME -ErrorAction Stop'
                '} catch {'
                '    if ($PSHOME) {'
                '        Write-Error -ErrorRecord $_'
                '    }'
                "    Write-Verbose 'Cleaning up.'"
                '}'
            ) -join "`n"
        }
        @{
            RuleId = 'TST-19'
            Reason = 'a test file calls the command it is named after with -ErrorAction SilentlyContinue'
            FileName = 'Get-Thing.Tests.ps1'
            Code = @(
                "Describe 'Get-Thing' {"
                "    It 'Goes on' {"
                "        Get-Thing -Name 'alpha' -ErrorAction SilentlyContinue | Should-Be 'alpha'"
                '    }'
                '}'
            ) -join "`n"
        }
        @{
            RuleId = 'TST-19'
            Reason = 'a test file calls the command it is named after with -ErrorAction:Ignore'
            FileName = 'Get-Thing.Tests.ps1'
            Code = @(
                "Describe 'Get-Thing' {"
                "    It 'Goes on' {"
                "        Get-Thing -Name 'alpha' -ErrorAction:Ignore | Should-Be 'alpha'"
                '    }'
                '}'
            ) -join "`n"
        }
        @{
            RuleId = 'TST-19'
            Reason = 'a test file calls the command it is named after with -ea SilentlyContinue'
            FileName = 'Get-Thing.Tests.ps1'
            Code = @(
                "Describe 'Get-Thing' {"
                "    It 'Goes on' {"
                "        Get-Thing -Name 'alpha' -ea SilentlyContinue | Should-Be 'alpha'"
                '    }'
                '}'
            ) -join "`n"
        }
        @{
            RuleId = 'TST-19'
            Reason = 'a test file calls the command it is named after with the prefix -ErrorA'
            FileName = 'Get-Thing.Tests.ps1'
            Code = @(
                "Describe 'Get-Thing' {"
                "    It 'Goes on' {"
                "        Get-Thing -Name 'alpha' -ErrorA SilentlyContinue | Should-Be 'alpha'"
                '    }'
                '}'
            ) -join "`n"
        }
        @{
            RuleId = 'TST-19'
            Reason = 'a test file gives the command it is named after a member of the enumeration'
            FileName = 'Get-Thing.Tests.ps1'
            Code = @(
                "Describe 'Get-Thing' {"
                "    It 'Goes on' {"
                '        Get-Thing -ErrorAction ([System.Management.Automation.ActionPreference]::Ignore)'
                '    }'
                '}'
            ) -join "`n"
        }
        @{
            RuleId = 'TST-19'
            Reason = 'a test file gives the command it is named after the preference as a number'
            FileName = 'Get-Thing.Tests.ps1'
            Code = @(
                "Describe 'Get-Thing' {"
                "    It 'Goes on' {"
                "        Get-Thing -Name 'alpha' -ErrorAction 0"
                '    }'
                '}'
            ) -join "`n"
        }
        @{
            RuleId = 'TST-19'
            Reason = 'a test file silences the command it is named after behind a module prefix'
            FileName = 'Get-Thing.Tests.ps1'
            Code = @(
                "Describe 'Get-Thing' {"
                "    It 'Goes on' {"
                "        ModuleName\Get-Thing -Name 'alpha' -ErrorAction SilentlyContinue"
                '    }'
                '}'
            ) -join "`n"
        }
        @{
            RuleId = 'TST-19'
            Reason = 'a test file silences the script it is named after, called by a path in a variable'
            FileName = 'Get-Thing.Tests.ps1'
            Code = @(
                'BeforeAll {'
                "    `$scriptPath = Join-Path -Path `$PSScriptRoot -ChildPath 'Get-Thing.ps1'"
                '}'
                "Describe 'Get-Thing' {"
                "    It 'Goes on' {"
                "        & `$scriptPath -Name 'alpha' -ErrorAction SilentlyContinue"
                '    }'
                '}'
            ) -join "`n"
        }
        @{
            RuleId = 'TST-19'
            Reason = 'a test file silences the script it is named after, called by a path in a string'
            FileName = 'Get-Thing.Tests.ps1'
            Code = @(
                "Describe 'Get-Thing' {"
                "    It 'Goes on' {"
                "        & `"`$PSScriptRoot/Get-Thing.ps1`" -Name 'alpha' -ErrorAction SilentlyContinue"
                '    }'
                '}'
            ) -join "`n"
        }
        @{
            RuleId = 'TST-19'
            Reason = 'a test file silences the script it is named after, called by a path from Join-Path'
            FileName = 'Get-Thing.Tests.ps1'
            Code = @(
                "Describe 'Get-Thing' {"
                "    It 'Goes on' {"
                "        `$name = 'alpha'"
                "        & (Join-Path -Path `$PSScriptRoot -ChildPath 'Get-Thing.ps1') -Name `$name -ea Ignore"
                '    }'
                '}'
            ) -join "`n"
        }
        @{
            RuleId = 'TST-19'
            Reason = 'a test file adds a silent ErrorAction to a splatted hashtable by index'
            FileName = 'Get-Thing.Tests.ps1'
            Code = @(
                "Describe 'Get-Thing' {"
                "    It 'Goes on' {"
                "        `$thingParameters = @{ Name = 'alpha' }"
                "        `$thingParameters['ErrorAction'] = 'SilentlyContinue'"
                "        Get-Thing @thingParameters | Should-Be 'alpha'"
                '    }'
                '}'
            ) -join "`n"
        }
        @{
            RuleId = 'TST-19'
            Reason = 'a test file adds a silent ErrorAction to a splatted hashtable by member'
            FileName = 'Get-Thing.Tests.ps1'
            Code = @(
                "Describe 'Get-Thing' {"
                "    It 'Goes on' {"
                "        `$thingParameters = @{ Name = 'alpha' }"
                "        `$thingParameters.ErrorAction = 'Ignore'"
                "        Get-Thing @thingParameters | Should-Be 'alpha'"
                '    }'
                '}'
            ) -join "`n"
        }
        @{
            RuleId = 'TST-19'
            Reason = 'a setup block assigns the silent hashtable that a test splats'
            FileName = 'Get-Thing.Tests.ps1'
            Code = @(
                "Describe 'Get-Thing' {"
                '    BeforeEach {'
                "        `$thingParameters = @{ Name = 'alpha'; ErrorAction = 'SilentlyContinue' }"
                '    }'
                "    It 'Goes on' {"
                "        Get-Thing @thingParameters | Should-Be 'alpha'"
                '    }'
                '}'
            ) -join "`n"
        }
        @{
            RuleId = 'TST-19'
            Reason = 'a test file splats a silent ErrorAction to the command it is named after'
            FileName = 'Get-Thing.Tests.ps1'
            Code = @(
                "Describe 'Get-Thing' {"
                "    It 'Goes on' {"
                "        `$thingParameters = @{ Name = 'alpha'; ErrorAction = 'SilentlyContinue' }"
                "        Get-Thing @thingParameters | Should-Be 'alpha'"
                '    }'
                '}'
            ) -join "`n"
        }
        @{
            RuleId = 'ERR-02'
            Reason = 'a root module sets $ErrorActionPreference'
            FileName = 'Fixture.psm1'
            Code = "Set-StrictMode -Version Latest`n`$ErrorActionPreference = 'Stop'"
        }
        @{
            RuleId = 'STY-40'
            Reason = 'an array is grown with += in a loop'
            FileName = 'Fixture.ps1'
            Code = "`$items = @()`nforeach (`$number in 1..3) {`n    `$items += `$number`n}`n`$items"
        }
        @{
            RuleId = 'STY-41'
            Reason = 'ArrayList is used'
            FileName = 'Fixture.ps1'
            Code = "`$items = [System.Collections.ArrayList]::new()`n`$items"
        }
        @{
            RuleId = 'VER-05'
            Reason = 'the script requires a version past its end of support'
            FileName = 'Fixture.ps1'
            Code = "#requires -Version 7.4`n`n'text'"
        }
        @{
            RuleId = 'VER-06'
            Reason = 'a Windows PowerShell command is used'
            FileName = 'Fixture.ps1'
            Code = "Get-EventLog -LogName Application -Newest 1"
        }
        @{
            RuleId = 'PLT-01'
            Reason = 'a retired platyPS command is used'
            FileName = 'Fixture.ps1'
            Code = "New-MarkdownHelp -Module Example -OutputFolder ./docs"
        }
        @{
            RuleId = 'SEC-01'
            Reason = 'a literal is assigned to a secret variable'
            FileName = 'Fixture.ps1'
            Code = "`$apiToken = 'abc123def456'`n`$apiToken"
        }
        @{
            RuleId = 'SEC-01'
            Reason = 'a literal is assigned to a secret key in a hashtable'
            FileName = 'Fixture.ps1'
            Code = "`$settings = @{`n    Password = 'hunter22'`n}`n`$settings"
        }
        @{
            RuleId = 'SEC-09'
            Reason = 'a request with a token lets a redirect be followed'
            FileName = 'Fixture.ps1'
            Code = "Invoke-RestMethod -Uri 'https://api.example.com/items' -Authentication Bearer -Token `$token"
        }
        @{
            RuleId = 'SEC-09'
            Reason = 'a request with a credential allows three redirects'
            FileName = 'Fixture.ps1'
            Code = "Invoke-WebRequest -Uri `$uri -Credential `$credential -MaximumRedirection 3"
        }
        @{
            RuleId = 'SEC-09'
            Reason = 'a request with a credential is paged with -FollowRelLink'
            FileName = 'Fixture.ps1'
            Code = "Invoke-RestMethod -Uri 'https://api.example.com' -Credential `$credential -FollowRelLink"
        }
        @{
            RuleId = 'SEC-09'
            Reason = 'the Authorization header is kept on a redirect'
            FileName = 'Fixture.ps1'
            Code = "Invoke-WebRequest -Uri `$uri -Headers `$headers -PreserveAuthorizationOnRedirect"
        }
        @{
            RuleId = 'SEC-09'
            Reason = 'a request with the credential of the current user lets a redirect be followed'
            FileName = 'Fixture.ps1'
            Code = "Invoke-RestMethod -Uri 'https://intranet.example.com/items' -UseDefaultCredentials"
        }
        @{
            RuleId = 'SEC-09'
            Reason = 'the redirect limit of a request with a token is only text inside its address'
            FileName = 'Fixture.ps1'
            Code = "Invoke-RestMethod -Uri 'https://api.example.com/?q=-MaximumRedirection 0' -Token `$token"
        }
        @{
            RuleId = 'SEC-09'
            Reason = 'a request with a token is made through the alias irm'
            FileName = 'Fixture.ps1'
            Code = "irm -Uri 'https://api.example.com/items' -Token `$token"
        }
        @{
            RuleId = 'PSMissingModuleManifestField'
            Reason = 'a manifest has no ModuleVersion'
            FileName = 'Fixture.psd1'
            Code = "@{`n    RootModule = 'Fixture.psm1'`n}"
        }
        @{
            RuleId = 'MOD-03'
            Reason = 'a manifest still has the placeholder GUID'
            FileName = 'Fixture.psd1'
            Code = "@{`n    ModuleVersion = '1.0.0'`n    GUID = '00000000-0000-0000-0000-000000000000'`n}"
        }
        @{
            RuleId = 'STY-14'
            Reason = 'an alias is used'
            FileName = 'Fixture.ps1'
            Code = "gci -LiteralPath `$PSHOME"
        }
        @{
            RuleId = 'STY-20'
            Reason = '$null is on the right of a comparison'
            FileName = 'Fixture.ps1'
            Code = "`$value = Get-Item -LiteralPath `$PSHOME`nif (`$value -eq `$null) {`n    'none'`n}"
        }
        @{
            RuleId = 'STY-23'
            Reason = 'the format operator follows the parentheses of a command argument'
            FileName = 'Fixture.ps1'
            Code = "Write-Output ('{0} items' + ' found') -f 5"
        }
        @{
            RuleId = 'STY-07'
            Reason = 'one blank line separates a function from the code before it'
            FileName = 'Fixture.ps1'
            Code = "`$count = 1`n`nfunction Get-One {`n    1`n}"
        }
        @{
            RuleId = 'STY-07'
            Reason = 'one blank line separates two functions'
            FileName = 'Fixture.ps1'
            Code = "function Get-One {`n    1`n}`n`nfunction Get-Two {`n    2`n}"
        }
        @{
            RuleId = 'STY-07'
            Reason = 'one blank line separates a function from the code after it'
            FileName = 'Fixture.ps1'
            Code = "function Get-One {`n    1`n}`n`nGet-One"
        }
        @{
            RuleId = 'STY-07'
            Reason = 'two blank lines follow each other inside a function'
            FileName = 'Fixture.ps1'
            Code = "function Get-One {`n    `$value = 1`n`n`n    `$value`n}"
        }
        @{
            RuleId = 'ERR-17'
            Reason = 'a statement follows a loop that the statement after Write-Error breaks out of'
            FileName = 'Fixture.ps1'
            Code = @(
                'try {'
                '    $null = Get-Item -LiteralPath $PSHOME -ErrorAction Stop'
                '} catch {'
                '    foreach ($problem in @($_)) {'
                '        Write-Error -ErrorRecord $problem'
                '        break'
                '    }'
                "    Write-Verbose 'Cleaning up.'"
                '}'
            ) -join "`n"
        }
        @{
            RuleId = 'ERR-17'
            Reason = 'a statement follows a switch that the statement after the report continues'
            FileName = 'Fixture.ps1'
            Code = @(
                'function Get-Thing {'
                $helpBlock
                '    [CmdletBinding()]'
                '    param()'
                ''
                '    foreach ($item in 1..3) {'
                '        try {'
                '            $null = Get-Item -LiteralPath $PSHOME -ErrorAction Stop'
                '        } catch {'
                '            $failure = $_'
                '            switch ($item) {'
                '                1 {'
                '                    $PSCmdlet.WriteError($failure)'
                '                    continue'
                '                }'
                "                default { Write-Verbose 'Other.' }"
                '            }'
                "            Write-Verbose 'Cleaning up.'"
                '        }'
                '    }'
                '}'
            ) -join "`n"
        }
        @{
            RuleId = 'ERR-17'
            Reason = 'a statement follows a ForEach-Object block that contains the report'
            FileName = 'Fixture.ps1'
            Code = @(
                'function Get-Thing {'
                $helpBlock
                '    [CmdletBinding()]'
                '    param()'
                ''
                '    try {'
                '        $null = Get-Item -LiteralPath $PSHOME -ErrorAction Stop'
                '    } catch {'
                '        $problems = @($_)'
                '        $problems | ForEach-Object { $PSCmdlet.WriteError($_) }'
                "        Write-Verbose 'Cleaning up.'"
                '    }'
                '}'
            ) -join "`n"
        }
    )

    # Code that looks close to a violation and is allowed.
    $allowedCases = @(
        @{
            RuleId = 'PSMissingModuleManifestField'
            Reason = 'a data file has a hashtable without a key'
            FileName = 'Counts.psd1'
            Code = "# The permitted counts.`n@{`n}"
        }
        @{
            RuleId = 'TST-19'
            Reason = 'a test file splats ErrorAction Continue to the command it is named after'
            FileName = 'Get-Thing.Tests.ps1'
            Code = @(
                "Describe 'Get-Thing' {"
                "    It 'Goes on' {"
                "        `$thingParameters = @{ Name = 'alpha'; ErrorAction = 'Continue' }"
                "        Get-Thing @thingParameters | Should-Be 'alpha'"
                '    }'
                '}'
            ) -join "`n"
        }
        @{
            RuleId = 'TST-19'
            Reason = 'another test gave the same variable name a silent hashtable for a setup command'
            FileName = 'Get-Thing.Tests.ps1'
            Code = @(
                "Describe 'Get-Thing' {"
                "    It 'Sets up' {"
                "        `$parameters = @{ LiteralPath = `$PSHOME; ErrorAction = 'SilentlyContinue' }"
                '        $null = Get-Item @parameters'
                '    }'
                ''
                "    It 'Goes on' {"
                "        `$parameters = @{ Name = 'alpha'; ErrorAction = 'Continue' }"
                "        Get-Thing @parameters | Should-Be 'alpha'"
                '    }'
                '}'
            ) -join "`n"
        }
        @{
            RuleId = 'TST-19'
            Reason = 'a splatted hashtable is given a silent ErrorAction and then Continue'
            FileName = 'Get-Thing.Tests.ps1'
            Code = @(
                "Describe 'Get-Thing' {"
                "    It 'Goes on' {"
                "        `$thingParameters = @{ Name = 'alpha'; ErrorAction = 'SilentlyContinue' }"
                "        `$thingParameters['ErrorAction'] = 'Continue'"
                "        Get-Thing @thingParameters | Should-Be 'alpha'"
                '    }'
                '}'
            ) -join "`n"
        }
        @{
            RuleId = 'TST-19'
            Reason = 'a test file silences a command other than the one it is named after'
            FileName = 'Get-Thing.Tests.ps1'
            Code = @(
                "Describe 'Get-Thing' {"
                "    It 'Goes on' {"
                '        $null = Get-Item -LiteralPath $PSHOME -ErrorAction SilentlyContinue'
                "        Get-Thing -Name 'alpha' -ErrorAction Continue | Should-Be 'alpha'"
                '    }'
                '}'
            ) -join "`n"
        }
        @{
            RuleId = 'TST-19'
            Reason = 'a file that is not a test file calls a command with -ErrorAction SilentlyContinue'
            FileName = 'Fixture.ps1'
            Code = "`$null = Get-Item -LiteralPath `$PSHOME -ErrorAction SilentlyContinue"
        }
        @{
            RuleId = 'ERR-17'
            Reason = 'the report is the last statement before continue'
            FileName = 'Fixture.ps1'
            Code = @(
                'function Get-Thing {'
                $helpBlock
                '    [CmdletBinding()]'
                '    param()'
                ''
                '    foreach ($item in 1..3) {'
                '        try {'
                '            $null = Get-Item -LiteralPath $PSHOME -ErrorAction Stop'
                '        } catch {'
                "            Write-Verbose 'Cleaning up.'"
                '            $PSCmdlet.WriteError($_)'
                '            continue'
                '        }'
                '    }'
                '}'
            ) -join "`n"
        }
        @{
            RuleId = 'ERR-17'
            Reason = 'Write-Error is the last statement of the catch block and of its own block'
            FileName = 'Fixture.ps1'
            Code = @(
                'try {'
                '    $null = Get-Item -LiteralPath $PSHOME -ErrorAction Stop'
                '} catch {'
                "    Write-Verbose 'Cleaning up.'"
                '    if ($PSHOME) {'
                '        Write-Error -ErrorRecord $_'
                '    }'
                '}'
                "Write-Verbose 'After the catch.'"
            ) -join "`n"
        }
        @{
            RuleId = 'ERR-17'
            Reason = 'continue follows the report, and the statement after the block is another branch'
            FileName = 'Fixture.ps1'
            Code = @(
                'function Get-Thing {'
                $helpBlock
                '    [CmdletBinding()]'
                '    param()'
                ''
                '    foreach ($item in 1..3) {'
                '        try {'
                '            $null = Get-Item -LiteralPath $PSHOME -ErrorAction Stop'
                '        } catch {'
                '            if ($item -eq 1) {'
                '                $PSCmdlet.WriteError($_)'
                '                continue'
                '            }'
                "            Write-Verbose 'Another kind of failure.'"
                '        }'
                '    }'
                '}'
            ) -join "`n"
        }
        @{
            RuleId = 'ERR-17'
            Reason = 'return follows the report, and the statement after the block is another branch'
            FileName = 'Fixture.ps1'
            Code = @(
                'function Get-Thing {'
                $helpBlock
                '    [CmdletBinding()]'
                '    param()'
                ''
                '    try {'
                '        $null = Get-Item -LiteralPath $PSHOME -ErrorAction Stop'
                '    } catch {'
                '        if ($PSHOME) {'
                '            $PSCmdlet.WriteError($_)'
                '            return'
                '        }'
                '        $PSCmdlet.ThrowTerminatingError($_)'
                '    }'
                '}'
            ) -join "`n"
        }
        @{
            RuleId = 'ERR-17'
            Reason = 'Write-Error has its own -ErrorAction Continue, which a stopping caller does not change'
            FileName = 'Fixture.ps1'
            Code = @(
                'try {'
                '    $null = Get-Item -LiteralPath $PSHOME -ErrorAction Stop'
                '} catch {'
                '    Write-Error -ErrorRecord $_ -ErrorAction Continue'
                "    Write-Verbose 'Cleaning up.'"
                '}'
            ) -join "`n"
        }
        @{
            RuleId = 'ERR-17'
            Reason = 'Write-Error is in the script block of a job, which runs in another process'
            FileName = 'Fixture.ps1'
            Code = @(
                'function Get-Thing {'
                $helpBlock
                '    [CmdletBinding()]'
                '    param()'
                ''
                '    foreach ($item in 1..3) {'
                '        try {'
                '            $null = Get-Item -LiteralPath $PSHOME -ErrorAction Stop'
                '        } catch {'
                "            `$job = Start-Job -ScriptBlock { Write-Error 'in the job' }"
                '            Write-Verbose "Started job $($job.Id)."'
                '            $PSCmdlet.WriteError($_)'
                '            continue'
                '        }'
                '    }'
                '}'
            ) -join "`n"
        }
        @{
            RuleId = 'ERR-17'
            Reason = 'the report is in a ForEach-Object -Parallel block, which runs in another runspace'
            FileName = 'Fixture.ps1'
            Code = @(
                'function Get-Thing {'
                $helpBlock
                '    [CmdletBinding()]'
                '    param()'
                ''
                '    foreach ($item in 1..3) {'
                '        try {'
                '            $null = Get-Item -LiteralPath $PSHOME -ErrorAction Stop'
                '        } catch {'
                "            1..2 | ForEach-Object -Parallel { Write-Error 'in the runspace' }"
                "            Write-Verbose 'Cleaning up.'"
                '            $PSCmdlet.WriteError($_)'
                '            continue'
                '        }'
                '    }'
                '}'
            ) -join "`n"
        }
        @{
            RuleId = 'ERR-17'
            Reason = 'the report is in a script block that the catch only defines'
            FileName = 'Fixture.ps1'
            Code = @(
                'try {'
                '    $null = Get-Item -LiteralPath $PSHOME -ErrorAction Stop'
                '} catch {'
                '    $reportLater = { Write-Error -ErrorRecord $_ }'
                "    Write-Verbose 'Cleaning up.'"
                '}'
            ) -join "`n"
        }
        @{
            RuleId = 'ERR-11'
            Reason = 'throw is at the top level of a script'
            FileName = 'Fixture.ps1'
            Code = "[CmdletBinding()]`nparam()`n`nthrow 'failed'"
        }
        @{
            RuleId = 'ERR-11'
            Reason = 'throw is inside a ValidateScript block'
            FileName = 'Fixture.ps1'
            Code = @(
                'function Get-Thing {'
                $helpBlock
                '    [CmdletBinding()]'
                '    param('
                "        [ValidateScript({ if (`$_ -gt 0) { `$true } else { throw 'Must be positive.' } })]"
                '        [int]$Count = 1'
                '    )'
                ''
                '    $Count'
                '}'
            ) -join "`n"
        }
        @{
            RuleId = 'ERR-11'
            Reason = 'throw is inside a class method'
            FileName = 'Fixture.ps1'
            Code = "class Thing {`n    [string] GetName() {`n        throw 'Not implemented.'`n    }`n}"
        }
        @{
            RuleId = 'FUN-01'
            Reason = 'a class method is not a function'
            FileName = 'Fixture.ps1'
            Code = "class Thing {`n    [string] GetName() {`n        return 'thing'`n    }`n}"
        }
        @{
            RuleId = 'STY-40'
            Reason = 'a number is increased with += in a loop'
            FileName = 'Fixture.ps1'
            Code = "`$total = 0`nforeach (`$number in 1..3) {`n    `$total += `$number`n}`n`$total"
        }
        @{
            RuleId = 'VER-05'
            Reason = 'the script requires Windows PowerShell 5.1'
            FileName = 'Fixture.ps1'
            Code = "#requires -Version 5.1`n`n'text'"
        }
        @{
            RuleId = 'VER-05'
            Reason = 'the script requires PowerShell 7.6'
            FileName = 'Fixture.ps1'
            Code = "#requires -Version 7.6`n`n'text'"
        }
        @{
            RuleId = 'SEC-01'
            Reason = 'the variable name only starts with a secret word'
            FileName = 'Fixture.ps1'
            Code = "`$passwordPrompt = 'Enter the password'`n`$passwordPrompt"
        }
        @{
            RuleId = 'SEC-01'
            Reason = 'the secret comes from the environment'
            FileName = 'Fixture.ps1'
            Code = "`$apiToken = `$env:API_TOKEN`n`$apiToken"
        }
        @{
            RuleId = 'SEC-09'
            Reason = 'a request with a token refuses redirects'
            FileName = 'Fixture.ps1'
            Code = "Invoke-RestMethod -Uri 'https://api.example.com' -Token `$token -MaximumRedirection 0"
        }
        @{
            RuleId = 'SEC-09'
            Reason = 'the redirect limit of a request with a token is written with a colon'
            FileName = 'Fixture.ps1'
            Code = "Invoke-RestMethod -Uri 'https://api.example.com' -Token `$token -MaximumRedirection:0"
        }
        @{
            RuleId = 'SEC-09'
            Reason = 'a request with the credential of the current user refuses redirects'
            FileName = 'Fixture.ps1'
            Code = "Invoke-WebRequest -Uri `$uri -UseDefaultCredentials -MaximumRedirection 0"
        }
        @{
            RuleId = 'SEC-09'
            Reason = 'a request without a credential is paged with -FollowRelLink'
            FileName = 'Fixture.ps1'
            Code = "Invoke-RestMethod -Uri 'https://api.example.com/items' -FollowRelLink"
        }
        @{
            RuleId = 'ERR-02'
            Reason = 'a script, not a module, sets $ErrorActionPreference'
            FileName = 'Fixture.ps1'
            Code = "Set-StrictMode -Version Latest`n`$ErrorActionPreference = 'Stop'"
        }
        @{
            RuleId = 'STY-23'
            Reason = 'the format operator is inside the parentheses'
            FileName = 'Fixture.ps1'
            Code = "Write-Output (('{0} items' + ' found') -f 5)"
        }
        @{
            RuleId = 'STY-07'
            Reason = 'two blank lines surround each function'
            FileName = 'Fixture.ps1'
            Code = "`$count = 1`n`n`nfunction Get-One {`n    1`n}`n`n`nfunction Get-Two {`n    2`n}`n`n`n`$count"
        }
        @{
            RuleId = 'STY-07'
            Reason = 'the file contains one function and nothing else'
            FileName = 'Fixture.ps1'
            Code = "function Get-One {`n    `$value = 1`n`n    `$value`n}"
        }
        @{
            RuleId = 'STY-07'
            Reason = 'a comment sits directly above the function, after two blank lines'
            FileName = 'Fixture.ps1'
            Code = "`$count = 1`n`n`n# Gets one.`nfunction Get-One {`n    1`n}"
        }
        @{
            RuleId = 'STY-07'
            Reason = 'the blank lines are inside a here-string'
            FileName = 'Fixture.ps1'
            Code = "function Get-Text {`n    @'`none`n`n`ntwo`n'@`n}"
        }
    )
}

BeforeAll {
    $repositoryRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
    $complianceScript = Join-Path -Path $repositoryRoot -ChildPath 'Tools/Test-StandardsCompliance.ps1'

    # Writes code to a new file in its own folder under TestDrive and returns the file's path.
    $newFixtureFile = {
        param([string]$Code, [string]$FileName)
        $folder = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid().ToString('N'))
        $null = New-Item -Path $folder -ItemType Directory
        $filePath = Join-Path -Path $folder -ChildPath $FileName
        [System.IO.File]::WriteAllText($filePath, $Code + "`n", [System.Text.UTF8Encoding]::new($false))
        $filePath
    }

    # Takes away, or gives back, the access to a folder. Mode is what is left on Linux and macOS:
    # 300 refuses a listing, 600 refuses a lookup of an item by its name, and 000 refuses both. For
    # 000 the folder must have a .git item. Returns $false where no such folder can be made: for
    # root on Linux and macOS, which no file mode stops, and for 600 on Windows.
    $setListAccess = {
        param([string]$Folder, [switch]$Deny, [string]$Mode = '300')

        if ($IsWindows) {
            if ($Mode -eq '600') {
                return $false
            }
            $user = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name
            $change = if ($Deny) { @('/deny', "${user}:(RD)") } else { @('/remove:d', $user) }
            $attributeChange = if ($Deny) { @('/deny', "${user}:(RA)") } else { $change }
            $gitPath = Join-Path -Path $Folder -ChildPath '.git'
            # Windows lets a user pass through a folder, so the right to read the item goes too.
            if ($Mode -eq '000' -and $Deny) {
                $null = & icacls $gitPath @attributeChange
            }
            $null = & icacls $Folder @change
            if ($Mode -eq '000' -and -not $Deny) {
                $null = & icacls $gitPath @attributeChange
            }
        } else {
            if ((& id -u) -eq '0') {
                return $false
            }
            $newMode = if ($Deny) { $Mode } else { '755' }
            $null = & chmod $newMode $Folder
        }
        if ($LASTEXITCODE -ne 0) {
            throw "The access to '$Folder' could not be changed. Exit code $LASTEXITCODE."
        }
        $true
    }

    # A line that breaks VER-06, for tests that only need some finding.
    $eventLogCode = 'Get-EventLog -LogName Application -Newest 1'

    # Returns the code of a function that breaks ERR-11 in its catch block and nothing else. The
    # script block writes the given lines directly above the statement that breaks the rule, and the
    # suffix at the end of that statement's line.
    $newExceptionCode = {
        param([string[]]$LinesAbove = @(), [string]$Suffix = '')
        $before = @(
            'function Get-Thing {'
            '    <#'
            '    .SYNOPSIS'
            '    Gets the thing.'
            ''
            '    .DESCRIPTION'
            '    Gets the thing, and ends the calling script when that fails.'
            ''
            '    .EXAMPLE'
            '    Get-Thing'
            ''
            '    Gets the thing.'
            ''
            '    .INPUTS'
            '    None.'
            ''
            '    .OUTPUTS'
            '    System.IO.DirectoryInfo.'
            '    #>'
            '    [CmdletBinding()]'
            '    [OutputType([System.IO.DirectoryInfo])]'
            '    param()'
            ''
            '    try {'
            '        $item = Get-Item -LiteralPath $PSHOME -ErrorAction Stop'
            '    } catch {'
        )
        $after = @(
            "        Write-Error -ErrorRecord `$_ -ErrorAction Stop$Suffix"
            '    }'
            ''
            '    $item'
            '}'
        )
        @($before + $LinesAbove + $after) -join "`n"
    }
}

Describe 'Test-StandardsCompliance.ps1' -Tag 'Unit' {
    Context 'When code breaks a rule' {
        It 'Reports <RuleId> when <Reason>' -ForEach $violationCases {
            $filePath = & $newFixtureFile -Code $Code -FileName $FileName

            $ruleIds = @(& $complianceScript -Path $filePath -PassThru | ForEach-Object { $_.RuleId })

            $ruleIds -contains $RuleId | Should-BeTrue
        }

        It 'Reports STY-06 when a comment contains a non-ASCII character' {
            $code = "# Range 1$([char]0x2013)5`n'text'"
            $filePath = & $newFixtureFile -Code $code -FileName 'Fixture.ps1'

            $findings = @(& $complianceScript -Path $filePath -PassThru)

            @($findings | Where-Object { $_.RuleId -eq 'STY-06' -and $_.Source -eq 'Standards' }) |
                Should-BeCollection -Count 1
        }

        It 'Reports STY-36 when a file for Windows PowerShell 5.1 with a non-ASCII string has no byte order mark' {
            $code = "#requires -Version 5.1`n`n'caf$([char]0xE9)'"
            $filePath = & $newFixtureFile -Code $code -FileName 'Fixture.ps1'

            $findings = @(& $complianceScript -Path $filePath -PassThru)

            @($findings | Where-Object { $_.RuleId -eq 'STY-36' -and $_.Source -eq 'PSScriptAnalyzer' }) |
                Should-BeCollection -Count 1
            @($findings | Where-Object { $_.RuleId -eq 'STY-06' }).Count | Should-Be 0
        }

        # Each case is a tree of files under one folder, and the file of the tree that the test
        # checks. <text> stands for a string literal with a character that is not ASCII. The test
        # writes each file without a byte order mark. A .git item marks the root of a repository.
        It 'Reports STY-36 for a file without a byte order mark when <Reason>' -ForEach @(
            @{
                Reason = 'the manifest above declares PowerShellVersion 5.1'
                File = 'Public/Get-Fixture.ps1'
                Tree = @{
                    'Fixture.psd1' = "@{ ModuleVersion = '1.0.0'; PowerShellVersion = '5.1' }"
                    'Public/Get-Fixture.ps1' = '<text>'
                }
            }
            @{
                Reason = 'the manifest above declares the Desktop edition'
                File = 'Public/Get-Fixture.ps1'
                Tree = @{
                    'Fixture.psd1' = "@{ ModuleVersion = '1.0.0'; CompatiblePSEditions = @('Desktop', 'Core') }"
                    'Public/Get-Fixture.ps1' = '<text>'
                }
            }
            @{
                Reason = 'the manifest for 5.1 is two folders above'
                File = 'Public/Nested/Get-Fixture.ps1'
                Tree = @{
                    'Fixture.psd1' = "@{ ModuleVersion = '1.0.0'; PowerShellVersion = '5.1' }"
                    'Public/Nested/Get-Fixture.ps1' = '<text>'
                }
            }
            @{
                # Such a file can be the manifest that declares 5.1, so the finding stays.
                Reason = 'the data file beside it does not parse'
                File = 'Get-Fixture.ps1'
                Tree = @{
                    '.git' = ''
                    'Fixture.psd1' = '@{ ModuleVersion = '
                    'Get-Fixture.ps1' = '<text>'
                }
            }
            @{
                Reason = 'the version of the manifest beside it is not a constant'
                File = 'Get-Fixture.ps1'
                Tree = @{
                    '.git' = ''
                    'Fixture.psd1' = "@{ ModuleVersion = '1.0.0'; PowerShellVersion = `$version }"
                    'Get-Fixture.ps1' = '<text>'
                }
            }
            @{
                Reason = 'a data file that is no manifest is beside it and the manifest above declares 5.1'
                File = 'Public/Get-Fixture.ps1'
                Tree = @{
                    'Fixture.psd1' = "@{ ModuleVersion = '1.0.0'; PowerShellVersion = '5.1' }"
                    'Public/Settings.psd1' = "@{ Region = 'westeurope' }"
                    'Public/Get-Fixture.ps1' = '<text>'
                }
            }
            @{
                Reason = 'a script above it requires version 5.1'
                File = 'lib/Functions.ps1'
                Tree = @{
                    '.git' = ''
                    'Main.ps1' = "#requires -Version 5.1`n`n. `"`$PSScriptRoot/lib/Functions.ps1`""
                    'lib/Functions.ps1' = '<text>'
                }
            }
            @{
                Reason = 'the file requires the Desktop edition'
                File = 'Get-Fixture.ps1'
                Tree = @{
                    '.git' = ''
                    'Get-Fixture.ps1' = "#requires -PSEdition Desktop`n`n<text>"
                }
            }
        ) {
            $root = Split-Path -Path (& $newFixtureFile -Code '' -FileName 'root.txt') -Parent
            $text = "'caf$([char]0xE9)'`n"
            foreach ($entry in $Tree.GetEnumerator()) {
                $entryPath = Join-Path -Path $root -ChildPath $entry.Key
                $null = New-Item -Path (Split-Path -Path $entryPath -Parent) -ItemType Directory -Force
                $content = $entry.Value.Replace('<text>', $text)
                [System.IO.File]::WriteAllText($entryPath, $content, [System.Text.UTF8Encoding]::new($false))
            }

            $findings = @(& $complianceScript -Path (Join-Path -Path $root -ChildPath $File) -PassThru)

            @($findings | Where-Object { $_.RuleId -eq 'STY-36' }) | Should-BeCollection -Count 1
        }

        It 'Does not report STY-36 for a file without a byte order mark when <Reason>' -ForEach @(
            @{
                Reason = 'the file requires PowerShell 7.6'
                File = 'Get-Fixture.ps1'
                Tree = @{
                    '.git' = ''
                    'Get-Fixture.ps1' = "#requires -Version 7.6`n`n<text>"
                }
            }
            @{
                Reason = 'nothing declares a version'
                File = 'Get-Fixture.ps1'
                Tree = @{
                    '.git' = ''
                    'Get-Fixture.ps1' = '<text>'
                }
            }
            @{
                Reason = 'the manifest beside it declares PowerShell 7.6'
                File = 'Get-Fixture.ps1'
                Tree = @{
                    '.git' = ''
                    'Fixture.psd1' = ("@{ ModuleVersion = '1.0.0'; PowerShellVersion = '7.6'; " +
                        "CompatiblePSEditions = @('Core') }")
                    'Get-Fixture.ps1' = '<text>'
                }
            }
            @{
                Reason = 'the file requires 7.6 under a manifest for 5.1'
                File = 'Get-Fixture.ps1'
                Tree = @{
                    '.git' = ''
                    'Fixture.psd1' = "@{ ModuleVersion = '1.0.0'; PowerShellVersion = '5.1' }"
                    'Get-Fixture.ps1' = "#requires -Version 7.6`n`n<text>"
                }
            }
            @{
                Reason = 'a strings file that calls a command is beside it'
                File = 'Get-Fixture.ps1'
                Tree = @{
                    '.git' = ''
                    'Fixture.psd1' = "@{ ModuleVersion = '1.0.0'; PowerShellVersion = '7.6' }"
                    'Fixture.Strings.psd1' = "ConvertFrom-StringData @'`nGreeting = Hello`n'@"
                    'Get-Fixture.ps1' = '<text>'
                }
            }
            @{
                Reason = 'the file is a strings file under a manifest for 7.6'
                File = 'Mod/de-DE/Mod.Strings.psd1'
                Tree = @{
                    '.git' = ''
                    'Mod/Mod.psd1' = "@{ ModuleVersion = '1.0.0'; PowerShellVersion = '7.6' }"
                    'Mod/de-DE/Mod.Strings.psd1' = 'ConvertFrom-StringData <text>'
                }
            }
            @{
                Reason = 'another key of the manifest for 7.6 is not a constant'
                File = 'Get-Fixture.ps1'
                Tree = @{
                    '.git' = ''
                    'Fixture.psd1' = ("@{ ModuleVersion = '1.0.0'; PowerShellVersion = '7.6'; " +
                        "FileList = @(`"`$PSScriptRoot/M.psm1`") }")
                    'Get-Fixture.ps1' = '<text>'
                }
            }
            @{
                Reason = 'the manifest for 5.1 is above the root of the repository'
                File = 'repo/Get-Fixture.ps1'
                Tree = @{
                    'Fixture.psd1' = "@{ ModuleVersion = '1.0.0'; PowerShellVersion = '5.1' }"
                    'repo/.git' = ''
                    'repo/Get-Fixture.ps1' = '<text>'
                }
            }
            @{
                Reason = 'a manifest for 7.6 is nearer than a manifest for 5.1'
                File = 'Mod/Get-Fixture.ps1'
                Tree = @{
                    '.git' = ''
                    'Fixture.psd1' = "@{ ModuleVersion = '1.0.0'; PowerShellVersion = '5.1' }"
                    'Mod/Mod.psd1' = "@{ ModuleVersion = '1.0.0'; PowerShellVersion = '7.6' }"
                    'Mod/Get-Fixture.ps1' = '<text>'
                }
            }
            @{
                Reason = 'the file requires version 5.1 and the Core edition'
                File = 'Get-Fixture.ps1'
                Tree = @{
                    '.git' = ''
                    'Get-Fixture.ps1' = "#requires -Version 5.1`n#requires -PSEdition Core`n`n<text>"
                }
            }
            @{
                Reason = 'a script beside it requires version 5.1 and the Core edition'
                File = 'Get-Fixture.ps1'
                Tree = @{
                    '.git' = ''
                    'Main.ps1' = "#requires -Version 5.1`n#requires -PSEdition Core`n`n'text'"
                    'Get-Fixture.ps1' = '<text>'
                }
            }
            @{
                Reason = 'a script for 7.6 is nearer than a manifest for 5.1'
                File = 'Tools/Get-Fixture.ps1'
                Tree = @{
                    '.git' = ''
                    'Fixture.psd1' = "@{ ModuleVersion = '1.0.0'; PowerShellVersion = '5.1' }"
                    'Tools/Build.ps1' = "#requires -Version 7.6`n`n'text'"
                    'Tools/Get-Fixture.ps1' = '<text>'
                }
            }
        ) {
            $root = Split-Path -Path (& $newFixtureFile -Code '' -FileName 'root.txt') -Parent
            $text = "'caf$([char]0xE9)'`n"
            foreach ($entry in $Tree.GetEnumerator()) {
                $entryPath = Join-Path -Path $root -ChildPath $entry.Key
                $null = New-Item -Path (Split-Path -Path $entryPath -Parent) -ItemType Directory -Force
                $content = $entry.Value.Replace('<text>', $text)
                [System.IO.File]::WriteAllText($entryPath, $content, [System.Text.UTF8Encoding]::new($false))
            }

            $findings = @(& $complianceScript -Path (Join-Path -Path $root -ChildPath $File) -PassThru)

            @($findings | Where-Object { $_.RuleId -eq 'STY-36' }).Count | Should-Be 0
            # The string literal is still permitted, and the script read the file.
            @($findings | Where-Object { $_.RuleId -eq 'STY-06' }).Count | Should-Be 0
        }

        # VER-06 is about code that targets PowerShell 7. <commands> stands for two commands that
        # only Windows PowerShell has. The script reports one, and PSScriptAnalyzer the other.
        It 'Reports VER-06 for both commands when <Reason>' -ForEach @(
            @{
                Reason = 'nothing declares a target'
                File = 'Get-Fixture.ps1'
                Tree = @{
                    '.git' = ''
                    'Get-Fixture.ps1' = '<commands>'
                }
            }
            @{
                # A version without an edition is the least version, so the file also runs on 7.
                Reason = 'the file requires version 5.1 and names no edition'
                File = 'Get-Fixture.ps1'
                Tree = @{
                    '.git' = ''
                    'Get-Fixture.ps1' = "#requires -Version 5.1`n`n<commands>"
                }
            }
            @{
                Reason = 'the manifest beside it has the Desktop and the Core edition'
                File = 'Get-Fixture.ps1'
                Tree = @{
                    '.git' = ''
                    'Fixture.psd1' = ("@{ ModuleVersion = '1.0.0'; PowerShellVersion = '5.1'; " +
                        "CompatiblePSEditions = @('Desktop', 'Core') }")
                    'Get-Fixture.ps1' = '<commands>'
                }
            }
            @{
                Reason = 'the manifest beside it declares version 5.1 and no edition'
                File = 'Get-Fixture.ps1'
                Tree = @{
                    '.git' = ''
                    'Fixture.psd1' = "@{ ModuleVersion = '1.0.0'; PowerShellVersion = '5.1' }"
                    'Get-Fixture.ps1' = '<commands>'
                }
            }
            @{
                Reason = 'the editions of the manifest beside it are not a constant'
                File = 'Get-Fixture.ps1'
                Tree = @{
                    '.git' = ''
                    'Fixture.psd1' = "@{ ModuleVersion = '1.0.0'; CompatiblePSEditions = `$editions }"
                    'Get-Fixture.ps1' = '<commands>'
                }
            }
            @{
                Reason = 'the file requires the Core edition under a manifest for the Desktop edition'
                File = 'Get-Fixture.ps1'
                Tree = @{
                    '.git' = ''
                    'Fixture.psd1' = "@{ ModuleVersion = '1.0.0'; CompatiblePSEditions = @('Desktop') }"
                    'Get-Fixture.ps1' = "#requires -PSEdition Core`n`n<commands>"
                }
            }
            @{
                Reason = 'a script beside it requires version 5.1 and nothing names an edition'
                File = 'Get-Fixture.ps1'
                Tree = @{
                    '.git' = ''
                    'Main.ps1' = "#requires -Version 5.1`n`n'text'"
                    'Get-Fixture.ps1' = '<commands>'
                }
            }
            @{
                Reason = 'a script for 7.6 and a manifest for the Desktop edition are beside it'
                File = 'Get-Fixture.ps1'
                Tree = @{
                    '.git' = ''
                    'Fixture.psd1' = "@{ ModuleVersion = '1.0.0'; CompatiblePSEditions = @('Desktop') }"
                    'Build.ps1' = "#requires -Version 7.6`n`n'text'"
                    'Get-Fixture.ps1' = '<commands>'
                }
            }
            @{
                Reason = 'a script for 7.6 is between a script for 5.1 and a manifest for the Desktop edition'
                File = 'Tools/Run/Get-Fixture.ps1'
                Tree = @{
                    '.git' = ''
                    'Fixture.psd1' = "@{ ModuleVersion = '1.0.0'; CompatiblePSEditions = @('Desktop') }"
                    'Tools/Build.ps1' = "#requires -Version 7.6`n`n'text'"
                    'Tools/Run/Main.ps1' = "#requires -Version 5.1`n`n'text'"
                    'Tools/Run/Get-Fixture.ps1' = '<commands>'
                }
            }
            @{
                Reason = 'a manifest for version 5.1 without an edition is beside it and nothing names an edition'
                File = 'Public/Get-Fixture.ps1'
                Tree = @{
                    '.git' = ''
                    'Public/Fixture.psd1' = "@{ ModuleVersion = '1.0.0'; PowerShellVersion = '5.1' }"
                    'Public/Get-Fixture.ps1' = '<commands>'
                }
            }
            @{
                Reason = 'the file requires version 7.6 and the Desktop edition'
                File = 'Get-Fixture.ps1'
                Tree = @{
                    '.git' = ''
                    'Get-Fixture.ps1' = "#requires -Version 7.6`n#requires -PSEdition Desktop`n`n<commands>"
                }
            }
            @{
                Reason = 'the manifest beside it has version 7.6 and only the Desktop edition'
                File = 'Get-Fixture.ps1'
                Tree = @{
                    '.git' = ''
                    'Fixture.psd1' = ("@{ ModuleVersion = '1.0.0'; PowerShellVersion = '7.6'; " +
                        "CompatiblePSEditions = @('Desktop') }")
                    'Get-Fixture.ps1' = '<commands>'
                }
            }
            @{
                Reason = 'a script for 7.6 is beside it under a manifest for the Desktop edition'
                File = 'Tools/Get-Fixture.ps1'
                Tree = @{
                    '.git' = ''
                    'Fixture.psd1' = "@{ ModuleVersion = '1.0.0'; CompatiblePSEditions = @('Desktop') }"
                    'Tools/Build.ps1' = "#requires -Version 7.6`n`n'text'"
                    'Tools/Get-Fixture.ps1' = '<commands>'
                }
            }
        ) {
            $root = Split-Path -Path (& $newFixtureFile -Code '' -FileName 'root.txt') -Parent
            $commands = "$eventLogCode`nGet-WmiObject -Class Win32_Bios`n"
            foreach ($entry in $Tree.GetEnumerator()) {
                $entryPath = Join-Path -Path $root -ChildPath $entry.Key
                $null = New-Item -Path (Split-Path -Path $entryPath -Parent) -ItemType Directory -Force
                $content = $entry.Value.Replace('<commands>', $commands)
                [System.IO.File]::WriteAllText($entryPath, $content, [System.Text.UTF8Encoding]::new($false))
            }

            $findings = @(& $complianceScript -Path (Join-Path -Path $root -ChildPath $File) -PassThru |
                    Where-Object { $_.RuleId -eq 'VER-06' })

            $findings | Should-BeCollection -Count 2
            @($findings | ForEach-Object { $_.Source } | Sort-Object) |
                Should-BeCollection @('PSScriptAnalyzer', 'Standards')
        }

        It 'Reports VER-06 only for Send-MailMessage when <Reason>' -ForEach @(
            @{
                Reason = 'the file requires the Desktop edition'
                File = 'Get-Fixture.ps1'
                Tree = @{
                    '.git' = ''
                    'Get-Fixture.ps1' = "#requires -PSEdition Desktop`n`n<commands>"
                }
            }
            @{
                Reason = 'the manifest beside it has only the Desktop edition'
                File = 'Get-Fixture.ps1'
                Tree = @{
                    '.git' = ''
                    'Fixture.psd1' = ("@{ ModuleVersion = '1.0.0'; PowerShellVersion = '5.1'; " +
                        "CompatiblePSEditions = @('Desktop') }")
                    'Get-Fixture.ps1' = "#requires -Version 5.1`n`n<commands>"
                }
            }
            @{
                Reason = 'the manifest above it has only the Desktop edition'
                File = 'Public/Get-Fixture.ps1'
                Tree = @{
                    'Fixture.psd1' = "@{ ModuleVersion = '1.0.0'; CompatiblePSEditions = @('Desktop') }"
                    'Public/Get-Fixture.ps1' = '<commands>'
                }
            }
            @{
                Reason = 'a script for version 5.1 is beside it and the manifest has only the Desktop edition'
                File = 'Get-Fixture.ps1'
                Tree = @{
                    '.git' = ''
                    'Fixture.psd1' = "@{ ModuleVersion = '1.0.0'; CompatiblePSEditions = @('Desktop') }"
                    'Main.ps1' = "#requires -Version 5.1`n`n'text'"
                    'Get-Fixture.ps1' = '<commands>'
                }
            }
            @{
                Reason = 'the file requires version 5.1 and the manifest above it has only the Desktop edition'
                File = 'Public/Get-Fixture.ps1'
                Tree = @{
                    'Fixture.psd1' = "@{ ModuleVersion = '1.0.0'; CompatiblePSEditions = @('Desktop') }"
                    'Public/Get-Fixture.ps1' = "#requires -Version 5.1`n`n<commands>"
                }
            }
            @{
                Reason = 'the file and a script beside it require 5.1 under a manifest for the Desktop edition'
                File = 'Public/Get-Fixture.ps1'
                Tree = @{
                    'Fixture.psd1' = "@{ ModuleVersion = '1.0.0'; CompatiblePSEditions = @('Desktop') }"
                    'Public/Main.ps1' = "#requires -Version 5.1`n`n'text'"
                    'Public/Get-Fixture.ps1' = "#requires -Version 5.1`n`n<commands>"
                }
            }
            @{
                Reason = 'a script beside it requires version 5.1 under a manifest for the Desktop edition'
                File = 'Public/Get-Fixture.ps1'
                Tree = @{
                    'Fixture.psd1' = "@{ ModuleVersion = '1.0.0'; CompatiblePSEditions = @('Desktop') }"
                    'Public/Main.ps1' = "#requires -Version 5.1`n`n'text'"
                    'Public/Get-Fixture.ps1' = '<commands>'
                }
            }
            @{
                Reason = 'a manifest for version 5.1 and a script for the Desktop edition are beside it'
                File = 'Get-Fixture.ps1'
                Tree = @{
                    '.git' = ''
                    'Fixture.psd1' = "@{ ModuleVersion = '1.0.0'; PowerShellVersion = '5.1' }"
                    'Main.ps1' = "#requires -PSEdition Desktop`n`n'text'"
                    'Get-Fixture.ps1' = '<commands>'
                }
            }
            @{
                Reason = 'a script above it requires the Desktop edition'
                File = 'lib/Functions.ps1'
                Tree = @{
                    '.git' = ''
                    'Main.ps1' = "#requires -PSEdition Desktop`n`n. `"`$PSScriptRoot/lib/Functions.ps1`""
                    'lib/Functions.ps1' = '<commands>'
                }
            }
        ) {
            $root = Split-Path -Path (& $newFixtureFile -Code '' -FileName 'root.txt') -Parent
            $commands = ("$eventLogCode`nGet-WmiObject -Class Win32_Bios`n" +
                "Send-MailMessage -To 'a@example.com' -From 'b@example.com' -Subject 'text' -SmtpServer 'mail'`n")
            foreach ($entry in $Tree.GetEnumerator()) {
                $entryPath = Join-Path -Path $root -ChildPath $entry.Key
                $null = New-Item -Path (Split-Path -Path $entryPath -Parent) -ItemType Directory -Force
                $content = $entry.Value.Replace('<commands>', $commands)
                [System.IO.File]::WriteAllText($entryPath, $content, [System.Text.UTF8Encoding]::new($false))
            }

            $findings = @(& $complianceScript -Path (Join-Path -Path $root -ChildPath $File) -PassThru |
                    Where-Object { $_.RuleId -eq 'VER-06' })

            $findings | Should-BeCollection -Count 1
            $findings[0].Message | Should-BeLikeString 'Send-MailMessage*'
        }

        It 'Gives a finding the file, the line, a message, and its source' {
            $code = "`$first = 1`n`$items = [System.Collections.ArrayList]::new()`n`$first, `$items"
            $filePath = & $newFixtureFile -Code $code -FileName 'Fixture.ps1'

            $finding = @(& $complianceScript -Path $filePath -PassThru | Where-Object { $_.RuleId -eq 'STY-41' })

            $finding | Should-BeCollection -Count 1
            $finding[0] | Should-HaveType 'PowerShellStandards.Finding'
            $finding[0].File | Should-BeString $filePath
            $finding[0].Line | Should-Be 2
            $finding[0].Severity | Should-BeString 'Error'
            $finding[0].Source | Should-BeString 'Standards'
            $finding[0].Message | Should-MatchString 'ArrayList'
        }

        It 'Reports STY-07 with the severity Error when <Reason>' -ForEach @(
            @{
                Reason = 'a function has one blank line before it'
                Code = "`$count = 1`n`nfunction Get-One {`n    1`n}"
                Message = 'before the function'
            }
            @{
                Reason = 'a function has one blank line after it'
                Code = "function Get-One {`n    1`n}`n`nGet-One"
                Message = 'after the function'
            }
            @{
                Reason = 'two blank lines follow each other inside a function'
                Code = "function Get-One {`n    `$value = 1`n`n`n    `$value`n}"
                Message = 'inside'
            }
        ) {
            $filePath = & $newFixtureFile -Code $Code -FileName 'Fixture.ps1'

            $findings = @(& $complianceScript -Path $filePath -PassThru | Where-Object { $_.RuleId -eq 'STY-07' })

            $findings | Should-BeCollection -Count 1
            $findings[0].Message | Should-MatchString $Message
            $findings[0].Severity | Should-BeString 'Error'
        }

        It 'Gives a finding of PSScriptAnalyzer for <RuleId> the severity <Severity>' -ForEach @(
            # PSScriptAnalyzer reports the first with Information and the second with Warning.
            @{ RuleId = 'STY-05'; Severity = 'Error'; Code = "`$count = 1  `n`$count" }
            @{ RuleId = 'SEC-10'; Severity = 'Error'; Code = "Invoke-Expression -Command 'Get-Date'" }
            # STY-03 says SHOULD NOT, so the finding keeps the severity of PSScriptAnalyzer.
            @{ RuleId = 'STY-03'; Severity = 'Warning'; Code = "`$text = '$('a' * 120)'`n`$text" }
        ) {
            $filePath = & $newFixtureFile -Code $Code -FileName 'Fixture.ps1'

            $findings = @(& $complianceScript -Path $filePath -PassThru | Where-Object { $_.RuleId -eq $RuleId })

            $findings | Should-BeCollection -Count 1
            $findings[0].Source | Should-BeString 'PSScriptAnalyzer'
            $findings[0].Severity | Should-BeString $Severity
        }

        It 'Fails for a finding that PSScriptAnalyzer reports with Information for a requirement' {
            $filePath = & $newFixtureFile -Code "`$count = 1  `n`$count" -FileName 'Fixture.ps1'

            { & $complianceScript -Path $filePath -WarningAction SilentlyContinue 6>$null } |
                Should-Throw -ExceptionMessage '*1 finding(s) with severity Error or Warning*'
        }
    }

    Context 'When code is allowed' {
        It 'Does not report <RuleId> when <Reason>' -ForEach $allowedCases {
            $filePath = & $newFixtureFile -Code $Code -FileName $FileName

            $ruleIds = @(& $complianceScript -Path $filePath -PassThru | ForEach-Object { $_.RuleId })

            $ruleIds -contains $RuleId | Should-BeFalse
        }

        It 'Reports nothing for the function template' {
            $templatePath = Join-Path -Path $repositoryRoot -ChildPath 'standards/examples/Get-ConfigValue.ps1'

            $findings = @(& $complianceScript -Path $templatePath -PassThru)

            $findings.Count | Should-Be 0
        }
    }

    Context 'When another checkout is inside the folder' {
        BeforeEach {
            $rootPath = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid().ToString('N'))
            $worktreePath = Join-Path -Path $rootPath -ChildPath 'work'
            $similarPath = Join-Path -Path $rootPath -ChildPath 'work-notes'
            $null = New-Item -Path $worktreePath, $similarPath -ItemType Directory
            foreach ($checkoutPath in $rootPath, $worktreePath) {
                $null = New-Item -Path (Join-Path -Path $checkoutPath -ChildPath '.git') -ItemType File
            }
            $worktreeFile = Join-Path -Path $worktreePath -ChildPath 'Old.ps1'
            $similarFile = Join-Path -Path $similarPath -ChildPath 'New.ps1'
            Set-Content -LiteralPath $worktreeFile, $similarFile -Value $eventLogCode -Encoding ascii
        }

        It 'Leaves the checkout out and names it in a warning' {
            $output = @(& $complianceScript -Path $rootPath -PassThru 3>&1)
            $warnings = @($output | Where-Object { $_ -is [System.Management.Automation.WarningRecord] })
            $findings = @($output | Where-Object { $_ -isnot [System.Management.Automation.WarningRecord] })

            $findings.Count | Should-BeGreaterThan 0
            @($findings.File | Select-Object -Unique) -join '; ' | Should-BeString $similarFile
            $warnings | Should-BeCollection -Count 1
            $warnings[0].Message.Contains("'$worktreePath'") | Should-BeTrue
        }

        It 'Names the checkout in the error when nothing else is there to check' {
            Remove-Item -LiteralPath $similarFile
            $message = $null

            try {
                & $complianceScript -Path $rootPath -WarningAction SilentlyContinue
            } catch {
                $message = $_.Exception.Message
            }

            $message | Should-MatchString 'Nothing was checked'
            $message.Contains("'$worktreePath'") | Should-BeTrue
        }

        It 'Checks the checkout, without a warning, when it is the folder' {
            $output = @(& $complianceScript -Path $worktreePath -PassThru 3>&1)

            $output.Count | Should-BeGreaterThan 0
            @($output.File | Select-Object -Unique) -join '; ' | Should-BeString $worktreeFile
        }

        It 'Checks every clone in a folder that is not in a checkout, without a warning' {
            Remove-Item -LiteralPath (Join-Path -Path $rootPath -ChildPath '.git') -Force -ErrorAction Stop

            $output = @(& $complianceScript -Path $rootPath -PassThru 3>&1)

            @($output.File | Sort-Object -Unique) -join '; ' | Should-BeString "$similarFile; $worktreeFile"
        }

        It 'Goes on when a hidden folder cannot be <Refused>' -ForEach @(
            @{ Refused = 'listed'; Mode = '300' }
            @{ Refused = 'entered'; Mode = '600' }
            @{ Refused = 'listed or entered'; Mode = '000' }
        ) {
            $hiddenPath = Join-Path -Path $rootPath -ChildPath '.cache'
            $null = New-Item -Path $hiddenPath -ItemType Directory
            if ($Mode -ne '300') {
                $null = New-Item -Path (Join-Path -Path $hiddenPath -ChildPath '.git') -ItemType File
            }
            if ($IsWindows) {
                (Get-Item -LiteralPath $hiddenPath).Attributes = 'Directory, Hidden'
            }
            if (-not (& $setListAccess -Folder $hiddenPath -Deny -Mode $Mode)) {
                Set-ItResult -Skipped -Because 'this user or system cannot have such a folder'
                return
            }

            try {
                $findings = @(& $complianceScript -Path $rootPath -PassThru -WarningAction SilentlyContinue)
            } finally {
                $null = & $setListAccess -Folder $hiddenPath -Mode $Mode
            }

            @($findings.File | Select-Object -Unique) -join '; ' | Should-BeString $similarFile
        }
    }

    Context 'When a comment records an exception' {
        It 'Reports the finding as a recorded exception with its reason, and does not fail' {
            $comment = '        # Exception to ERR-11: a scheduled script must end here.'
            $code = & $newExceptionCode -LinesAbove $comment
            $filePath = & $newFixtureFile -Code $code -FileName 'Fixture.ps1'

            $findings = @(& $complianceScript -Path $filePath)

            $findings | Should-BeCollection -Count 1
            $findings[0].RuleId | Should-BeString 'ERR-11'
            $findings[0].Severity | Should-BeString 'Information'
            $findings[0].Message | Should-BeLikeString 'Recorded exception: a scheduled script must end here. | *'
        }

        It 'Reads a reason that runs over several comment lines' {
            $comments = @(
                '        # Exception to ERR-11: a scheduled script must end here,'
                '        # which the form of ERR-10 does not do.'
            )
            $code = & $newExceptionCode -LinesAbove $comments
            $filePath = & $newFixtureFile -Code $code -FileName 'Fixture.ps1'

            $findings = @(& $complianceScript -Path $filePath -PassThru)

            $findings | Should-BeCollection -Count 1
            $findings[0].Severity | Should-BeString 'Information'
            $findings[0].Message | Should-BeLikeString '*must end here, which the form of ERR-10 does not do. | *'
        }

        It 'Accepts an exception to TST-19 above <Form>' -ForEach @(
            @{
                Form = 'a call on one line'
                FileName = 'Get-Thing.Tests.ps1'
                Call = @("        `$output = Get-Thing -Name 'alpha' -ErrorAction SilentlyContinue")
            }
            @{
                Form = 'a call that is piped to on the next line'
                FileName = 'Get-Thing.Tests.ps1'
                Call = @(
                    "        `$output = 'alpha', 'beta' |"
                    '            Get-Thing -ErrorAction SilentlyContinue'
                )
            }
            @{
                Form = 'a call on its own line inside @( )'
                FileName = 'Get-Thing.Tests.ps1'
                Call = @(
                    '        $output = @('
                    "            Get-Thing -Name 'alpha' -ErrorAction SilentlyContinue *>&1"
                    '        )'
                )
            }
            @{
                Form = 'a call on its own line inside $( )'
                FileName = 'Get-Thing.Tests.ps1'
                Call = @(
                    '        $output = $('
                    "            Get-Thing -Name 'alpha' -ErrorAction SilentlyContinue"
                    '        )'
                )
            }
            @{
                Form = 'a silent call in a test file with another name'
                FileName = 'Invoke-Report.Tests.ps1'
                Call = @("        `$output = Get-Thing -Name 'alpha' -ErrorAction SilentlyContinue")
            }
        ) {
            $code = @(
                "Describe 'Get-Thing' {"
                "    It 'Gives a caller who asked for silence nothing' {"
                '        # Exception to TST-19: the test asserts what a silent caller receives.'
                $Call
                '        $output | Should-BeNull'
                '    }'
                '}'
            ) -join "`n"
            $filePath = & $newFixtureFile -Code $code -FileName $FileName

            $findings = @(& $complianceScript -Path $filePath -PassThru |
                    Where-Object -Property Source -EQ -Value 'Standards')

            $findings | Should-BeCollection -Count 1
            $findings[0].RuleId | Should-BeString 'TST-19'
            $findings[0].Severity | Should-BeString 'Information'
            $findings[0].Line | Should-Be 4
            $expectedMessage = 'Recorded exception: the test asserts what a silent caller receives. | *'
            $findings[0].Message | Should-BeLikeString $expectedMessage
        }

        It 'Reports an exception to TST-19 above a call that is not silent' {
            $code = @(
                "Describe 'Invoke-Report' {"
                "    It 'Goes on' {"
                '        # Exception to TST-19: nothing below is silent.'
                "        `$output = Get-Thing -Name 'alpha' -ErrorAction Continue"
                '    }'
                '}'
            ) -join "`n"
            $filePath = & $newFixtureFile -Code $code -FileName 'Invoke-Report.Tests.ps1'

            $findings = @(& $complianceScript -Path $filePath -PassThru |
                    Where-Object -Property Source -EQ -Value 'Standards')

            $findings | Should-BeCollection -Count 1
            $findings[0].RuleId | Should-BeString 'DOC-22'
            $findings[0].Severity | Should-BeString 'Warning'
        }

        It 'Accepts the comment at the end of the line' {
            $code = & $newExceptionCode -Suffix ' # Exception to ERR-11: a scheduled script must end here.'
            $filePath = & $newFixtureFile -Code $code -FileName 'Fixture.ps1'

            $findings = @(& $complianceScript -Path $filePath -PassThru)

            $findings | Should-BeCollection -Count 1
            $findings[0].Severity | Should-BeString 'Information'
        }

        It 'Keeps the finding and reports DOC-22 when the comment gives no reason' {
            $code = & $newExceptionCode -LinesAbove '        # Exception to ERR-11:'
            $filePath = & $newFixtureFile -Code $code -FileName 'Fixture.ps1'

            $findings = @(& $complianceScript -Path $filePath -PassThru)
            $errors = @($findings | Where-Object { $_.Severity -eq 'Error' } | ForEach-Object { $_.RuleId })

            $errors | Should-BeCollection -Count 2
            $errors -contains 'ERR-11' | Should-BeTrue
            $errors -contains 'DOC-22' | Should-BeTrue
            { & $complianceScript -Path $filePath } | Should-Throw -ExceptionMessage '*finding(s) with severity*'
        }

        It 'Keeps the finding and reports DOC-22 when <Reason>' -ForEach @(
            @{
                Reason = 'a blank line separates the comment from the statement'
                LinesAbove = @('        # Exception to ERR-11: a scheduled script must end here.', '')
            }
            @{
                Reason = 'the comment names another rule that the script checks'
                LinesAbove = @('        # Exception to ERR-21: the reason does not matter here.')
            }
        ) {
            $code = & $newExceptionCode -LinesAbove $LinesAbove
            $filePath = & $newFixtureFile -Code $code -FileName 'Fixture.ps1'

            $findings = @(& $complianceScript -Path $filePath -PassThru)
            $kept = @($findings | Where-Object { $_.RuleId -eq 'ERR-11' })
            $unused = @($findings | Where-Object { $_.RuleId -eq 'DOC-22' })

            $kept | Should-BeCollection -Count 1
            $kept[0].Severity | Should-BeString 'Error'
            $unused | Should-BeCollection -Count 1
            $unused[0].Severity | Should-BeString 'Warning'
            $unused[0].Message | Should-BeLikeString '*excuses nothing*'
        }

        It 'Accepts a rule ID and a marker written in lower case' {
            $comment = '        # exception to err-11: a scheduled script must end here.'
            $code = & $newExceptionCode -LinesAbove $comment
            $filePath = & $newFixtureFile -Code $code -FileName 'Fixture.ps1'

            $findings = @(& $complianceScript -Path $filePath)

            $findings | Should-BeCollection -Count 1
            $findings[0].RuleId | Should-BeString 'ERR-11'
            $findings[0].Severity | Should-BeString 'Information'
        }

        It 'Keeps the finding and reports DOC-22 when the comment has <Reason>' -ForEach @(
            @{ Reason = 'no colon'; Comment = '# Exception to ERR-11 the script must end here.' }
            @{ Reason = 'no hyphen in the rule ID'; Comment = '# Exception to ERR11: the script must end here.' }
        ) {
            $code = & $newExceptionCode -LinesAbove "        $Comment"
            $filePath = & $newFixtureFile -Code $code -FileName 'Fixture.ps1'

            $findings = @(& $complianceScript -Path $filePath -PassThru)
            $kept = @($findings | Where-Object { $_.RuleId -eq 'ERR-11' })
            $malformed = @($findings | Where-Object { $_.RuleId -eq 'DOC-22' })

            $kept | Should-BeCollection -Count 1
            $kept[0].Severity | Should-BeString 'Error'
            $malformed | Should-BeCollection -Count 1
            $malformed[0].Severity | Should-BeString 'Warning'
            $malformed[0].Message | Should-BeLikeString '*is not in the form*'
        }

        It 'Does not let a comment excuse <RuleId>, and reports the comment' -ForEach @(
            @{
                RuleId = 'SEC-01'
                Code = "# Exception to SEC-01: test data.`n`$apiToken = 'abc123def456'`n`$apiToken"
            }
            @{
                RuleId = 'SEC-09'
                Code = "# Exception to SEC-09: an internal service.`nInvoke-RestMethod -Uri `$uri -Token `$token"
            }
        ) {
            $filePath = & $newFixtureFile -Code $Code -FileName 'Fixture.ps1'

            $findings = @(& $complianceScript -Path $filePath -PassThru)
            $kept = @($findings | Where-Object { $_.RuleId -eq $RuleId })
            $refused = @($findings | Where-Object { $_.RuleId -eq 'DOC-22' })

            $kept | Should-BeCollection -Count 1
            $kept[0].Severity | Should-BeString 'Error'
            $kept[0].Message | Should-NotBeLikeString 'Recorded exception*'
            $refused | Should-BeCollection -Count 1
            $refused[0].Severity | Should-BeString 'Error'
            $refused[0].Message | Should-BeLikeString "*cannot excuse a security rule*$RuleId*"
            { & $complianceScript -Path $filePath } | Should-Throw -ExceptionMessage '*finding(s) with severity*'
        }

        It 'Reports a comment for a security rule that the script does not check' {
            $code = "# Exception to SEC-14: the device has a self-signed certificate.`n'text'"
            $filePath = & $newFixtureFile -Code $code -FileName 'Fixture.ps1'

            $findings = @(& $complianceScript -Path $filePath -PassThru)

            $findings | Should-BeCollection -Count 1
            $findings[0].RuleId | Should-BeString 'DOC-22'
            $findings[0].Severity | Should-BeString 'Error'
        }

        It 'Leaves a comment for a rule that the script cannot check to a reader' {
            $code = "# Exception to FUN-11: the caller needs the whole list at once.`n'text'"
            $filePath = & $newFixtureFile -Code $code -FileName 'Fixture.ps1'

            $findings = @(& $complianceScript -Path $filePath)

            $findings.Count | Should-Be 0
        }

        It 'Does not excuse a finding of PSScriptAnalyzer' {
            $code = "# Exception to VER-06: the report needs the old class.`nGet-WmiObject -Class Win32_Bios"
            $filePath = & $newFixtureFile -Code $code -FileName 'Fixture.ps1'

            $findings = @(& $complianceScript -Path $filePath -PassThru | Where-Object { $_.RuleId -eq 'VER-06' })

            $findings | Should-BeCollection -Count 1
            $findings[0].Source | Should-BeString 'PSScriptAnalyzer'
            $findings[0].Severity | Should-NotBe 'Information'
        }

        It 'Lists every rule that its own checks report as one whose exception it can check' {
            $scriptText = [System.IO.File]::ReadAllText($complianceScript)
            $reported = [regex]::Matches($scriptText, "issues\.Add\(@\('(?<id>[A-Z]{3}-\d{2})'") |
                ForEach-Object { $_.Groups['id'].Value } |
                Where-Object { $_ -ne 'DOC-22' } |
                Sort-Object -Unique
            $listPattern = '(?s)\$rulesThisScriptChecks = @\((?<list>.*?)\r?\n\)'
            $listText = [regex]::Match($scriptText, $listPattern).Groups['list'].Value
            $listed = [regex]::Matches($listText, "'(?<id>[A-Z]{3}-\d{2})'") |
                ForEach-Object { $_.Groups['id'].Value } |
                Sort-Object -Unique

            ($listed -join ',') | Should-BeString ($reported -join ',')
        }
    }

    Context 'Failing and passing' {
        It 'Fails after reporting when a finding is an error' {
            $filePath = & $newFixtureFile -Code $eventLogCode -FileName 'Fixture.ps1'

            { & $complianceScript -Path $filePath } | Should-Throw -ExceptionMessage '*finding(s) with severity*'
        }

        It 'Does not fail when nothing is found' {
            $filePath = & $newFixtureFile -Code "'text'" -FileName 'Fixture.ps1'

            $findings = @(& $complianceScript -Path $filePath)

            $findings.Count | Should-Be 0
        }

        It 'Reports SEC-09 without failing when the redirect limit of a request with a token is a variable' {
            $code = "Invoke-RestMethod -Uri 'https://api.example.com' -Token `$token -MaximumRedirection `$limit"
            $filePath = & $newFixtureFile -Code $code -FileName 'Fixture.ps1'

            $findings = @(& $complianceScript -Path $filePath | Where-Object { $_.RuleId -eq 'SEC-09' })

            $findings | Should-BeCollection -Count 1
            $findings[0].Severity | Should-BeString 'Information'
            $findings[0].Message | Should-MatchString 'not a number'
        }

        It 'Checks every PowerShell file under a folder' {
            $firstPath = & $newFixtureFile -Code $eventLogCode -FileName 'First.ps1'
            $folder = Split-Path -Path $firstPath -Parent
            $secondPath = Join-Path -Path $folder -ChildPath 'Second.psm1'
            Set-Content -LiteralPath $secondPath -Value "`$ErrorActionPreference = 'Stop'" -Encoding ascii

            $ruleIds = @(& $complianceScript -Path $folder -PassThru | ForEach-Object { $_.RuleId })

            $ruleIds -contains 'VER-06' | Should-BeTrue
            $ruleIds -contains 'ERR-02' | Should-BeTrue
        }

        It 'Leaves out test files when -ExcludeTests is given' {
            $testPath = & $newFixtureFile -Code $eventLogCode -FileName 'Sample.Tests.ps1'
            $cleanPath = Join-Path -Path (Split-Path -Path $testPath -Parent) -ChildPath 'Clean.ps1'
            $folder = Split-Path -Path $testPath -Parent
            Set-Content -LiteralPath $cleanPath -Value "'text'" -Encoding ascii

            $findings = @(& $complianceScript -Path $folder -ExcludeTests -PassThru)

            $findings.Count | Should-Be 0
        }

        It 'Fails when there is nothing to check' {
            $folder = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid().ToString('N'))
            $null = New-Item -Path $folder -ItemType Directory

            { & $complianceScript -Path $folder } | Should-Throw -ExceptionMessage '*Nothing was checked*'
        }

        It 'Fails when the settings file does not exist' {
            $filePath = & $newFixtureFile -Code "'text'" -FileName 'Fixture.ps1'
            $missingSettings = Join-Path -Path $TestDrive -ChildPath 'absent.psd1'

            { & $complianceScript -Path $filePath -SettingsPath $missingSettings } |
                Should-Throw -ExceptionMessage '*does not exist*'
        }
    }
}

Describe 'The repository''s own PowerShell files' -Tag 'Integration' {
    It 'Pass the compliance check in <Folder>' -ForEach @(
        @{ Folder = 'Tools' }
        @{ Folder = 'standards' }
        @{ Folder = 'Templates' }
        @{ Folder = 'powershell-standards/Examples' }
    ) {
        $folderPath = Join-Path -Path $repositoryRoot -ChildPath $Folder

        # Test-QualityGates.ps1 breaks the rules on purpose, to give the quality gates something to
        # catch. The script lists a recorded exception with the severity Information, and it is not
        # a failure (DOC-22).
        $findings = @(& $complianceScript -Path $folderPath -PassThru |
                Where-Object { (Split-Path -Path $_.File -Leaf) -ne 'Test-QualityGates.ps1' } |
                Where-Object -Property Severity -NE -Value 'Information')
        $summary = $findings | ForEach-Object { "$(Split-Path -Path $_.File -Leaf):$($_.Line) $($_.RuleId)" }

        @($summary) -join '; ' | Should-BeString ''
    }
}
