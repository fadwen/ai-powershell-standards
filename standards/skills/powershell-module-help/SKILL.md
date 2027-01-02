---
name: powershell-module-help
description: Generate, update, validate, or build PowerShell module help with Microsoft.PowerShell.PlatyPS, where help is written as Markdown and shipped as compiled external help. Use when asked to document a module's commands, update help after a parameter change, or fix Get-Help output for a module.
---

# Maintain module help with PlatyPS

Unless it is already loaded, read `.github/instructions/powershell-platyps.instructions.md` first. It
has the rules, and each command that the steps below use.

## Steps

1. Check the tool. `Get-Module -ListAvailable Microsoft.PowerShell.PlatyPS` must show version 1.0.4
   or later. Do not use the retired `platyPS` module or its commands (PLT-01).
2. Find the state of the help of the module:
   - Whether `docs/<ModuleName>/` exists.
   - Which exported commands have a Markdown file.
   - Whether the exported functions have `.EXTERNALHELP`.
3. For each command that has no Markdown yet, do these steps in this order:
   1. Make sure that the function has complete comment-based help.
   2. Run `New-MarkdownCommandHelp` with `-Locale`. Under strict mode, it fails and writes no file. The
      PlatyPS rules show how a script calls it.
   3. Add `.EXTERNALHELP`.
   4. Reduce the comment block to a one-line `.SYNOPSIS`.

   The order matters (PLT-04).
4. For each command whose parameters changed, do these steps:
   1. Import the module.
   2. Run `Update-MarkdownCommandHelp`, also without strict mode. When a backup file (`.bak`) of an
      earlier update is still there, the update fails. Compare that backup with its file and remove
      it first.
   3. Remove each parameter that the command no longer has, as the PlatyPS rules show. The update
      keeps such a parameter.
   4. Update the module page.

   Do not edit the syntax blocks or the parameter metadata by hand (PLT-03).
5. Write the content:
   - Replace each placeholder in double braces, such as `{{ Fill in the Description }}` and
     `{{Insert list of aliases}}` (PLT-06). In place of that, you can remove an optional section, such
     as `## ALIASES`.
   - Put the command of each example in a fenced `powershell` block.
   - Describe only what the command does.
6. Run the checks in the PlatyPS rules: the structure, the remaining placeholders, and the relative
   links. Run the two drift checks that read the Markdown and the module: the documented commands
   and the documented parameters (PLT-09).

   Read also the headings under `## INPUTS` and `## OUTPUTS`. Each one is the full name of a type
   and nothing else. When a heading has other text, keep the type name. Put the text under the
   heading. Remove a second heading for the same type. The heading `None` is correct for a command
   that takes no pipeline input or returns nothing.
7. Build the compiled help with `Export-MamlCommandHelp`. Copy it into the culture folder of the
   module. When the project commits `en-US/`, compare the committed help file with a build of the
   Markdown after the copy (PLT-09).

   Import the module in a new session, or with `-Force`. A session that already read the help of
   the module shows the help of the earlier build. Then check with `Get-Help <Command> -Full` that
   the text and the examples appear. Before a release, repeat the check with the packaged module on
   a case-sensitive file system (PLT-14).

## Report

List these things:

- The Markdown files that you created or changed.
- The result of each check of step 6, and of the comparison of step 7.
- What `Get-Help` showed.

Name each command whose description or examples you could not write from the code alone. Ask the user
for the missing facts. Do not invent them.
