#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    $moduleRoot = Split-Path -Path $PSScriptRoot -Parent
    $loadedCopies = @(Get-Module -Name ModuleName)
    if ($loadedCopies.Count -ne 1 -or $loadedCopies[0].ModuleBase -ne $moduleRoot) {
        # The copy in this folder is the code under test, and it has to be the only one loaded.
        $loadedCopies | Remove-Module -Force
        Import-Module -Name (Join-Path -Path $moduleRoot -ChildPath 'ModuleName.psd1')
    }
}

# Import-TemplateSetting is private, so the tests reach it with InModuleScope.

Describe 'Import-TemplateSetting' -Tag 'Integration' {
    It 'Returns the content of the settings file that ships with the module' {
        InModuleScope ModuleName {
            $settings = Import-TemplateSetting

            $settings | Should-HaveType ([hashtable])
            $settings['Environments'] | Should-HaveType ([hashtable])
            $settings['Environments'].ContainsKey('Production') | Should-BeTrue
        }
    }

    It 'Reads the file from the Configuration folder of the module' {
        $configurationFolder = Join-Path -Path $moduleRoot -ChildPath 'Configuration'
        $expectedPath = Join-Path -Path $configurationFolder -ChildPath 'DefaultConfiguration.psd1'

        InModuleScope ModuleName -Parameters @{ ExpectedPath = $expectedPath } {
            Mock -CommandName Import-PowerShellDataFile -MockWith { @{} }

            $null = Import-TemplateSetting

            # The function reads one file, so a call for any other path fails the count (TST-22).
            Should-Invoke -CommandName Import-PowerShellDataFile -Times 1 -Exactly -ExclusiveFilter {
                $LiteralPath -eq $ExpectedPath
            }
        }
    }

    It 'Throws the error that reading the file raised' {
        InModuleScope ModuleName {
            Mock -CommandName Import-PowerShellDataFile -MockWith {
                throw [System.IO.FileNotFoundException]::new('The settings file was not found.')
            }

            { Import-TemplateSetting } | Should-Throw -ExceptionType ([System.IO.FileNotFoundException])
        }
    }
}
