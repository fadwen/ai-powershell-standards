#requires -Version 7.6

<#
.SYNOPSIS
Checks the text of this repository against the writing profile.

.DESCRIPTION
Reads the Markdown sources and the comments of the PowerShell files, and counts what breaks a rule of
Documentation/Writing/writing-profile.md that a script can check:

- SentenceLength (WRT-01): a sentence with more than 25 words.
- ParagraphLength (WRT-11): a paragraph or a list item with more than six sentences.
- Semicolon (WRT-07): a semicolon in a sentence.
- Contraction (WRT-06): a word such as "don't".
- LatinAbbreviation (WRT-25): an abbreviation such as "e.g.".
- BritishSpelling (WRT-24): a word from the list in this script.
- RejectedWord (WRT-20): a word that the glossary of the profile rejects with each meaning. The
  script reads these words from the glossary.

The script compares the counts with a baseline, which has the permitted count for each check and
file. It fails when a count is higher than its baseline, and also when a count is lower. The
baseline thus always states the truth. Update-WritingProfileBaseline.ps1 lowers it.

The script counts words as the profile says under "How to count words". The two checks of length
read the paragraphs and the list items of Markdown. The check of semicolons also reads headings and table
cells. The other four checks read all of these.

In a PowerShell file, the script reads the comments. It reads comment-based help as Markdown, and
each check applies to it. A comment is help for the script when one of its lines starts with a help
keyword. The script does not read a help keyword, the code of an example, or the lines under .LINK.
It also does not read the value on the line of a keyword, such as the name after .PARAMETER. In a
comment that is not help, only the last four checks apply.

No check reads these things:

- Code, quoted text, or a block quote.
- Front matter.
- The tables of the profile itself.
- The entries of a released version in CHANGELOG.md.

The script does not read generated files, the help Markdown under a docs folder, or another git
checkout inside the repository.

A clean result does not prove that a text follows the profile. The active voice, the tenses, the
limit of 20 words for an instruction, and one topic for each paragraph need a reader.

.PARAMETER RepositoryRoot
Folder whose text the script checks. The default is the repository that contains this script.

.PARAMETER BaselinePath
File with the permitted counts. The default is Tools/WritingProfileBaseline.psd1 under RepositoryRoot.

.PARAMETER PassThru
Returns each finding, also one that the baseline permits, and does not read the baseline or fail.

.EXAMPLE
./Tools/Test-WritingProfile.ps1

Compares the text of this repository with the baseline, and fails when a count differs.

.EXAMPLE
./Tools/Test-WritingProfile.ps1 -PassThru | Where-Object -Property File -EQ -Value 'README.md'

Lists each finding in README.md.

.INPUTS
None.

.OUTPUTS
PowerShellStandards.ProseFinding. One object for each finding, with RuleId, Check, File, Line, Count,
and Text properties. Count is the number of words or sentences for a check of length, and 1 for
the others. In Text, the words CODE, QUOTE, and PAREN stand for inline code, quoted text, and text in
parentheses. Without PassThru, the script returns only the findings of a file and a check that are
over the baseline. The error then also has their lines.
#>
[CmdletBinding()]
[OutputType('PowerShellStandards.ProseFinding')]
param(
    [Parameter()]
    [string]$RepositoryRoot = (Split-Path -Path $PSScriptRoot -Parent),

    [Parameter()]
    [string]$BaselinePath,

    [Parameter()]
    [switch]$PassThru
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$maximumWords = 25
$maximumSentences = 6
$ruleIds = @{
    SentenceLength = 'WRT-01'
    Contraction = 'WRT-06'
    Semicolon = 'WRT-07'
    ParagraphLength = 'WRT-11'
    RejectedWord = 'WRT-20'
    BritishSpelling = 'WRT-24'
    LatinAbbreviation = 'WRT-25'
}
$profilePath = 'Documentation/Writing/writing-profile.md'

# These files are generated, or are the output of PlatyPS. The script compares a pattern with the
# path from the root, with forward slashes. The case has to agree, because a tool always writes the
# same name.
$notRead = @(
    '^\.github/(skills/|copilot-instructions\.md$|instructions/powershell-[^/]+\.instructions\.md$)'
    '^AGENTS\.md$'
    '(^|/)docs/[^/]+/[^/]+\.md$'
)

# A name of a product or an organization counts as one word.
$productNames = @(
    'Windows PowerShell', 'PowerShell Gallery', 'GitHub Actions', 'GitHub Copilot', 'Claude Code',
    'Visual Studio Code', 'VS Code', 'Azure DevOps', 'Azure Pipelines', 'Azure Key Vault', 'GitLab CI',
    'Windows Server', 'Smart App Control', 'Active Directory', 'Keep a Changelog'
)
$units = @(
    'percent', 'bytes?', 'KB', 'MB', 'GB', 'ms', 'milliseconds?', 'seconds?', 'minutes?', 'hours?',
    'days?', 'weeks?', 'months?', 'years?'
)

# "Analyses" is not in the list, because it is also the American plural of "analysis". The first three
# groups also find their words after a prefix, as in "denormalise" and "unlabelled".
$prefix = '(?:de|dis|un|re|pre|mis|non|multi)?'
$britishStems = @(
    "$prefix(?:behaviour|colour|favour|honour|neighbour|labour|flavour|harbour)\w*"
    "$prefix(?:organ|recogn|normal|initial|serial|real|util|final|custom|optim|minim|maxim|summar|" +
    'author|categor|character|emphas|general|standard|synchron|token|visual|capital|central|modern|' +
    'priorit|special|random|sanit|material|apolog|anonym|parameter|local|parallel|container|modular|' +
    'stabil|item|formal|global|personal|legal|public)is(?:e[ds]?|ers?|ing|ations?|able)'
    "$prefix(?:cancel|label|signal|model|travel|total|channel|tunnel|level|marshal|dial|fuel|" +
    'initial|equal)l(?:ed|ing|ers?)'
    '(?:analys|catalys|paralys)(?:e|ed|er|ers|ing)'
    '(?:cent|(?:centi|kilo|milli)?met|fib|theat|lit)res?', 'centred', '(?:de|of)fences?', 'licences?'
    'catalogue[ds]?', 'programmes?', 'artefacts?', 'grey(?:ed)?', 'judgements?', 'practis(?:e[ds]?|ing)'
    'whilst', 'amongst', 'learnt', 'spelt', 'ageing', 'fulfil(?:s|ment)?', 'enrol(?:s|ment)?'
)

$singleLine = [System.Text.RegularExpressions.RegexOptions]::Singleline
$ignoreCase = [System.Text.RegularExpressions.RegexOptions]::IgnoreCase
# The script makes each pattern once, because it applies it to each block of text. The rule IDs at
# the start of a bullet or a note are its label and not a part of a sentence. A sentence can end
# inside the quotation marks, and its end must stay visible.
$hiddenText = @(
    @{ Pattern = [regex]::new('(`+)(?!`).+?(?<!`)\1(?!`)', $singleLine); Replacement = 'CODE' }
    @{ Pattern = [regex]::new('<!--.*?-->', $singleLine); Replacement = '' }
    @{ Pattern = [regex]'(?<=!?\[[^\[\]]*\])(?:\([^()]*\)|\[[^\[\]]*\])'; Replacement = '' }
    @{ Pattern = [regex]'<?https?://[^\s<>)]+[^\s<>).,;:]>?'; Replacement = 'ADDRESS' }
    @{ Pattern = [regex]'</?[A-Za-z][\w-]*(?:\s[^<>]*)?/?>'; Replacement = '' }
    @{ Pattern = [regex]'"[^"]*[.!?]"(?=\s+\p{Lu})'; Replacement = 'QUOTE.' }
    @{ Pattern = [regex]'["\u201C][^"\u201C\u201D]+["\u201D]'; Replacement = 'QUOTE' }
    @{ Pattern = [regex]'&#?\w+;'; Replacement = ' ' }
    @{
        Pattern = [regex]'\A\s*\*\*[A-Z]{3}-\d\d(?:(?:,|,? and| to)\s+[A-Z]{3}-\d\d)*\.?\*\*'
        Replacement = ''
    }
    @{ Pattern = [regex]'\*\*|(?<!\w)[*_](?=\w)|(?<=[\w.])[*_](?!\w)|!?\[|\]'; Replacement = '' }
)
$nameOrNumber = @(
    @{ Pattern = [regex]"\b(?:$($productNames -join '|'))\b"; Replacement = 'NAME' }
    @{ Pattern = [regex]"\b\d[\d.,]*\s(?:$($units -join '|'))\b"; Replacement = 'NUMBER' }
)
$wordPattern = [regex]"[\w$](?:[\w$.,'\u2019/%+-]*[\w$%+])?"
$sentencePattern = [regex]::new('\S.*?(?:[.!?](?=\s)|\z)', $singleLine)
$newFinding = {
    param([string]$File, [string]$Check, [int]$Line, [int]$Count, [string]$Text)
    [PSCustomObject]@{
        PSTypeName = 'PowerShellStandards.ProseFinding'
        RuleId = $ruleIds[$Check]
        Check = $Check
        File = $File
        Line = $Line
        Count = $Count
        Text = $Text
    }
}
# A name such as $color or -Via is code, also where nobody marked it as code. A hyphen inside a word
# is different: "re-emits" has a word after it.
$wordStart = '(?<![\w$./\\])(?<!(?<!\w)-)'
# The script reads a comment that has one of these keywords at the start of a line as comment-based
# help. Get-Help is narrower: it finds no help in such a comment when, for example, another comment
# is directly above it (DOC-04). The script thus reads as help a text that someone wrote as help,
# also where a mistake hides it from Get-Help. The script thus also reads as help a comment that is
# not help, but names a keyword at the start of a line. The text of such a comment after .EXAMPLE
# counts as code and its text after .LINK as names, and the script does not read them.
#
# A keyword of $helpKeywordsWithValue has its value on its own line: the name of a parameter, a
# file, a command, a category, or a session. A link section has a name or an address on each of its
# lines.
$helpKeywordsWithValue = @(
    'PARAMETER', 'EXTERNALHELP', 'FORWARDHELPTARGETNAME', 'FORWARDHELPCATEGORY', 'REMOTEHELPRUNSPACE'
)
$helpKeywords = @(
    'SYNOPSIS', 'DESCRIPTION', 'EXAMPLE', 'INPUTS', 'OUTPUTS', 'NOTES', 'COMPONENT', 'ROLE',
    'FUNCTIONALITY', 'LINK'
) + $helpKeywordsWithValue
$multiline = [System.Text.RegularExpressions.RegexOptions]::Multiline
$helpKeywordLine = [regex]::new("^[ \t]*\.($($helpKeywords -join '|'))\b", $ignoreCase -bor $multiline)
$wordPatterns = [ordered]@{
    Contraction = [regex]::new("\b\w+(?:n['\u2019]t|['\u2019](?:re|ve|ll|d|m))\b|" +
        "\b(?:it|that|there|here|what|who|where|how|let|he|she)['\u2019]s\b", $ignoreCase)
    LatinAbbreviation = [regex]::new(
        "$wordStart(?:e\.\s?g\b|i\.\s?e\b|etc\b|et al\b|cf\.|viz\b|(?-i:vs)\b|n\.b\.)", $ignoreCase)
    BritishSpelling = [regex]::new("$wordStart(?:$($britishStems -join '|'))\b", $ignoreCase)
}


function Hide-Match {
    <#
    .SYNOPSIS
    Replaces each match of a pattern with one word and keeps the line breaks.

    .DESCRIPTION
    Puts the replacement in the place of each match, followed by the line breaks that the match
    contains. The number of a line in the result is thus the number of that line in the text.

    .PARAMETER Text
    The text to change.

    .PARAMETER Pattern
    The regular expression to replace.

    .PARAMETER Replacement
    The text that takes the place of a match.

    .EXAMPLE
    Hide-Match -Text 'Run `git fetch` first.' -Pattern '`[^`]+`' -Replacement 'CODE'

    Returns 'Run CODE first.'

    .INPUTS
    None.

    .OUTPUTS
    System.String. The changed text.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Text,

        [Parameter(Mandatory)]
        [regex]$Pattern,

        [Parameter()]
        [string]$Replacement = ''
    )

    $builder = [System.Text.StringBuilder]::new()
    $position = 0
    foreach ($match in $Pattern.Matches($Text)) {
        $null = $builder.Append($Text, $position, $match.Index - $position).Append($Replacement)
        $null = $builder.Append("`n"[0], $match.Value.Split("`n").Count - 1)
        $position = $match.Index + $match.Length
    }
    $builder.Append($Text, $position, $Text.Length - $position).ToString()
}


function ConvertTo-PlainProse {
    <#
    .SYNOPSIS
    Removes the code, the quoted text, and the markup from Markdown text.

    .DESCRIPTION
    Replaces inline code with CODE and quoted text with QUOTE, because each counts as one word. A
    link keeps its text, and an address becomes one word. Line breaks stay where they are.

    .PARAMETER Text
    The Markdown text of one paragraph, list item, heading, table row, or comment.

    .EXAMPLE
    ConvertTo-PlainProse -Text 'Read [the profile](profile.md).'

    Returns 'Read the profile.'

    .INPUTS
    None.

    .OUTPUTS
    System.String. The text without code, quoted text, and markup.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Text
    )

    $plain = $Text
    foreach ($hidden in $hiddenText) {
        # Most blocks have no match for most patterns, and a call for nothing costs more than the test.
        if ($hidden['Pattern'].IsMatch($plain)) {
            $plain = Hide-Match -Text $plain @hidden
        }
    }
    $plain
}


function Get-MarkdownBlock {
    <#
    .SYNOPSIS
    Divides Markdown text into paragraphs, list items, headings, and table rows.

    .DESCRIPTION
    Returns one object for each block, with the number of its first line. The function omits fenced
    code, block quotes, front matter, HTML comments, and link definitions. Text that comes after the
    nested list of an item has the number of the item in Owner, because it belongs to the same
    paragraph.

    .PARAMETER Text
    The Markdown text, with LF line endings.

    .EXAMPLE
    Get-MarkdownBlock -Text (Get-Content -LiteralPath './README.md' -Raw)

    Returns the blocks of README.md.

    .INPUTS
    None.

    .OUTPUTS
    PowerShellStandards.MarkdownBlock. An object with Kind, Id, Owner, Line, and Text properties.
    #>
    [CmdletBinding()]
    [OutputType('PowerShellStandards.MarkdownBlock')]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Text
    )

    $lines = $Text.Split("`n")
    $blockId = 0
    $current = $null
    $fence = $null
    $inComment = $false
    # The list items that are open, from the outer one to the inner one.
    $items = [System.Collections.Generic.List[hashtable]]::new()

    $index = 0
    if ($lines[0] -ceq '---') {
        $end = [System.Array]::IndexOf($lines, '---', 1)
        $index = $end + 1
    }

    for (; $index -lt $lines.Count; $index++) {
        $line = $lines[$index]
        $trimmed = $line.Trim()
        $indent = $line.Length - $line.TrimStart().Length

        if ($null -ne $fence) {
            if ($trimmed.StartsWith($fence) -and $trimmed.Trim($fence[0]) -eq '') {
                $fence = $null
            }
            continue
        }
        if ($inComment) {
            $inComment = -not $trimmed.Contains('-->')
            continue
        }

        $kind = $null
        $content = $line
        # In the text of a paragraph, only the number 1 starts a list. Another number at the start of a
        # line is a part of the sentence. A line to the left of the text is not in the paragraph.
        $textIndent = if ($items.Count -gt 0) { $items[$items.Count - 1]['Indent'] } else { 0 }
        $number = if ($null -ne $current -and $indent -ge $textIndent) { '1' } else { '\d+' }
        $itemMatch = [regex]::Match($line, "^(\s*(?:[-*+]|$number[.)])\s+)(.*)`$")
        # A line that has another backtick after the first ones is inline code and starts no fence.
        if ($trimmed -match '^(`{3,}(?=[^`]*$)|~{3,})') {
            $fence = $Matches[1]
            $kind = 'Skip'
        } elseif ($trimmed.StartsWith('<!--') -and -not $trimmed.Contains('-->')) {
            $inComment = $true
            $kind = 'Skip'
        } elseif ($trimmed -eq '' -or $trimmed -match '^(?:>|-{3,}$|\*{3,}$)') {
            $kind = 'Skip'
        } elseif ($trimmed -match '^\[\^[^\]]+\]:\s+(.*)$') {
            # A footnote is a text of its own. Its label is not a part of the sentence.
            $kind = 'Paragraph'
            $content = $Matches[1]
        } elseif ($null -eq $current -and $trimmed -match '^\[[^\]]+\]:\s') {
            $kind = 'Skip'
        } elseif ($trimmed -match '^#{1,6}\s') {
            $kind = 'Heading'
            $content = $trimmed.TrimStart('#')
        } elseif ($trimmed.StartsWith('|')) {
            $kind = 'Table'
        } elseif ($itemMatch.Success) {
            $kind = 'Item'
            $content = $itemMatch.Groups[2].Value
        } elseif ($null -eq $current) {
            $kind = 'Paragraph'
        }

        if ($null -eq $kind) {
            $current.Text += "`n$content"
            continue
        }

        if ($null -ne $current) {
            $current
            $current = $null
        }
        if ($kind -eq 'Skip') {
            continue
        }

        # An item that starts to the right of this line is complete.
        while ($items.Count -gt 0 -and $indent -lt $items[$items.Count - 1]['Indent']) {
            $items.RemoveAt($items.Count - 1)
        }
        $blockId++
        $owner = $null
        if ($kind -eq 'Item') {
            if ($items.Count -gt 0) {
                $items[$items.Count - 1]['HasList'] = $true
            }
            $items.Add(@{ Id = $blockId; Indent = $itemMatch.Groups[1].Length; HasList = $false })
        } elseif ($kind -eq 'Paragraph' -and $items.Count -gt 0 -and $items[$items.Count - 1]['HasList']) {
            $owner = $items[$items.Count - 1]['Id']
        }

        $block = [PSCustomObject]@{
            PSTypeName = 'PowerShellStandards.MarkdownBlock'
            Kind = $kind
            Id = $blockId
            Owner = $owner
            Line = $index + 1
            Text = $content
        }
        if ($kind -in 'Heading', 'Table') {
            $block
        } else {
            $current = $block
        }
    }

    if ($null -ne $current) {
        $current
    }
}


function Get-Sentence {
    <#
    .SYNOPSIS
    Divides plain text into sentences and counts the words of each.

    .DESCRIPTION
    A sentence ends at a period, a question mark, or an exclamation mark before a space, and at the
    end of the text. Text in parentheses counts as one word of its sentence. The function also
    returns it as a sentence of its own, with IsParenthesis set. The function omits parentheses that
    contain full sentences only.

    .PARAMETER Text
    Text from ConvertTo-PlainProse.

    .PARAMETER Line
    The number of the first line of the text in its file.

    .EXAMPLE
    Get-Sentence -Text 'Run the gate. Read the result (all of it).' -Line 1

    Returns a sentence of three words, one of four words, and the text in parentheses.

    .INPUTS
    None.

    .OUTPUTS
    PowerShellStandards.Sentence. An object with Text, Line, WordCount, and IsParenthesis properties.
    #>
    [CmdletBinding()]
    [OutputType('PowerShellStandards.Sentence')]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Text,

        [Parameter(Mandatory)]
        [int]$Line
    )

    $countable = [regex]::Replace($Text, '\b([ei])\.\s?([ge])\.', '$1$2')
    $countable = [regex]::Replace($countable, '\b(etc|vs|cf|al)\.(?=\s+[^\p{Lu}\s])', '$1')

    $pieces = [System.Collections.Generic.List[hashtable]]::new()
    $innermost = [regex]'\(([^()]*)\)'
    # The parentheses contain full sentences when they start and end where a sentence does.
    $fullSentence = [regex]'(?<=(?:\A|[.!?])\s*)\(([^()]*[.!?])\)(?=\s+[^\p{Ll}\s]|\s*\z)'
    while (($match = $innermost.Match($countable)).Success) {
        $full = $fullSentence.Match($countable, $match.Index)
        if ($full.Success -and $full.Index -eq $match.Index) {
            $inner = $match.Groups[1].Value
            $countable = $countable.Remove($match.Index, $match.Length).Insert($match.Index, $inner)
            continue
        }
        $firstLine = $Line + $countable.Substring(0, $match.Index).Split("`n").Count - 1
        $pieces.Add(@{ Text = $match.Groups[1].Value; Line = $firstLine; IsParenthesis = $true })
        $breaks = "`n" * ($match.Value.Split("`n").Count - 1)
        $countable = $countable.Remove($match.Index, $match.Length).Insert($match.Index, "PAREN$breaks")
    }
    $pieces.Insert(0, @{ Text = $countable; Line = $Line; IsParenthesis = $false })

    foreach ($piece in $pieces) {
        foreach ($match in $sentencePattern.Matches($piece['Text'])) {
            $sentence = [regex]::Replace($match.Value, '\s+', ' ').Trim()
            $counted = $sentence
            foreach ($item in $nameOrNumber) {
                $counted = $item['Pattern'].Replace($counted, $item['Replacement'])
            }
            $wordCount = $wordPattern.Matches($counted).Count
            if ($wordCount -eq 0) {
                continue
            }

            [PSCustomObject]@{
                PSTypeName = 'PowerShellStandards.Sentence'
                Text = $sentence
                Line = $piece['Line'] + $piece['Text'].Substring(0, $match.Index).Split("`n").Count - 1
                WordCount = $wordCount
                IsParenthesis = $piece['IsParenthesis']
            }
        }
    }
}


function Get-RejectedWordPattern {
    <#
    .SYNOPSIS
    Makes a pattern of the words that the glossary rejects.

    .DESCRIPTION
    Reads the glossary of the writing profile. It takes the synonyms in bold from the tables of
    terms, and the left column of the table under "Words to replace". The pattern also finds the
    usual forms of each word, such as the plural. The function omits a word that BritishSpelling
    finds. The function returns nothing for a text without such words. The function compares a term
    with an uppercase letter, such as "PR", with its case.

    .PARAMETER GlossaryText
    The Markdown text of the writing profile, with LF line endings.

    .EXAMPLE
    Get-RejectedWordPattern -GlossaryText (Get-Content -LiteralPath $path -Raw)

    Returns the pattern for the glossary of the profile.

    .INPUTS
    None.

    .OUTPUTS
    System.Text.RegularExpressions.Regex. The pattern.
    #>
    [CmdletBinding()]
    [OutputType([regex])]
    param(
        [Parameter(Mandatory)]
        [string]$GlossaryText
    )

    $section = ''
    $terms = @(
        foreach ($block in Get-MarkdownBlock -Text $GlossaryText) {
            if ($block.Kind -eq 'Heading') {
                $section = $block.Text.Trim()
            } elseif ($block.Kind -eq 'Table' -and $section -in 'Nouns', 'Verbs') {
                $lastCell = $block.Text.Trim().Trim('|').Split('|')[-1]
                foreach ($match in [regex]::Matches($lastCell, '\*\*([^*]+)\*\*')) {
                    $match.Groups[1].Value
                }
            } elseif ($block.Kind -eq 'Table' -and $section -eq 'Words to replace') {
                $firstCell = $block.Text.Trim().Trim('|').Split('|')[0].Trim()
                if ($firstCell -ne 'Do not write' -and $firstCell -notmatch '^-+$') {
                    $firstCell -split ',\s*'
                }
            }
        }
    )
    $patterns = @(
        foreach ($term in $terms) {
            if ($wordPatterns['BritishSpelling'].IsMatch($term)) {
                continue
            }

            $words = foreach ($word in $term -split '\s+') {
                $escaped = [regex]::Escape($word)
                if ($word -match '[^aeiou]y$') {
                    $escaped.Substring(0, $escaped.Length - 1) + '(?:y|ies|ied|ying)'
                } elseif ($word -match 'e$') {
                    $escaped.Substring(0, $escaped.Length - 1) + '(?:e|es|ed|ing)'
                } else {
                    "$escaped(?:s|$($word[-1])?ed|$($word[-1])?ing)?"
                }
            }
            $options = if ($term -cmatch '[A-Z]') { '(?-i:' } else { '(?i:' }
            $options + ($words -join '\s+') + ')'
        }
    )
    if ($patterns.Count -gt 0) {
        [regex]::new("$wordStart(?:$($patterns -join '|'))(?!\w)")
    }
}


function ConvertTo-HelpMarkdown {
    <#
    .SYNOPSIS
    Makes Markdown text of comment-based help, with each line in its place.

    .DESCRIPTION
    Returns the text of the help with the same number of lines. A line number in the result is thus a
    line number in the comment. The function removes these things, which are no sentences:

    - A help keyword, and the value that follows it on the same line where the keyword takes one,
      such as .PARAMETER or .EXTERNALHELP. A section whose keyword is alone on its line is thus a
      paragraph of its own.
    - The code of an example, which ends at the first empty line after it.
    - The lines of a .LINK section, and a name on the line of .LINK.

    Other text after a keyword on its line stays, as text of the section. After .EXAMPLE, that text
    is code.

    .PARAMETER Text
    The text of a comment that contains a help keyword, without its comment characters.

    .EXAMPLE
    ConvertTo-HelpMarkdown -Text $comment.Text

    Returns the help of a comment as Markdown text.

    .INPUTS
    None.

    .OUTPUTS
    System.String. The Markdown text, with LF line endings.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Text
    )

    $section = ''
    $inCode = $false
    $hasCode = $false
    $markdownLines = foreach ($line in $Text.Split("`n")) {
        $keyword = $helpKeywordLine.Match($line)
        if ($keyword.Success) {
            $section = $keyword.Groups[1].Value.ToUpperInvariant()
            $inCode = $section -eq 'EXAMPLE'
            $hasCode = $false
            $rest = $line.Substring($keyword.Index + $keyword.Length)
            if ($section -in $helpKeywordsWithValue) {
                $rest = $rest -replace '^[ \t]+\S+', ''
            }
            if ($section -eq 'LINK' -or -not $rest.Trim()) {
                ''
            } elseif ($inCode) {
                # Text on the line of .EXAMPLE is the first line of the code.
                $hasCode = $true
                ''
            } else {
                # Other text on the line of a keyword is text of the section, at the indentation of
                # the line.
                $line.Substring(0, $line.Length - $line.TrimStart().Length) + $rest.TrimStart()
            }
        } elseif (-not $line.Trim()) {
            # PowerShell skips the empty lines between .EXAMPLE and the code. The code thus ends at
            # the first empty line that comes after a line of code.
            if ($hasCode) {
                $inCode = $false
            }
            ''
        } elseif ($inCode) {
            $hasCode = $true
            ''
        } elseif ($section -eq 'LINK') {
            ''
        } else {
            $line
        }
    }
    $markdownLines -join "`n"
}


function Get-ProseFinding {
    <#
    .SYNOPSIS
    Checks one block of text and returns its findings.

    .DESCRIPTION
    Applies the checks of words to each block, and the check of the semicolon to each block that is not
    a comment. For a paragraph and a list item, it also applies the check of the length of a sentence.
    The caller gives the sentences, because it also needs them to count the length of a paragraph.

    .PARAMETER Block
    A block from Get-MarkdownBlock, or an object with the same properties for a comment. Its Text is
    the result of ConvertTo-PlainProse.

    .PARAMETER File
    The path of the file from the root, for the findings.

    .PARAMETER Sentence
    The sentences of the block, from Get-Sentence. Without it, the function checks no length.

    .EXAMPLE
    Get-ProseFinding -Block $block -File 'README.md' -Sentence $sentences

    Returns the findings of one block of README.md.

    .INPUTS
    None.

    .OUTPUTS
    PowerShellStandards.ProseFinding. An object with RuleId, Check, File, Line, Count, and Text.
    #>
    [CmdletBinding()]
    [OutputType('PowerShellStandards.ProseFinding')]
    param(
        [Parameter(Mandatory)]
        [PSCustomObject]$Block,

        [Parameter(Mandatory)]
        [string]$File,

        [Parameter()]
        [PSCustomObject[]]$Sentence = @()
    )

    $plain = $Block.Text
    foreach ($check in $wordPatterns.Keys) {
        foreach ($match in $wordPatterns[$check].Matches($plain)) {
            $line = $Block.Line + $plain.Substring(0, $match.Index).Split("`n").Count - 1
            & $newFinding -File $File -Check $check -Line $line -Count 1 -Text $match.Value
        }
    }
    if ($Block.Kind -eq 'Comment') {
        return
    }

    foreach ($match in [regex]::Matches($plain, '\S*;')) {
        $line = $Block.Line + $plain.Substring(0, $match.Index).Split("`n").Count - 1
        & $newFinding -File $File -Check 'Semicolon' -Line $line -Count 1 -Text $match.Value
    }
    foreach ($item in $Sentence) {
        if ($item.WordCount -gt $maximumWords) {
            $length = @{ Line = $item.Line; Count = $item.WordCount; Text = $item.Text }
            & $newFinding -File $File -Check 'SentenceLength' @length
        }
    }
}


function Get-MarkdownFinding {
    <#
    .SYNOPSIS
    Gets the findings in Markdown text.

    .DESCRIPTION
    Divides the text into blocks and applies each check to them. It also counts the sentences of each
    paragraph and each list item, and reports one that has too many.

    .PARAMETER Text
    Markdown text with LF line endings. It can be the result of ConvertTo-HelpMarkdown.

    .PARAMETER File
    The path of the file from the root, for the findings.

    .PARAMETER FirstLine
    The line of the file where the text starts. The default is 1.

    .PARAMETER ExcludeTable
    Omits the rows of tables. The tables of the profile have the words that the check rejects.

    .EXAMPLE
    Get-MarkdownFinding -Text $text -File 'README.md'

    Returns the findings of README.md.

    .INPUTS
    None.

    .OUTPUTS
    PowerShellStandards.ProseFinding. An object with RuleId, Check, File, Line, Count, and Text.
    #>
    [CmdletBinding()]
    [OutputType('PowerShellStandards.ProseFinding')]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Text,

        [Parameter(Mandatory)]
        [string]$File,

        [Parameter()]
        [int]$FirstLine = 1,

        [Parameter()]
        [switch]$ExcludeTable
    )

    $sentenceCounts = @{}
    $firstLines = @{}
    foreach ($block in Get-MarkdownBlock -Text $Text) {
        if ($ExcludeTable -and $block.Kind -eq 'Table') {
            continue
        }
        $block.Line += $FirstLine - 1
        $block.Text = ConvertTo-PlainProse -Text $block.Text
        $sentences = @()
        if ($block.Kind -in 'Paragraph', 'Item') {
            $sentences = @(Get-Sentence -Text $block.Text -Line $block.Line)
            $paragraphId = if ($null -ne $block.Owner) { $block.Owner } else { $block.Id }
            if (-not $firstLines.ContainsKey($paragraphId)) {
                $firstLines[$paragraphId] = $block.Line
                $sentenceCounts[$paragraphId] = 0
            }
            $sentenceCounts[$paragraphId] += $sentences.Where({ -not $_.IsParenthesis }).Count
        }
        Get-ProseFinding -Block $block -File $File -Sentence $sentences
    }
    foreach ($paragraphId in $sentenceCounts.Keys | Sort-Object) {
        if ($sentenceCounts[$paragraphId] -gt $maximumSentences) {
            $length = @{ Line = $firstLines[$paragraphId]; Count = $sentenceCounts[$paragraphId] }
            & $newFinding -File $File -Check 'ParagraphLength' @length
        }
    }
}


$rootPath = (Convert-Path -LiteralPath $RepositoryRoot).TrimEnd([System.IO.Path]::DirectorySeparatorChar)
$glossaryPath = Join-Path -Path $rootPath -ChildPath $profilePath
if (-not (Test-Path -LiteralPath $glossaryPath -PathType Leaf)) {
    throw "The writing profile '$glossaryPath' does not exist. The check reads the rejected words from it."
}
$readText = { param([string]$FilePath) [System.IO.File]::ReadAllText($FilePath).Replace("`r`n", "`n") }
$wordPatterns['RejectedWord'] = Get-RejectedWordPattern -GlossaryText (& $readText -FilePath $glossaryPath)
if ($null -eq $wordPatterns['RejectedWord']) {
    throw "The glossary of '$glossaryPath' has no word that a script can reject. Read its tables."
}

$nestedCheckoutScript = Join-Path -Path $PSScriptRoot -ChildPath 'Get-NestedCheckout.ps1'
$nestedPrefixes = @(& $nestedCheckoutScript -Path $rootPath) |
    ForEach-Object { $_ + [System.IO.Path]::DirectorySeparatorChar }

# The folders .claude and .agents have generated files only. The files of git are no text.
$rootItems = Get-ChildItem -LiteralPath $rootPath -Force |
    Where-Object { $_.Name -notin '.git', '.claude', '.agents' }
$sourceFiles = [System.Collections.Generic.SortedDictionary[string, PSCustomObject]]::new(
    [System.StringComparer]::Ordinal)
foreach ($rootItem in $rootItems) {
    foreach ($file in Get-ChildItem -LiteralPath $rootItem.FullName -File -Recurse -Force) {
        $isMarkdown = $file.Extension -eq '.md'
        if (-not $isMarkdown -and $file.Extension -notin '.ps1', '.psm1', '.psd1') {
            continue
        }
        $relativePath = $file.FullName.Substring($rootPath.Length + 1).Replace('\', '/')
        $isNested = $nestedPrefixes.Where({ $file.FullName.StartsWith($_, [System.StringComparison]::Ordinal) })
        if (-not $isNested -and -not $notRead.Where({ $relativePath -cmatch $_ })) {
            $sourceFiles[$relativePath] = [PSCustomObject]@{ Path = $file.FullName; IsMarkdown = $isMarkdown }
        }
    }
}

$findings = @(
    foreach ($relativePath in $sourceFiles.Keys) {
        $text = & $readText -FilePath $sourceFiles[$relativePath].Path
        if (-not $sourceFiles[$relativePath].IsMarkdown) {
            $tokens = $null
            $parseErrors = $null
            $null = [System.Management.Automation.Language.Parser]::ParseInput(
                $text, [ref]$tokens, [ref]$parseErrors)
            $comments = [System.Collections.Generic.List[PSCustomObject]]::new()
            $lastLine = -1
            foreach ($token in $tokens) {
                if ($token.Kind -ne [System.Management.Automation.Language.TokenKind]::Comment) {
                    continue
                }
                # The comment characters are no text. A help keyword then starts its line, also
                # where it is on the first line of a block comment.
                $commentText = $token.Text -replace '\A(?:<#|#+)|#>\z', ''
                # The comment lines that follow each other are one text.
                if ($token.Extent.StartLineNumber -eq $lastLine + 1) {
                    $comments[$comments.Count - 1].Text += "`n" + $commentText
                } else {
                    $comments.Add([PSCustomObject]@{
                            Kind = 'Comment'
                            Line = $token.Extent.StartLineNumber
                            Text = $commentText
                        })
                }
                $lastLine = $token.Extent.EndLineNumber
            }
            foreach ($comment in $comments) {
                if ($helpKeywordLine.IsMatch($comment.Text)) {
                    # Comment-based help has paragraphs and lists, so the script reads it as Markdown.
                    $helpText = ConvertTo-HelpMarkdown -Text $comment.Text
                    Get-MarkdownFinding -Text $helpText -File $relativePath -FirstLine $comment.Line
                    continue
                }
                $comment.Text = ConvertTo-PlainProse -Text $comment.Text
                Get-ProseFinding -Block $comment -File $relativePath
            }
            continue
        }

        if ($relativePath -ceq 'CHANGELOG.md') {
            # The entries of a released version are a record. They start at the second version heading.
            $released = [regex]::Match($text, '(?m)^## \[(?!Unreleased\])')
            if ($released.Success) {
                $text = $text.Substring(0, $released.Index)
            }
        }

        # The tables of the profile have the words that the check rejects.
        $isProfile = $relativePath -ceq $profilePath
        Get-MarkdownFinding -Text $text -File $relativePath -ExcludeTable:$isProfile
    }
)

if ($PassThru) {
    $findings
    return
}

if (-not $BaselinePath) {
    $BaselinePath = Join-Path -Path $rootPath -ChildPath 'Tools/WritingProfileBaseline.psd1'
}
$baseline = Import-PowerShellDataFile -LiteralPath $BaselinePath
$ordinal = [System.StringComparer]::Ordinal
$findingsByPlace = [System.Collections.Generic.Dictionary[string, object[]]]::new($ordinal)
foreach ($group in $findings | Group-Object -Property File, Check -CaseSensitive) {
    $findingsByPlace["$($group.Group[0].File)|$($group.Group[0].Check)"] = @($group.Group)
}
$permitted = [System.Collections.Generic.Dictionary[string, int]]::new($ordinal)
foreach ($file in $baseline.Keys) {
    foreach ($check in $baseline[$file].Keys) {
        $permitted["$file|$check"] = $baseline[$file][$check]
    }
}

$higher = [System.Collections.Generic.List[string]]::new()
$lower = [System.Collections.Generic.List[string]]::new()
$places = [System.Collections.Generic.SortedSet[string]]::new([string[]]$findingsByPlace.Keys, $ordinal)
$places.UnionWith([string[]]$permitted.Keys)
foreach ($place in $places) {
    $found = if ($findingsByPlace.ContainsKey($place)) { $findingsByPlace[$place].Count } else { 0 }
    $limit = if ($permitted.ContainsKey($place)) { $permitted[$place] } else { 0 }
    $description = '  {0}, {1}: {2}, and the baseline has {3}' -f ($place.Split('|') + $found + $limit)
    if ($found -gt $limit) {
        $findingsByPlace[$place]
        $higher.Add("$description, on line $($findingsByPlace[$place].Line -join ', ')")
    } elseif ($found -lt $limit) {
        $lower.Add($description)
    }
}

$problems = @(
    if ($higher.Count -gt 0) {
        'The text breaks the writing profile in more places than the baseline permits. Correct the text.'
        './Tools/Test-WritingProfile.ps1 -PassThru returns the text of each finding:'
        $higher
    }
    if ($lower.Count -gt 0) {
        'The text is better than the baseline says. Run ./Tools/Update-WritingProfileBaseline.ps1:'
        $lower
    }
)
if ($problems.Count -gt 0) {
    throw ($problems -join "`n")
}
