# Workflow templates

This folder has workflows to copy into a project that uses these standards. They are templates. No
file in this folder runs in the standards repository itself.

## sync-copilot-standards.yml

This workflow keeps the copy of the standards in a project up to date. It runs weekly. It installs
the files from the standards repository again with `Tools/Install-CopilotStandards.ps1`, and opens a
pull request when a file changed.

### Install

```powershell
./Tools/Install-CopilotStandards.ps1 -ProjectPath 'C:\Projects\MyModule' -IncludeSyncWorkflow
```

When the project uses fewer than all three agents, add `-Agent` with the same agents as in the first
installation. The installer writes them into the workflow as `STANDARDS_AGENTS`.

You can also copy the file by hand to `.github/workflows/sync-copilot-standards.yml` in the project.

The installer writes the file with a first line that starts with `# Generated from`. While the file
has that first line, a later run with `-IncludeSyncWorkflow` replaces it. To keep a change of your
own, remove the line. The installer then replaces the file only with `-Force`. A copy that you made
by hand, or that an earlier version of the installer wrote, has no such line.

The installer keeps the configuration of a file that it replaces: the three values under `env` and
the `cron` line. A file that differs from the current one only in them is current. When
`STANDARDS_AGENTS` in the file names other agents than `-Agent` does, a warning names both. The next
sync installs the files for the agents of the workflow.

The sync does not update its own workflow file. When the file of the project differs from the
current one, each run of the installer writes a warning that says so. It does so with or without
the first line. The workflow shows each warning of the installer as an annotation of its run. It also writes
the warnings into the pull request that it opens. To update the file, run the command above again,
with `-Force` for a file without the line.

### Enable the repository setting first

The job needs permission to open pull requests. In the repository of the project, enable Settings >
Actions > General > Workflow permissions > "Allow GitHub Actions to create and approve pull
requests". Without this setting, the job installs the files and then fails at the step that opens
the pull request.

### Configuration

Edit the three values under `env` in the workflow file.

| Value | Default | Meaning |
| --- | --- | --- |
| `STANDARDS_REPO` | `fadwen/ai-powershell-standards` | The repository that publishes the standards. Change it if you maintain a fork. |
| `STANDARDS_REF` | `main` | The branch, tag, or commit to install from. Set a release tag to decide when updates arrive. |
| `STANDARDS_AGENTS` | The agents that `-Agent` named | The agents that the project uses. The template has all three. |

The schedule is Mondays at 06:00 UTC. You can also start the workflow by hand from the Actions tab,
after the file is on the default branch.

### What it changes

| Path | Behavior |
| --- | --- |
| `.github/instructions/powershell-*.instructions.md`, `.github/instructions/pester-supporting-docs/`, and `.github/instructions/powershell-evidence/` | Replaced. Files that the standards no longer contain are removed. |
| `.claude/rules/powershell-standards/` | Replaced, when Claude Code is selected. |
| Skills whose names start with `powershell-` | Replaced, in the skill folder of each selected agent. |
| `.github/copilot-instructions.md`, `AGENTS.md` | Replaced only if an earlier installation wrote them. A file that the project wrote itself is not changed. |
| `.github/powershell-attribution.md` | Created when it is missing, from the profile of the project's GitHub owner or the empty template. Never changed afterwards. |
| Instruction and prompt files from versions before 2.0 | Removed. |
| Everything else, including other instruction files, rules, skills, and workflows | Never changed. |

The next run overwrites a change that the project made to a file that the standards own. Put the
rules of your project in a file of your own, as the main README describes. Propose a change to the
shared rules in the standards repository.

### Actions it uses

Both are pinned to a commit, with the release in a comment beside it:

- `actions/checkout` v7.0.1
- `peter-evans/create-pull-request` v8.1.5

## credential-scan.yml

This workflow scans a project for credentials on each pull request and each push to `main`. It runs
`.github/scripts/Invoke-CredentialScan.ps1` with the scanner that the project chose: betterleaks,
gitleaks, or trufflehog. The file here is a template with three placeholders. The installer replaces
the placeholders with values. Thus install the workflow with the installer, and do not copy it by
hand.

### Install

```powershell
./Tools/Install-CopilotStandards.ps1 -ProjectPath 'C:\Projects\MyModule' -IncludeCredentialScan gitleaks
```

When the project uses fewer than all three agents, add `-Agent` with the same agents as in the first
installation. Without it, the installer also installs the files of the others.

The installer writes the workflow, the scan script, and the configuration of the scanner from
[Templates/CredentialScan](../CredentialScan). It installs none of them without the parameter. It
never replaces a workflow or a configuration of the scan that the project already has, also not with
`-Force`. The scan script is the exception. It belongs to the standards, and each later installation
or sync replaces it.

The installer thus does not change the scanner of a workflow that is there. When
`-IncludeCredentialScan` names another scanner than the workflow runs, a warning names both. To
change the scanner, change the three values below in the workflow. Then run the installer with the
new scanner, which adds its configuration.

### Configuration

| Value | Meaning |
| --- | --- |
| `SCANNER` | The scanner: `betterleaks`, `gitleaks`, or `trufflehog`. |
| `SCANNER_VERSION` | The version to download. The installer writes the one that the scan script was tested with. |
| `SCANNER_SHA256` | The SHA-256 of the release archive of that version for the runner, as the checksum file of the release gives it. |

Change the version and the hash together. In the same change, read what the new version reports. The
reason is that the built-in rules of a scanner belong to its version. The script supports
betterleaks 2.x, gitleaks 8.x, and trufflehog 3.x, and refuses a different major version.

The job checks out with `fetch-depth: 0`. The script refuses a clone that does not have the whole
history. The reason is that a scan of one commit passes while a credential is in an earlier commit.

### What it uses

- `actions/checkout`, pinned to the same commit as in the sync workflow.
- The release archive of the scanner. The script downloads the archive from the repository of the
  scanner on GitHub. It compares the archive with the hash above, and then unpacks the archive.
