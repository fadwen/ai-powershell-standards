# Writing profile

This document says how to write the text of this repository. It has two goals:

- The reader understands each sentence the first time.
- Each contributor writes the same thing in the same way.

The profile does not make a text smaller. The files that an agent loads have size budgets, and a
rewrite must stay in them. To make room, move evidence to a file that an agent opens only when it
needs it. Do not remove content (WRT-50).

The profile is for contributors. The installer does not copy it to a consuming repository, and its rules do
not apply to the text there.

## Contents

- [Source](#source)
- [Kinds of text](#kinds-of-text)
- [Rules](#rules)
- [How to count words](#how-to-count-words)
- [Examples](#examples)
- [Glossary](#glossary)
- [Differences from STE](#differences-from-ste)

## Source

This is a writing profile based on ASD-STE100, issue 9, of 2025-01-15. The name of that standard is
Simplified Technical English (STE). ASD, which owns the standard, did not review or approve this
profile.

The rules here use the words of this project. The number in parentheses after a rule names the
related STE rule. The text, the dictionary, and the examples of the standard are under copyright. Do
not copy them into this repository. You can get the standard free of charge from
<https://www.asd-ste100.org>. You do not need it to use this profile.

## Kinds of text

STE has different limits for an instruction and for a description. This table says which one applies.

| Text | Kind | Notes |
| --- | --- | --- |
| Rule bullet with an ID | Instruction, description, or both | Each sentence follows the limit for its kind |
| Numbered step, checklist item | Instruction | |
| Note, reason, or measurement | Description | WRT-42 says what a note can contain |
| Changelog entry | Description | Entries of a released version stay as they are |
| Comment-based help, code comment | Description | The DOC rules also apply |
| Error message | Description, then an instruction | Say what is wrong. Then say what to do |
| Pull request, issue, commit message | Description | The PRQ rules also apply |
| Heading, table cell | Neither | No limit. Use the glossary. No semicolons. Keep the text short |
| Code, output, quoted text | Neither | Do not change it to agree with this profile |

The profile does not apply to generated files. Change their sources.

## Rules

Each rule is a requirement, unless it says SHOULD.

`Tools/Test-WritingProfile.ps1` checks WRT-01, WRT-07, WRT-11, WRT-24, and WRT-25, the contractions of
WRT-06, and the words that the glossary rejects with each meaning (WRT-20). The other rules need a
reader. `CONTRIBUTING.md` has the procedure.

### Sentences

- **WRT-01** A sentence has at most 25 words (4.1, 6.3).
- **WRT-02** A sentence that gives an instruction has at most 20 words (5.1).
- **WRT-03** Write one instruction in each sentence. Put two in one sentence only when the reader does
  them at the same time (5.2).
- **WRT-04** Write an instruction in the imperative: "Pass the path", not "The path is to be passed"
  (5.3).
- **WRT-05** When an instruction has a condition, put the condition first. End the condition with a
  comma (5.4).
- **WRT-06** Do not remove words to make a sentence shorter. Keep the subject, the verb, the article,
  and the word "that". Do not use contractions (4.2, 4.5, GR-1).
- **WRT-07** Do not use a semicolon. Write two sentences (8.1).
- **WRT-08** Connect related sentences with a word that shows the relation, such as "but", "thus", or
  "then" (4.4).

### Paragraphs and lists

- **WRT-10** A paragraph has one topic (6.4, 6.5).
- **WRT-11** A paragraph has at most six sentences (6.6). A rule bullet is a paragraph. The items of
  a vertical list do not count toward this limit.
- **WRT-12** Start with what the reader knows. Then add what is new (6.1, 6.2).
- **WRT-13** Use a vertical list for three or more conditions, items, or actions that are not single
  words (4.3). Short noun phrases can stay in one sentence that keeps its limit.
- **WRT-14** Write a vertical list in this form (4.3):
  - A colon ends the text before the list.
  - Each item starts with an uppercase letter, unless it starts with code.
  - Each item continues the text before the list in the same grammatical form.
  - A full sentence ends with a period, and so does the last item.
  - No item ends with a comma or a semicolon.

### Words

- **WRT-20** Use the same term for the same thing each time. The glossary decides which term
  (1.11, 9.4).
- **WRT-21** Use a common word where it has the same meaning as a rare one. Do not use slang or jargon
  (1.1, 1.9, 1.10).
- **WRT-22** Do not use a technical noun as a verb, or a technical verb as a noun (1.7, 1.13). The
  words that the glossary has as both are exceptions. A common word, such as "name" or "change", can
  be both.
- **WRT-23** Do not put more than three nouns in a row. Use "of", "for", or "in" to divide them. The
  name of a product or a command counts as one noun (2.1, 2.2).
- **WRT-24** Use American English spelling (1.14).
- **WRT-25** Write "for example", "that is", and "and so on", not the Latin abbreviations (GR-6).
- **WRT-26** Make sure that a pronoun can refer to one thing only. If it can refer to two, repeat the
  noun (GR-3, GR-4).
- **WRT-27** Do not use a verb and a preposition together for a meaning that one verb has. Write
  "omit", not "leave out" (9.3).
- **WRT-28** Use language that includes all persons. Refer to a person as "they" (GR-7).

### Verbs

- **WRT-30** Use the active voice. Name the function, the command, or the person that does the action.
  In a description, you can use the passive voice when you do not know who or what does it (3.6).
- **WRT-31** Use the simple present, the simple past, or the simple future. Write "the function
  returned", not "the function has returned" or "the function is returning" (3.2 to 3.4).
- **WRT-32** Do not use the `-ing` form as a verb. It is correct in a technical noun, such as "logging"
  or "line ending" (3.5).
- **WRT-33** Use a verb for an action. Write "measure the time", not "do a measurement of the time"
  (3.7).

### Force and cautions

- **WRT-40** The uppercase keywords `MUST`, `MUST NOT`, `SHOULD`, `SHOULD NOT`, and `MAY` have the
  meaning that the core gives them. Use them only in these places:
  - A rule bullet.
  - The core, and the pointer in `AGENTS.md`.
  - A skill, because its instructions have no rule IDs.
  - A note or a guide that repeats a requirement of a rule and names the rule.

  A text that explains a keyword, such as the README, can name it.
- **WRT-41** In other text, write "must" for a requirement and "can" for a possibility or a permission.
  Do not write "should", "may", or "shall" in lowercase.
- **WRT-42** A note gives the reason and the samples of a rule, and the conclusion of each measurement. It
  can show how to apply the rule, and it can have a short measurement. Put a long measurement in an
  evidence file. A note, a guide, or an evidence file MUST NOT contain a requirement that is not in a
  rule (5.5).
- **WRT-43** Start a caution with a clear instruction or condition. Then say what goes wrong if the reader
  ignores it (7.2, 7.3).

### Changes to existing text

- **WRT-50** A rewrite keeps each rule, exception to a rule, caution, measurement, and version. A shorter
  text is not a reason to remove one.
- **WRT-51** A rewrite MUST NOT change the ID of a rule. It MUST NOT add, remove, or replace a keyword of
  WRT-40. A rewrite makes these corrections, and the ledger records them:
  - When a requirement is only in a note or a guide, move it into a rule with its keyword.
  - When a note or a guide repeats a requirement but does not name the rule, add the rule ID.
- **WRT-52** The pull request for a rewrite has a ledger that compares the old and the new text. For each
  statement, it says "kept", "changed", or "removed". It gives a reason for each change and each
  removal.

## How to count words

These counts follow section 8 of STE:

- Inline code counts as one word, also when it contains spaces.
- Quoted text counts as one word.
- A number counts as one word, and so does a number with its unit.
- An abbreviation, an identifier, and a rule ID each count as one word.
- A name of a product or an organization counts as one word.
- A word with hyphens counts as one word.
- Text in parentheses counts as one word of its sentence. Count the words in the parentheses as a
  different sentence.
- The colon before a vertical list ends a sentence. Each item of the list is a new sentence, with the
  limit of WRT-01 or WRT-02.
- To count the sentences of a paragraph, count the text before and after its vertical list. Do not
  count the items.

## Examples

The left column has sentences from the rules as they were before this profile.

| Before | After | Rules |
| --- | --- | --- |
| Open the pull request as a draft when a check fails and cannot be fixed, and name the check in the body. | When a check fails and you cannot correct it, open the pull request as a draft. Name the check in the body. | WRT-03, WRT-05, WRT-30 |
| Help written as consecutive `#` lines is equally valid; do not convert it, and keep a blank line between it and any comment above it. | Help that uses consecutive `#` lines is equally valid. Do not convert it. Keep a blank line between the help and a comment above it. | WRT-03, WRT-07, WRT-26 |
| `$args` MUST NOT be used. | Code MUST NOT use `$args`. | WRT-30 |
| Not found is an answer. Any other failure is reported, and the code takes the branch that changes nothing. | "Not found" is an answer. Report each other failure. Then use the branch that changes nothing. | WRT-04, WRT-30 |

A sentence with many conditions becomes a vertical list. This is the text of SEC-55 before the
profile:

> A credential MAY be written as plain text for a person to read only when all of these hold: the code
> itself created the account, in a test environment; the caller asks for the file with a parameter;
> only the current user has access to the file; and the help says what the file holds. A credential of
> an account that the code did not create MUST NOT be written this way.

With the profile, the same rule has this form:

> Code MAY write a credential as plain text for a person to read only when all of these conditions are
> true:
>
> - The code itself created the account, in a test environment.
> - The caller asks for the file with a parameter.
> - Only the current user has access to the file.
> - The help says what the file contains.
>
> When the code did not create the account, it MUST NOT write the credential as plain text.

## Glossary

The glossary has the terms that overlap or that have a special meaning here. A term of PowerShell,
Pester, or git that is not in the glossary keeps the meaning that its own documentation gives it.

The column "Do not use" has the synonyms of a term. Each synonym is wrong only for the meaning in its
row. For example, "exit code" and "the output of a program" are correct. A synonym in bold is wrong
with each meaning, so a script can reject it.

### Nouns

| Term | Meaning | Do not use |
| --- | --- | --- |
| agent | A tool that reads the rules and writes or reviews code, such as GitHub Copilot, Claude Code, or Codex | assistant, bot |
| argument | A value that a caller passes to a parameter | |
| caller | The code that calls a function or a script | user, for code |
| check | One condition that a script or a reviewer examines | |
| CI pipeline | The automated jobs that build, test, and publish | pipeline, alone |
| cmdlet | A compiled command only | |
| command | A thing that PowerShell can run by name: a cmdlet, a function, a script, or a native executable | command, for an instruction in a text |
| computer | The physical or virtual system that runs the code. "Virtual machine" is also correct | machine, box |
| consuming repository | A repository that installs these standards | **consumer**, **downstream repository** |
| core | `.github/copilot-instructions.md`, and its source `standards/core.md` | |
| evidence | The measurements that prove the statements of a note | proof |
| evidence file | One of the files in `.github/instructions/powershell-evidence/`. It has the long measurements for the notes of one rule file | |
| example | A case that shows the reader how to apply something: an `.EXAMPLE` entry in help, a project under `powershell-standards/Examples/`, or a text in a document | example, for a code block |
| exception, of .NET | An exception object | |
| exception, to a rule | A case that a rule does not cover. Write "exception to" and name the rule | |
| finding | One result of a review, an analyzer, or a scan | violation, hit |
| folder | A place for files. "Working directory" and "Active Directory" are names, and stay | directory |
| function | A command that PowerShell code defines | cmdlet |
| gate | The set of checks that a pull request must pass | |
| guide | One of the files in `.github/instructions/pester-supporting-docs/` | |
| issue | An issue on GitHub | issue, for a defect or a finding |
| native executable | A command that is a program file and not PowerShell code or a cmdlet, such as `git` | **external command**, binary |
| note | The text of a rule file that is not a rule, such as the text under "Notes and examples" | |
| parameter | An input that a function or a script declares | argument, for the declaration |
| pipeline | The PowerShell pipeline | |
| PowerShell 7 | Version 7.0 and later. Name the full version for a measurement | **PowerShell Core**, "pwsh" for the product |
| pull request | A pull request on GitHub | **PR** |
| recorded exception | A departure from a rule that a code comment records (DOC-22) | |
| rule | One bullet with an ID, such as STY-02 | |
| sample | A code block in a document | **snippet** |
| script block | Code in braces that is a value, such as `{ $_.Name }`. "Block" is for a named block, such as `process` or `try` | block, alone |
| skill | A `SKILL.md` file with a procedure for an agent | |
| standards | All the rules, guides, and skills together | |
| template | A file that a reader copies and completes | |
| test | An `It` block of Pester, or a run of one: "The test passes" | check, for an `It` block |
| user | The person who gives an agent a task, or who runs a script | caller, for a person |
| Windows PowerShell 5.1 | The version that Windows includes. In the same paragraph, "5.1" is sufficient after the full name | Windows PowerShell, for all versions |
| workflow | A GitHub Actions file | pipeline, for the file |

### Verbs

STE lets a project add its own technical verbs (1.12). This table has the technical verbs that overlap
in meaning, and some common verbs that need one meaning here.

| Verb | Meaning | Do not use |
| --- | --- | --- |
| call | To start a function, a command, or a method from code | invoke, unless it is part of a name |
| check | To look at a value or a condition and decide what to do | |
| fail | To end with an error or a wrong result | |
| pass, with an object | To give an argument to a parameter: "Pass the path to `-LiteralPath`" | supply, hand over |
| pass, without an object | To end with the correct result: "The test passes" | succeed |
| return | To give a result to the caller. Use it for the output of a function: "The function returns one object for each name" | yield |
| run | To start code, or to operate as a process: "Run the gate", "The script runs in CI" | execute |
| test | To run code and learn if its result is correct. For a condition, use "check" | |
| end | To run no more code: "The function ends" | terminate, abort, exit |
| measure | To run a statement or a sample, and record its result with the version | verify, confirm |
| raise | To cause a PowerShell error of the two kinds, terminating and non-terminating | |
| remove | To make an item not exist, or to move it out of its place. "Delete" is correct for git and HTTP | delete, drop |
| report | To tell the caller or the reader about a failure or a finding. The code then continues, unless the caller asked to stop | |
| throw | To raise a terminating error with `throw`, or an exception from a .NET method | |
| write | To put text in a file, or an object in a stream. For the output of a function, use it only when the text is about the stream or the time: "Write each object to the pipeline when it is ready" | **emit**, output |

These technical verbs have their usual meaning for code: bind, compile, declare, encode, encrypt,
expand, filter, import, load, mock, parse, sort, and splat. These have it for a repository or a
release: build, commit, install, merge, publish, push, and sign.

These verbs are also correct as nouns, with their usual meaning: build, call, commit, filter, import,
merge, mock, report, and run. "Release" is also correct as a verb.

### Words to replace

The words in the left column are wrong with each meaning, so a script can reject them.

| Do not write | Write |
| --- | --- |
| ensure | make sure that |
| perform, carry out | do, or the verb for the action |
| utilize, leverage | use |
| in order to | to |
| via | through, with |
| prior to | before |
| behaviour, colour, organisation, analyse, cancelled | behavior, color, organization, analyze, canceled |

## Differences from STE

| STE | This profile | Reason |
| --- | --- | --- |
| Approves "must" only (dictionary) | Keeps `SHOULD`, `SHOULD NOT`, and `MAY` as defined keywords | "Must" would change each default into a requirement |
| Approves a fixed list of words, each with its meaning and its form (1.1 to 1.6, 1.8, 3.1, 9.2) | Uses the glossary, and common words for all other text | The dictionary has the words of aircraft maintenance |
| Does not use a technical noun as a verb, or a technical verb as a noun (1.7, 1.13) | Permits both when the glossary has both | "A test", "a call", and "a commit" are the usual terms of the subject |
| Does not say how to count list items that are full sentences (6.6) | Does not count the items of a list toward the limit of the paragraph | A rule with many conditions is easier to read as a list |
| Puts a note only in a procedure (5.5) | Uses a note under a rule | A note has the reasons of the rule and the conclusions of the measurements |
| Gives each safety instruction a label, such as "warning" (7.1) | Has no labels | The text has no risk of injury, and the keywords show the force of a rule |

The word counts of STE rules 8.4 to 8.7 are under [How to count words](#how-to-count-words). Rules
8.2, 8.3, 9.1, GR-2, GR-5, and GR-8 have no rule here. They are about hyphens, parentheses, different
sentence constructions, the word "with", false friends, and the possessive form.
