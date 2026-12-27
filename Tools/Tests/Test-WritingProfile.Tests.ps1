#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    $repositoryRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
    $profileScript = Join-Path -Path $repositoryRoot -ChildPath 'Tools/Test-WritingProfile.ps1'
    $realProfilePath = Join-Path -Path $repositoryRoot -ChildPath 'Documentation/Writing/writing-profile.md'

    # Writes a file below the root and makes its folder.
    $writeFile = {
        param([string]$Root, [string]$File, [string]$Text)
        $path = Join-Path -Path $Root -ChildPath $File
        $null = New-Item -Path (Split-Path -Path $path -Parent) -ItemType Directory -Force
        [System.IO.File]::WriteAllText($path, $Text, [System.Text.UTF8Encoding]::new($false))
    }

    # A profile with a glossary of a few words. Most tests use it, because the script reads the whole
    # profile in each call, and the real one takes several times as long.
    $smallProfile = @(
        '### Nouns'
        '| Term | Meaning | Do not use |'
        '| --- | --- | --- |'
        '| consuming repository | One | **consumer**, **downstream repository**, client |'
        '| pull request | Two | **PR** |'
        '### Verbs'
        '| Verb | Meaning | Do not use |'
        '| --- | --- | --- |'
        '| write | Three | **emit**, output |'
        '### Words to replace'
        '| Do not write | Write |'
        '| --- | --- |'
        '| ensure | make sure that |'
        '| perform, carry out | do |'
        '| via | through |'
        '| behaviour | behavior |'
    ) -join "`n"

    # Makes a repository that has the small profile and the given files. Returns its folder.
    $newRepository = {
        param([hashtable]$File)
        $root = Join-Path -Path $TestDrive -ChildPath ([guid]::NewGuid().ToString('N'))
        & $writeFile -Root $root -File 'Documentation/Writing/writing-profile.md' -Text $smallProfile
        foreach ($name in $File.Keys) {
            & $writeFile -Root $root -File $name -Text $File[$name]
        }
        $root
    }

    # Returns the findings in one text, which is README.md of a new repository unless File names it.
    $getFinding = {
        param([string]$Text, [string]$File = 'README.md')
        $root = & $newRepository -File @{ $File = $Text }
        & $profileScript -RepositoryRoot $root -PassThru | Where-Object -Property File -EQ -Value $File
    }

    # Returns a text of the given number of words, without a period.
    $newWords = { param([int]$Count) ('word ' * $Count).Trim() }
}

Describe 'Test-WritingProfile.ps1' -Tag 'Unit', 'Tools' {
    Context 'The length of a sentence' {
        It 'Permits 25 words and reports 26 with the count and the line' {
            $text = "# Title`n`n$(& $newWords 25).`n`n$(& $newWords 13)`n$(& $newWords 13).`n"

            $findings = @(& $getFinding -Text $text)

            $findings | Should-BeCollection -Count 1
            $findings[0] | Should-HaveType 'PowerShellStandards.ProseFinding'
            $findings[0].RuleId | Should-Be 'WRT-01'
            $findings[0].Check | Should-Be 'SentenceLength'
            $findings[0].Count | Should-Be 26
            $findings[0].Line | Should-Be 5
        }

        It 'Counts <Description> as one word' -ForEach @(
            @{ Description = 'inline code with spaces'; Construct = '`Get-Item -LiteralPath $path`' }
            @{ Description = 'inline code in two backticks'; Construct = '``a `b` c``' }
            @{ Description = 'quoted text'; Construct = '"three quoted words"' }
            @{ Description = 'quoted text on two lines'; Construct = "`"three`nquoted words`"" }
            @{ Description = 'a number'; Construct = '1,804.5' }
            @{ Description = 'a number with its unit'; Construct = '25 percent' }
            @{ Description = 'a word with hyphens'; Construct = 'one-to-one' }
            @{ Description = 'a rule ID'; Construct = 'SEC-10' }
            @{ Description = 'the name of a product'; Construct = 'Visual Studio Code' }
            @{ Description = 'the name of a CI system'; Construct = 'Azure Pipelines' }
            @{ Description = 'text in parentheses'; Construct = '(three more words)' }
            @{ Description = 'parentheses in parentheses'; Construct = '(three (or four) more)' }
            @{ Description = 'an address'; Construct = '<https://example.com/a/b?c=d>' }
            @{ Description = 'the text of a link'; Construct = '[guide](docs/some/long/path.md)' }
            @{ Description = 'an ending in parentheses'; Construct = 'item(s)' }
        ) {
            $atLimit = @(& $getFinding -Text "$(& $newWords 24) $Construct.`n")
            $overLimit = @(& $getFinding -Text "$(& $newWords 25) $Construct.`n")

            $atLimit.Count | Should-Be 0
            $overLimit | Should-BeCollection -Count 1
            $overLimit[0].Count | Should-Be 26
        }

        It 'Counts the words in parentheses as a sentence of its own' {
            $findings = @(& $getFinding -Text "One two`nthree ($(& $newWords 26)) four.`n")

            $findings | Should-BeCollection -Count 1
            $findings[0].Count | Should-Be 26
            $findings[0].Line | Should-Be 2
        }

        It 'Does not count the rule ID at the start of a bullet' {
            @(& $getFinding -Text "- **STY-01** $(& $newWords 25).`n").Count | Should-Be 0
            @(& $getFinding -Text "**STY-01, STY-02.** $(& $newWords 25).`n").Count | Should-Be 0
        }

        It 'Ends a sentence at <Description>' -ForEach @(
            @{ Description = 'a question mark'; End = '?' }
            @{ Description = 'an exclamation mark'; End = '!' }
            @{ Description = 'a period inside the quotation marks'; End = ' "quoted."' }
            @{ Description = 'a period inside the parentheses'; End = '. (This is a note.)' }
            @{ Description = 'the colon before a list'; End = ":`n`n-" }
            @{ Description = 'the end of a list item'; End = "`n-" }
            @{ Description = 'an empty line'; End = "`n`n" }
        ) {
            $text = "$(& $newWords 20)$End Next $(& $newWords 20).`n"

            @(& $getFinding -Text $text).Count | Should-Be 0
        }

        It 'Does not count a full sentence in parentheses as a word of the next one' {
            @(& $getFinding -Text "(This is a note.) One $(& $newWords 24).`n").Count | Should-Be 0
        }

        It 'Counts a full sentence in parentheses' {
            $findings = @(& $getFinding -Text "One.`n($(& $newWords 26).) Two.`n")

            $findings | Should-BeCollection -Count 1
            $findings[0].Count | Should-Be 26
            $findings[0].Line | Should-Be 2
        }

        It 'Counts parentheses with a period as one word <Description>' -ForEach @(
            @{ Description = 'inside a sentence'; Before = 20; Text = ' (one!) Two '; After = 20; Expected = 42 }
            @{ Description = 'before lowercase'; Before = 1; Text = '. (Two.) three '; After = 24; Expected = 26 }
        ) {
            $findings = @(& $getFinding -Text "$(& $newWords $Before)$Text$(& $newWords $After).`n")

            $findings | Should-BeCollection -Count 1
            $findings[0].Count | Should-Be $Expected
        }

        It 'Does not end a sentence at a line that starts with <Start>' -ForEach @(
            @{ Start = '7)' }
            @{ Start = '[one]: ' }
        ) {
            $findings = @(& $getFinding -Text "$(& $newWords 21)`n$Start $(& $newWords 20).`n")

            $findings | Should-BeCollection -Count 1
            $findings[0].Count | Should-Be 42
        }

        It 'Ends a sentence at the next item of a list with numbers' {
            $words = & $newWords 20

            @(& $getFinding -Text "1) $words`n2) $words`n`n   $words`n3) $words`n").Count | Should-Be 0
        }

        It 'Does not end a sentence at an abbreviation' {
            $findings = @(& $getFinding -Text "$(& $newWords 20) e.g. $(& $newWords 20).`n")

            @($findings | Where-Object -Property Check -EQ -Value 'SentenceLength')[0].Count | Should-Be 41
        }
    }

    Context 'The length of a paragraph' {
        It 'Permits six sentences and reports seven' {
            $findings = @(& $getFinding -Text "$('One. ' * 6)`n`n$('One. ' * 7)`n")

            $findings | Should-BeCollection -Count 1
            $findings[0].RuleId | Should-Be 'WRT-11'
            $findings[0].Check | Should-Be 'ParagraphLength'
            $findings[0].Count | Should-Be 7
            $findings[0].Line | Should-Be 3
        }

        It 'Does not count text in parentheses as a sentence' {
            @(& $getFinding -Text "One (a note). $('One. ' * 5)`n").Count | Should-Be 0
        }

        It 'Counts each full sentence in parentheses' {
            $findings = @(& $getFinding -Text "$('(One.) ' * 7)`n")

            $findings | Should-BeCollection -Count 1
            $findings[0].Check | Should-Be 'ParagraphLength'
            $findings[0].Count | Should-Be 7
        }

        It 'Reads on at a line that starts with a number and a period' {
            $findings = @(& $getFinding -Text "One. Two. Three. This is version`n7. Five. Six. Seven.`n")

            $findings | Should-BeCollection -Count 1
            $findings[0].Count | Should-Be 7
        }

        It 'Does not count the items of a list' {
            $text = "- **STY-01** One. Two. Three:`n" + ("  - Item.`n" * 8)

            @(& $getFinding -Text $text).Count | Should-Be 0
        }

        It 'Counts the text after the nested list of an item' {
            $text = "- One. Two. Three. Four:`n  - Item.`n  - Item.`n`n  Five. Six. Seven.`n- Next.`n"

            $findings = @(& $getFinding -Text $text)

            $findings | Should-BeCollection -Count 1
            $findings[0].Count | Should-Be 7
            $findings[0].Line | Should-Be 1
        }

        It 'Does not add a second paragraph to the first one of an item' {
            @(& $getFinding -Text "- One. Two. Three. Four.`n`n  Five. Six. Seven.`n").Count | Should-Be 0
        }
    }

    Context 'Words and punctuation' {
        It 'Reports <Match> as <Check>' -ForEach @(
            @{ Check = 'Semicolon'; RuleId = 'WRT-07'; Text = 'This is one; this is two.'; Match = 'one;' }
            @{ Check = 'Contraction'; RuleId = 'WRT-06'; Text = "Do not write don't here."; Match = "don't" }
            @{ Check = 'Contraction'; RuleId = 'WRT-06'; Text = "Then it's wrong."; Match = "it's" }
            @{ Check = 'LatinAbbreviation'; RuleId = 'WRT-25'; Text = 'A file, e.g. a script.'; Match = 'e.g' }
            @{ Check = 'LatinAbbreviation'; RuleId = 'WRT-25'; Text = 'Files, folders, etc.'; Match = 'etc' }
            @{ Check = 'LatinAbbreviation'; RuleId = 'WRT-25'; Text = 'Speed vs size.'; Match = 'vs' }
            @{ Check = 'BritishSpelling'; RuleId = 'WRT-24'; Text = 'The behaviour.'; Match = 'behaviour' }
            @{ Check = 'BritishSpelling'; RuleId = 'WRT-24'; Text = 'It is Labelled.'; Match = 'Labelled' }
            @{ Check = 'BritishSpelling'; RuleId = 'WRT-24'; Text = 'The _colour_.'; Match = 'colour' }
            @{ Check = 'BritishSpelling'; RuleId = 'WRT-24'; Text = 'We normalise it.'; Match = 'normalise' }
            @{ Check = 'BritishSpelling'; RuleId = 'WRT-24'; Text = 'A re-organised one.'; Match = 'organised' }
            @{ Check = 'BritishSpelling'; RuleId = 'WRT-24'; Text = 'Denormalise it.'; Match = 'Denormalise' }
            @{ Check = 'BritishSpelling'; RuleId = 'WRT-24'; Text = 'Is unlabelled.'; Match = 'unlabelled' }
            @{ Check = 'BritishSpelling'; RuleId = 'WRT-24'; Text = 'Multicoloured.'; Match = 'Multicoloured' }
            @{ Check = 'BritishSpelling'; RuleId = 'WRT-24'; Text = 'It fulfils it.'; Match = 'fulfils' }
            @{ Check = 'LatinAbbreviation'; RuleId = 'WRT-25'; Text = 'Is non-viz here.'; Match = 'viz' }
            @{ Check = 'RejectedWord'; RuleId = 'WRT-20'; Text = 'It re-emits one.'; Match = 'emits' }
            @{ Check = 'RejectedWord'; RuleId = 'WRT-20'; Text = 'It ensures this.'; Match = 'ensures' }
            @{ Check = 'RejectedWord'; RuleId = 'WRT-20'; Text = 'It emitted one.'; Match = 'emitted' }
            @{ Check = 'RejectedWord'; RuleId = 'WRT-20'; Text = 'Each consumer.'; Match = 'consumer' }
            @{ Check = 'RejectedWord'; RuleId = 'WRT-20'; Text = 'Two PRs.'; Match = 'PRs' }
            @{ Check = 'RejectedWord'; RuleId = 'WRT-20'; Text = 'It carried out it.'; Match = 'carried out' }
            @{
                Check = 'RejectedWord'
                RuleId = 'WRT-20'
                Text = "Two downstream`nrepositories."
                Match = "downstream`nrepositories"
            }
        ) {
            $findings = @(& $getFinding -Text "First line`n$Text`n")

            $findings | Should-BeCollection -Count 1
            $findings[0].Check | Should-Be $Check
            $findings[0].RuleId | Should-Be $RuleId
            $findings[0].Text | Should-Be $Match
            $findings[0].Line | Should-Be 2
        }

        It 'Reports nothing in <Description>' -ForEach @(
            @{ Description = 'inline code'; Text = 'Read `$behaviour; e.g.` here.' }
            @{ Description = 'quoted text'; Text = 'The text "the behaviour; ensure" is old.' }
            @{ Description = 'a fenced block'; Text = "Text:`n`n~~~text`nbehaviour; ensure`n~~~`n" }
            @{ Description = 'a longer fence'; Text = '````', '```', 'ensure;', '```', '````' -join "`n" }
            @{ Description = 'a block quote'; Text = '> The behaviour; ensure.' }
            @{ Description = 'front matter'; Text = "---`ndescription: the behaviour; ensure`n---`n`nText." }
            @{ Description = 'an HTML comment'; Text = "<!-- behaviour;`nensure; -->`n`nText." }
            @{ Description = 'a long HTML comment'; Text = "<!-- one`nbehaviour;`nensure -->`n`nText." }
            @{ Description = 'an HTML comment in a line'; Text = 'One <!-- behaviour; --> word.' }
            @{ Description = 'an HTML tag'; Text = 'Press <kbd class=behaviour>Enter</kbd>.' }
            @{ Description = 'an address'; Text = 'Read https://example.com/ensure;behaviour here.' }
            @{ Description = 'the path of a link'; Text = 'Read [it](docs/one;ensure.md).' }
            @{ Description = 'an HTML entity'; Text = 'One&nbsp;word.' }
            @{ Description = 'a variable or a parameter'; Text = 'Pass -Via, --ensure, or $ensure.' }
            @{ Description = 'a link definition'; Text = '[behaviour]: https://example.com' }
            @{ Description = 'the name VS Code'; Text = 'Open VS Code.' }
            @{ Description = 'a term in another case'; Text = 'The command gh pr view.' }
            @{ Description = 'an American plural'; Text = 'Two analyses, a color, and a possessive: the file''s.' }
            @{ Description = 'a word that only starts like a rejected one'; Text = 'The performance is good.' }
            @{ Description = 'a synonym that is not in bold'; Text = 'The client reads the output.' }
        ) {
            @(& $getFinding -Text "$Text`n").Count | Should-Be 0
        }

        It 'Reads the text after a line that starts with code in three backticks' {
            $findings = @(& $getFinding -Text "``````code`````` is code.`n`nThe behaviour.`n")

            $findings | Should-BeCollection -Count 1
            $findings[0].Line | Should-Be 3
        }

        It 'Reads each footnote as a text of its own, without its label' {
            $text = "[^1]: $(& $newWords 25)`n[^2]: The behaviour.`n"

            $findings = @(& $getFinding -Text $text)

            $findings | Should-BeCollection -Count 1
            $findings[0].Check | Should-Be 'BritishSpelling'
            $findings[0].Line | Should-Be 2
        }

        It 'Reads the words and the semicolons of a <Description>, but not its length' -ForEach @(
            @{ Description = 'heading'; Prefix = '## '; Suffix = '' }
            @{ Description = 'table row'; Prefix = '| '; Suffix = ' |' }
        ) {
            $text = "$Prefix$(& $newWords 30); behaviour. $('One. ' * 7)$Suffix`n"

            $findings = @(& $getFinding -Text $text)

            $findings.Check | Should-BeCollection @('BritishSpelling', 'Semicolon')
        }

        It 'Takes the rejected words from the glossary of the real profile' {
            $words = 'consumer', 'snippets', 'PowerShell Core', 'external command', 'emits', 'ensured', 'prior to'
            $root = & $newRepository -File @{
                'Documentation/Writing/writing-profile.md' = [System.IO.File]::ReadAllText($realProfilePath)
                'README.md' = $words -join ', '
            }

            $findings = @(& $profileScript -RepositoryRoot $root -PassThru |
                    Where-Object -Property File -EQ -Value 'README.md')

            $findings.Text | Should-BeCollection $words
        }

        It 'Knows each British spelling that the glossary names' {
            $row = Select-String -LiteralPath $realProfilePath -Pattern '^\| (behaviour[^|]*) \|'
            $spellings = $row.Matches[0].Groups[1].Value -split ',\s*'

            $findings = @(& $getFinding -Text "$($spellings -join ' ')`n")

            $spellings.Count | Should-BeGreaterThan 1
            $findings | Should-BeCollection -Count $spellings.Count
            $findings | Should-All { $_.Check -eq 'BritishSpelling' }
        }
    }

    Context 'PowerShell files' {
        It 'Reads the words of a comment that is not help, and nothing else' {
            $code = @(
                '# The first line is short;'
                '# the behaviour is on the second.'
                '$behaviour = ''ensure this behaviour; e.g. here'''
                '<#'
                "$(& $newWords 40)"
                'It ensures something.'
                '#>'
                '# A downstream'
                '# repository.'
            ) -join "`n"

            $findings = @(& $getFinding -Text $code -File 'Tools/Get-Thing.ps1')

            $findings.Check | Should-BeCollection @('BritishSpelling', 'RejectedWord', 'RejectedWord')
            $findings.Line | Should-BeCollection @(2, 6, 8)
        }

        It 'Counts the words of a sentence in comment-based help, with the line of the file' {
            $code = @(
                '#requires -Version 7.6'
                ''
                '<#'
                '.SYNOPSIS'
                "$(& $newWords 25)."
                ''
                '.DESCRIPTION'
                "$(& $newWords 13)"
                "$(& $newWords 13)."
                '#>'
                'param()'
            ) -join "`n"

            $findings = @(& $getFinding -Text $code -File 'Tools/Get-Thing.ps1')

            $findings | Should-BeCollection -Count 1
            $findings[0].Check | Should-Be 'SentenceLength'
            $findings[0].Count | Should-Be 26
            $findings[0].Line | Should-Be 8
        }

        It 'Reads each section of help as a paragraph of its own' {
            # Without a period, the two sections would be one sentence of 26 words.
            $code = @('<#', '.SYNOPSIS', (& $newWords 13), '.DESCRIPTION', (& $newWords 13), '#>') -join "`n"

            @(& $getFinding -Text $code -File 'Tools/Get-Thing.ps1').Count | Should-Be 0
        }

        It 'Does not read <Description> in help' -ForEach @(
            @{
                Description = 'the code of an example'
                Lines = '.EXAMPLE', "Get-Thing -Name $('word ' * 30); ensure the behaviour"
            }
            @{
                Description = 'the code of an example after an empty line'
                Lines = '.EXAMPLE', '', 'Get-Thing; ensure the behaviour', '', 'Gets one thing.'
            }
            @{
                Description = 'code on the line of .EXAMPLE'
                Lines = '.EXAMPLE Get-Thing; ensure the behaviour', 'Get-Other; ensure it', '', 'Gets things.'
            }
            @{
                Description = 'the code of a second example after an empty line'
                Lines = @(
                    '.EXAMPLE', 'Get-Thing', '', 'Gets one thing.', ''
                    '.EXAMPLE', '', 'Get-Other; ensure the behaviour', '', 'Gets things.'
                )
            }
            @{ Description = 'a line under .LINK'; Lines = '.LINK', 'https://example.com/a; ensure the behaviour' }
            @{ Description = 'a name on the line of .LINK'; Lines = '.LINK Behaviour', '' }
            @{ Description = 'the name of a parameter'; Lines = '.PARAMETER Behaviour', 'A name.' }
            @{ Description = 'the file name of external help'; Lines = '.EXTERNALHELP Behaviour-Help.xml', '' }
            @{ Description = 'the name of a forward target'; Lines = '.FORWARDHELPTARGETNAME Behaviour', '' }
            @{ Description = 'the name of a forward category'; Lines = '.FORWARDHELPCATEGORY Behaviour', '' }
            @{ Description = 'the name of a session'; Lines = '.REMOTEHELPRUNSPACE Behaviour', '' }
        ) {
            $code = @('<#', '.SYNOPSIS', 'Gets a thing.', '') + $Lines + '#>' -join "`n"

            @(& $getFinding -Text $code -File 'Tools/Get-Thing.ps1').Count | Should-Be 0
        }

        It 'Knows the keyword <KeywordLine> in any letter case' -ForEach @(
            @{ KeywordLine = '.synopsis' }
            @{ KeywordLine = '.description' }
            @{ KeywordLine = '.parameter Name' }
            @{ KeywordLine = '.inputs' }
            @{ KeywordLine = '.outputs' }
            @{ KeywordLine = '.notes' }
            @{ KeywordLine = '.component' }
            @{ KeywordLine = '.role' }
            @{ KeywordLine = '.functionality' }
            @{ KeywordLine = '.externalhelp Thing-Help.xml' }
            @{ KeywordLine = '.forwardhelptargetname Get-Thing' }
            @{ KeywordLine = '.forwardhelpcategory Cmdlet' }
            @{ KeywordLine = '.remotehelprunspace session' }
        ) {
            # A line that is no keyword joins the two texts to one sentence of more than 25 words.
            $code = @('<#', '.SYNOPSIS', (& $newWords 13), $KeywordLine, (& $newWords 13), '#>') -join "`n"

            @(& $getFinding -Text $code -File 'Tools/Get-Thing.ps1').Count | Should-Be 0
        }

        It 'Knows the keyword <KeywordLine>, whose section has no sentence, in any letter case' -ForEach @(
            @{ KeywordLine = '.example' }
            @{ KeywordLine = '.link' }
        ) {
            # The line under the keyword is code or a name. When the script does not know the keyword,
            # it reads that line as text.
            $code = @('<#', '.SYNOPSIS', 'Gets a thing.', $KeywordLine, 'ensure the behaviour', '#>') -join "`n"

            @(& $getFinding -Text $code -File 'Tools/Get-Thing.ps1').Count | Should-Be 0
        }

        It 'Reads the text that follows a keyword on its line' {
            $code = @('<#', '.SYNOPSIS Gets a probe, to ensure the behaviour.', '#>') -join "`n"

            $findings = @(& $getFinding -Text $code -File 'Tools/Get-Thing.ps1')

            $findings.Check | Should-BeCollection @('BritishSpelling', 'RejectedWord')
            $findings.Line | Should-BeCollection @(2, 2)
        }

        It 'Reads a comment that names a keyword at the start of a line' {
            $code = @(
                'param()'
                '# The help of each exported function has the keyword'
                '# .EXTERNALHELP, to ensure the behaviour of Get-Help.'
            ) -join "`n"

            $findings = @(& $getFinding -Text $code -File 'Tools/Get-Thing.ps1')

            $findings.Check | Should-BeCollection @('BritishSpelling', 'RejectedWord')
        }

        It 'Reads the text after the code of an example' {
            $code = @('<#', '.EXAMPLE', 'Get-Thing', '', "$(& $newWords 26).", '#>') -join "`n"

            $findings = @(& $getFinding -Text $code -File 'Tools/Get-Thing.ps1')

            $findings.Check | Should-BeCollection @('SentenceLength')
            $findings[0].Line | Should-Be 5
        }

        It 'Reads the text after code that is on the line of .EXAMPLE' {
            $code = @('<#', '.EXAMPLE Get-Thing', '', "$(& $newWords 26).", '#>') -join "`n"

            $findings = @(& $getFinding -Text $code -File 'Tools/Get-Thing.ps1')

            $findings.Check | Should-BeCollection @('SentenceLength')
            $findings[0].Line | Should-Be 4
        }

        It 'Counts the sentences of a paragraph and the semicolons in help' {
            $code = @('<#', '.DESCRIPTION', ('One. ' * 7), '', 'A list; with a semicolon.', '#>') -join "`n"

            $findings = @(& $getFinding -Text $code -File 'Tools/Get-Thing.ps1')

            $findings.Check | Should-BeCollection @('Semicolon', 'ParagraphLength')
            $findings.Line | Should-BeCollection @(5, 3)
            $findings[1].Count | Should-Be 7
        }

        It 'Reads the list items in the help of a function' {
            $code = @(
                'function Get-Thing {'
                '    <#'
                '    .DESCRIPTION'
                '    Does these things:'
                ''
                "    - $(& $newWords 13)"
                "      $(& $newWords 13)."
                "    - $(& $newWords 25)."
                '    #>'
                '    param()'
                '}'
            ) -join "`n"

            $findings = @(& $getFinding -Text $code -File 'Tools/Get-Thing.ps1')

            $findings.Check | Should-BeCollection @('SentenceLength')
            $findings[0].Count | Should-Be 26
            $findings[0].Line | Should-Be 6
        }

        It 'Reads help whose text is on the lines of the comment characters' {
            $code = @('<# .SYNOPSIS', "$(& $newWords 26).", '', '.DESCRIPTION', "$('One. ' * 6)#>") -join "`n"

            $findings = @(& $getFinding -Text $code -File 'Tools/Get-Thing.ps1')

            $findings.Check | Should-BeCollection @('SentenceLength')
            $findings[0].Line | Should-Be 2
        }

        It 'Reads help that is written as # lines' {
            $code = @('# .SYNOPSIS', "# $(& $newWords 26).", 'param()') -join "`n"

            $findings = @(& $getFinding -Text $code -File 'Tools/Get-Thing.ps1')

            $findings.Check | Should-BeCollection @('SentenceLength')
            $findings[0].Line | Should-Be 2
        }
    }

    Context 'The files that are read' {
        It 'Reads <File>' -ForEach @(
            @{ File = 'README.md' }
            @{ File = 'standards/core.md' }
            @{ File = 'NOTES.MD' }
            @{ File = '.github/instructions/pester-supporting-docs/guide.md' }
            @{ File = '.github/instructions/powershell-evidence/powershell-style.md' }
            @{ File = 'Documentation/Writing/writing-profile-notes.md' }
            @{ File = 'standards/skills/powershell-review/example.psm1' }
        ) {
            $findings = @(& $getFinding -Text "# The behaviour`n" -File $File)

            $findings | Should-BeCollection -Count 1
            $findings[0].File | Should-Be $File
        }

        It 'Does not read <File>' -ForEach @(
            @{ File = 'AGENTS.md' }
            @{ File = '.github/copilot-instructions.md' }
            @{ File = '.github/instructions/powershell-style.instructions.md' }
            @{ File = '.github/skills/powershell-review/SKILL.md' }
            @{ File = '.claude/skills/powershell-review/SKILL.md' }
            @{ File = '.agents/skills/powershell-review/SKILL.md' }
            @{ File = 'powershell-standards/Examples/One/docs/One/Get-Thing.md' }
            @{ File = 'notes.txt' }
        ) {
            @(& $getFinding -Text "# The behaviour`n" -File $File).Count | Should-Be 0
        }

        It 'Does not read another checkout inside the repository' {
            $root = & $newRepository -File @{
                '.git/HEAD' = 'ref'
                'copy/.git' = 'gitdir: elsewhere'
                'copy/README.md' = "# The behaviour`n"
                'copy-of-mine/README.md' = "# The behaviour`n"
            }

            $findings = @(& $profileScript -RepositoryRoot $root -PassThru)

            $findings | Should-BeCollection -Count 1
            $findings[0].File | Should-Be 'copy-of-mine/README.md'
        }

        It 'Reads the changelog down to the first released version' {
            $text = "## [Unreleased]`n`n- The behaviour.`n`n## [1.0.0] - 2026-01-01`n`n- The behaviour.`n"

            $findings = @(& $getFinding -Text $text -File 'CHANGELOG.md')

            $findings | Should-BeCollection -Count 1
            $findings[0].Line | Should-Be 3
        }

        It 'Reads the text of the writing profile, but not its tables' {
            $file = 'Documentation/Writing/writing-profile.md'
            $text = [System.IO.File]::ReadAllText($realProfilePath) + "`nIt ensures this.`n`n| ensure |`n"

            $findings = @(& $getFinding -Text $text -File $file | Where-Object -Property Check -EQ 'RejectedWord')

            $findings | Should-BeCollection -Count 1
            $findings[0].Text | Should-Be 'ensures'
        }

        It 'Gives the same line numbers for CRLF line endings' {
            $findings = @(& $getFinding -Text "---`r`nname: ensure`r`n---`r`nThe behaviour.`r`n")

            $findings | Should-BeCollection -Count 1
            $findings[0].Line | Should-Be 4
        }

        It 'Fails when <Description>' -ForEach @(
            @{ Description = 'the writing profile is missing'; Text = $null; Message = '*does not exist*' }
            @{ Description = 'the glossary rejects no word'; Text = "# Empty`n"; Message = '*has no word*' }
        ) {
            $root = & $newRepository -File @{ 'README.md' = 'Text.' }
            $path = Join-Path -Path $root -ChildPath 'Documentation/Writing/writing-profile.md'
            if ($null -eq $Text) {
                Remove-Item -LiteralPath $path
            } else {
                Set-Content -LiteralPath $path -Value $Text -Encoding utf8
            }

            { & $profileScript -RepositoryRoot $root -PassThru } | Should-Throw -ExceptionMessage $Message
        }
    }

    Context 'The baseline' {
        BeforeAll {
            $newBaselineRepository = {
                param([string]$Text, [string]$Baseline)
                & $newRepository -File @{
                    'README.md' = $Text
                    'Tools/WritingProfileBaseline.psd1' = $Baseline
                }
            }
        }

        It 'Passes without output when each count is equal to the baseline' {
            $baseline = "@{ 'README.md' = @{ BritishSpelling = 2; Semicolon = 1 } }"
            $root = & $newBaselineRepository -Text 'Behaviour; behaviour.' -Baseline $baseline

            @(& $profileScript -RepositoryRoot $root).Count | Should-Be 0
        }

        It 'Fails for a higher count, names it, and returns the findings of that file and check' {
            $baseline = "@{ 'README.md' = @{ BritishSpelling = 1; Semicolon = 1 } }"
            $root = & $newBaselineRepository -Text "Behaviour; `nbehaviour." -Baseline $baseline
            $findings = [System.Collections.Generic.List[object]]::new()

            $message = '*more places*-PassThru*README.md, BritishSpelling: 2, and the baseline has 1, on line 1, 2'
            { & $profileScript -RepositoryRoot $root | ForEach-Object { $findings.Add($_) } } |
                Should-Throw -ExceptionMessage $message

            $findings | Should-BeCollection -Count 2
            $findings | Should-All { $_.Check -eq 'BritishSpelling' }
            $findings[1].Line | Should-Be 2
        }

        It 'Fails for a finding in a file that the baseline does not have' {
            $root = & $newBaselineRepository -Text 'Behaviour.' -Baseline '@{}'

            { & $profileScript -RepositoryRoot $root } |
                Should-Throw -ExceptionMessage '*README.md, BritishSpelling: 1, and the baseline has 0, on line 1'
        }

        It 'Fails for a lower count and names the script that lowers the baseline' {
            $baseline = "@{ 'README.md' = @{ BritishSpelling = 2 } }"
            $root = & $newBaselineRepository -Text 'Behaviour.' -Baseline $baseline

            { & $profileScript -RepositoryRoot $root } |
                Should-Throw -ExceptionMessage '*Update-WritingProfileBaseline.ps1*BritishSpelling: 1, *has 2'
        }

        It 'Fails for a file in the baseline that does not exist' {
            $root = & $newBaselineRepository -Text 'Text.' -Baseline "@{ 'gone.md' = @{ Semicolon = 1 } }"

            { & $profileScript -RepositoryRoot $root } |
                Should-Throw -ExceptionMessage '*gone.md, Semicolon: 0, and the baseline has 1'
        }

        It 'Fails when the baseline is missing' {
            $root = & $newRepository -File @{ 'README.md' = 'Text.' }

            { & $profileScript -RepositoryRoot $root } |
                Should-Throw -ExceptionMessage '*WritingProfileBaseline.psd1*'
        }
    }
}

Describe 'The text of this repository' -Tag 'Integration', 'Tools' {
    It 'Has the counts of the baseline' {
        # The exception names each file and check whose count differs, and the lines of a higher count.
        $findings = @(& $profileScript -RepositoryRoot $repositoryRoot)

        $findings.Count | Should-Be 0
    }
}
