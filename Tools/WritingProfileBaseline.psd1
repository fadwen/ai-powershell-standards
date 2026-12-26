# The number of findings of Tools/Test-WritingProfile.ps1 that each file is permitted to have.
# Tools/Update-WritingProfileBaseline.ps1 lowers a number after a text is corrected.
@{
    '.github/instructions/pester-supporting-docs/assertion-guide.md' = @{
        SentenceLength = 7
    }
    '.github/instructions/pester-supporting-docs/cicd-integration.md' = @{
        ParagraphLength = 1
        SentenceLength = 13
    }
    '.github/instructions/pester-supporting-docs/custom-assertions.md' = @{
        RejectedWord = 1
        SentenceLength = 4
    }
    '.github/instructions/pester-supporting-docs/integration-test-template.md' = @{
        SentenceLength = 10
    }
    '.github/instructions/pester-supporting-docs/mocking-patterns.md' = @{
        SentenceLength = 13
    }
    '.github/instructions/pester-supporting-docs/performance-test-template.md' = @{
        RejectedWord = 1
        SentenceLength = 6
    }
    '.github/instructions/pester-supporting-docs/pester-configuration.md' = @{
        SentenceLength = 24
    }
    '.github/instructions/pester-supporting-docs/security-test-template.md' = @{
        RejectedWord = 1
        SentenceLength = 3
    }
    '.github/instructions/pester-supporting-docs/test-data-guide.md' = @{
        RejectedWord = 1
        SentenceLength = 9
    }
    '.github/instructions/pester-supporting-docs/test-execution.md' = @{
        SentenceLength = 18
    }
    '.github/instructions/pester-supporting-docs/test-structure-guide.md' = @{
        SentenceLength = 20
    }
    '.github/instructions/pester-supporting-docs/unit-test-template.md' = @{
        ParagraphLength = 1
        RejectedWord = 1
        SentenceLength = 6
    }
    '.github/instructions/pester-supporting-docs/v6-migration.md' = @{
        ParagraphLength = 1
        SentenceLength = 21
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
        ParagraphLength = 1
        RejectedWord = 7
        SentenceLength = 10
    }
    'README.md' = @{
        RejectedWord = 1
        SentenceLength = 20
    }
    'SECURITY.md' = @{
        RejectedWord = 2
        SentenceLength = 2
    }
    'Templates/Enterprise-Application/README.md' = @{
        SentenceLength = 2
    }
    'Templates/Powershell-Module/Public/Get-TemplateFunction.ps1' = @{
        RejectedWord = 1
    }
    'Templates/Powershell-Module/README.md' = @{
        SentenceLength = 1
    }
    'Templates/Script-Collection/README.md' = @{
        SentenceLength = 1
    }
    'Templates/Workflows/README.md' = @{
        SentenceLength = 2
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
    'powershell-standards/Examples/README.md' = @{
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
        SentenceLength = 31
    }
    'standards/rules/powershell-error-handling.md' = @{
        SentenceLength = 18
    }
    'standards/rules/powershell-functions.md' = @{
        RejectedWord = 4
        SentenceLength = 15
    }
    'standards/rules/powershell-help.md' = @{
        SentenceLength = 10
    }
    'standards/rules/powershell-modules.md' = @{
        SentenceLength = 10
    }
    'standards/rules/powershell-pester.md' = @{
        RejectedWord = 1
        SentenceLength = 16
    }
    'standards/rules/powershell-platyps.md' = @{
        SentenceLength = 10
    }
    'standards/rules/powershell-pull-requests.md' = @{
        SentenceLength = 4
    }
    'standards/rules/powershell-readme.md' = @{
        RejectedWord = 1
        SentenceLength = 5
    }
    'standards/rules/powershell-security.md' = @{
        ParagraphLength = 1
        SentenceLength = 23
    }
    'standards/rules/powershell-style.md' = @{
        RejectedWord = 2
        SentenceLength = 21
    }
    'standards/rules/powershell-version.md' = @{
        SentenceLength = 10
    }
    'standards/skills/powershell-ci-pipeline/SKILL.md' = @{
        SentenceLength = 2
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
        SentenceLength = 4
    }
    'standards/skills/powershell-new-module/SKILL.md' = @{
        SentenceLength = 1
    }
    'standards/skills/powershell-performance-review/SKILL.md' = @{
        SentenceLength = 2
    }
    'standards/skills/powershell-review/SKILL.md' = @{
        SentenceLength = 2
    }
    'standards/skills/powershell-security-review/SKILL.md' = @{
        ParagraphLength = 1
        SentenceLength = 4
    }
    'standards/skills/powershell-write-tests/SKILL.md' = @{
        SentenceLength = 4
    }
}
