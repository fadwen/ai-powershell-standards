# AI PowerShell Standards

These are PowerShell standards that GitHub Copilot, Claude Code, and Codex share. The rules exist in
one place, under `standards/`. `Tools/Build-AgentInstructions.ps1` generates the instruction files,
the Claude Code rules, the skills, and `AGENTS.md`. Do not edit a generated file under `.github/`,
`.claude/`, or `.agents/` by hand. Edit each other file there directly, such as a Pester guide, an
evidence file, or a workflow.

- Always-on rules: `.claude/rules/powershell-standards/copilot-instructions.md` imports
  `.github/copilot-instructions.md`. A rule with no `paths` loads at launch, like this file.
- Scoped rules: the other files in `.claude/rules/powershell-standards/` import
  `.github/instructions/powershell-*.instructions.md`, and have the same globs as the `applyTo` of
  each file. A topic whose glob is `**` becomes a rule with no `paths`.
- Pull requests: the conventions for branches, commits, and pull requests are in
  `.github/instructions/powershell-pull-requests.instructions.md`, and load in every session.
- Skills: `.claude/skills/powershell-*` are generated from `standards/skills/`.
- `AGENTS.md` refers Codex to the core. GitHub Copilot reads `AGENTS.md` too. For that reason, the
  file does not repeat the rules.

## Working in this repository

- Before you start, run `git fetch`. Make sure that the branch is not behind `origin/main`.
- Change a rule in `standards/rules/`. Then run `./Tools/Build-AgentInstructions.ps1`. Commit the
  sources and the generated files together.
- Before you write or change text in this repository, read
  `Documentation/Writing/writing-profile.md`. Follow its rules. The sentence limit is 25 words, and 20
  for an instruction. Use the terms of its glossary.
- Before you write a claim about PowerShell, Pester, or a tool into a rule, test it. Test it on
  PowerShell 7.6 and Windows PowerShell 5.1, and say what was measured. Test a claim about
  PowerShell 7.7 on PowerShell 7.7 as well.
- When the wording of a rule is ambiguous, follow the tested templates under `standards/examples/`
  and the worked examples under `powershell-standards/Examples/`.
- Run the gate before you open a pull request. CI runs the same script from
  `.github/workflows/quality-gates-pr.yml`:
  - `./Tools/Invoke-QualityGate.ps1` (PowerShell 7.6, PSScriptAnalyzer 1.25.0, Pester 6.3.0)
  - `markdownlint-cli2 "**/*.md" "!**/docs/*/*.md" "!.claude/worktrees"` with `.markdownlint.json`
    (120-column lines)
  - After a change to the installer, to an example under `standards/examples/`, or to their tests,
    also those tests on Windows PowerShell 5.1. `CONTRIBUTING.md` has the command under "The checks".
- `Templates/` has templates only, and is not in the coverage.
  `Documentation/Anti-Patterns/Test-QualityGates.ps1` breaks the rules on purpose. Do not "fix"
  either.
- Keep `.github/prompts/`, `powershell-standards/`, and `.claude/commands/powershell-standards/`
  where they are. Consuming repositories that run an earlier sync workflow copy those folders, and
  their sync fails when one is missing.
