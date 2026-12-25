# The number of findings of Tools/Test-WritingProfile.ps1 that each file is permitted to have.
# Tools/Update-WritingProfileBaseline.ps1 lowers a number after a text is corrected.
@{
    '.github/instructions/pester-supporting-docs/assertion-guide.md' = @{
        BritishSpelling = 3
        Semicolon = 6
        SentenceLength = 7
    }
    '.github/instructions/pester-supporting-docs/cicd-integration.md' = @{
        BritishSpelling = 1
        ParagraphLength = 1
        Semicolon = 21
        SentenceLength = 15
    }
    '.github/instructions/pester-supporting-docs/custom-assertions.md' = @{
        BritishSpelling = 1
        RejectedWord = 1
        Semicolon = 2
        SentenceLength = 4
    }
    '.github/instructions/pester-supporting-docs/integration-test-template.md' = @{
        Semicolon = 3
        SentenceLength = 10
    }
    '.github/instructions/pester-supporting-docs/mocking-patterns.md' = @{
        BritishSpelling = 2
        Semicolon = 7
        SentenceLength = 13
    }
    '.github/instructions/pester-supporting-docs/performance-test-template.md' = @{
        RejectedWord = 1
        Semicolon = 7
        SentenceLength = 7
    }
    '.github/instructions/pester-supporting-docs/pester-configuration.md' = @{
        BritishSpelling = 6
        Semicolon = 19
        SentenceLength = 25
    }
    '.github/instructions/pester-supporting-docs/security-test-template.md' = @{
        RejectedWord = 1
        Semicolon = 2
        SentenceLength = 4
    }
    '.github/instructions/pester-supporting-docs/test-data-guide.md' = @{
        BritishSpelling = 1
        RejectedWord = 1
        Semicolon = 4
        SentenceLength = 10
    }
    '.github/instructions/pester-supporting-docs/test-execution.md' = @{
        BritishSpelling = 2
        Semicolon = 10
        SentenceLength = 20
    }
    '.github/instructions/pester-supporting-docs/test-structure-guide.md' = @{
        BritishSpelling = 4
        Semicolon = 6
        SentenceLength = 21
    }
    '.github/instructions/pester-supporting-docs/unit-test-template.md' = @{
        BritishSpelling = 1
        ParagraphLength = 1
        RejectedWord = 1
        Semicolon = 1
        SentenceLength = 6
    }
    '.github/instructions/pester-supporting-docs/v6-migration.md' = @{
        BritishSpelling = 6
        ParagraphLength = 1
        Semicolon = 18
        SentenceLength = 27
    }
    '.github/instructions/powershell-evidence/powershell-functions.md' = @{
        SentenceLength = 3
    }
    '.github/instructions/powershell-evidence/powershell-style.md' = @{
        SentenceLength = 15
    }
    '.github/prompts/README.md' = @{
        SentenceLength = 1
    }
    'CHANGELOG.md' = @{
        ParagraphLength = 1
        RejectedWord = 1
        SentenceLength = 23
    }
    'CLAUDE.md' = @{
        RejectedWord = 2
        SentenceLength = 1
    }
    'CONTRIBUTING.md' = @{
        BritishSpelling = 1
        ParagraphLength = 1
        RejectedWord = 7
        Semicolon = 1
        SentenceLength = 10
    }
    'README.md' = @{
        BritishSpelling = 1
        RejectedWord = 1
        Semicolon = 8
        SentenceLength = 20
    }
    'SECURITY.md' = @{
        RejectedWord = 2
        Semicolon = 1
        SentenceLength = 2
    }
    'Templates/Enterprise-Application/README.md' = @{
        SentenceLength = 2
    }
    'Templates/Powershell-Module/Public/Get-TemplateFunction.ps1' = @{
        RejectedWord = 1
    }
    'Templates/Powershell-Module/README.md' = @{
        Semicolon = 1
        SentenceLength = 1
    }
    'Templates/Script-Collection/README.md' = @{
        SentenceLength = 1
    }
    'Templates/Workflows/README.md' = @{
        BritishSpelling = 1
        SentenceLength = 2
    }
    'Tools/Find-DependencyUpdate.ps1' = @{
        RejectedWord = 1
    }
    'Tools/Invoke-CredentialScan.ps1' = @{
        BritishSpelling = 1
    }
    'Tools/Tests/Build-AgentInstructions.Tests.ps1' = @{
        BritishSpelling = 1
        RejectedWord = 1
    }
    'Tools/Tests/Find-DependencyUpdate.Tests.ps1' = @{
        RejectedWord = 1
    }
    'powershell-standards/Examples/Basic-Function-Example.ps1' = @{
        RejectedWord = 2
    }
    'powershell-standards/Examples/Module-Structure-Example/README.md' = @{
        BritishSpelling = 1
    }
    'powershell-standards/Examples/README.md' = @{
        Semicolon = 1
        SentenceLength = 1
    }
    'standards/attribution/profiles/fadwen.md' = @{
        SentenceLength = 1
    }
    'standards/attribution/template.md' = @{
        SentenceLength = 1
    }
    'standards/core.md' = @{
        SentenceLength = 2
    }
    'standards/examples/Get-ConfigValue.ps1' = @{
        RejectedWord = 1
    }
    'standards/examples/Get-FolderSize.ps1' = @{
        RejectedWord = 1
    }
    'standards/pointer.md' = @{
        SentenceLength = 1
    }
    'standards/rules/powershell-cicd.md' = @{
        ParagraphLength = 1
        Semicolon = 4
        SentenceLength = 31
    }
    'standards/rules/powershell-error-handling.md' = @{
        BritishSpelling = 1
        Semicolon = 1
        SentenceLength = 18
    }
    'standards/rules/powershell-functions.md' = @{
        RejectedWord = 4
        Semicolon = 8
        SentenceLength = 15
    }
    'standards/rules/powershell-help.md' = @{
        BritishSpelling = 5
        Semicolon = 5
        SentenceLength = 11
    }
    'standards/rules/powershell-modules.md' = @{
        Semicolon = 5
        SentenceLength = 10
    }
    'standards/rules/powershell-pester.md' = @{
        BritishSpelling = 3
        RejectedWord = 1
        Semicolon = 7
        SentenceLength = 17
    }
    'standards/rules/powershell-platyps.md' = @{
        Semicolon = 5
        SentenceLength = 11
    }
    'standards/rules/powershell-pull-requests.md' = @{
        SentenceLength = 4
    }
    'standards/rules/powershell-readme.md' = @{
        RejectedWord = 1
        Semicolon = 2
        SentenceLength = 6
    }
    'standards/rules/powershell-security.md' = @{
        ParagraphLength = 1
        Semicolon = 13
        SentenceLength = 24
    }
    'standards/rules/powershell-style.md' = @{
        RejectedWord = 2
        Semicolon = 5
        SentenceLength = 23
    }
    'standards/rules/powershell-version.md' = @{
        BritishSpelling = 7
        Semicolon = 9
        SentenceLength = 10
    }
    'standards/skills/powershell-ci-pipeline/SKILL.md' = @{
        Semicolon = 2
        SentenceLength = 3
    }
    'standards/skills/powershell-credential-scan/SKILL.md' = @{
        SentenceLength = 14
    }
    'standards/skills/powershell-logging/SKILL.md' = @{
        ParagraphLength = 1
        SentenceLength = 6
    }
    'standards/skills/powershell-module-help/SKILL.md' = @{
        SentenceLength = 3
    }
    'standards/skills/powershell-new-function/SKILL.md' = @{
        Semicolon = 1
        SentenceLength = 4
    }
    'standards/skills/powershell-new-module/SKILL.md' = @{
        Semicolon = 2
        SentenceLength = 2
    }
    'standards/skills/powershell-performance-review/SKILL.md' = @{
        Semicolon = 2
        SentenceLength = 2
    }
    'standards/skills/powershell-review/SKILL.md' = @{
        BritishSpelling = 1
        Semicolon = 2
        SentenceLength = 2
    }
    'standards/skills/powershell-security-review/SKILL.md' = @{
        ParagraphLength = 1
        Semicolon = 2
        SentenceLength = 5
    }
    'standards/skills/powershell-write-tests/SKILL.md' = @{
        BritishSpelling = 4
        Semicolon = 2
        SentenceLength = 5
    }
}
