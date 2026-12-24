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
        $null = New-Item -Path $rootPath -ItemType Directory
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
        $null = New-Item -Path (Join-Path -Path $rootPath -ChildPath '.git') -ItemType File
        $null = New-Item -Path (Join-Path -Path $rootPath -ChildPath 'src') -ItemType Directory

        @(& $nestedCheckoutScript -Path $rootPath).Count | Should-Be 0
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
