# README files for PowerShell projects

These rules apply to a project's `README.md`.

## Rules

- **RDM-01** A README says these things, in this order:

  - What the project does.
  - What it needs.
  - How to install it.
  - How to use it.
  - How to run its tests.
- **RDM-02** State the requirements exactly:

  - The version and the edition of PowerShell.
  - The operating systems.
  - Each required module, with its minimum version.

  Take them from the manifest and the `#requires` lines, not from memory. State support for Windows
  PowerShell 5.1 only when the project is tested on it.
- **RDM-03** Every command in a README MUST run as written against the current code. The command
  MUST also be valid for the PowerShell version that the project declares.
- **RDM-04** A README MUST NOT contain invented content. Each of these is invented content:

  - A badge for a CI pipeline that does not exist.
  - A coverage or performance figure that was not measured.
  - A compliance claim.
  - A testimonial.
- **RDM-05** Write in plain language. Do not put emoji in headings. Do not write marketing text.
- **RDM-06** Link to files with relative paths that exist in the repository. Do not describe folders
  or documents that the repository does not contain.

### Sections

- **RDM-07** Open with an overview: a technical summary, the key features, and the audiences that
  the project serves.
- **RDM-08** Give a quick start with these parts:

  - One command that installs the project.
  - One command that uses it.
  - The output to expect.
  - Links to the sections to read next.
- **RDM-09** Give the system requirements as a table. It has a minimum and a recommended value for
  PowerShell, the operating system, memory, disk space, and the network.
- **RDM-10** State the permissions and the access that the project needs. Name the account, its
  rights on the target systems, the protocols, and the ports.
- **RDM-11** Describe every supported way to install the project:

  - The PowerShell Gallery.
  - A manual download with a signature check.
  - The deployment system of an organization.

  End each one with a command that verifies the installation.
- **RDM-12** Document the configuration: the template to copy, the structure of the configuration
  file, and the environment variables.
- **RDM-13** Order the usage examples from basic to advanced. Give each one its expected output or
  the use case that it serves.
- **RDM-14** Give troubleshooting guidance:

  - A diagnostic command.
  - The common problems, with their symptoms, causes, and solutions.
  - A table of error codes, with the action to take.

  An error code in the table MUST be one that the code reports.
- **RDM-15** Document the performance characteristics of the project from measurements. When the
  project has a monitoring integration, document that too.

### Structure and presentation

- **RDM-16** Give the README a table of contents whose links work. Keep the heading levels in a
  logical order. Keep the layout readable on a narrow screen.
- **RDM-17** Name the language of every code block, so that it is highlighted.
- **RDM-18** Use tables for structured information. Use Mermaid diagrams for workflow and
  architecture. Use collapsible `<details>` sections for detail that most readers skip.

## Notes and examples

A README that follows these rules has this shape. Omit a section that has nothing true to say.

````markdown
# ModuleName

One or two sentences that say what the module does and who it is for.

- Feature: what it lets the user do.
- Feature: what it lets the user do.

## Contents

- [Quick start](#quick-start)
- [Requirements](#requirements)
- [Installation](#installation)
- [Configuration](#configuration)
- [Usage](#usage)
- [Troubleshooting](#troubleshooting)
- [Tests](#tests)
- [License](#license)

## Quick start

```powershell
Install-PSResource -Name ModuleName
Get-Thing -Name 'alpha'
```

Expected output:

```text
Name  Status
----  ------
alpha Ready
```

Next: [Configuration](#configuration) and [Usage](#usage).

## Requirements

| Component | Minimum | Recommended |
| --- | --- | --- |
| PowerShell | 7.6 | 7.6 |
| Operating system | Windows 10, Linux, or macOS | Windows Server 2022 |

| Module | Version | Purpose |
| --- | --- | --- |
| Microsoft.PowerShell.SecretManagement | 1.1.2 or later | Reads the API token |

<details>
<summary>Permissions and access</summary>

- The account that runs the commands is a local administrator on the target computers.
- WinRM over HTTPS, port 5986, outbound to the target computers.

</details>

## Installation

### From the PowerShell Gallery

```powershell
Install-PSResource -Name ModuleName
Get-Module -Name ModuleName -ListAvailable
```

### Manual download

```powershell
$uri = 'https://github.com/owner/repository/releases/latest/download/ModuleName.zip'
Invoke-WebRequest -Uri $uri -OutFile './ModuleName.zip'
Expand-Archive -LiteralPath './ModuleName.zip' -DestinationPath './ModuleName'
Get-AuthenticodeSignature -LiteralPath './ModuleName/ModuleName.psm1'
```

## Configuration

Copy `config-template.json` to `config.json` and edit it:

```json
{
  "environment": "Production",
  "logging": { "level": "Information", "path": "./Logs/" }
}
```

| Environment variable | Purpose |
| --- | --- |
| `MODULE_CONFIG_PATH` | Path of the configuration file |

## Usage

### Basic

```powershell
Get-Thing -Name 'alpha'
```

Gets the thing named alpha. Run `Get-Help Get-Thing -Full` for every parameter.

### Advanced

```powershell
'alpha', 'beta' | Get-Thing | Export-Csv -LiteralPath './things.csv'
```

Use case: a weekly inventory report.

## Troubleshooting

Run the failing command again with `-Verbose`.

<details>
<summary>"Access is denied"</summary>

- Symptoms: the command fails with an authentication error.
- Cause: the account has no rights on the target computer.
- Solution: grant the rights listed under Requirements, then check with
  `Test-WSMan -ComputerName 'SERVER01'`.

</details>

| Error code | Description | Immediate action |
| --- | --- | --- |
| `ThingNotFound` | No thing has the given name | List the names with `Get-Thing` |

## Tests

```powershell
Invoke-Pester -Path ./Tests
```

## License

MIT. See [LICENSE](LICENSE).
````

**RDM-03.** Before you write a usage example, read the parameters of the function. Two mistakes are
common: a parameter name that does not exist, and a command that the declared version does not have.

**RDM-04.** Add a status badge only for a workflow file that exists in the repository. Use the badge
URL of that workflow. The same rule applies to the other header badges (Gallery version, license,
coverage, downloads): each one shows what a real source reports. A static image with a figure that a
person typed, such as a fixed coverage percentage, is invented content.

**RDM-07.** The overview is plain description. Return-on-investment statements and other business
claims are marketing text (RDM-05).

**RDM-09, RDM-15.** Give a memory, disk space, network, or performance figure only when you measured
it or a dependency declares it. In each other case, omit the row (RDM-04).

**RDM-11.** For an organization's own deployment system, show the command that the system really
uses. The verification step can be `Get-Module -Name ModuleName -ListAvailable`. For a manual
download, it can be `Get-AuthenticodeSignature`.

**RDM-13.** An example that runs the commands unattended starts with
`$ErrorActionPreference = 'Stop'` (ERR-01). When a command raises a terminating error,
`-ErrorAction Stop` on the call does not end the script. The measurements are under ERR-24 in
`.github/instructions/powershell-error-handling.instructions.md`.
