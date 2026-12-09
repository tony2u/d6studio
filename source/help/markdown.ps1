<#
  Topics of D6 Studio's help (this folder, the markup of README.md) as one Markdown file, for a reader that shows
  Markdown: the AI Assistant's guide, which its package links and its /help command shows.

  Each topic becomes a section: its title (with @where in parentheses) a level-2 heading, its run-in headings level 3,
  its paragraphs, items, steps, notes, tables and code as Markdown has them. Links to topics become their text (a
  topic's title when they have none), links to web pages Markdown links; the headers that serve WinHelp alone
  (@keywords, @f1, @see, @link, @popup) are left out. The topic files are Windows-1252; the result is UTF-8.

  -Topics  the topics' ids, in the order the file gives them
  -Title   the file's level-1 heading
  -Out     the file written
#>
param(
  [Parameter(Mandatory = $true)][string[]]$Topics,
  [Parameter(Mandatory = $true)][string]$Title,
  [Parameter(Mandatory = $true)][string]$Out
)
$ErrorActionPreference = 'Stop'
# a relative name against the shell's folder, not the process's
$Out = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Out)
$ansi = [Text.Encoding]::GetEncoding(1252)

# every topic of the folder: its title and its lines, by id
$all = @{}
foreach ($file in Get-ChildItem -LiteralPath $PSScriptRoot -Filter *.txt) {
  $topic = $null
  foreach ($line in [IO.File]::ReadAllLines($file.FullName, $ansi)) {
    if ($line -match '^@topic\s+(\S+)') {
      $topic = [pscustomobject]@{ Id = $Matches[1]; Title = ''; Where = ''; Lines = New-Object Collections.ArrayList }
      $all[$topic.Id] = $topic
      continue
    }
    if ($null -eq $topic) { continue }
    if ($line -match '^@title\s+(.*)$') { $topic.Title = $Matches[1]; continue }
    if ($line -match '^@where\s+(.*)$') { $topic.Where = $Matches[1]; continue }
    if ($line -match '^@\w+') { continue }
    [void]$topic.Lines.Add($line)
  }
}

# a line's links as Markdown: a topic's as its text, a web page's as a link
function Convert-Links([string]$s) {
  $s = [regex]::Replace($s, '\[\[url:([^|\]]+)\|([^\]]+)\]\]', '[$2]($1)')
  $s = [regex]::Replace($s, '\[\[(?:popup:)?[^|\]]+\|([^\]]+)\]\]', '$1')
  [regex]::Replace($s, '\[\[([^|\]]+)\]\]', {
    param($m)
    $t = $all[$m.Groups[1].Value]
    if ($t) { $t.Title } else { $m.Groups[1].Value }
  })
}

$md = New-Object Text.StringBuilder
[void]$md.AppendLine("# $Title").AppendLine()
foreach ($id in $Topics) {
  $t = $all[$id]
  if (-not $t) { throw "No topic $id in $PSScriptRoot" }
  $head = $t.Title
  if ($t.Where) { $head += " ($($t.Where -replace '\\\|', '|'))" }
  [void]$md.AppendLine("## $head").AppendLine()
  $code = $false
  foreach ($line in $t.Lines) {
    if ($line -match '^```') { $code = -not $code; [void]$md.AppendLine($line); continue }
    if ($code) { [void]$md.AppendLine($line); continue }
    if ($line -match '^# (.*)$') { [void]$md.AppendLine("### $($Matches[1])"); continue }
    $l = Convert-Links $line
    if ($l -match '^\|') {
      # a table's row: its escaped bars stay escaped, as Markdown writes them
      [void]$md.AppendLine($l)
      continue
    }
    $l = $l -replace '\\\|', '|'
    $l = $l -replace '^(Note|Caution|Tip|Warning):', '**$1:**'
    [void]$md.AppendLine($l)
  }
  [void]$md.AppendLine()
}
$text = $md.ToString() -replace "(\r?\n){3,}", "`r`n`r`n"
[IO.File]::WriteAllText($Out, $text.TrimEnd() + "`r`n", (New-Object Text.UTF8Encoding($false)))
"wrote $Out ($($Topics.Count) topics)"
