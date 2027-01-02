# Changelog

This file follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Added

- STY-36 and STY-53 are new. STY-36 is about a source file that is not ASCII and that also runs on
  Windows PowerShell 5.1. It is saved as UTF-8 with a byte order mark. STY-53 says that a check that
  decides a removal covers everything that the removal covers. Both requirements were only in notes.
- TST-48 is new. Unless the user asks, an agent does not enable `Run.Parallel` or `Mock.Global`, or
  add a `Pester.BeforeContainer.ps1` file. TST-15 now covers a failed .NET method call when it is
  not certain how the error reaches `Should-Throw`. The test then asserts the message or the error
  ID. Both requirements were only in notes.
- SEC-54 and SEC-55 say that the permissions of a file for a secret are set before the secret is
  written. The requirement was only in a note.
- FUN-10 also covers a class of the module. FUN-13 says that the help of a command whose purpose is
  to change its input says so. FUN-32 says what counts as a refusal when a command compares the
  answer with a word. The three requirements were only in notes.
- CIC-12 says that the findings of the security gate go to the security monitoring system of the
  organization, when there is one. CIC-20 says that production needs several manual approvals.
  CIC-22 names the parallel jobs, the artifact management, and the automated rollback of a CI
  pipeline in Azure DevOps. CIC-23 requires a review by the second reader of a project, when there
  is one, for a change to the credential scan. These requirements were only in notes.
- ERR-02 says that a file that a caller dot-sources does not set strict mode. ERR-24 also covers
  text for callers, such as a README or a help example. ERR-30 says that an agent does not change
  the `Write-PSFMessage` calls of a project that requires PSFramework. The three requirements were
  only in notes.
- MOD-01 says when to add another folder. MOD-03 says who the copyright holder is when the
  attribution file names none: the author. MOD-11 says that the release refuses a tag that differs
  from `ModuleVersion`. The three requirements were only in notes.
- PLT-07 says when a related link is a bare topic name and when it is a URL. The choice was only in
  a note.
- FUN-13: an object that a function received as input belongs to the caller. The function does not
  add a member to it or change its properties, unless that is the purpose of the command. To add a
  property, the function returns a new object. `Add-Member` on the input left the new property on
  the caller's object, and a second call wrote `MemberAlreadyExists`.
- FUN-28: a parameter that takes a property name reads the name as a wildcard pattern. A property
  name that comes from data is not passed to such a parameter:

  - `-Property` of `Select-Object`, `Sort-Object`, `Group-Object`, `Measure-Object`, `Where-Object`,
    `Compare-Object`, `ConvertTo-Html`, `Join-String`, and the `Format-` commands.
  - `-GroupBy` and `-ExcludeProperty` of the `Format-` commands.
  - `-ExcludeProperty` and `-ExpandProperty` of `Select-Object`.
  - `-MemberName` of `ForEach-Object`, and `-Name` of `Get-Member`.

  For a column named `Price[USD]`, `Select-Object` and `Measure-Object` returned two other columns,
  `Sort-Object` sorted by another column, and `Where-Object` returned no rows. A script block that
  reads `PSObject.Properties[$name]` gives the right result.
- STY-24: a key or an identifier from input is compared with an ordinal comparison that states its
  case rule. This applies wherever a value that only looks like the expected one must not count as
  the expected one. A dictionary or a set of such keys gets the matching `StringComparer`. `-eq`,
  `-ceq`, `-in`, `-contains`, and a `switch` clause treat a composed and a decomposed accented
  letter as equal, and ignore a soft hyphen. A `@{}` key does so on Windows PowerShell 5.1 and not
  on PowerShell 7. `-Unique` keeps `a` and `A` apart on `Select-Object` and not on `Sort-Object`.
- FUN-07: a script block that is made in one place and run later reads the values that it was made
  for. In a loop that means `.GetNewClosure()`, without which every script block reads the last
  value. A closed script block no longer sees a private function and the `$script:` state of its
  module. The note says so, and how to give the script block both.
- VER-11: code does not depend on the older behavior of a feature that a PowerShell version changed. The
  requirement was only in a note.
- VER-12 and VER-13, whose requirements were only in notes. When a project is pinned to a version without
  support, an agent says so and recommends the current LTS. It does not silently change the target. When
  no target is declared and it is not clear which row of the table applies, the agent asks. If it cannot
  ask, it writes for 7.6 and says that it assumed the target.
- VER-06 also names `Send-MailMessage`, which is obsolete. The requirement was only in a note, and the
  compliance check already reported the command under this rule.
- DOC-23: the suppression of a finding of PSScriptAnalyzer has a justification, which says why the rule
  does not apply there. The requirement was only in a note, and a review already reported its absence.
- A writing profile for the text of this repository, `Documentation/Writing/writing-profile.md`. It is
  based on ASD-STE100 Simplified Technical English, issue 9. It has limits for sentences and
  paragraphs, and a glossary with one term for each thing. The installer does not copy it, and it does
  not apply to consuming repositories.
- The quality gate of this repository compares its text with the writing profile. A baseline has the
  permitted number of findings for each file. The gate fails when a number rises, and also when it
  falls and the baseline stays the same. `CONTRIBUTING.md` has the procedure.
- The core gives the meaning of `SHOULD NOT`, which STY-03 and STY-22 use, and of `MAY`, which SEC-55
  uses. `SHOULD NOT` is a default, as `SHOULD` is, and `MAY` is a permission.
- The `powershell-writing` skill is new. On request, it writes or edits the text of a project in
  short, plain sentences. Its limits are 25 words in a sentence, 20 in an instruction, six
  sentences in a paragraph, and no semicolon. It also has advice that cannot be counted, such as
  the active voice and one term for one thing. No rule sets these limits, so a review of a project
  reports nothing new.

### Changed

- The STY-24 note no longer retells what `-Unique` did on each command, to keep the style rules
  within their size budget. The evidence file for the style rules has it. No rule ID and no
  requirement changed.
- The FUN-28 note says in three groups what the listed parameters do with a name from data. That
  keeps the function rules within their size budget. The evidence file for the function rules has
  the result of each call. No rule ID and no other requirement changed.
- The notes of TST-18, TST-19, and TST-40 retell fewer measurements, to keep the Pester rules
  within their size budget. The evidence file for the Pester rules has the example run of TST-18,
  the third test of TST-19, and the paths of TST-40. No rule ID and no other requirement changed.
- The notes of SEC-09, SEC-12, and SEC-16 retell fewer measurements, to keep the security rules
  within their size budget. These left the notes: the run of the SEC-09 sample, the credential
  passed as `-Credential` alone, and the path of 40,000 characters. So did the caller without
  `try` and the start of the walk in the SEC-12 sample. The evidence file for the security rules
  has them. No rule ID and no other requirement changed.
- The writing profile check also reads comment-based help. `Tools/Test-WritingProfile.ps1` counts
  the length of its sentences and paragraphs, and its semicolons, as it does for Markdown. It no
  longer reads the code of an example, a help keyword with its value, or the lines under `.LINK`.
- The help of the examples under `standards/examples/` has shorter sentences in the active voice.
  These files show the new text: the function template of the core, the samples of SEC-09 and
  SEC-54, and the samples of the `powershell-logging` skill. The help of `Get-BasicServerInfo` in
  the worked examples and of `Get-TemplateFunction` in the module template has the same form. The
  synopsis of `New-PrivateFile` now has less than 80 characters (DOC-10). No code changed.
- The help of the scripts under `Tools/` has shorter sentences and lists. The credential scan writes
  its count after `Omitted from this scan:`, where it wrote `Left out of this scan:`, and its
  verbose lines start with `Omitted by`. Five error messages now also say what to do. Sixteen other
  messages have a different word, such as "has" for "holds". Twelve clauses of that help now name
  the script or the function that does the action. The code comments of those scripts name it too.
- The README files of the templates, the examples, the prompt folder, and the attribution folder
  have shorter sentences and lists. So do the attribution template and the attribution profile under
  `standards/attribution/`. A new project gets the new first paragraph in
  `.github/powershell-attribution.md`. The installer does not change a file that a project already
  has.
- The contributor documents have shorter sentences and lists: `CONTRIBUTING.md`, `SECURITY.md`,
  `CLAUDE.md`, and the pointer in `AGENTS.md`. `SECURITY.md` no longer says that the repository has
  no releases. No requirement changed.
- `README.md` has shorter sentences and lists. No command, no parameter, and no file name changed.
- The guide `v6-migration.md` has shorter sentences and lists. It now names PowerShell 7.7 as a
  supported version. No code sample and no requirement changed.
- The guides `test-execution.md` and `cicd-integration.md` have shorter sentences and lists, and use
  the term "CI pipeline". No code sample and no requirement changed.
- The guides `test-structure-guide.md` and `pester-configuration.md` have shorter sentences and
  lists. No code sample and no requirement changed.
- The text of the four test templates, for unit, integration, performance, and security tests, has
  shorter sentences and lists. No code sample and no requirement changed.
- The guides `mocking-patterns.md` and `test-data-guide.md` have shorter sentences and lists. No
  code sample and no requirement changed.
- The guides `assertion-guide.md` and `custom-assertions.md` have shorter sentences and lists. No
  code sample and no requirement changed.
- The skill `powershell-logging` has shorter sentences and lists. The steps that standardize the
  logging of a project have a section of their own. No requirement changed.
- The skill `powershell-credential-scan` has shorter sentences and lists. It prohibits an
  exception whose only purpose is to make the scan pass. No other requirement changed.
- The skills `powershell-review` and `powershell-security-review` have shorter sentences and lists.
  Each has a section about lookups and removals. No requirement changed.
- Six skills have shorter sentences, lists, and numbered steps: `powershell-new-function`,
  `powershell-new-module`, `powershell-write-tests`, `powershell-module-help`,
  `powershell-ci-pipeline`, and `powershell-performance-review`. The
  `powershell-ci-pipeline` skill now also says which paths to set for the test runner. No other
  requirement changed.
- The rules about style have shorter sentences and lists. STY-52 now lists the ways to discard an
  error. The compliance check reports a missing byte order mark under STY-36 in place of STY-06. No
  other rule ID and no other requirement changed.
- The rules about testing have shorter sentences and lists. No other rule ID and no other
  requirement changed.
- The rules about security have shorter sentences and lists. SEC-11 has the conditions of its
  exception in a list. The SEC-12 note no longer has the result of each error preference. The
  evidence file has these results. No rule ID and no other requirement changed.
- The rules about functions have shorter sentences and lists. The FUN-28 note no longer has the
  result of each command for an escaped name, or for a name that matches no other column. The
  evidence file has these results. No rule ID and no other requirement changed.
- The rules about CI have shorter sentences and lists, and use the term "CI pipeline". No rule ID
  and no other requirement changed.
- The rules about errors have shorter sentences and lists. No rule ID and no other requirement
  changed.
- The rules about modules have shorter sentences and lists. Some details about the tags, the release
  notes, and the icon of a package are now in the evidence file. No rule ID and no other requirement
  changed.
- The rules about command help have shorter sentences and lists. No rule ID and no other requirement
  changed.
- The rules about PowerShell versions have shorter sentences. No rule ID and no other requirement
  changed.
- The rules about help have shorter sentences and lists. No rule ID and no other requirement changed.
- The text of the core has shorter sentences. Its term for a departure that a code comment records is
  now "recorded exception", as in the notes of DOC-22. No requirement changed.
- The rules about pull requests have one instruction in each sentence. PRQ-52 now says clearly that
  the condition "unless the user asks" applies to each of its three actions. No requirement and no
  rule ID changed.
- The rules about README files have shorter sentences and lists. RDM-05 now says directly that a
  README has no marketing text. No requirement and no rule ID changed.
- The rules, the skills, and the Pester guides use American spelling, and have no semicolons in
  their sentences, headings, and tables. The notice at the top of each generated file has two
  sentences. SEC-55 has its four conditions in a list. No rule changed its meaning.
- The full measurements for some rules are in new files under
  `.github/instructions/powershell-evidence/`, one for each rule file. The rule file keeps each
  conclusion and each caution. It names the rules that have evidence. The installer copies the new
  folder, and no agent loads it automatically. An agent that works on a script thus loads about
  7,000 bytes less, and one that works on a test file about 9,000 bytes less. No rule changed.
- The rules that have an evidence file are:
  - Nine style rules
  - Three function rules
  - Five security rules
  - Eight testing rules
  - Four module rules
  - Three CI rules.
- The testing notes say which exception `Should-Throw -ExceptionType` compares for a failed .NET
  method call in a function. For an advanced function it is the `MethodInvocationException`, unless
  a bare `throw` passed the failure on. For any other function, Pester 6.3.0 compares the exception
  that the method raised, unless a `throw $_` passed it on.
- The ERR-11 note says that `-ErrorAction SilentlyContinue` suppresses a `throw` only when no `try`
  encloses the call or the `throw`. The DOC-03 note says when a `param()` block between the help and
  a function keeps the help for the script. Such a block has `[CmdletBinding()]` above it, or a
  blank line before or after it.
- The SEC-12 note says what happens when the root is not a full path, such as `.`, `R:`, or `\`. The
  function then looks at another folder and can answer `$true` for a link. The note also says which
  error preferences let a caller continue after a guard that ends with an error.
- The version rules list a JSON array from `ConvertFrom-Json` among the differences of Windows
  PowerShell 5.1, which writes the array as one object. The STY-42 note shows that `@()` around the
  call counts some arrays wrongly on one version or the other. `@()` does so with and without
  parentheses inside it. The note gives the form that keeps the array whole on both versions:
  `-NoEnumerate` where `ConvertFrom-Json` has the parameter.
- DOC-03: in a script without a `param()` block, two blank lines separate the help block from a
  function that follows it. With one, the block is the help of the function and `Get-Help` shows
  no synopsis for the script.
- The STY-32 note says when the `-Path` of `New-Item` is a pattern. With `-Name`, an item for the
  folder `a[1]` was created in the folder `a1`. The whole path of the new item goes in `-Path`.
- The STY-52 note says not to distinguish failures by the text of the message. That text differs
  between Windows PowerShell 5.1 and PowerShell 7, and with the UI culture.
- The samples of the standards follow STY-24. The cache of MOD-21 is a dictionary with an ordinal
  comparer, so that upper and lower case are now different keys. `Get-PagedResponse` (SEC-09)
  compares the scheme and the host of a next link ordinally. The signing sample (SEC-30) has its
  extensions in a set with a stated comparer. The removal sample of STY-52 puts the paths of what
  the code made into a set with an ordinal comparer. With `-notin`, it removed a folder that
  contained a file whose name differed from the name of its own file by a soft hyphen.
- SEC-12: a path that passes through a symbolic link or a junction below the allowed folder is
  refused. The `Test-PathInRoot` sample compared the text of the two paths. For a junction inside
  the root that points outside it, the sample answered "inside" while the file was written outside.
  The sample now also refuses each existing part of the path that is a reparse point. When it cannot
  resolve the path or read a part of it, the sample now answers `$false`, with an error that says
  why. A hard link is not seen, and the note says so.
- SEC-17: a file name from input is also refused when it ends in a period or a space. It is also
  refused when it is a name that Windows reserves for a device, such as `NUL`, `COM1`, or `COM` with
  a superscript digit. Those names pass the check against `GetInvalidFileNameChars()`, and Windows
  then addresses another item or a device with them. The parameter sample and `Protect-UserInput`
  make the check.
- TST-05: a test file imports the module under test unless the copy from its own folder is the only
  copy loaded. It removes every other copy first. The guard tested the name alone, so with an
  installed release of the module loaded in the session the tests ran the installed code. The rule's
  sample, the test templates, the guides, and the tests of the module template now count the loaded
  copies and compare `ModuleBase`. A test file that was written from the earlier sample still has
  the guard by name.

  A CI pipeline that imports a staged copy and then runs the tests now tests the source beside them.
  The note says how a project points the tests at the staged copy.
- TST-22: where no other call is permitted, a call count uses `-ExclusiveFilter`. A count with
  `-ParameterFilter` passes when the mock was also called with other arguments. The sample under
  TST-19 and a test of the module template now count with `-ExclusiveFilter`. So do the tests of the
  paging example and of the basic function example. The tests of the logging example count every
  call beside each filtered count.

  In the unit test template and the security test template, the samples that passed the filter in a
  splatted hashtable do the same. The test of the DELETE request and the test of the encrypted
  transmission use `ExclusiveFilter`. The test that stops at a failure counts every request.
- TST-43: a test of an injection attempt also asserts that the input did not run. The security test
  template has a function that accepts free text. Its test has a payload that would create a file,
  and asserts that the file is not there.
- `SECURITY.md` names each script under `Tools/` in "What the tooling touches". The section did not
  say that `Tools/Invoke-CredentialScan.ps1` downloads and runs a scanner, or that
  `Tools/Find-DependencyUpdate.ps1` sends requests to the network. It also names three more things
  that the installer writes: the attribution file, the analyzer settings, and the credential scan.
- The help of the module example under `powershell-standards/Examples/Module-Structure-Example/`
  says that `Get-ExampleData` returns its objects, where it said "emits". The help of the examples
  under `standards/examples/` already says "returns". The compiled help is built again.
- The help of `Import-TemplateSetting` in the module template and of `Get-BasicServerInfo` in the
  worked examples names what does the action in three more sentences. No code changed.
- The evidence files for the style rules and the function rules follow the writing profile. They
  had 18 sentences of more than 25 words. Each version, each condition, and each result is the
  same. The baseline of the prose check is now empty.
- The `powershell-ci-pipeline` skill names what the runner of the test guide needs beside it: the
  helper file, the settings file, and a `Tests/TestData` folder. It adds the push trigger and the
  nightly trigger of CIC-17, and it uses `ubuntu-latest` when a project declares no operating system.
  The runner has a suppression of `PSAvoidUsingWriteHost` with a justification. Without it, a gate
  that fails for each finding of PSScriptAnalyzer failed for the runner itself. The minimal gate
  of the test rules and the gate script of the CI guide list the uncovered commands with
  `Write-Warning`, for the same reason.
- The `powershell-write-tests` skill runs PSScriptAnalyzer on the test files. It says what to do with
  `PSUseDeclaredVarsMoreThanAssignments`, which reports a variable that one block assigns and another
  block reads. The `powershell-new-function` skill adds a new function to the README, the help
  Markdown, and the changelog of a module that has them. It says that a function that returns
  nothing has no `[OutputType()]`. TST-18 says to remove or change the guarded line. Both skills say
  that the fault for a test of a limit or of a default is a changed value.
- The `powershell-new-module` skill asks if the module is the root of the repository. An author, a
  company, or a copyright holder that the user gives takes precedence over the attribution file. A
  coverage path does not name a folder that has no file yet. The `powershell-module-help` skill
  says to replace each placeholder in double braces, and names one that does not start with
  `Fill in`. Its checks now include the drift checks of PLT-09 and the headings under `## INPUTS`
  and `## OUTPUTS`.
- The report of the `powershell-review` skill has a group and a heading for each finding. The group
  follows the statement that the code breaks. A defect, a finding of a statement that has neither
  MUST nor SHOULD, and a finding of PSScriptAnalyzer that no rule covers had no group. The report of
  the `powershell-security-review` skill gives the reason for the tier of a finding whose tier the
  rules do not give.
- The `powershell-performance-review` skill starts with the cause that takes the most time. It says
  how to measure code that is too slow to run with the real input. It says that a hashtable does not
  find every key that `-eq` finds, and that an index with a `$null` key is an error.
- The `powershell-credential-scan` skill says how to decide if a finding is a real credential, and to
  ask the user in case of doubt. It says that the installer also updates the other files of the
  standards. Its report repeats what the skill tells the user about the files that decide what the
  scan reports.
- The `powershell-logging` skill says that a message loses the text of an exception on purpose.
  `-Target` takes a path as the caller gave it. Its report names each status message that the
  console no longer shows.
- An instruction that has none of the words MUST, SHOULD, and MAY is a requirement, and the core
  says so. The report of the `powershell-review` skill puts a finding of such an instruction in its
  first group. The heading of that group is now "Defects and requirements". STY-43, STY-44, and
  STY-45 said "prefer" and now say SHOULD, so each of them stays a default.
- `Tools/Test-StandardsCompliance.ps1` reports each finding of a requirement with the severity
  Error. That changes STY-07, and each finding of PSScriptAnalyzer that has the ID of a requirement.
  The check thus fails for a finding of STY-05, STY-14, or STY-15 that PSScriptAnalyzer reports with
  Information, which it passed before.
- DOC-18: a value that the user gives for the author, the company, or the copyright holder comes
  before the value of the attribution file. The note on the manifest in the module rules says the
  same.
- TST-30: a block that has `-AllowNullOrEmptyForEach` has a comment above it that says why its list
  can be empty. The unit test template shows such a comment. The integration test template, the test
  data guide, and the migration guide name the comment where they name the switch.
- The `powershell-security-review` skill has a table that gives the tier of a finding whose tier
  the rules do not give. The tier follows from what a person gets from the problem and from what
  that person needs first. The skill defines each column, and gives the tier of a finding that
  fits no row. Two reviews of the same code thus give the same tier.
- The custom assertion guide for Pester names its exception to FUN-21: a function that calls
  `New-ShouldAssertion` has no `process` block. Its first sample has the suppression of
  `PSUseProcessBlockForPipelineCommand` with a justification. The samples no longer assign a
  parameter (STY-16).
- The sync workflow that the installer adds pins `peter-evans/create-pull-request` at v8.1.5, by the
  commit of that tag. It pinned v8.1.4. A project gets the new pin when it updates its workflow
  file.
- The credential scan runs trufflehog 3.101.0, pinned by the SHA-256 of each of its six release
  archives. A scan that the installer adds with `-IncludeCredentialScan trufflehog` gets the same
  pin. Tests now check the statements of the CI rules about trufflehog in CI, on Linux, macOS, and
  Windows. They hold on 3.101.0 as written. The share of random values that it omits was
  measured once more, and the figures in the evidence file are new.

### Fixed

- The assertion guide for Pester no longer gives `Should-BeString` as an exact comparison of the
  text of a file. `Should-Be` and `Should-BeString` pass for two texts that differ only by a soft
  hyphen, the second also with `-CaseSensitive`. The guide and a new row in the notes of the Pester rules say
  to add an ordinal comparison for exact text (STY-24). The measurements are under TST-11 in the
  evidence file for the Pester rules.
- The sample of STY-34 compares the text of a file with `[string]::Equals()` and `Ordinal`. It used
  `-ceq`, which takes two texts as equal when they differ only by a soft hyphen (STY-24). The
  sample of TST-18 compares the changed text the same way.
- `Tools/Build-AgentInstructions.ps1 -Check` reports a generated file that differs from its source
  only by such a character. `Tools/Install-CopilotStandards.ps1` updates an installed file that
  differs that way, and `Tools/Update-WritingProfileBaseline.ps1` writes the baseline again. Each
  compared with `-ceq` or `-cne` and found no difference.
- The credential scan says what git wrote when git gives it no folder to scan. Its error said "is
  not inside a git repository" also for a repository without a work tree, and for a repository that
  git refuses for its owner. The help of `Tools/Install-CopilotStandards.ps1` says that `-Force`
  replaces a workflow of the credential scan that the project changed. It said that the script never
  replaces that workflow.
- The README of the examples gives the folder of the negative example,
  `Documentation/Anti-Patterns/`, in its links and in its two commands. The commands named a file
  that is not in the examples folder. The first command failed, and the second ran only the tests of
  the function example.
- `SECURITY.md` says which consuming repositories receive a fix at their next sync: those that
  install from `main`. A repository that set `STANDARDS_REF` to a release tag or a commit receives a
  fix only when it changes that value. `CLAUDE.md` says that only the generated files under
  `.github/`, `.claude/`, and `.agents/` are not edited by hand. It said that of each file there
  except the Pester guides and the evidence files, and thus of the workflows.
- The README names both Claude Code rules that have no `paths`. The rule for pull requests also
  loads when a session starts, and the README said that only one rule does. The README also said
  that the module template has one function to replace, and it has two.
- `Tools/Build-AgentInstructions.ps1` copies a rule with a vertical list into the core as a whole. It
  stopped at the first empty line or at the second line of an item, and no error appeared. A line of a
  rule without an indentation of two spaces is now an error.
- The installer distinguishes a name that only looks like one of its own from that name. It compared
  paths with `-contains` and names with `-like`, which ignore a soft hyphen and take two forms of an
  accented letter for one. A file whose name only looks like the name of an installed one counted as
  installed and stayed. A folder whose name only looks like `instructions`, or like `powershell-`
  and a skill name, was listed as a location that the standards own. Files in it were then removed.
  The installer and the build script now compare a name by its characters (STY-24).

  A name that differs from one of theirs by case alone is taken for it only where the file system
  does so. The folder is asked, not the platform. Thus the answer is also right for a Linux process
  on a file system that ignores case, and for a macOS volume that does not.
- The PSScriptAnalyzer step of the CI samples reports a file that does not parse. The samples called
  the analyzer with `-Severity Error, Warning`. The analyzer gives a parse error a severity of its
  own, `ParseError`, which that list omits. For a file with unclosed braces, the call returned
  nothing and the step passed. The samples now pass `-Severity ParseError, Error, Warning`, and
  CIC-01 requires `ParseError` in every severity filter. The `Severity` key of a settings file
  filters the same way, and CIC-01 names it too.

  A workflow that was copied from the sample has the old list. Add `ParseError` to it. If the
  project has a `Severity` key in `PSScriptAnalyzerSettings.psd1`, add `ParseError` to that key too.
- `Tools/Invoke-QualityGate.ps1` does not run the tests of another checkout inside the repository
  folder, such as a worktree under `.claude/worktrees`. It ran both copies of each test, and failed
  because two copies of a module were loaded, for a commit that passes in CI.
  `Tools/Test-StandardsCompliance.ps1` omits such a checkout too when it is given the folder around
  it. A clone or a submodule inside a project was checked before and is not checked now. To check
  it, give its own folder as `-Path`.

  Both scripts write a warning that names each folder that they omit. In a folder that is not in a
  checkout itself, such as a folder of clones, they omit nothing. Both use the new
  `Tools/Get-NestedCheckout.ps1`, which finds a worktree, a clone, or a submodule by its `.git`
  item.
- TST-30 has the exception that three Pester guides already describe. A block for which an empty
  list is a correct result passes `-AllowNullOrEmptyForEach`, and a security test does not have
  that switch. Before, a review by rule ID reported the sample of the unit test template. Six
  Pester guides and templates now name TST-30 for the exception.
- The SEC-12 sample `Test-PathInRoot` refuses a root that is not a full path, such as `.`, `R:`, or
  `\`. It also refuses a child path that starts at a drive or a separator and is not a full path,
  such as `R:a.txt`. It answers `$false` and writes an error. Before, it checked another folder
  than the caller meant, and it could answer `$true` for a path outside the root.
- PLT-09 has a fourth case: the project commits `en-US/`, and the committed help file differs from
  a build of the Markdown. The note "The CI drift gate" has a sample that makes the comparison. The
  two checks that the note already had read the Markdown and the module only, so stale compiled
  help passed them.
- The `powershell-logging` skill says how a script without a manifest declares PSFramework, with a
  `#requires -Modules` line. In the script and in a test, the agent reads the state of the
  `filesystem` provider before it disables the provider. Step 1, step 6, and the section "Report"
  now agree about a failed import. The agent continues only when the user asks, and it names the
  checks that it could not run.
- The section "The tests" of the `powershell-logging` skill names the stand-in for
  `Write-PSFMessage`. With it, a test that dot-sources the function file runs without the module.
  The tests of a module that requires PSFramework do not.
- The core rules and the `powershell-logging` skill pass `-Recurse` to PSScriptAnalyzer for a
  folder, as the review skills do. The note "PSScriptAnalyzer settings" of the CI rules says what
  the switch is for. Without it, the files in subfolders were not read.
- The `powershell-ci-pipeline` skill makes the PSScriptAnalyzer step of a workflow pass `-Recurse`
  for a folder. The step also names `ParseError` in a severity list. Both are true for a workflow
  that the skill extends too. The note "PSScriptAnalyzer settings" of the CI rules, that skill, and
  `powershell-review` say that `-Path` names the folder itself. With a pattern such as `*.ps1`,
  `-Recurse` does not read the files in subfolders.
- The help of `Tools/Invoke-QualityGate.ps1` said that the default of `-CoveragePath` omits
  `Test-QualityGates.ps1`. That file is in `Documentation/Anti-Patterns/`, which is not one of the
  measured folders, and the help now says so. The header of the negative example gives the path of
  the example to copy.
- `Tools/Test-StandardsCompliance.ps1` does not report `PSMissingModuleManifestField` for a data
  file whose hashtable has no key. PSScriptAnalyzer takes such a file for a module manifest.
- `Tools/Test-StandardsCompliance.ps1` reports a missing byte order mark (STY-36) only for a file
  that runs on Windows PowerShell 5.1. It reported one for each file with a character that is not
  ASCII, also for a file that requires PowerShell 7.6. The `#requires` line of the file decides.
  - A file without one takes the nearest declaration, in its folder or in a folder above. That is
    a module manifest, or the `#requires` line of a script (VER-01, VER-02).
  - The check reads only the `PowerShellVersion` and `CompatiblePSEditions` keys of a manifest. A
    manifest that does not parse, or whose value for one of them is not a constant, keeps the
    finding.
- `Tools/Test-StandardsCompliance.ps1` reports a command that only Windows PowerShell has
  (VER-06) only for a file that targets PowerShell 7. It reported `Get-EventLog` and `Get-WmiObject`
  also in a project that declares only the Desktop edition.
  - A file does not target PowerShell 7 when its declaration names the Desktop edition and not
    Core: `#requires -PSEdition Desktop`, or `CompatiblePSEditions` with `Desktop` alone.
  - A version before 6 without an edition names the least version, in a `#requires` line and in a
    manifest. The search then goes on in the folders above for a declaration that names an
    edition, and the finding stays when none does.
  - The byte order mark finding (STY-36) is no longer reported for a file whose `#requires` lines
    name a version before 6 and the Core edition.
  - `Send-MailMessage` stays a finding for each target.
- The parameter check in the PLT-09 note passes for a command that declares
  `SupportsShouldProcess`. It removed `Confirm` and `WhatIf` from the parameters of the command but
  not from those of the Markdown, so it failed for each such command. It now omits only the common
  parameters, and also fails when a command gains or loses `SupportsShouldProcess`.
  - The message of the check names both lists of parameters.
  - `Update-MarkdownCommandHelp` keeps a parameter that the command no longer has. The PlatyPS
    rules show how to remove one with PlatyPS and keep the written text.
  - The `powershell-module-help` skill has that step.
- Two samples of the test templates follow their rules. The integration test of a missing thing
  passes `-ErrorAction Continue` (TST-17, TST-19). The security test that asserts no prompt mocks
  `Read-Host` as well as `Get-Credential` (SEC-05).
- Statements in four Pester guides are corrected:
  - The unit test template names each part of TST-41.
  - The performance test template says which tests save a figure, and which tests the warm-up
    covers.
  - The configuration guide says that Pester accepts the value `Minimal`.
  - The test data guide names the condition of TST-48 for a shared setup file, in two places.
- The runner of the test execution guide shows the hint that fits the failure. A test that calls
  `Assert-MockCalled` got the hint for a command that was not found. A file with an empty
  `-ForEach` got no hint, because only a failed test got one. The table of messages has a row for
  `Assert-MockCalled`. Three more corrections:
  - The runner ended with an index error when the setup of a block or of a file failed. It now
    prints such a test without an error of its own, and prints each failed block with its error.
  - Only the message decides the hint. The name of a test decided it too, so a test that names
    `Timeout` or `Connection` got that hint for each failure.
  - The hint for an empty `-ForEach` no longer matches a message that names `ForEach-Object`.
- Five skills no longer omit a step or name a thing that a project can lack:
  - `powershell-credential-scan` says that the workflow runs for a pull request and not for a push
    of another branch. It names the workflow that has the job after the job moved, and reads the
    triggers of that workflow. It sets the name of the default branch when that is not `main`.
  - `powershell-review` and `powershell-security-review` pass `-Recurse` to PSScriptAnalyzer for a
    folder. Without it, the files in subfolders were not read.
  - `powershell-module-help` imports the module with `-Force` or in a new session before the check
    with `Get-Help`. A session that read the help showed the help of the earlier build. The PlatyPS
    rules say the same.
  - `powershell-new-function` lists pipeline input and both outcomes of a `Test-` function among
    the tests (TST-44, TST-41). `powershell-write-tests` names the same two rules.
- The `powershell-credential-scan` skill ran the installer without `-Agent`, so the run wrote the
  files of all three agents. In a project that uses fewer agents, a request for a scan thus added
  files that the project did not ask for. The skill now passes the agents of the project.
- The text on a coverage path that names nothing gave one outcome, 0 percent with the result
  `Passed`. That is the outcome when the session has the error preference `Continue`. When it has
  `Stop`, as a step of a CI pipeline has, `Invoke-Pester` returns nothing, and a gate script fails
  with `Pester ran no tests.`. The test rules, their evidence file, three guides, and the
  `powershell-new-module` skill now give both outcomes. The texts say that the error above that
  message has the cause.
- `Install-CopilotStandards.ps1 -Force` replaced a `.github/workflows/credential-scan.yml` that the
  project changed. The help, the README, and the workflow guide said that the installer never
  replaces that file. The installer now never replaces it, also not with `-Force`. It treats the
  file as it treats the configuration of the scanner. The help of `-Force` names each such file.
  When `-IncludeCredentialScan` names another scanner than that workflow runs, a warning names both
  and says which values to change.
- The installer did not update `PSScriptAnalyzerSettings.psd1` or the sync workflow that it
  installed. It could not tell its own copy from a file of the project. It now writes each
  with a first line that starts with `# Generated from`, and replaces a copy that has the line. A
  project that changes its copy removes the line. A copy from an earlier installation has no such
  line. To get the line, run the installer once with `-Force` and the parameter of the file.
- A project that has the installed analyzer settings gets each later version of them from the sync.
  The sync does not change its own workflow file. When that file differs from the current one, the
  installer writes a warning, and a run with `-IncludeSyncWorkflow` updates the file. The warning
  also comes for a sync workflow without the first line, and then names `-Force`.
- The installer keeps the configuration of a sync workflow that it replaces: `STANDARDS_REPO`,
  `STANDARDS_REF`, `STANDARDS_AGENTS`, and the `cron` line. A copy that differs from the current
  file only in these values is current, and gets no warning.
- The sync workflow shows each warning of the installer as an annotation of its run. It also writes
  the warnings into the pull request that it opens. A warning in the log of a scheduled run had no
  reader. A project gets this with its next update of the workflow file.
- The README said that the installer never replaces a file that the project wrote. It replaces such
  a file with `-Force`, and the README now says so and names the three files that it never
  replaces. The warning for a file that the installer did not replace no longer says that the
  installer did not install the file.
- PRQ-33 forbade an edit of each installed file, also of the attribution file, which the project
  must complete (DOC-18). The rule now has the exception for a file that belongs to the project.
  Its note did not name the Pester guides and the skills, which an update also replaces. The note
  now lists the three marks of a file that an update replaces, and the files that no update
  replaces. A test compares the note with what a second installation replaces.
- The file scan of `Invoke-CredentialScan.ps1` also reported the files of a worktree inside the
  repository, such as one under `.claude/worktrees/`. A value that the ignore file covers was then
  reported again at the path of the worktree, and the scan failed. The file scan now leaves out
  what a scanner reports below such a worktree, because the history scan reads its branch. The
  "Omitted from this scan" warning names each such folder. A clone or a submodule inside the
  repository stays in the file scan.
- Two worktrees stay in the file scan. One is a worktree without a branch whose commit no branch
  and no tag has. A scanner that reads a clone does not read that commit in the history. The other
  is a worktree whose folder was deleted and that git still lists. The checkout nearest to a file
  decides. Each of these, and a clone or a submodule, is thus read also inside a worktree that is
  left out.
- The tests of the logging sample passed also when the script did not turn the own log of
  PSFramework off. They read only the state of the provider after a run. A test now sends
  that log to a folder of its own and asserts that no message of the script is there. The
  `powershell-logging` skill describes the test.
- On Windows PowerShell 5.1, the own log of PSFramework has no file for the messages that the
  `powershell-logging` skill prescribes. A test of the files thus cannot fail there. The skill now
  describes an assertion on the state of the provider at each message, which works on each version.
  The sample has a test for it.
- The tests of the logging sample wrote messages to the own log of PSFramework, in the profile of
  the account. A block of tests disabled that log and enabled it again at its end, and the log then
  wrote what the tests had sent. Each block now calls `Wait-PSFMessage` before it enables the log
  again. The `powershell-logging` skill says so, and a test guards it.
- The Pester rules and guides say what a test takes from the script that calls `Invoke-Pester`. In a
  sequential run, strict mode and the error preference of that script also apply in the test files.
  In a parallel run, they do not. The execution guide has the table. Statements that gave the result
  of one case only now name the condition. One of them said that a test file has no strict mode
  unless its `BeforeAll` sets it.
- The Pester guides say where the error of a run without test files goes: to the information stream.
  The same is true for a configuration value that Pester rejects when the run starts.
- Two tests of the performance test template no longer fail at random on PowerShell 7. The consistency
  test computed the length of its measurements from one slow call. The concurrency test compared new
  processes with a session that was already warm. It now compares five jobs with one job, and it finds
  a function whose calls wait for each other.
- The test runner of the execution guide says `Required module missing: Pester.` when no Pester is
  installed. Before, its check of the environment ended with an error about the property `Version`.
- Five notes gave a result without its condition, or gave a wrong one:
  - STY-52: under the error preference `Stop`, `2>$null` raises the error of a lookup. It hides the
    error only under `Continue`.
  - ERR-11: `Write-Error -ErrorAction Stop` also keeps the original exception with `-Exception`, and
    not only with `-ErrorRecord`.
  - MOD-05: without its `try` and `throw`, a root module continues past a file that does not parse. It
    does so only for a caller that does not stop on errors. A file that throws ends the import.
  - Before PowerShell 7.6, `Join-Path -ChildPath` rejects an array. The note said that it joined the
    array into one segment.
  - STY-40: for 40,000 elements on PowerShell 7, `+=` takes about three times as long as
    `List.Add()`. The note said that it was more than ten times slower.
- The PlatyPS rules say that `New-MarkdownCommandHelp` and `Update-MarkdownCommandHelp` fail under
  strict mode, which ERR-01 requires in a script. They show how a script calls the two commands. They
  also say that an update fails while the backup of an earlier one is there. The
  `powershell-module-help` skill says both.
- No test failed when the SEC-12 sample compared a path with a root without its last separator. Such
  a comparison takes the folder `root2` for a part of `root`. A test now has that case, and the case
  of a full path outside the root.
- Three tests of the installer failed on Windows PowerShell 5.1, which the installer supports. They
  read `$IsWindows`, or called an overload of `Contains()` that 5.1 does not have. The gate runs on
  PowerShell 7, so no check showed it. A CI job now runs the tests of the installer on 5.1, and
  `main` requires it. A second job runs the tests of the examples there, because the rules say that
  the templates run on 5.1.
- The installer wrote each new sync workflow with all three agents, whatever `-Agent` named. The
  first sync of a project that uses fewer agents then added the files of the others. The workflow
  now names the agents of `-Agent`. The installer keeps the value of a sync workflow that is already
  there. When that value and `-Agent` differ, a warning names both.
- Some commands add the sync workflow or the credential scan to a project that already has the
  standards. The README, the workflow guide, and the help of the installer gave them without a word
  about `-Agent`. In a project that uses fewer agents, such a command also installs the files of the
  others. The texts now say to give the same agents again. The warning for an outdated sync workflow
  gives its command with the agents of the run.

## [2.1.0] - 2026-12-22

### Added

- TST-18: a new test is run once against the fault before it is committed. The guarded line is taken
  out, or the old code is put back, and the test has to fail for the reason its name gives. This is
  required of a test that guards a fix or a rule, and of each part of a contract test. The notes
  show how to make the change and restore the file in `finally`, and a measured case: a test for a
  function that turns strict mode off passes with that line removed, because Pester runs a test
  file without strict mode unless the file sets it. The `powershell-write-tests` skill does this as
  its last step and reports the change that it tried, and the `powershell-new-function` and
  `powershell-new-module` skills do it for the tests they write. The Verification section of a pull
  request names the change for a test that guards a fix or a rule, one for each part of a contract
  test.
- A check for newer releases of what the repository pins. `Tools/Dependencies.psd1` lists each pin
  and the text in each file that installs or requires it, and `Tools/Find-DependencyUpdate.ps1`
  looks up the latest release in the PowerShell Gallery or on GitHub. A workflow runs it on the 1st
  and 15th of each month and keeps one issue open for each pinned dependency that is behind, titled
  `Move the <pin> pin to <version>`, so that each release is tested and moved on its own. The issue
  moves to a still newer release, and closes once the pin is current. Dependabot opens a monthly
  pull request for the GitHub Actions in `.github/workflows`.
- TST-19: a test of a failure path passes `-ErrorAction Continue` to the command under test, or
  `-ErrorAction Stop` where it asserts the throw, and not `SilentlyContinue` or `Ignore`. TST-41
  asks for both where a function goes on past a failed item, because such a function ends at its
  report for a caller that asked to stop (ERR-17). The notes hold the pair of tests and what was
  measured: for a function that reports before its cleanup, only the test under `Stop` fails.
  `Tools/Test-StandardsCompliance.ps1` reports a test file that silences the command or script it
  is named after, and lists a call whose silence a `# Exception to TST-19:` comment records, in any
  test file. The unit test template, a sample of the mocking guide, and a test of the
  `Get-FolderSize` example did so, and now pass `-ErrorAction Continue`. The test of that example
  which asserts what a silent caller receives records its exception. The `powershell-write-tests`
  and `powershell-new-function` skills name both preferences and the rule.
- STY-52: a lookup whose answer decides what the code removes, keeps, reuses, or reports as the
  state of a system does not discard the error of the lookup, whether with
  `-ErrorAction SilentlyContinue` or `Ignore`, with `2>$null`, with an `$ErrorActionPreference`
  that silences it, or in a `catch` that returns an empty answer. A lookup that failed gives the
  same empty answer there as one that found nothing, so code that removes a folder when its listing
  is empty removes a folder that it could not read. Such a lookup runs with `-ErrorAction Stop` in
  `try`, and its `catch` tells "not found" from every other failure. STY-51 keeps the null test for
  a probe that only feeds a message or an optional feature. The two review skills report such a
  lookup when it guards a removal or a change, decides what is kept or reused, or becomes a count
  or a state in a report.
- ERR-17 and ERR-18 say where a function reports an error. In the `catch` for one item the report
  comes last, after the function has recorded the failure and removed what the item left behind,
  and a function that reports collected errors at its end writes its result first. Under
  `$ErrorActionPreference = 'Stop'` or `-ErrorAction Stop` the report ends the function, measured
  on PowerShell 7.7.1, 7.6.11, and Windows PowerShell 5.1. `Test-StandardsCompliance.ps1` reports a
  statement that follows the report in a `catch` block.
- STY-09: a length limit is met by breaking the line or by rewording, never by removing content. An
  error message, a comment, and the justification of a suppression keep what they said. DOC-10 says
  the same of a synopsis: one that is too long is rewritten, not cut off, and its detail moves to
  the description. A change of layout alone leaves the nesting of a condition and the arguments of
  a call as readable as they were. The notes show a justification that is continued on the next
  line as one string literal, because PSScriptAnalyzer 1.25.0 does not apply a suppression whose
  justification is joined from two strings. The two review skills read the justification of a
  suppression and report one whose reason is missing or cut off. PRQ-35 asks a pull request that
  applies a layout or length rule across existing code to say how the result was checked for
  meaning.

### Changed

- STY-52 says which forms of a listing hide a folder that cannot be listed even under
  `-ErrorAction Stop`: a wildcard in the path, and on PowerShell 7 `-Filter` without `-Recurse`.
  Where the answer decides a removal or a reported state, list the folder by `-LiteralPath` without
  `-Filter` and match the names in the code. STY-43 names that case as the exception to filtering at
  the source, the samples under STY-42 and FUN-30 list that way, and the `powershell-review` and
  `powershell-security-review` skills look for such a listing.
- The credential scan runs betterleaks 2.0.3, and no longer runs betterleaks 1. This is a breaking
  change for a project that installed the scan with `-IncludeCredentialScan betterleaks`: an update
  of the standards replaces its scan script, and the scan then fails with
  `has another major version` until the project changes three files of its own, in one pull
  request. The error names them, and it comes before the script reads the ignore file. Its
  workflow names the new version and the SHA-256 of the archive for its runner. Its
  `.betterleaks.toml` is replaced, because betterleaks 2 ends with an error for `[[allowlists]]`:
  an exception is now a condition of a `filter` expression, as in the new
  `Templates/CredentialScan/betterleaks.toml`. And its `.betterleaksignore` is written again: a
  line is now the SHA-256 of a value and leaves that value out in every place, where a line of
  betterleaks 1 named one place. The scan fails for a line in any other form, which betterleaks
  itself passes over with a warning. The `powershell-credential-scan` skill has the steps. The scan
  also reads what a merge commit itself added, gives betterleaks every item of the repository but
  `.git`, whose objects betterleaks 2 reads as files, fails when the report says that the scan is
  incomplete, and runs betterleaks without the `BETTERLEAKS_` environment variables, through which
  a configuration or an ignore file would reach it uncounted. The fingerprint of a finding of
  betterleaks is the SHA-256 of its value. The statements of the CI rules and the skill about
  betterleaks were measured again with 2.0.3. Scans with gitleaks and trufflehog are unchanged.
- A file that a command writes on purpose to hold a secret is a credential store, and no longer a
  SEC-06 finding in every review. SEC-54 says where a secret that is kept for later use goes: a
  secret vault, or a file that only the current user has access to and that holds the secret
  encrypted, with help that says what is stored. SEC-55 allows plain-text credentials for a person
  to read only for accounts that the code itself created in a test environment, only when the
  caller asks for the file. The notes say what the permissions are on each platform, and the new
  example `New-PrivateFile` sets them before the secret is written. `Export-Clixml` of a credential
  encrypts on Windows only, so such a file does not meet SEC-54 on Linux or macOS. The security
  review skill checks such a file against the two rules.
- The credential scan runs trufflehog 3.100.1, pinned by the SHA-256 of each of its six release
  archives, and a scan that the installer adds with `-IncludeCredentialScan trufflehog` gets the same
  pin. The statements of the CI rules and the `powershell-credential-scan` skill about trufflehog
  were measured again on 3.100.1 on Linux, macOS, and Windows, and hold as written; only the share
  of random values that it leaves out is restated from the new runs.
- The sync workflow that the installer adds pins `peter-evans/create-pull-request` at v8.1.4, by the
  commit of that tag. It pinned v8.1.3.
- The README shows what the installer writes: the start and the end of its table, with the number of
  rows in a new project, and a filter that lists only the files that a run changed. A test compares
  both with the installer's real output.
- PLT-01 requires Microsoft.PowerShell.PlatyPS 1.0.4 or later, where it required 1.0.3, and the
  tool versions, the drift gate sample, and the `powershell-module-help` skill name 1.0.4 as well.
  A project on 1.0.3 only has to update the module: every statement of the help rules about it was
  run again on 1.0.4 beside 1.0.3, on PowerShell 7.6 and Windows PowerShell 5.1, and the two
  versions gave the same result for each, so no help Markdown changes.
- SEC-16 no longer limits a path to 1,000 characters. The limit stays for names, IDs, addresses,
  and other text, and the platform sets the maximum length of a path.
- The statements that name a servicing release of PowerShell were measured again on PowerShell
  7.6.11 and 7.7.1, with Windows PowerShell 5.1 beside them, and name those versions: the table of
  what a calling script sees, the web request statements of SEC-09, the features and the changed
  behaviour of 7.7, and the PSFramework statements of the `powershell-logging` skill. Each holds
  as written but one, and no rule changed. The skill said that the last message is missing from
  the log file when a process ends without `Wait-PSFMessage`. One of 2,000 messages was missing,
  and never the last one, so the skill and its example script now say "a message".
- SEC-11, SEC-18, and SEC-19 cover input that code puts into a command, a query, or a path that it
  builds. A command line that the caller hands over to be run as given, such as an install command
  under test, is passed whole, without a token check or sanitizing, when it runs with the caller's
  own rights, the help says that it is run as a command, and the code does not put it into
  PowerShell that it builds itself. Passing it as the command of `cmd.exe /c` or
  `powershell.exe -Command` is that case.
- The rules and the Pester guides target Pester 6.3.0, and every statement in them about Pester was
  run again on it under PowerShell 7.6 and Windows PowerShell 5.1. TST-14 now says that
  `Should-BeCollection` compares the items in order, with `-IgnoreOrder` to opt out. The texts also
  follow these changes of 6.3.0: `Should-Throw -ExceptionType` compares the exception that a method
  call in its own script block raised, a configuration key that is not an option is an error when
  the configuration is created and `GetUnknownKeys()` is gone, an empty or `$null` `-ForEach` has
  new messages, a name token without a value stays as written, a shuffle seed gives each file the
  same order in every kind of run, and a repository root is found where `.git` is a file. A test
  file that follows TST-01 now requires Pester 6.3.0. This is a breaking change for a project that
  uses the standards. Its workflow has to install Pester 6.3.0. A test that relied on
  `Should-BeCollection` to ignore order fails until it passes `-IgnoreOrder`. A settings file with
  a key that is not an option fails until the key is corrected or removed, and a script that calls
  `GetUnknownKeys()` fails until the call is removed. The migration guide lists the other cases
  under "Moving From 6.2 to 6.3".

### Fixed

- `Tools/Build-AgentInstructions.ps1` and `Tools/Install-CopilotStandards.ps1` end with an error
  when a folder that they manage cannot be listed. Both listed it with a wildcard path and
  `-ErrorAction SilentlyContinue`, so `-Check` passed with stale files in place and the installer
  left obsolete rule files in a project, each without a word. A folder that does not exist still
  means that there is nothing to remove. The installer also fails when the folder of attribution
  profiles cannot be listed, where it used the empty template.
- The credential scan reports a value on a line that holds an inline marker: `gitleaks:allow`,
  `betterleaks:allow`, or `trufflehog:ignore`. Each scanner passes over such a line by itself, in
  the files and in the history, and the line was in neither count of the "Left out of this scan"
  warning, so a pull request could add a credential and the marker together and pass. The script
  now runs the scanners with `--ignore-gitleaks-allow`, `--no-allow-signatures`, and
  `--no-ignore-tag`. A project that relied on a marker sees the finding again, and leaves it out
  in the ignore file. The script also runs gitleaks without the environment variables whose names
  start with `GITLEAKS_`: gitleaks took a configuration from `GITLEAKS_CONFIG` or
  `GITLEAKS_CONFIG_TOML` when the repository had none, and what that configuration left out was
  not counted. And with gitleaks the scan fails when `-IgnorePath` names a file while the root of
  the repository holds a `.gitleaksignore`: gitleaks applies both, and the scan counted the entries
  of one.
- The release sample under MOD-11 imports the staged module in a new process with a call that the
  child process can parse. It passed the command as a string followed by `-args`, which `pwsh`
  joins to the command, so the sample ended with "The staged module failed to import" for every
  module. The command is now a script block. A release script copied from the sample changes the
  same call.
- The "What is in it" table of the README counts ten skills, not nine, and links the thirteen Pester
  guides in `.github/instructions/pester-supporting-docs/`, which it named without saying where they
  are.
- The same table names the credential scan: its workflow and scanner configurations under
  `Templates`, and its script under `Tools`.
- The `Get-FolderSize` example of the `powershell-logging` skill names an empty folder in its warning
  as the caller gave the path. It wrote the resolved path, which can hold the user name, into the log
  file that the skill keeps free of personal data (SEC-06).
- The `powershell-logging` skill no longer logs a failure with `-ErrorRecord`. PSFramework adds the
  exception's message to the logged message, and the message of a file system error, such as access
  denied, holds the resolved path. The logged message names the type of the exception instead, and
  the caller still gets the whole error.
- The credential scan writes `Left out of this scan: nothing.` on a clean run, as its help and its
  workflow say that every run does. A passing run wrote nothing to the log before, so a reader could
  not tell a scan that left nothing out from a step that did nothing. A run in which a scan fails
  writes no count, not even a partial one, because it would miss what the failed scan reports.
- Three samples, in the function rules, the PlatyPS rules, and the Pester migration guide, indented
  a line that continues an expression after an operator, which `PSUseConsistentIndentation` reports
  under the settings that the CI rules give. Each expression is now in parentheses, which the rule
  accepts, and the style notes say to write a break after an operator or a comma that way. A test
  runs every PowerShell sample through the layout rules of `PSScriptAnalyzerSettings.psd1`.
- The README's sample for a new module splats the installer's parameters. Its command line was 132
  characters, over the 115 that STY-03 and the analyzer settings it installs allow. The samples of
  the README, `CONTRIBUTING.md`, and the READMEs of the templates and examples are now parsed,
  checked for layout, and checked for non-ASCII characters with those of the instruction files.
- The CI gate of the Pester rules and the runners of the guides fail when a filter selects no test,
  and when every selected test is skipped. They tested `TotalCount`, which also counts the tests
  that were not run, so a run with a tag that no test has ended as passed. They now fail when no
  test ended as passed or failed. A project that copied one of them changes the same line.
- Four statements in the Pester guides are corrected to what was measured on Pester 6.3.0: only an
  assignment to `Enabled` keeps a report section off, and assigning an option its default value
  turns the section on; `Output.Verbosity = 'Normal'` prints no line for a file with a failed
  test; a mock body runs under the strict mode of the place where the mock is declared, the
  blocks of the test file for `Mock -ModuleName` and the module for a mock inside `InModuleScope`;
  and a directive in a block comment is not read.
- The README no longer names the PowerShell and Pester releases that the rules were tested on, or
  the date. It named PowerShell 7.6.9 while the rules named later releases. Each statement in the
  rules names the release that it was run on, and the README points there. The lines of
  `CONTRIBUTING.md` and of `CLAUDE.md` that name the versions of the gate's tools are now checked
  against the pins, as the same line of the README is.

## [2.0.0] - 2026-11-24

Version 2.0.0 is a rewrite of the standards. The rules are now written once under `standards/` and
generated into the files that GitHub Copilot, Claude Code, and Codex read. A project that installed
an earlier version runs the installer with `-RemoveLegacyFiles`.

### Added

- Every rule has an ID and states whether it is a requirement (MUST) or a default (SHOULD).
- A credential scan that a project turns on by naming a scanner:
  `Install-CopilotStandards.ps1 -IncludeCredentialScan betterleaks`, `gitleaks`, or `trufflehog`.
  It installs `.github/scripts/Invoke-CredentialScan.ps1`, a workflow that runs it, and a
  configuration for the scanner. The scan reads the history of every branch and tag and the files,
  pins the scanner by version and by the SHA-256 of its archive, finds a planted value before it
  trusts a result, never writes a value that it finds, and says in every run how much its ignore
  file and its configuration leave out (CIC-23). Nothing of it is installed
  without the parameter, and a workflow or configuration that the project already has is never
  replaced. The `powershell-credential-scan` skill installs it and reads its first findings.
- A way to record a deliberate departure from a rule (DOC-22): a comment directly above the
  statement, `# Exception to ERR-11: <reason>`. The user decides an exception, and an agent leaves
  a recorded one as it is. `Tools/Test-StandardsCompliance.ps1` reports the excused finding with
  the severity Information and does not fail on it. It reports the comment itself when the reason
  is missing, when the comment is not in that form, and when it names a rule that the script checks
  and excuses nothing. A security rule (SEC) cannot be excused: its finding keeps its severity and
  the comment is reported as well. The review skill lists recorded exceptions apart from its
  findings. A finding of PSScriptAnalyzer is still suppressed with its own attribute.
- `standards/` holds the sources, and `Tools/Build-AgentInstructions.ps1` generates the agent files
  from them. With `-Check` it fails when they do not match.
- Codex support: `AGENTS.md` and the skills under `.agents/skills`.
- Eight skills, installed for all three agents.
- A function template and a test template that are real files, run by the test suite on
  PowerShell 7.6 and Windows PowerShell 5.1.
- `PSScriptAnalyzerSettings.psd1`, which checks the layout rules.
- `Tools/Invoke-QualityGate.ps1`, the one script that CI and developers run. It runs the tests in a
  shuffled order and reports the seed when one fails.
- Rules for failures that raise no error: a local variable named like a parameter (STY-16),
  `return` in `begin` (FUN-04), state that does not reach a job or a parallel block (FUN-05),
  functions that reduce their input (FUN-25), response data in two shapes (FUN-26), confirmation in
  unattended runs (FUN-32), and the reach of `-WhatIf` (FUN-33).
- Rules for releasing to the PowerShell Gallery (MOD-10 to MOD-14) and for rehearsing the release on
  every pull request (CIC-10).
- Test rules: import the module once (TST-05), mock scope across setup blocks (TST-23), both
  pipeline paths (TST-44), documented examples (TST-45), and a shuffled order in every test run
  (TST-46). The test runner shuffles unless `-NoShuffle` is passed, and performance tests keep
  their declared order.
- A rule to write a function's output after its `try` block (ERR-15).
- Six rules taken from a comparison with Frank Lesniak's
  [PSStyleGuide](https://github.com/franklesniak/PSStyleGuide), each tested on PowerShell 7.6 and Windows
  PowerShell 5.1: blank lines around functions (STY-07), the `-f` operator inside a command's
  parentheses (STY-23), line endings in comparisons (STY-34), a check that an output file can be
  written before long work starts (STY-35), a preference test around log messages in loops
  (ERR-32), and an operating system check that fails early (VER-10).
- A `.gitattributes` file that checks every text file out with LF, and the rule that asks for one
  (CIC-11). `Tools/Test-StandardsCompliance.ps1` now reports STY-07 and STY-23.
- The cautions and prescriptions of the earlier instruction files that the first draft of this
  version had dropped, about 345 of them, restored as rules with IDs and as sections of the guides.
  Among them: what help contains (DOC-10 to DOC-17), preferred constructs (STY-50, STY-51), code
  signing, classification, and input checks (SEC-16 to SEC-53), the features promoted out of
  experimental in 7.5 and 7.6, the release cautions for the PowerShell Gallery, the multi-job CI
  workflow with its matrix and nightly run (CIC-12 to CIC-22), the README sections (RDM-07 to
  RDM-18), the test runner and its reports, and the performance, security, and integration test
  cases. Each statement about behaviour was run again first; the Fixed section below lists the
  ones that did not hold.
- A caution that one `CodeCoverage.Path` entry in a folder that does not exist makes Pester 6.2.0
  measure nothing while the result stays `Passed` (TST-40).
- `.github/powershell-attribution.md`, the author details that agents write into the `.NOTES` of
  new help and into a new module manifest (DOC-18). The installer creates it when it is missing and
  never changes it afterwards, not even with `-Force`. It starts from the profile of the project's
  GitHub owner under `standards/attribution/profiles`, or from an empty template; the new `-Owner`
  parameter chooses the profile when the `origin` remote does not.
- PowerShell 7.7 in the version rules: its support dates, the features it adds with what to use on
  7.6, and the behaviour it changes. PowerShell 7.6 stays the default target. Three changes made by
  servicing releases of 7.6 are listed as well: the `Authorization` header is not sent to a link
  followed with `-FollowRelLink` (7.6.5), `Test-Json` needs `-FetchExternalReference` for a schema
  reference by URL (7.6.7), and a version 1 file catalog writes a warning (7.6.10).
- A rule for a web request that carries a credential (SEC-09): it passes `-MaximumRedirection 0`
  and is not paged with `-FollowRelLink`. The cmdlet follows a redirect without the `Authorization`
  header, and since PowerShell 7.6.5 a link as well, so the reply can be the one an anonymous
  caller gets, and a key in another header goes to any host that a redirect or a link names. The
  function that follows the links itself, `standards/examples/Get-PagedResponse.ps1`, is a real
  file with tests. `Tools/Test-StandardsCompliance.ps1` reports the rule as an error for a request
  that names a credential (`-Authentication`, `-Token`, `-Credential`, or
  `-UseDefaultCredentials`) and follows a redirect, is paged with `-FollowRelLink`, or passes
  `-PreserveAuthorizationOnRedirect`. In a project that runs the check, existing calls of that
  kind fail it until they pass `-MaximumRedirection 0`. A limit that is not a number, such as a
  variable, is reported without failing the check.
- The skill `powershell-logging`. It adds log files to a module or a script with the PSFramework
  module, or brings the logging that a project already has into one form. The streams stay the
  default (ERR-30), and the skill is for a project that asks for log files. Module code only
  writes messages, with the levels Verbose, Debug, Warning, and Error; the script that runs it
  turns off PSFramework's own log and writes JSON lines with UTC timestamps and chosen columns.
  The function and the script that the skill shows, `standards/examples/Get-FolderSize.ps1` and
  `standards/examples/Invoke-FolderSizeReport.ps1`, are real files with tests. PSFramework's
  assembly is not signed, so Windows Smart App Control refuses to load it; the skill checks for
  that first.

### Changed

- The always-loaded core went from about 33 KB to about 15 KB. For a `.ps1` file an agent loads
  about 118 KB of instructions in total, against about 123 KB before.
- Twelve topic files named `powershell-<topic>.instructions.md` replace the earlier instruction
  files. Their front matter contains only keys that instruction files support.
- The Claude Code rules under `.claude/rules/powershell-standards/` are generated. Each one imports
  its instruction file, as before, and is now named after it.
- The core rules are installed once. GitHub Copilot loads `AGENTS.md` as well as its own file, so
  `AGENTS.md` is a short pointer to `.github/copilot-instructions.md` wherever that file is installed.
- The branch, commit, and pull request conventions are now a topic with rule IDs (PRQ), and ask for
  a fetch before work starts (PRQ-01).
- Errors that end an advanced function are raised with `$PSCmdlet.ThrowTerminatingError()` from a
  `catch` block. `throw` and `Write-Error -ErrorAction Stop` are no longer used there (ERR-10,
  ERR-11). A failure of one input item is reported with `$PSCmdlet.WriteError()` (ERR-13).
- A script that is run directly sets `$ErrorActionPreference = 'Stop'`; module code never sets it.
  `Set-StrictMode -Version Latest` is required, and code must run under it (ERR-01 to ERR-03).
- Local variables are camelCase (STY-12), and hashtables are not padded to align their `=` signs
  (STY-04).
- An array is never grown with `+=` in a loop, on any version (STY-40).
- Help written as `#` lines is valid (DOC-04). Help contains no version, date, or change history
  (DOC-07).
- `SupportsShouldProcess` is not declared on functions that only read (FUN-31).
- CI fails when the Pester result is not `Passed`, which also catches a failed setup or teardown
  block, and when coverage is below 80 percent (TST-40, TST-42).
- The tests of a module sit directly in `Tests` or in `Unit`, `Integration`, and `Performance`
  folders under it (MOD-01). In a flat folder the test runner selects the test type by its tag.
- `Tools/Install-CopilotStandards.ps1` installs for the agents selected with `-Agent`, never
  replaces a file the project wrote, never touches `CLAUDE.md`, and removes files it no longer
  installs.
- `Tools/Test-StandardsCompliance.ps1` reports findings by rule ID and returns objects.
- The sync workflow template runs the installer instead of copying folders, pins its actions to
  commits, and lets a project choose the reference to install from. An earlier sync workflow keeps
  working, because the folders it copies are still present.
- The thirteen Pester guides were rewritten against Pester 6.2.0. The test suite checks that every
  PowerShell sample in them parses.
- The core rules and the README say that the core rules are a selection from the topic files and
  that rule numbers have gaps, so a number that is skipped is not read as a missing rule.
- Only the body of a commit message is wrapped at 72 columns (PRQ-12). A pull request description
  or a comment has one line for each paragraph and list item, because GitHub renders a line break
  inside one as a line break.
- ERR-24 says that `-ErrorAction Stop` on a call does not make a terminating error of that command
  end the script, so a script sets `$ErrorActionPreference = 'Stop'` as well. The error-handling
  rules now compare what a calling script sees when a function fails with
  `$PSCmdlet.ThrowTerminatingError()`, with `throw`, and with
  `Write-Error -ErrorRecord $_ -ErrorAction Stop`. With the first, which ERR-10 requires, a script
  without the preference goes on after the failed command and ends with exit code 0. Text that
  tells a caller to pass `-ErrorAction Stop` so that a failure fails a job step is wrong for such
  a command; an unattended example sets the preference (RDM-13). The note on `throw` names the two
  cases in which `-ErrorAction` does not suppress it: a bare `throw` that passes on an error raised
  with `-ErrorAction Stop`, and `-ErrorAction Ignore` on Windows PowerShell 5.1.

### Fixed

- Pester 6.0.0, 6.0.1, and 6.1.0 fail to import on PowerShell 7.4.0 to 7.4.4. The note under CIC-02
  and the Pester guides said 7.4.0 to 7.4.5, from a statement that had not been run. The range and
  the error text are now the ones measured on Linux, macOS, and Windows.
- The worked example `Get-BasicServerInfo` ends with an error that names Windows on another
  operating system (VER-10), and its tests are skipped there. Before, its 22 tests failed on Linux
  and macOS, because the CIM commands that they mock do not exist there.
- The quality gate runs on Linux and macOS in CI as well as on Windows. Its message for a project
  without tests starts with "No tests were run", so that a long path cannot break the words apart.
- `Test-Json` takes `-Options IgnoreComments, AllowTrailingCommas`. The earlier text named switches
  that do not exist.
- `Join-Path` with several child paths has worked since PowerShell 6. It was described as new in 7.6.
- `+=` on an array still copies the array on every append in PowerShell 7.5 and 7.6. It keeps pace
  with `List.Add()` up to about 10,000 elements and is more than ten times slower by 40,000.
- `Should-BeCollection` does not check order in Pester 6.2.0.
- A custom object's `PSTypeName` is its type name, not a property, so the earlier test template
  could not pass.
- PowerShell 7.4 and 7.5 reached the end of support on 10-Nov-2026.
- A module class can be a parameter type when the class file loads before the function file. The
  earlier text said that it breaks the import.
- `.Count` on a `[PSCustomObject]` is `1` on PowerShell 7 and `$null` on Windows PowerShell 5.1. The
  earlier text said the two versions agree.
- Adding `Tls12` to a `SecurityProtocol` of `SystemDefault` restricts a session to TLS 1.2. The
  earlier sample did that on every import.
- A mandatory collection parameter rejects an empty array as well as `$null`, so wrapping a call in
  `@()` is not enough without `[AllowEmptyCollection()]`.
- `HelpInfoURI = ''` does not fail the pack. `IconUri`, `ProjectUri`, and `LicenseUri` set to an
  empty string each do (MOD-13).
- The `foreach` statement is faster than the pipeline for a collection in memory: 291 ms against
  2,518 ms for 200,000 objects on PowerShell 7.6 (STY-44).
- `::set-output` is deprecated, not disabled: GitHub postponed its removal in July 2023.
- `[System.Web.HttpUtility]::HtmlEncode` needs `Add-Type` on Windows PowerShell 5.1, not on
  PowerShell 7.
- `Run.ExcludePath` does not exclude files from code coverage.
- When a parallel worker dies, Pester 6.2.0 returns no result object.
- `Should-BeEquivalent -Comparator Equality` still compares nested objects, `-As None` unrolls a
  single item, and `PassedCount` does not show whether a tag filter worked.
- A discovery-only run does not find a test file that depends on another one.
- `Install-Module` and `Find-Module` are PowerShellGet 2.2.5's own functions on PowerShell 7.6, not
  a compatibility layer.
- Samples that did not run are repaired: the deny-list check that a backtick defeated, the secret
  pattern that did not parse, the test runner that did not parse, the processor test whose filter
  matched nothing, and a signing check that let a file with only critical findings through.
- The README again tells a new user how to start: the quick start, the module template, the
  template repository, how each agent loads the rules, the skills, the GitHub Actions workflows,
  an example of a project's own rules, and links to the documentation. It also acknowledges the
  PowerShell community, the GitHub Copilot team, and enterprise PowerShell users again. The rewrite
  had cut all of these.
- The example test `Basic-Function-Example.Tests.ps1` no longer fails PSScriptAnalyzer in a project
  that installs the examples and analyzes its whole repository. It suppresses
  `PSAvoidUsingComputerNameHardcoded`, because its computer names are test data for mocked calls.
- MOD-12 no longer asks a release to measure its tags. The rules gave the PowerShell Gallery a limit
  of 4,000 characters for a tag list that counts two tags for every command. The Gallery adds those
  tags itself and does not hold that list to a limit: it accepted a module with 100 functions. A
  release script that copied the earlier sample refuses such a module, and can drop the
  measurement. The limits for the release notes and the description stay, and the sample now counts
  a line break as two characters.

### Removed

- The ten prompt files and the Claude Code commands that attached them. VS Code documents that
  prompt files run only in a mode that is being removed; the skills replace them.
- Correlation IDs, `Write-EnterpriseLog`, and the PSFramework dependency. Functions use the output
  streams (ERR-30).
- The compliance patterns for specific regulations. They called functions that were defined
  nowhere, and one block did not parse.
- The `Troubleshooting` folder. Its samples broke the rules, for example with `Write-Host`, `+=` in
  loops, and correlation IDs, and nothing referred to it.
- `Documentation/PowerShell-Best-Practices.md`, `Implementation-Guide.md`, `Prompt-Files-Guide.md`,
  and `Enterprise-Extensions.md`, which repeated or contradicted the rules.
- The installer parameters `-StandardsType` and `-LinkType`, and the compliance checker parameters
  `-Detailed`, `-OutputFormat`, and `-OutputPath`.

[Unreleased]: https://github.com/fadwen/ai-powershell-standards/compare/v2.1.0...HEAD
[2.1.0]: https://github.com/fadwen/ai-powershell-standards/compare/v2.0.0...v2.1.0
[2.0.0]: https://github.com/fadwen/ai-powershell-standards/releases/tag/v2.0.0
