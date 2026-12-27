# Prompt files were replaced by skills

This folder stays only so that a sync workflow that was installed before version 2.0 continues to
run. That workflow copies this folder into your repository, and it fails when the folder does not
exist.

Version 2.0 of the PowerShell standards has no prompt files. The tasks that they covered are now
skills. GitHub Copilot, Claude Code, and Codex load the skills from `.github/skills`,
`.claude/skills`, and `.agents/skills`.

If you read this in your own repository, the old sync workflow updated your instruction files. But
it did not install the skills or the files for Claude Code and Codex. To get them, do these steps:

1. Clone the standards repository.
2. Run `./Tools/Install-CopilotStandards.ps1 -ProjectPath <your repository> -RemoveLegacyFiles`.
3. Replace `.github/workflows/sync-copilot-standards.yml` in your repository with the current
   template from `Templates/Workflows` in the standards repository.
4. Remove this folder.
