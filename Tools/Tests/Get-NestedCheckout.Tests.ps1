#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeDiscovery {
    $hasGit = $null -ne (Get-Command -Name git -CommandType Application -ErrorAction SilentlyContinue)
}

BeforeAll {
    $toolsPath = Split-Path -Path $PSScriptRoot -Parent
    $nestedCheckoutScript = Join-Path -Path $toolsPath -ChildPath 'Get-NestedCheckout.ps1'

    # Makes a folder below the root and gives it a .git file, as a worktree has, or a .git folder,
    # as a clone has. Returns the full path of the folder.
    $newCheckout = {
        param([string]$Root, [string]$ChildPath, [string]$ItemType)
        $folder = Join-Path -Path $Root -ChildPath $ChildPath
        $null = New-Item -Path $folder -ItemType Directory -Force
        $null = New-Item -Path (Join-Path -Path $folder -ChildPath '.git') -ItemType $ItemType
        (Get-Item -LiteralPath $folder -Force).FullName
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

    # Runs git and fails the test when git reports an error.
    $invokeGit = {
        param([string[]]$Argument)
        $output = & git @Argument 2>&1
        if ($LASTEXITCODE -ne 0) {
            throw "git $($Argument -join ' ') ended with exit code ${LASTEXITCODE}: $output"
        }
    }
}

Describe 'Get-NestedCheckout.ps1' -Tag 'Unit' {
    BeforeEach {
        $rootPath = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid().ToString('N'))
        $null = New-Item -Path (Join-Path -Path $rootPath -ChildPath '.git') -ItemType File -Force
    }

    It 'Returns a folder whose .git item is a <ItemType>, at the path <ChildPath>' -ForEach @(
        @{ ItemType = 'File'; ChildPath = 'work' }
        @{ ItemType = 'File'; ChildPath = '.claude/worktrees/one' }
        @{ ItemType = 'Directory'; ChildPath = 'vendor/clone' }
        @{ ItemType = 'File'; ChildPath = 'work [1]' }
    ) {
        $expected = & $newCheckout -Root $rootPath -ChildPath $ChildPath -ItemType $ItemType

        $result = @(& $nestedCheckoutScript -Path $rootPath)

        $result | Should-BeCollection -Count 1
        $result[0] | Should-BeString $expected
    }

    It 'Finds a checkout below a hidden folder' {
        $expected = & $newCheckout -Root $rootPath -ChildPath '.hidden/one' -ItemType File
        if ($IsWindows) {
            # The period at the start of the name hides the folder on Linux and macOS only.
            $hiddenFolder = Get-Item -LiteralPath (Join-Path -Path $rootPath -ChildPath '.hidden')
            $hiddenFolder.Attributes = $hiddenFolder.Attributes -bor [System.IO.FileAttributes]::Hidden
        }

        @(& $nestedCheckoutScript -Path $rootPath) -join '; ' | Should-BeString $expected
    }

    It 'Does not return the folder itself when it is a checkout' {
        $null = New-Item -Path (Join-Path -Path $rootPath -ChildPath 'src') -ItemType Directory

        @(& $nestedCheckoutScript -Path $rootPath).Count | Should-Be 0
    }

    It 'Returns a checkout below a folder of a checkout' {
        $expected = & $newCheckout -Root $rootPath -ChildPath 'src/clone' -ItemType Directory
        $sourcePath = Join-Path -Path $rootPath -ChildPath 'src'

        @(& $nestedCheckoutScript -Path $sourcePath) -join '; ' | Should-BeString $expected
    }

    It 'Returns nothing for a folder of clones that is not in a checkout' {
        Remove-Item -LiteralPath (Join-Path -Path $rootPath -ChildPath '.git') -Force -ErrorAction Stop
        $null = & $newCheckout -Root $rootPath -ChildPath 'first' -ItemType Directory
        $null = & $newCheckout -Root $rootPath -ChildPath 'second' -ItemType Directory

        @(& $nestedCheckoutScript -Path $rootPath).Count | Should-Be 0
    }

    It 'Does not return a checkout inside another one that it returns' {
        $expected = & $newCheckout -Root $rootPath -ChildPath 'outer' -ItemType Directory
        $null = & $newCheckout -Root $rootPath -ChildPath 'outer/inner' -ItemType Directory

        @(& $nestedCheckoutScript -Path $rootPath) -join '; ' | Should-BeString $expected
    }

    It 'Does not search the .git folder' {
        Remove-Item -LiteralPath (Join-Path -Path $rootPath -ChildPath '.git') -Force -ErrorAction Stop
        $null = & $newCheckout -Root $rootPath -ChildPath '.git/modules/one' -ItemType File

        @(& $nestedCheckoutScript -Path $rootPath).Count | Should-Be 0
    }

    It 'Does not follow a link to a folder' {
        $targetPath = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid().ToString('N'))
        $null = & $newCheckout -Root $targetPath -ChildPath 'one' -ItemType File
        $linkType = if ($IsWindows) { 'Junction' } else { 'SymbolicLink' }
        $linkPath = Join-Path -Path $rootPath -ChildPath 'link'
        $link = New-Item -Path $linkPath -ItemType $linkType -Value $targetPath

        try {
            $result = @(& $nestedCheckoutScript -Path $rootPath)
            # The checkout can be reached through the link, so an empty result is not an accident.
            $viaLink = Test-Path -LiteralPath (Join-Path -Path $linkPath -ChildPath 'one/.git')
        } finally {
            $link.Delete()
        }

        $viaLink | Should-BeTrue
        $result.Count | Should-Be 0
    }

    It 'Warns about a folder that cannot be <Refused>, and goes on' -ForEach @(
        @{ Refused = 'listed'; Mode = '300' }
        @{ Refused = 'entered'; Mode = '600' }
        @{ Refused = 'listed or entered'; Mode = '000' }
    ) {
        $expected = & $newCheckout -Root $rootPath -ChildPath 'work' -ItemType File
        $lockedPath = Join-Path -Path $rootPath -ChildPath 'locked'
        $null = New-Item -Path $lockedPath -ItemType Directory
        if ($Mode -ne '300') {
            $null = New-Item -Path (Join-Path -Path $lockedPath -ChildPath '.git') -ItemType File
        }
        if (-not (& $setListAccess -Folder $lockedPath -Deny -Mode $Mode)) {
            Set-ItResult -Skipped -Because 'this user or system cannot have such a folder'
            return
        }

        try {
            $output = @(& $nestedCheckoutScript -Path $rootPath 3>&1)
        } finally {
            $null = & $setListAccess -Folder $lockedPath -Mode $Mode
        }
        $warnings = @($output | Where-Object { $_ -is [System.Management.Automation.WarningRecord] })
        $checkouts = @($output | Where-Object { $_ -is [string] })

        $checkouts -join '; ' | Should-BeString $expected
        $warnings | Should-BeCollection -Count 1
        $warnings[0].Message.Contains("'$lockedPath'") | Should-BeTrue
    }

    It 'Adds nothing to $Error for the folders that have no .git item' {
        $null = New-Item -Path (Join-Path -Path $rootPath -ChildPath 'src/one') -ItemType Directory -Force
        $expected = & $newCheckout -Root $rootPath -ChildPath 'work' -ItemType File
        # $Error holds a limited number of records, so its count can stay the same when one is added.
        # The newest record shows an addition also when the list is full.
        $lastMessage = 'The last error before the search.'
        try { throw $lastMessage } catch { $null = $_ }

        $result = @(& $nestedCheckoutScript -Path $rootPath)
        $newestMessage = $global:Error[0].Exception.Message

        $result -join '; ' | Should-BeString $expected
        $newestMessage | Should-BeString $lastMessage
    }

    It 'Throws when the folder does not exist' {
        $missingPath = Join-Path -Path $rootPath -ChildPath 'absent'

        { & $nestedCheckoutScript -Path $missingPath } |
            Should-Throw -ExceptionType ([System.Management.Automation.ItemNotFoundException])
    }
}

Describe 'Get-NestedCheckout.ps1 with a worktree that git makes' -Tag 'Integration' -Skip:(-not $hasGit) {
    It 'Returns the worktree inside the repository, and nothing for the worktree itself' {
        $repositoryPath = Join-Path -Path $TestDrive -ChildPath 'repository'
        $worktreePath = Join-Path -Path $repositoryPath -ChildPath '.claude/worktrees/one'
        & $invokeGit -Argument 'init', '--quiet', $repositoryPath
        # An orphan worktree needs no commit, so the test needs no git identity.
        $worktreeArguments = @('worktree', 'add', '--quiet', '--orphan', '-b', 'one', $worktreePath)
        & $invokeGit -Argument (@('-C', $repositoryPath) + $worktreeArguments)

        $nested = @(& $nestedCheckoutScript -Path $repositoryPath)

        $nested | Should-BeCollection -Count 1
        $nested[0] | Should-BeString (Get-Item -LiteralPath $worktreePath -Force).FullName
        @(& $nestedCheckoutScript -Path $worktreePath).Count | Should-Be 0
    }
}
