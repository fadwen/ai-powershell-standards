---
name: powershell-writing
description: Write or edit the prose of a PowerShell project in short, plain sentences, such as comment-based help, help Markdown, a README, a changelog, an error message, or a pull request. Use when asked to make such text clearer, simpler, shorter to read, or easier to translate.
---

# Write the text of a PowerShell project in plain language

Use this skill only when the user asks for plain or clear text. No rule of the standards sets the
limits below. Thus a review does not report text that breaks them.

Apply the limits to text that you write or change. Do not rewrite text that the task does not touch.

This skill names rules of the standards by their IDs. The table in `.github/copilot-instructions.md`,
or in `AGENTS.md` when the repository has no such file, names the file of each topic. Before you
apply a rule whose file is not loaded, read the rule there. For a README or a pull request, no agent
loads the style rules, which have STY-09.

## Limits that you can count

- A sentence has at most 25 words. A sentence that gives an instruction has at most 20.
- A paragraph has at most six sentences. An item of a list is a paragraph.
- Do not use a semicolon. Write two sentences.

Count a word as the text between two spaces. A code span, a path, or a command with its parameters
is one word.

## How to write

These are not limits that you can count. Apply them with judgment, and do not list them in the
report.

- Give a paragraph one topic.
- Write one instruction in each sentence, in the imperative: "Pass the path".
- When an instruction has a condition, put the condition first.
- Use a list for three or more items, conditions, or actions.
- Use the same term for the same thing each time. Use the terms that the project already has.
- Use a common word where it has the same meaning as a rare one.
- Use the active voice. Name the command or the person that does the action.
- Do not remove an article, a subject, or a verb to make a sentence shorter. Write two sentences.

## What stays as it is

- The content. Each caution, condition, number, and version of the old text is in the new text
  (STY-09). When a limit and the content do not both fit, keep the content. Then say so in the
  report.
- What the text claims. The new text says nothing that the old text did not say (DOC-05).
- Code, the names of commands and parameters, error IDs, and quoted output.
- The limits that the rules already set, such as the 80 characters of a synopsis (DOC-10). To meet
  a limit, reword the text or break the line. Do not cut it (STY-09).
- The headings of a README that its table of contents links to (RDM-16). When you change a heading,
  change each link to it.

## Steps

1. Find the text. When the user did not name the files, ask which text they mean.
2. Before you change an error message, search the tests and the callers for its text. A test can
   compare the message (TST-15). Change the test with the message, or leave the message.
3. Rewrite the text to the limits.
4. Compare the old and the new text, statement by statement, in both directions. Restore each
   statement that the new text lost. Remove each statement that only the new text makes.
5. Run the checks of the project: the tests, and the Markdown linter when the project has one. When
   help Markdown changed, build the help again (PLT-09).

## Report

List these things:

- The files that you changed.
- Each text that is still over a limit that you can count, with the reason.
- Each error message that you changed, and the tests that you changed with it.
- What you ran, and what it reported.

Do not say that the text follows a standard for technical writing. The limits are those of this
skill only.
