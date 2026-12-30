#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    $repositoryRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
    $updateScript = Join-Path -Path $repositoryRoot -ChildPath 'Tools/Update-WritingProfileBaseline.ps1'
    $profileScript = Join-Path -Path $repositoryRoot -ChildPath 'Tools/Test-WritingProfile.ps1'
}

Describe 'Update-WritingProfileBaseline.ps1' -Tag 'Unit', 'Tools' {
    BeforeEach {
        $root = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid().ToString('N'))
        $baselinePath = Join-Path -Path $root -ChildPath 'Tools/WritingProfileBaseline.psd1'
        $writingPath = Join-Path -Path $root -ChildPath 'Documentation/Writing'
        $null = New-Item -Path $writingPath, (Join-Path -Path $root -ChildPath 'Tools') -ItemType Directory -Force
        $profilePath = Join-Path -Path $writingPath -ChildPath 'writing-profile.md'
        $glossary = "### Words to replace`n| ensure | make sure that |"
        Set-Content -LiteralPath $profilePath -Value $glossary -Encoding utf8
        $readmePath = Join-Path -Path $root -ChildPath 'README.md'
        $otherPath = Join-Path -Path $root -ChildPath 'it''s.md'
        Set-Content -LiteralPath $readmePath -Value 'Behaviour; behaviour.' -Encoding utf8
        Set-Content -LiteralPath $otherPath -Value 'One; two.' -Encoding utf8
    }

    It 'Creates a baseline that the check passes with, sorted and with LF line endings' {
        & $updateScript -RepositoryRoot $root

        $text = [System.IO.File]::ReadAllText($baselinePath)
        $baseline = Import-PowerShellDataFile -LiteralPath $baselinePath
        $baseline.Keys | Should-BeCollection -Count 2
        $baseline['README.md']['BritishSpelling'] | Should-Be 2
        $baseline['README.md']['Semicolon'] | Should-Be 1
        $baseline['it''s.md']['Semicolon'] | Should-Be 1
        $text.Contains("`r") | Should-BeFalse
        $text.IndexOf('README.md') | Should-BeLessThan $text.IndexOf('it''''s.md')
        @(& $profileScript -RepositoryRoot $root).Count | Should-Be 0
    }

    It 'Writes the baseline again when the file differs only by a soft hyphen' {
        # -cne takes the two texts as equal (STY-24), so the comparison has to be ordinal.
        & $updateScript -RepositoryRoot $root
        $text = [System.IO.File]::ReadAllText($baselinePath)
        $editedText = $text.Insert($text.IndexOf('number of findings') + 1, [string][char]0xAD)
        [System.IO.File]::WriteAllText($baselinePath, $editedText, [System.Text.UTF8Encoding]::new($false))

        & $updateScript -RepositoryRoot $root

        [string]::Equals([System.IO.File]::ReadAllText($baselinePath), $text, [System.StringComparison]::Ordinal) |
            Should-BeTrue
    }

    It 'Lowers a count, and removes a count that is zero and a file that is gone' {
        & $updateScript -RepositoryRoot $root
        Set-Content -LiteralPath $readmePath -Value 'Behaviour.' -Encoding utf8
        Remove-Item -LiteralPath $otherPath

        & $updateScript -RepositoryRoot $root

        $baseline = Import-PowerShellDataFile -LiteralPath $baselinePath
        $baseline.Keys | Should-BeCollection -Count 1
        $baseline['README.md'].Keys | Should-BeCollection -Count 1
        $baseline['README.md']['BritishSpelling'] | Should-Be 1
    }

    It 'Does not raise a count, and warns' {
        & $updateScript -RepositoryRoot $root
        $before = [System.IO.File]::ReadAllText($baselinePath)
        Set-Content -LiteralPath $readmePath -Value 'Behaviour; behaviour behaviour. Don''t.' -Encoding utf8

        $warnings = @(& $updateScript -RepositoryRoot $root 3>&1)

        $warnings | Should-BeCollection -Count 2
        "$($warnings -join ' ')" | Should-BeLikeString '*README.md has 3 findings of BritishSpelling*permits 2*'
        "$($warnings -join ' ')" | Should-BeLikeString '*README.md has 1 findings of Contraction*permits 0*'
        $after = [System.IO.File]::ReadAllText($baselinePath)
        $after | Should-BeString $before -CaseSensitive
        [string]::Equals($after, $before, [System.StringComparison]::Ordinal) | Should-BeTrue
    }

    It 'Writes nothing with -WhatIf' {
        & $updateScript -RepositoryRoot $root -WhatIf

        Test-Path -LiteralPath $baselinePath | Should-BeFalse
    }

    It 'Writes the baseline to the path that the caller names' {
        $otherBaseline = Join-Path -Path $root -ChildPath 'other.psd1'

        & $updateScript -RepositoryRoot $root -BaselinePath $otherBaseline

        Test-Path -LiteralPath $baselinePath | Should-BeFalse
        @(& $profileScript -RepositoryRoot $root -BaselinePath $otherBaseline).Count | Should-Be 0
    }
}
