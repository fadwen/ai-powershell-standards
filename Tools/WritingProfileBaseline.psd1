# The number of findings of Tools/Test-WritingProfile.ps1 that each file is permitted to have.
# Tools/Update-WritingProfileBaseline.ps1 lowers a number after a text is corrected.
@{
    '.github/instructions/powershell-evidence/powershell-functions.md' = @{
        SentenceLength = 3
    }
    '.github/instructions/powershell-evidence/powershell-style.md' = @{
        SentenceLength = 15
    }
    'CHANGELOG.md' = @{
        ParagraphLength = 1
        RejectedWord = 1
        SentenceLength = 23
    }
    'Templates/Powershell-Module/Public/Get-TemplateFunction.ps1' = @{
        RejectedWord = 1
    }
    'Tools/Find-DependencyUpdate.ps1' = @{
        RejectedWord = 1
    }
    'Tools/Tests/Build-AgentInstructions.Tests.ps1' = @{
        RejectedWord = 1
    }
    'Tools/Tests/Find-DependencyUpdate.Tests.ps1' = @{
        RejectedWord = 1
    }
    'powershell-standards/Examples/Basic-Function-Example.ps1' = @{
        RejectedWord = 2
    }
    'standards/examples/Get-FolderSize.ps1' = @{
        RejectedWord = 1
    }
}
