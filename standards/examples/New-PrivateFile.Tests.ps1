#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.2.0' }

BeforeDiscovery {
    $onWindows = $PSVersionTable.PSVersion.Major -lt 6 -or $IsWindows
}

BeforeAll {
    . (Join-Path -Path $PSScriptRoot -ChildPath 'New-PrivateFile.ps1')

    $onWindows = $PSVersionTable.PSVersion.Major -lt 6 -or $IsWindows

    # Describes who has access to a file in one string, so that one assertion reads the same on
    # every platform: the single entry of the access list on Windows, the file mode elsewhere.
    function Get-TestFileAccess {
        [CmdletBinding()]
        [OutputType([string])]
        param(
            [Parameter(Mandatory)]
            [string]$LiteralPath
        )

        if ($PSVersionTable.PSVersion.Major -lt 6 -or $IsWindows) {
            $security = Get-Acl -LiteralPath $LiteralPath
            $sid = [System.Security.Principal.SecurityIdentifier]
            $entries = foreach ($rule in $security.GetAccessRules($true, $true, $sid)) {
                '{0}={1}/{2}' -f $rule.IdentityReference.Value, $rule.FileSystemRights, $rule.AccessControlType
            }
            'protected={0}; {1}' -f $security.AreAccessRulesProtected, (@($entries) -join '; ')
        } else {
            [string][System.IO.File]::GetUnixFileMode($LiteralPath)
        }
    }

    if ($onWindows) {
        $currentUser = [System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value
        $expectedAccess = "protected=True; $currentUser=FullControl/Allow"
    } else {
        $expectedAccess = 'UserRead, UserWrite'
    }
}

Describe 'New-PrivateFile' -Tag 'Unit', 'Public' {
    BeforeEach {
        $storePath = Join-Path -Path $TestDrive -ChildPath ('store-{0}.xml' -f [guid]::NewGuid())
    }

    Context 'Parameter Validation' {
        It 'Declares LiteralPath as a mandatory string' {
            Get-Command -Name New-PrivateFile |
                Should-HaveParameter -ParameterName 'LiteralPath' -Type ([string]) -Mandatory
        }
    }

    Context 'Core Functionality' {
        It 'Creates an empty file that only the current user has access to' {
            $result = New-PrivateFile -LiteralPath $storePath

            $result | Should-Be $storePath
            (Get-Item -LiteralPath $storePath).Length | Should-Be 0
            Get-TestFileAccess -LiteralPath $storePath | Should-Be $expectedAccess
        }

        It 'Gives the folder''s permissions to a file that is created without it' {
            # The reason the function exists: a new file is open to more than the current user.
            Set-Content -LiteralPath $storePath -Value 'plain' -Encoding ascii

            Get-TestFileAccess -LiteralPath $storePath | Should-NotBe $expectedAccess
        }

        It 'Restricts a file that is already there and keeps its content' {
            Set-Content -LiteralPath $storePath -Value 'kept' -Encoding ascii

            $null = New-PrivateFile -LiteralPath $storePath

            (Get-Content -LiteralPath $storePath -Raw).Trim() | Should-Be 'kept'
            Get-TestFileAccess -LiteralPath $storePath | Should-Be $expectedAccess
        }

        It 'Keeps the access when <Writer> writes the secret afterwards' -ForEach @(
            @{ Writer = 'Export-Clixml' }
            @{ Writer = 'Set-Content' }
            @{ Writer = 'WriteAllText' }
        ) {
            $null = New-PrivateFile -LiteralPath $storePath
            $text = [guid]::NewGuid().ToString()

            switch ($Writer) {
                'Export-Clixml' { $text | Export-Clixml -LiteralPath $storePath }
                'Set-Content' { Set-Content -LiteralPath $storePath -Value $text -Encoding ascii }
                'WriteAllText' { [System.IO.File]::WriteAllText($storePath, $text) }
            }

            (Get-Content -LiteralPath $storePath -Raw) | Should-MatchString ([regex]::Escape($text))
            Get-TestFileAccess -LiteralPath $storePath | Should-Be $expectedAccess
        }

        It 'Creates nothing under -WhatIf' {
            $result = New-PrivateFile -LiteralPath $storePath -WhatIf

            $result | Should-BeNull
            Test-Path -LiteralPath $storePath | Should-BeFalse
        }
    }

    Context 'Error Handling' {
        It 'Throws and leaves no file when the folder does not exist' {
            $missingFolder = Join-Path -Path $TestDrive -ChildPath 'absent'
            $missingPath = Join-Path -Path $missingFolder -ChildPath 'store.xml'

            # The failure of the .NET call arrives wrapped in a MethodInvocationException.
            { New-PrivateFile -LiteralPath $missingPath } |
                Should-Throw -ExceptionType ([System.Management.Automation.MethodInvocationException])
            Test-Path -LiteralPath $missingPath | Should-BeFalse
        }
    }

    Context 'What Export-Clixml writes for a credential' {
        BeforeEach {
            $null = New-PrivateFile -LiteralPath $storePath
            $password = [guid]::NewGuid().ToString()
            $securePassword = ConvertTo-SecureString -String $password -AsPlainText -Force
            [PSCredential]::new('store-user', $securePassword) | Export-Clixml -LiteralPath $storePath
            $fileText = Get-Content -LiteralPath $storePath -Raw
            # The password as the hexadecimal digits of its UTF-16 bytes, which is how a
            # SecureString is written where it is not encrypted.
            $passwordBytes = [System.Text.Encoding]::Unicode.GetBytes($password)
            $encodedPassword = -join ($passwordBytes | ForEach-Object { $_.ToString('x2') })
        }

        It 'Returns the password to the same user' {
            $restored = Import-Clixml -LiteralPath $storePath

            $restored.GetNetworkCredential().Password | Should-Be $password
        }

        It 'Encrypts the password on Windows' -Skip:(-not $onWindows) {
            $fileText | Should-NotMatchString ([regex]::Escape($password))
            $fileText | Should-NotMatchString $encodedPassword
        }

        It 'Only encodes the password on Linux and macOS' -Skip:$onWindows {
            $fileText | Should-MatchString $encodedPassword
        }
    }
}
