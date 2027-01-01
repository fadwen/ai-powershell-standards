# CI pipelines for PowerShell projects

These rules apply in a repository that contains PowerShell code. The rules cover workflow files, the
files of other CI systems, such as Azure DevOps, and the build scripts that these files call.

## Rules

- **CIC-01** The CI pipeline of a pull request runs PSScriptAnalyzer and Pester, and fails when
  either reports a problem. The CI pipeline of a module that ships compiled help also runs the help
  checks. An analyzer call that filters by severity, with the `-Severity` parameter or with the
  `Severity` key of its settings, MUST name `ParseError` in the list.
- **CIC-02** Install build tools at a fixed version, for example
  `Install-PSResource -Name Pester -Version 6.3.0`. An install without a fixed version can change
  what a passing build means.
- **CIC-03** Run PowerShell steps with `shell: pwsh`. When the project declares Windows PowerShell
  5.1 support, add a job that runs the tests under 5.1 (`shell: powershell` on a Windows runner).
  Otherwise, do not add one.
- **CIC-04** A build matrix MUST NOT include a PowerShell version that is past its end-of-support
  date.
- **CIC-05** A script of a CI pipeline sets `$ErrorActionPreference = 'Stop'` at the top, and throws
  to fail. It MUST NOT report a failure only as text. It MUST NOT reset `$LASTEXITCODE` before it
  acts on the failure that the variable reports.
- **CIC-06** Secrets come from the CI system's secret store and reach a step as environment
  variables. A secret MUST NOT be in a workflow file or in the log.
- **CIC-07** Give each job the least permissions that it needs, with an explicit `permissions`
  block.
- **CIC-08** Publish a module only from a tagged release. Take the API key from a secret.
- **CIC-09** Reference an action by a release tag or a full commit ID, never by a branch name such as
  `@main`.
- **CIC-10** A module that is published rehearses its release on every pull request. The release
  script runs with `-WhatIf` and does these steps (MOD-10 to MOD-14):

  - It stages the package.
  - It imports the package in a new process.
  - It checks the Gallery's limits.
  - It stops before the upload.
- **CIC-11** The repository has a `.gitattributes` file that fixes line endings, for example
  `* text=auto eol=lf`, so that every platform checks out the same bytes.

### Further gates

- **CIC-12** A CI pipeline has a security gate: credential scanning, static analysis for security
  problems, and dependency vulnerability scanning. When the build runs in containers, the gate also
  has container scanning. A high-risk finding fails the build. When the organization has a security
  monitoring system, send the findings to it.
- **CIC-13** A performance gate compares execution time and memory use with recorded baselines, for
  the code that has performance tests (TST-43).
- **CIC-14** A documentation gate validates the README. The CI pipeline SHOULD also do these things:

  - Generate a status report and a deployment summary for each run.
  - Keep the runbooks current.
- **CIC-23** A credential scan does these things:

  - It reads the history of every branch and tag as well as the files of the checkout.
  - It runs a scanner at a fixed version, whose download is checked against a hash.
  - It first finds a value that the job plants outside the repository.
  - It writes no value that it finds to the log.

  When a project has a second reader, it requires a review by that person for a change to the scan.
  A change to the ignore file, the configuration, the script, or the workflow is such a change.

### Jobs and triggers

- **CIC-15** A CI pipeline that packages, deploys, or publishes separates the work into jobs: build
  and test, security scan, package, deploy, and publish. A later job takes the package from the
  packaging job as an artifact. Each deployment environment has protection rules.
- **CIC-16** When the project declares more than one operating system or PowerShell version, run the
  tests as a matrix over them. The matrix has one parallel job for each combination.
- **CIC-17** Besides pull requests, run the CI pipeline on pushes to the main branch and on a
  nightly schedule.

### Release and deployment

- **CIC-18** Automated publishing does these things:

  - It derives the semantic version from the commit messages.
  - It publishes prerelease versions from development branches.
  - It generates the release notes from the changelog.
- **CIC-19** When the project requires signed code, the CI pipeline signs it. The certificate comes
  from secure storage, and a timestamp server is configured. The CI pipeline checks the signature
  after it signs.
- **CIC-20** A CI pipeline that deploys promotes a build through development, testing, staging, and
  production, with manual approval before staging and several manual approvals before production.
- **CIC-21** Monitor build performance. Track deployment metrics.
- **CIC-22** A CI pipeline in Azure DevOps has several stages, approval gates, a variable group for
  each environment, and secrets from Azure Key Vault. It also has parallel jobs for the PowerShell
  versions under test, artifact management and retention, and automated rollback when a deployment
  fails.

## Notes and examples

The full measurements for CIC-01, CIC-02, and CIC-23 are in
`.github/instructions/powershell-evidence/powershell-cicd.md`. Read that file to check or dispute a
statement. You do not need it to apply a rule.

### Pull request workflow (CIC-01 to CIC-05, CIC-07)

```yaml
name: Quality gates

on:
  pull_request:
    branches: [main]

permissions:
  contents: read

jobs:
  test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v7

      - name: Install build tools
        shell: pwsh
        run: |
          Install-PSResource -Name PSScriptAnalyzer -Version 1.25.0 -TrustRepository
          Install-PSResource -Name Pester -Version 6.3.0 -TrustRepository

      - name: Run PSScriptAnalyzer
        shell: pwsh
        run: |
          $ErrorActionPreference = 'Stop'
          $findings = @(Invoke-ScriptAnalyzer -Path . -Recurse -Severity ParseError, Error, Warning)
          $findings | Format-Table -Property Severity, RuleName, ScriptName, Line -AutoSize
          if ($findings.Count -gt 0) {
              throw "PSScriptAnalyzer reported $($findings.Count) finding(s)."
          }

      - name: Run Pester
        shell: pwsh
        run: ./Tests/Invoke-Tests.ps1 -TestType Unit -Environment CI -CodeCoverage
```

The test script is the runner in `.github/instructions/pester-supporting-docs/test-execution.md`. It
fails in these cases:

- The Pester result is not `Passed`.
- No tests ran.
- With `-CodeCoverage`, coverage is below the configured target of 80 percent (TST-40). Without that
  switch, the runner does not measure coverage.

The alternative is the minimal gate under "The CI gate" in
`.github/instructions/powershell-pester.instructions.md`. It makes the same three checks and is
called without parameters.

**CIC-01.** PSScriptAnalyzer reports a file that does not parse with a severity of its own,
`ParseError`. A severity list of `Error` and `Warning` omits it. The list can be in two places, and
it filters the same way in both:

- After the `-Severity` parameter.
- Under the `Severity` key of a settings file, or of a hashtable that is passed to `-Settings`.

For a file whose braces are not closed, a call with that list returns nothing and raises no error,
and the step passes. With `ParseError` in the list, or with no severity list at all, the call
returns the findings.

A list that you move from the call into the settings file therefore has the same effect. The key
needs `ParseError` as the parameter does.

The runner and the Pester settings files are kept in the `Tests` folder. A `build` folder beside
`Tests` is the alternative. Both are one level below the repository root, so the scripts are the
same in either folder.

**CIC-02.** A fixed version also avoids a known failure. Pester 6.0.0, 6.0.1, and 6.1.0 do not
import on PowerShell 7.4.0 to 7.4.4. The failure affects self-hosted agents and container images
that stay on one of these PowerShell versions. The error is
`Cannot convert the "PesterConfigurationDeserializer" value of type "System.String" to type "System.Type"`.

Pester 6.2.0 imports on each 7.4 release that was measured, 7.4.0 to 7.4.7 and 7.4.22. Pester 6.3.0
imports on PowerShell 7.4.0 on Windows. Other 7.4 releases and other systems were not measured with
it.

A commit ID is the stricter choice for CIC-09, because a tag can be moved. After the ID, write the
tag in a comment, as in `actions/checkout@<commit ID> # v7.0.1`. Look up the ID. Do not invent one.

When the code is Windows-only, use `runs-on: windows-latest`. When a project declares support for
Windows PowerShell 5.1, add a second job on a Windows runner (CIC-03). Its steps use
`shell: powershell`.

### PSScriptAnalyzer settings

PSScriptAnalyzer's default rules cover correctness but not layout. To check layout as well, enable
the formatting rules in a settings file. Save this as `PSScriptAnalyzerSettings.psd1` in the
repository root. Then run
`Invoke-ScriptAnalyzer -Path . -Recurse -Settings ./PSScriptAnalyzerSettings.psd1`:

<!-- include: PSScriptAnalyzerSettings.psd1 -->

With these settings, PSScriptAnalyzer reports a hashtable that is padded to align its `=` signs.
This enforces STY-04.

When a call omits `-Settings`, PSScriptAnalyzer 1.25.0 also applies a file with this name that is in
the folder passed to `-Path`. Pass `-Settings` anyway, so that the result does not depend on which
folder is analyzed.

Pass `-Recurse` whenever `-Path` names a folder. Without it, PSScriptAnalyzer 1.25.0 reads only the
files directly in that folder, and no error or warning says so. A clean result then says nothing
about the files in `Public` and `Private`. With the path of one file, `-Recurse` changes nothing.

`-Path` names the folder itself, not a pattern for file names. With `-Path <folder>/*.ps1`,
PSScriptAnalyzer 1.25.0 reads only the files that the pattern matches in that folder, with and
without `-Recurse`. `-Path <folder>/*` without `-Recurse` reads the files in the folder and the files
directly in each subfolder, and no more. No error or warning says so. This was measured on PowerShell
7.7.1, PowerShell 7.6.11, and Windows PowerShell 5.1.

The file omits `PSUseCorrectCasing` on purpose. In PSScriptAnalyzer 1.25.0, that rule intermittently
fails with a `NullReferenceException` in a new session. A CI run then fails at random.

Do not use the built-in `CodeFormattingOTBS` preset for these standards. It enables
`PSAlignAssignmentStatement`, which requires aligned `=` signs in a hashtable. That is the opposite
of STY-04.

`-Settings` also takes the name of a preset that ships with PSScriptAnalyzer. To run the `PSGallery`
preset, call `Invoke-ScriptAnalyzer -Path . -Recurse -Settings PSGallery`. Any finding fails the
build. To check both correctness and formatting, run a preset and the settings file together. No
shipped preset covers the 115-character line limit (STY-03), which is why the settings file enables
`PSAvoidLongLines` itself. The consuming team decides which presets to adopt.

### Help checks for a module with compiled help (CIC-01)

On every pull request, run the validation and drift checks from
`.github/instructions/powershell-platyps.instructions.md`. Before you package the module, build the
compiled help into it. Install Microsoft.PowerShell.PlatyPS on the runner with the other build
tools, at a fixed version (CIC-02).

### Publishing (CIC-06, CIC-08)

```yaml
name: Publish

on:
  push:
    tags: ['v*']

permissions:
  contents: read

jobs:
  publish:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v7

      - name: Publish to the PowerShell Gallery
        shell: pwsh
        env:
          GALLERY_API_KEY: ${{ secrets.GALLERY_API_KEY }}
        run: |
          $ErrorActionPreference = 'Stop'
          Publish-PSResource -Path ./ModuleName -ApiKey $env:GALLERY_API_KEY
```

### Failing correctly (CIC-05)

`Invoke-Pester` sets `$LASTEXITCODE` to the number of failures, and the GitHub runner fails the step
on a non-zero value. Before a script resets `$LASTEXITCODE` to zero, it must throw for every
failure. Otherwise, the step passes with failing tests.

The integration and performance steps of the CI guide report a failed test as a warning and let the
build continue. Such a step resets `$LASTEXITCODE` to zero only after it writes the warning.

### Line endings (CIC-11)

Without a `.gitattributes` file, git decides the line endings of a checkout from each computer's
settings. GitHub's Windows runners check text files out with CRLF, and Linux runners with LF. A test
can compare the text of a file with a here-string, or with text built in the test. Such a test then
passes on one runner and fails on the other (STY-34).

```text
* text=auto eol=lf
```

This line stores text files with LF and checks them out with LF on every platform. PowerShell 7 and
Windows PowerShell 5.1 both read such files.

### Security and documentation gates (CIC-12, CIC-14)

The security gate has these parts:

- Credential scanning, so that no secret is committed (SEC-01, CIC-23).
- Static analysis for security problems.
- Dependency vulnerability scanning.
- Container scanning, when the build runs in containers.
- A report of the findings to the security monitoring system, when the organization has one.

PSScriptAnalyzer 1.25.0 ships a `ScriptSecurity` preset that covers part of the static analysis:

```powershell
$findings = @(Invoke-ScriptAnalyzer -Path . -Recurse -Settings ScriptSecurity)
if ($findings.Count -gt 0) {
    throw "The security scan reported $($findings.Count) finding(s)."
}
```

The documentation gate validates the README and the other documentation that the project keeps. The
reports that the CI pipeline generates are a status report for each run, a deployment summary, and
updates to the runbooks.

### Credential scan (CIC-23)

Each part of the rule answers a scan that passes while a credential is in the repository. The
statements below were measured with betterleaks 2.0.3, gitleaks 8.30.1, and trufflehog 3.101.0 on
Linux, macOS, and Windows:

- A credential stays in the history after the commit that removes it. All three scanners find it
  there, also on a branch that was never merged and on a commit that only a tag contains. A checkout
  of one commit hides it, so the job checks out with `fetch-depth: 0`.
- The history scan of gitleaks and of trufflehog does not read what a merge commit itself added.
  betterleaks reads that text only with `--include merges`. The scan of the files reads it for as
  long as a file contains it.
- trufflehog ends with exit code 0 for a folder that does not exist, where betterleaks ends with 1.
  A configuration can also omit more than was meant. Thus the job must first find a value in the
  form of a key that it makes outside the repository. The job builds the value from parts, so that
  no file of the repository contains it.
- A scanner does not report every value that has the form of a key. trufflehog omitted a few of
  1,500 random values in the form of a Stripe key or of a GitHub token. Such a value contains a
  word, for example `code`, `user`, or `hash`, in any letter case. The job therefore makes several
  values of each form, and a rule must report one of them.
- An exception is not the only setting that omits a value. These settings of a configuration do so
  too:

  - In betterleaks and gitleaks, `disabledRules` disables a built-in rule.
  - In both, a rule that the configuration defines replaces the built-in rule of the same name.
  - In both, a file that the configuration extends has exceptions of its own.
  - betterleaks also takes a `filter` and a `prefilter`, each an expression.

  With each of them, the scan omitted a value while it still found the planted ones. TOML can write
  each setting in several ways, as a quoted key or under a header with spaces. The scan therefore
  does not read the configuration for these settings. It scans again without the configuration, and
  counts the places that only that scan reports.
- betterleaks reads a configuration and an ignore file only from `--config` and `--ignore-file`, or
  from an environment variable whose name starts with `BETTERLEAKS_`. A value that such a variable
  omits is in no count of the scan, so the scan runs betterleaks without those variables.
- gitleaks reads `.gitleaks.toml` from the folder that it scans. When it is given no configuration,
  it takes one from the environment variable `GITLEAKS_CONFIG` or `GITLEAKS_CONFIG_TOML`. The scan
  runs gitleaks without the variables whose names start with `GITLEAKS_`. gitleaks also applies the
  `.gitleaksignore` of the folder that it scans when `--gitleaks-ignore-path` names another file.
  The scan therefore fails when it is given another ignore file while that one exists.
- A comment on the line itself also omits a value, in the files and in the history:

  - gitleaks omits a line that contains `gitleaks:allow`.
  - betterleaks omits a line that contains `betterleaks:allow` or `gitleaks:allow`.
  - trufflehog omits a line that contains `trufflehog:ignore`.

  Such a line is in no ignore file and in no configuration, and a pull request can add it with the
  value. The scan therefore runs each scanner with the option that reports the line:
  `--ignore-gitleaks-allow`, `--no-allow-signatures`, or `--no-ignore-tag`.
- A line of `.betterleaksignore` is the SHA-256 of a value. It omits that value in every place: in
  every file, in every commit, and under every rule. A line of `.gitleaksignore` names one place.
  When a line of `.betterleaksignore` has another form, betterleaks ignores it with a warning.
  betterleaks then reports again the finding that the line was written for.
- A scanner is a release archive and not a module. Name its version and the SHA-256 of the archive,
  because a release tag can be moved to other content.
- trufflehog writes every value that it finds into its output, as text and as JSON. With `--redact`,
  betterleaks and gitleaks write `REDACTED` in its place. The log of a public repository is public
  (CIC-06). The report of betterleaks still contains the SHA-256 of each value, which is the
  fingerprint that the scan writes.
- When betterleaks and trufflehog are given the folder that contains `.git`, they read the `.git`
  folder as files. They then report again what the history scan reports. trufflehog takes a list of
  paths to omit. betterleaks has no such option, so its scan is given every item of the folder
  except `.git`.

betterleaks and trufflehog can check a value with the service that it seems to belong to.
betterleaks does so with `--validate` or `--analyze`, and trufflehog does so by default. The scan
disables that check with `--validate=false` and `--analyze=false` for betterleaks, and with
`--no-verification` for trufflehog. What such a check sends was not measured.

betterleaks 2 does not accept the files of betterleaks 1. It ends with an error for a configuration
that contains `[[allowlists]]`, which a `filter` replaces. It ignores a fingerprint in the form
`commit:file:rule:line`. The scan script therefore runs one major version of each scanner. A project
changes three things together: the version in its workflow, its configuration, and its ignore file.

The scan reads its ignore file, its configuration, and its own script from the commit that it scans.
On a pull request, that is the pull request's own copy. A change can therefore make the scan omit
the finding that the change adds. The scan guards against an accident, not against an author who
wants to avoid the scan.

Two things keep the omitted findings visible:

- Each run that completes says how much the ignore file and the configuration omit.
- A change to the ignore file, the configuration, the script, or the workflow is reviewed as a
  change to what the scan reports.

When a project has a second reader, it requires a review for those files (CIC-23). It can do so, for
example, with CODEOWNERS entries and the branch rule "Require review from Code Owners". GitHub's
documentation says this about them:

- An entry requires nothing without that branch rule.
- The code owners are taken from the base branch.
- An author cannot approve their own pull request.

In a repository with one maintainer, no branch rule binds the author. The line that the scan writes
is then the check to read.

The standards ship a scan that does all of this, for the one of the three scanners that the project
chooses. The installer adds it only on request, because the workflow of the scan uses the project's
CI time. `Install-CopilotStandards.ps1 -IncludeCredentialScan <scanner>` writes
`.github/scripts/Invoke-CredentialScan.ps1`, a workflow that runs it, and a configuration for the
scanner. The `powershell-credential-scan` skill adds the scan to a project and reads what its first
run reports. A project whose own scan works keeps it.

### A workflow with several jobs (CIC-15 to CIC-17)

```yaml
name: Build and release

on:
  pull_request:
    branches: [main]
  push:
    branches: [main]
    tags: ['v*']
  schedule:
    - cron: '0 2 * * *'

permissions:
  contents: read

jobs:
  build-and-test:
    strategy:
      fail-fast: false
      matrix:
        os: [ubuntu-latest, windows-latest, macos-latest]
    runs-on: ${{ matrix.os }}
    steps:
      - uses: actions/checkout@v7

      - name: Install build tools
        shell: pwsh
        run: |
          Install-PSResource -Name PSScriptAnalyzer -Version 1.25.0 -TrustRepository
          Install-PSResource -Name Pester -Version 6.3.0 -TrustRepository

      - name: Run Pester
        shell: pwsh
        run: ./Tests/Invoke-Tests.ps1 -TestType Unit -Environment CI -CodeCoverage

  security-scan:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v7

      - name: Run the security scans
        shell: pwsh
        run: ./build/Invoke-SecurityScan.ps1

  package-artifact:
    needs: [build-and-test, security-scan]
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v7

      - name: Stage the package
        shell: pwsh
        run: ./build/Publish-Module.ps1 -WhatIf

      - uses: actions/upload-artifact@v7
        with:
          name: module
          path: out/ModuleName

  deploy-environments:
    needs: package-artifact
    if: github.event_name == 'push' && github.ref == 'refs/heads/main'
    runs-on: ubuntu-latest
    environment: staging
    steps:
      - uses: actions/download-artifact@v8
        with:
          name: module
          path: out/ModuleName

      - name: Deploy
        shell: pwsh
        run: ./build/Deploy-Module.ps1 -Path ./out/ModuleName

  publish-gallery:
    needs: package-artifact
    if: github.event_name == 'push' && startsWith(github.ref, 'refs/tags/v')
    runs-on: ubuntu-latest
    environment: production
    steps:
      - uses: actions/download-artifact@v8
        with:
          name: module
          path: out/ModuleName

      - name: Publish to the PowerShell Gallery
        shell: pwsh
        env:
          GALLERY_API_KEY: ${{ secrets.GALLERY_API_KEY }}
        run: |
          $ErrorActionPreference = 'Stop'
          Publish-PSResource -Path ./out/ModuleName -ApiKey $env:GALLERY_API_KEY
```

The scripts under `build/` are the project's own, and the test runner is the one described under the
pull request workflow. The action versions are the releases that were current on 2026-11-16. Before
you copy one, look up the current release (CIC-09). The `staging` and `production` environments have
the protection rules, such as required reviewers. The `if` conditions run the deployment only for
the main branch and the publish only for a version tag.

The matrix lists the operating systems that the project declares. Windows PowerShell 5.1 is one more
job (CIC-03). PowerShell 7.4 and 7.5 are past end of support and are in no matrix (CIC-04).

GitHub's hosted runners have PowerShell 7.6, the LTS release, so `shell: pwsh` runs 7.6 there. A job
that tests on PowerShell 7.7 must install it first. That was the state of the Ubuntu 24.04, Windows
Server 2025, and macOS 15 images on 2026-11-17.

### Release, signing, and deployment (CIC-18 to CIC-20)

- Versioning: the next semantic version comes from the commit messages (PRQ-10 to PRQ-12). A
  development branch publishes a prerelease version. The release notes come from `CHANGELOG.md`
  (MOD-12).
- Code signing: keep the certificate in secure storage. Configure a timestamp server. After you
  sign, check each signature. Use the certificate type that each environment needs.
- Environment promotion:

| Environment | Deployment |
| --- | --- |
| Development | Automatic, on commits to a feature branch |
| Testing | Automatic, on commits to the main branch |
| Staging | Manual approval. Mirrors production |
| Production | Several approvals |

- Blue-green deployment, for a release without downtime:

  1. Deploy to the inactive environment slot.
  2. Run smoke tests and health checks.
  3. Switch traffic to the new deployment.
  4. Keep the previous version for a quick rollback.

### Metrics (CIC-21)

- Build performance: build execution time, test execution duration, artifact size, and resource
  usage.
- Deployment: deployment frequency and duration, failure rates and their root causes, mean time to
  recovery (MTTR), and change failure rate.

### Azure DevOps (CIC-22)

The CI pipeline can, for example, have these stages:

```text
Build and Validate
Security Scanning
Package Creation
Environment Deployments
PowerShell Gallery Publishing
```

CIC-22 says what the CI pipeline has besides these stages.
