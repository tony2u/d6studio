<#
  D6 Studio's WinHelp file: source\help (this folder) -> bin\Help\D6Studio.hlp, D6Studio.cnt, and
  source\ide\SdHelpMap.inc (the F1 keys of the IDE's dialogs, pages and views and their topics).

  The topics are written in the markup of source\help\README.md. This script turns them into the RTF
  of Microsoft Help Workshop, writes the project (.hpj) and the contents (.cnt), and compiles
  them with HCRTF.EXE of the installed Delphi 7 (Help\Tools), found by RootDir of its registry key.
  The look is Delphi 7's d7.hlp, measured from its |FONT and |SYSTEM: Arial, the title 12 pt bold in
  the non-scrolling region with a small subtitle and "See also" (an ALink) under it, the body 9 pt,
  run-in headings 9 pt bold, tables of options with a ruled header, square bullets, Note: paragraphs
  with a hanging indent, code in Courier New.

  D6Studio.cnt lists D6 Studio's topics alone (contents and index). The help is complete in itself:
  a link into Delphi 7's help ([[delphi:...]]) is an error.

  -Out       the output folder (default bin\Help)
  -NoCompile write the RTF, .hpj, .cnt and the map only
  -NoMap     do not write source\ide\SdHelpMap.inc
  -Check     check these topic files only (names in source\help), write nothing: links to topics of
             other files are reported as notes, the contents is not checked
#>
param(
  [string]$Out = '',
  [switch]$NoCompile,
  [switch]$NoMap,
  [string[]]$Check = @()
)
$ErrorActionPreference = 'Stop'
# this folder is source\help of D6 Studio's tree: the outputs lie in its bin\ and source\ide\
$src = $PSScriptRoot
$root = Split-Path (Split-Path $src)
if (-not $Out) { $Out = Join-Path $root 'bin\Help' }
$obj = Join-Path $root 'bin\help-obj'
$mapFile = Join-Path $root 'source\ide\SdHelpMap.inc'
$cp = [Text.Encoding]::GetEncoding(1252)

# ---------------------------------------------------------------------------------------------
# reading the topics

$topics = New-Object System.Collections.ArrayList
$byId = @{}
$errors = New-Object System.Collections.ArrayList

function Add-Error([string]$Where, [string]$Text) { [void]$errors.Add("${Where}: $Text") }

function New-Topic([string]$Id, [string]$File, [int]$Line) {
  [pscustomobject]@{ Id = $Id; File = $File; Line = $Line; Title = ''; Where = ''; Keywords = @(); See = @();
    Links = @(); F1 = @(); Body = (New-Object System.Collections.ArrayList); Window = ''; Popup = $false; Browse = '' }
}

$files = Get-ChildItem $src -Filter '*.txt' | Where-Object { $_.Name -ne 'contents.txt' -and $_.Name -ne 'ide-f1.txt' -and $_.Name -ne 'no-f1.txt' -and ($Check.Count -eq 0 -or $Check -contains $_.Name) } |
  Sort-Object Name
foreach ($f in $files) {
  $lines = [IO.File]::ReadAllLines($f.FullName, [Text.Encoding]::UTF8)
  $t = $null
  for ($i = 0; $i -lt $lines.Count; $i++) {
    $l = $lines[$i]
    $at = "$($f.Name):$($i + 1)"
    if ($l -match '^@topic\s+([A-Za-z][A-Za-z0-9_.]*)\s*$') {
      $t = New-Topic $Matches[1] $f.Name ($i + 1)
      if ($byId.ContainsKey($t.Id)) { Add-Error $at "topic $($t.Id) defined twice" }
      $byId[$t.Id] = $t; [void]$topics.Add($t)
      continue
    }
    if ($t -eq $null) {
      if ($l.Trim() -ne '' -and -not $l.StartsWith(';')) { Add-Error $at 'text before the first @topic' }
      continue
    }
    if ($t.Body.Count -eq 0 -and $l -match '^@(\w+)\s*(.*)$') {
      $v = $Matches[2].Trim()
      switch ($Matches[1]) {
        'title'    { $t.Title = $v }
        'where'    { $t.Where = $v }
        'keywords' { $t.Keywords += ($v -split ';' | ForEach-Object { $_.Trim() } | Where-Object { $_ }) }
        'see'      { $t.See += ($v -split ';' | ForEach-Object { $_.Trim() } | Where-Object { $_ }) }
        'link'     { $t.Links += $v }
        'f1'       { $t.F1 += ($v -split ';' | ForEach-Object { $_.Trim() } | Where-Object { $_ }) }
        'popup'    { $t.Popup = $true }
        default    { Add-Error $at "unknown header @$($Matches[1])" }
      }
      continue
    }
    if ($t.Body.Count -eq 0 -and $l.Trim() -eq '') { continue }
    [void]$t.Body.Add([pscustomobject]@{ Text = $l; At = $at })
  }
}
foreach ($t in $topics) {
  if (-not $t.Title -and -not $t.Popup) { Add-Error "$($t.File):$($t.Line)" "topic $($t.Id) has no @title" }
  while ($t.Body.Count -gt 0 -and $t.Body[$t.Body.Count - 1].Text.Trim() -eq '') { $t.Body.RemoveAt($t.Body.Count - 1) }
}
if ($Check.Count -eq 0 -and -not $byId.ContainsKey('main')) { Add-Error 'source\help' 'no topic main (the contents topic)' }

# ---------------------------------------------------------------------------------------------
# the contents: contents.txt, in the syntax of a .cnt - "1 Book", "2 Title=topic" - with D6 Studio's
# topic ids; the order of its entries is the browse sequence

$contents = [IO.File]::ReadAllLines((Join-Path $src 'contents.txt'), [Text.Encoding]::UTF8)
$browse = 0
$inContents = @{}
for ($i = 0; $i -lt $contents.Count; $i++) {
  $l = $contents[$i]
  if ($l -match '^\d+\s+[^=]+=\s*([A-Za-z][A-Za-z0-9_.]*)\s*$') {
    $id = $Matches[1]
    if (-not $byId.ContainsKey($id)) { if ($Check.Count -eq 0) { Add-Error "contents.txt:$($i + 1)" "no topic $id" }; continue }
    if (-not $inContents.ContainsKey($id)) {
      $browse += 10; $byId[$id].Browse = 'd7s:{0:D4}' -f $browse; $inContents[$id] = $true
    }
  }
}
foreach ($t in $topics) {
  if ($Check.Count -gt 0) { break }
  if (-not $t.Popup -and -not $inContents.ContainsKey($t.Id)) { Add-Error "$($t.File):$($t.Line)" "topic $($t.Id) is not in contents.txt" }
}

# ---------------------------------------------------------------------------------------------
# RTF

# The text into RTF: a C# helper, as a PowerShell function per character took most of the build's time.
# Text: the characters escaped ({ } \), those beyond ASCII as \'xx of code page 1252 (others are an error).
# Inline: **bold**, *italic*, `code`, \| (a bar) and the links [[id]], [[id|text]], [[popup:id|text]],
# [[url:address|text]] - a link's target is a topic of Titles (else an error, a note in -Check), and no
# link may lead into Delphi 7's help (delphi:): D6 Studio's help is complete in itself.
if (-not ('HelpRtf' -as [type])) {
  Add-Type -TypeDefinition @'
using System; using System.Collections; using System.Collections.Generic; using System.Text;
using System.Text.RegularExpressions;
public static class HelpRtf {
  public static IDictionary<string, string> Titles;
  public static IList Errors;
  public static List<string> Notes = new List<string>();
  public static bool CheckMode;
  // strict: .NET's default would put a look-alike in place of a character code page 1252 lacks (alpha: a)
  static readonly Encoding Cp = Encoding.GetEncoding(1252, EncoderFallback.ExceptionFallback, DecoderFallback.ExceptionFallback);
  static void Error(string at, string text) { Errors.Add(at + ": " + text); }
  public static string Text(string s) {
    var sb = new StringBuilder(s.Length + 16);
    foreach (char ch in s) {
      if (ch == '\\' || ch == '{' || ch == '}') sb.Append('\\').Append(ch);
      else if (ch < 128) sb.Append(ch);
      else {
        byte[] b;
        try { b = Cp.GetBytes(ch.ToString()); } catch (EncoderFallbackException) { b = new byte[0]; }
        if (b.Length != 1)
          throw new Exception("character U+" + ((int)ch).ToString("X4") + " is not in code page 1252");
        sb.Append("\\'").Append(b[0].ToString("x2"));
      }
    }
    return sb.ToString();
  }
  public static string MacroArg(string s) { return "`" + s.Replace("'", "\\'") + "'"; }
  public static string Link(string target, string text, string at) {
    Match m = Regex.Match(target, "^delphi:(.+)$", RegexOptions.IgnoreCase);
    if (m.Success) {
      Error(at, "a link into Delphi 7's help (" + target + "): describe it in D6 Studio's own words instead");
      return Text(text ?? "");
    }
    m = Regex.Match(target, "^url:(.+)$", RegexOptions.IgnoreCase);
    if (m.Success) {
      string url = m.Groups[1].Value.Trim();
      if (String.IsNullOrEmpty(text)) text = url;
      return "{\\uldb " + Text(text) + "}{\\v !EF(" + Text(MacroArg(url)) + ",`',1)}";
    }
    bool popup = false;
    m = Regex.Match(target, "^popup:(.+)$", RegexOptions.IgnoreCase);
    if (m.Success) { popup = true; target = m.Groups[1].Value.Trim(); }
    if (!Titles.ContainsKey(target)) {
      if (CheckMode) Notes.Add(at + ": note: link to " + target + ", not in these files");
      else Error(at, "link to a missing topic " + target);
      if (String.IsNullOrEmpty(text)) text = target;
      return Text(text);
    }
    if (String.IsNullOrEmpty(text)) text = Titles[target];
    return (popup ? "{\\ul " : "{\\uldb ") + Text(text) + "}{\\v " + target + "}";
  }
  public static string Inline(string s, string at) {
    var o = new StringBuilder(s.Length + 32);
    int i = 0;
    while (i < s.Length) {
      if (String.CompareOrdinal(s, i, "[[", 0, 2) == 0) {
        int e = s.IndexOf("]]", i, StringComparison.Ordinal);
        if (e < 0) { Error(at, "unclosed [["); o.Append(Text(s.Substring(i))); break; }
        string inner = s.Substring(i + 2, e - i - 2);
        int bar = inner.IndexOf('|');
        string tgt, txt;
        if (bar >= 0) { tgt = inner.Substring(0, bar).Trim(); txt = inner.Substring(bar + 1); } else { tgt = inner.Trim(); txt = ""; }
        o.Append(Link(tgt, txt, at));
        i = e + 2; continue;
      }
      if (s[i] == '\\' && i + 1 < s.Length && s[i + 1] == '|') { o.Append('|'); i += 2; continue; }
      if (String.CompareOrdinal(s, i, "**", 0, 2) == 0) {
        int e = s.IndexOf("**", i + 2, StringComparison.Ordinal);
        if (e > i) { o.Append("{\\b ").Append(Inline(s.Substring(i + 2, e - i - 2), at)).Append('}'); i = e + 2; continue; }
      }
      if (s[i] == '`') {
        int e = s.IndexOf('`', i + 1);
        if (e > i) { o.Append("{\\f1 ").Append(Text(s.Substring(i + 1, e - i - 1))).Append('}'); i = e + 1; continue; }
      }
      if (s[i] == '*' && i + 1 < s.Length && s[i + 1] != ' ') {
        int e = s.IndexOf('*', i + 1);
        if (e > i + 1) { o.Append("{\\i ").Append(Inline(s.Substring(i + 1, e - i - 1), at)).Append('}'); i = e + 1; continue; }
      }
      o.Append(Text(s[i].ToString()));
      i++;
    }
    return o.ToString();
  }
}
'@
}
$titles = New-Object 'System.Collections.Generic.Dictionary[string,string]' ([StringComparer]::OrdinalIgnoreCase)
foreach ($t in $topics) { $titles[$t.Id] = $t.Title }
[HelpRtf]::Titles = $titles
[HelpRtf]::Errors = $errors
[HelpRtf]::CheckMode = $Check.Count -gt 0
[HelpRtf]::Notes.Clear()

function ConvertTo-RtfText([string]$S) { [HelpRtf]::Text($S) }
function ConvertTo-MacroArg([string]$S) { [HelpRtf]::MacroArg($S) }
function ConvertTo-Link([string]$Target, [string]$Text, [string]$At) { [HelpRtf]::Link($Target, $Text, $At) }
function ConvertTo-RtfInline([string]$S, [string]$At) { [HelpRtf]::Inline($S, $At) }
# paragraph formats: twips; the body 9 pt (fs18), headings 9 pt bold, the title 12 pt bold
$P = '\pard\plain\f0\fs18\sb90\sa0 '
$PHead = '\pard\plain\f0\fs18\b\sb180\sa0\keep '
$PBullet = '\pard\plain\f0\fs18\sb90\sa0\fi-150\li300\tx300 '
$PNumber = '\pard\plain\f0\fs18\sb90\sa0\fi-210\li210\tx210 '
$PNote = '\pard\plain\f0\fs18\sb90\sa0\fi-{0}\li{0}\tx{0} '
$PCode = '\pard\plain\f1\fs18\sb0\sa0\keep\li220 '
$Bullet = '{\f2\fs16 \''a7}\tab '

# a table row's cells: split at a | outside [[...]] that is not written \|
function Split-TableRow([string]$Line) {
  $s = $Line.Trim()
  if ($s.StartsWith('|')) { $s = $s.Substring(1) }
  if ($s.EndsWith('|') -and -not $s.EndsWith('\|')) { $s = $s.Substring(0, $s.Length - 1) }
  $cells = New-Object System.Collections.ArrayList
  $cur = New-Object Text.StringBuilder
  $depth = 0
  for ($i = 0; $i -lt $s.Length; $i++) {
    $c = $s[$i]
    if ($c -eq '\' -and $i + 1 -lt $s.Length -and $s[$i + 1] -eq '|') { [void]$cur.Append('\|'); $i++; continue }
    if ($c -eq '[' -and $i + 1 -lt $s.Length -and $s[$i + 1] -eq '[') { $depth++; [void]$cur.Append('[['); $i++; continue }
    if ($c -eq ']' -and $i + 1 -lt $s.Length -and $s[$i + 1] -eq ']' -and $depth -gt 0) { $depth--; [void]$cur.Append(']]'); $i++; continue }
    if ($c -eq '|' -and $depth -eq 0) { [void]$cells.Add($cur.ToString().Trim()); [void]$cur.Clear(); continue }
    [void]$cur.Append($c)
  }
  [void]$cells.Add($cur.ToString().Trim())
  , $cells.ToArray()
}

function Write-Table($Rows, [bool]$Header, [string]$At) {
  $sb = New-Object Text.StringBuilder
  $cols = ($Rows | ForEach-Object { $_.Count } | Measure-Object -Maximum).Maximum
  # the first column as wide as Delphi 7's tables of options: 2,600 twips, the rest shares 6,400
  $widths = @(2600)
  for ($c = 1; $c -lt $cols; $c++) { $widths += [int](6400 / ($cols - 1)) }
  for ($r = 0; $r -lt $Rows.Count; $r++) {
    $row = $Rows[$r]
    $isHead = $Header -and $r -eq 0
    [void]$sb.Append('\trowd\trgaph108\trleft0')
    $x = 0
    for ($c = 0; $c -lt $cols; $c++) {
      $x += $widths[$c]
      [void]$sb.Append("\cellx$x")
    }
    [void]$sb.Append("`r`n")
    for ($c = 0; $c -lt $cols; $c++) {
      $cell = if ($c -lt $row.Count) { $row[$c] } else { '' }
      $txt = ConvertTo-RtfInline $cell $At
      $bold = $isHead -or $c -eq 0
      [void]$sb.Append('\pard\plain\intbl\f0\fs18\sb60\sa20 '); if ($isHead) { [void]$sb.Append('\brdrb\brdrs\brdrw15 ') }
      if ($bold) { [void]$sb.Append('{\b ').Append($txt).Append('}') } else { [void]$sb.Append($txt) }
      [void]$sb.Append('\cell ')
    }
    [void]$sb.Append("\row`r`n")
  }
  [void]$sb.Append("\pard`r`n")
  $sb.ToString()
}

function Write-Body($T) {
  $sb = New-Object Text.StringBuilder
  $para = New-Object System.Collections.ArrayList
  $paraKind = ''
  $paraLabel = ''
  $table = New-Object System.Collections.ArrayList
  $tableHeader = $false
  $tableAt = ''
  $inCode = $false

  $flush = {
    if ($para.Count -gt 0) {
      $text = ConvertTo-RtfInline (($para | ForEach-Object { $_.Trim() }) -join ' ') $paraAt
      switch ($paraKind) {
        'p'      { [void]$sb.Append($P).Append($text).Append("\par`r`n") }
        'head'   { [void]$sb.Append($PHead).Append($text).Append("\par`r`n") }
        'bullet' { [void]$sb.Append($PBullet).Append($Bullet).Append($text).Append("\par`r`n") }
        'number' { [void]$sb.Append($PNumber).Append((ConvertTo-RtfText $paraLabel)).Append('\tab ').Append($text).Append("\par`r`n") }
        'note'   { $w = if ($paraLabel -eq 'Note:' -or $paraLabel -eq 'Tip:') { 570 } else { 1000 }; [void]$sb.Append(($PNote -f $w)).Append('{\b ').Append((ConvertTo-RtfText $paraLabel)).Append('}\tab ').Append($text).Append("\par`r`n") }
      }
      $para.Clear()
    }
    if ($table.Count -gt 0) { [void]$sb.Append((Write-Table $table $tableHeader $tableAt)); $table.Clear() }
  }

  foreach ($b in $T.Body) {
    $l = $b.Text
    $paraAt = $b.At
    if ($l.Trim() -eq '```') {
      if ($inCode) { $inCode = $false; [void]$sb.Append("\pard`r`n") } else { & $flush; $inCode = $true }
      continue
    }
    if ($inCode) {
      [void]$sb.Append($PCode).Append((ConvertTo-RtfText $l)).Append("\par`r`n"); continue
    }
    if ($l.Trim() -eq '') { & $flush; $paraKind = ''; continue }
    if ($l -match '^\s*\|') {
      if ($para.Count -gt 0) { & $flush }
      if ($l -match '^\s*\|[\s\-|:]+\|?\s*$') { $tableHeader = $true; continue }
      if ($table.Count -eq 0) { $tableHeader = $false; $tableAt = $b.At }
      $cells = Split-TableRow $l
      [void]$table.Add(@($cells)); continue
    }
    if ($table.Count -gt 0) { & $flush }
    if ($l -match '^#\s+(.*)$') { & $flush; $paraKind = 'head'; [void]$para.Add($Matches[1]); & $flush; continue }
    if ($l -match '^-\s+(.*)$') { & $flush; $paraKind = 'bullet'; [void]$para.Add($Matches[1]); continue }
    if ($l -match '^(\d+\.)\s+(.*)$') { & $flush; $paraKind = 'number'; $paraLabel = $Matches[1]; [void]$para.Add($Matches[2]); continue }
    if ($l -match '^(Note|Caution|Tip|Warning):\s+(.*)$') { & $flush; $paraKind = 'note'; $paraLabel = $Matches[1] + ':'; [void]$para.Add($Matches[2]); continue }
    if ($para.Count -eq 0) { $paraKind = 'p' }
    [void]$para.Add($l)
  }
  if ($inCode) { Add-Error "$($T.File)" "topic $($T.Id): unclosed code block" }
  & $flush
  $sb.ToString()
}

# A-keywords of "See also": a topic whose @see lists others gives each of them the A-keyword
# sa_<its id>, and its See also runs ALink on it - WinHelp's Topics Found, as Delphi 7's
$aKeys = @{}
foreach ($t in $topics) {
  foreach ($s in $t.See) {
    if (-not $byId.ContainsKey($s)) {
      if ($Check.Count -gt 0) { Write-Host "$($t.File):$($t.Line): note: @see $s, not in these files" } else { Add-Error "$($t.File):$($t.Line)" "@see names a missing topic $s" }
      continue
    }
    if (-not $aKeys.ContainsKey($s)) { $aKeys[$s] = New-Object System.Collections.ArrayList }
    [void]$aKeys[$s].Add("sa_$($t.Id)")
  }
}

$rtf = New-Object Text.StringBuilder
[void]$rtf.Append("{\rtf1\ansi\ansicpg1252\deff0`r`n")
[void]$rtf.Append("{\fonttbl{\f0\fswiss Arial;}{\f1\fmodern Courier New;}{\f2\fnil\fcharset2 Wingdings;}}`r`n")
[void]$rtf.Append("{\colortbl;\red0\green0\blue0;}`r`n")
$first = $true
foreach ($t in $topics) {
  try {
    if (-not $first) { [void]$rtf.Append("\page`r`n") }
    $first = $false
    [void]$rtf.Append('\pard\plain\f0\fs18 ')
    [void]$rtf.Append('#{\footnote ' + $t.Id + '}')
    if (-not $t.Popup) {
      [void]$rtf.Append('${\footnote ' + (ConvertTo-RtfText $t.Title) + '}')
      if ($t.Keywords.Count -gt 0) { [void]$rtf.Append('K{\footnote ' + (ConvertTo-RtfText ($t.Keywords -join ';')) + '}') }
      if ($aKeys.ContainsKey($t.Id)) { [void]$rtf.Append('A{\footnote ' + ($aKeys[$t.Id] -join ';') + '}') }
      if ($t.Browse) { [void]$rtf.Append('+{\footnote ' + $t.Browse + '}') }
      [void]$rtf.Append("`r`n")
      # the non-scrolling region: the title, the subtitle in parentheses, then the links
      [void]$rtf.Append('\pard\plain\keepn\f0\fs24\b\sb60\sa40 ' + (ConvertTo-RtfText $t.Title))
      if ($t.Where) { [void]$rtf.Append(' {\fs16 (' + (ConvertTo-RtfText $t.Where) + ')}') }
      [void]$rtf.Append("\par`r`n")
      $links = @()
      if ($t.See.Count -gt 0) { $links += '{\uldb See also}{\v !AL(`sa_' + $t.Id + ''',1)}' }
      foreach ($k in $t.Links) {
        if ($k -match '^(url:[^|]+)\|(.+)$') { $links += (ConvertTo-Link $Matches[1].Trim() $Matches[2].Trim() "$($t.File):$($t.Line)") }
        elseif ($k -match '^(\S+)\s+(.+)$') { $links += (ConvertTo-Link $Matches[1] $Matches[2] "$($t.File):$($t.Line)") }
        else { $links += (ConvertTo-Link $k '' "$($t.File):$($t.Line)") }
      }
      if ($links.Count -gt 0) {
        [void]$rtf.Append('\pard\plain\keepn\f0\fs16\sb0\sa60\tx1800\tx3600\tx5400 ' + ($links -join '\tab ') + "\par`r`n")
      }
    }
    else { [void]$rtf.Append("`r`n") }
    [void]$rtf.Append((Write-Body $t))
  }
  catch { Add-Error "$($t.File):$($t.Line)" "topic $($t.Id): $_" }
}
[void]$rtf.Append("}`r`n")
foreach ($n in [HelpRtf]::Notes) { Write-Host $n }

# ---------------------------------------------------------------------------------------------
# the F1 map: the @f1 keys of the topics, and source\help\ide-f1.txt (keys where F1 is the IDE's own
# command - the code editor's Topic Search: SdHelp's '-'). A topic's context number is a hash of its id, so it stays as topics come
# and go

function Get-ContextNumber([string]$Id) {
  [uint32]$h = 2166136261
  foreach ($c in $Id.ToLowerInvariant().ToCharArray()) { $h = [uint32](($h -bxor [uint32][int]$c) * [uint64]16777619 % 4294967296) }
  [int](0x100000 + ($h % 0xEFFFFF))
}
$ctx = @{}
$ctxUsed = @{}
foreach ($t in $topics) {
  if ($t.F1.Count -eq 0) { continue }
  $n = Get-ContextNumber $t.Id
  if ($ctxUsed.ContainsKey($n)) { Add-Error $t.File "context number of $($t.Id) collides with $($ctxUsed[$n])" }
  $ctx[$t.Id] = $n; $ctxUsed[$n] = $t.Id
}
$f1 = New-Object System.Collections.ArrayList
$f1Keys = @{}
foreach ($t in $topics) {
  foreach ($k in $t.F1) {
    if ($f1Keys.ContainsKey($k)) { Add-Error "$($t.File):$($t.Line)" "F1 key $k also in $($f1Keys[$k])" }
    $f1Keys[$k] = $t.Id
    [void]$f1.Add([pscustomobject]@{ Key = $k; Context = $ctx[$t.Id]; Keyword = '' })
  }
}
$df = Join-Path $src 'ide-f1.txt'
if (Test-Path $df) {
  $dl = [IO.File]::ReadAllLines($df, [Text.Encoding]::UTF8)
  for ($i = 0; $i -lt $dl.Count; $i++) {
    $l = $dl[$i].Trim()
    if (-not $l -or $l.StartsWith(';')) { continue }
    if ($l -notmatch '^(T\w+(?:\.\w+)?)\s*(?:=.*)?$') { Add-Error "ide-f1.txt:$($i + 1)" 'expected a key: a class, or a class and a name'; continue }
    $k = $Matches[1]
    if ($f1Keys.ContainsKey($k)) { Add-Error "ide-f1.txt:$($i + 1)" "F1 key $k also in $($f1Keys[$k])" }
    $f1Keys[$k] = 'ide-f1.txt'
    [void]$f1.Add([pscustomobject]@{ Key = $k; Context = 0; Keyword = '-' })
  }
}

# Every form of D6Studio.dpr - its class, the first line of its .dfm - and every page of the Options
# dialog has an F1 key, or stands in no-f1.txt with the reason it has no help: a new dialog, view or
# page does not go without its help
if ($Check.Count -eq 0) {
  $noHelp = @{}
  $nf = Join-Path $src 'no-f1.txt'
  if (Test-Path $nf) {
    foreach ($l in [IO.File]::ReadAllLines($nf, [Text.Encoding]::UTF8)) {
      if ($l -match '^\s*(T\w+)\s*=\s*\S') { $noHelp[$Matches[1]] = $true }
    }
  }
  $ide = Join-Path $root 'source'
  $dpr = [IO.File]::ReadAllText((Join-Path $ide 'D6Studio.dpr'))
  foreach ($m in [regex]::Matches($dpr, "in '([^']+)\.pas' \{\w+(?:: \w+)?\}")) {
    $dfm = Join-Path $ide ($m.Groups[1].Value + '.dfm')
    if (-not (Test-Path $dfm)) { continue }
    $first = [IO.File]::ReadAllLines($dfm) | Where-Object { $_.Trim() } | Select-Object -First 1
    if ($first -notmatch '^\s*(?:object|inherited|inline)\s+\w+\s*:\s*(T\w+)') { continue }
    $cls = $Matches[1]
    if (-not $f1Keys.ContainsKey($cls) -and -not $noHelp.ContainsKey($cls)) {
      Add-Error "source\$($m.Groups[1].Value).dfm" "$cls has no F1 key: give a topic @f1 $cls, or a reason in no-f1.txt"
    }
  }
  foreach ($frame in 'SdEnvOptionsFrame', 'SdEditorOptionsFrame', 'SdDebuggerOptionsFrame', 'SdProjOptionsFrame', 'SdFormatterFrame') {
    $dfm = Join-Path $ide "ide\$frame.dfm"
    $lines = [IO.File]::ReadAllLines($dfm)
    if (($lines | Where-Object { $_.Trim() } | Select-Object -First 1) -notmatch ':\s*(T\w+)') { continue }
    $cls = $Matches[1]
    foreach ($l in $lines) {
      if ($l -match '^\s*object\s+(\w+)\s*:\s*TTabSheet') {
        $k = "$cls.$($Matches[1])"
        if (-not $f1Keys.ContainsKey($k)) { Add-Error "source\ide\$frame.dfm" "the Options page $k has no F1 key: give its topic @f1 $k" }
      }
    }
  }
}
if ($errors.Count -gt 0) {
  $errors | ForEach-Object { Write-Host $_ -ForegroundColor Red }
  throw "$($errors.Count) error(s) in source\help"
}

if ($Check.Count -gt 0) { "$($topics.Count) topics checked, no errors"; return }

# ---------------------------------------------------------------------------------------------
# writing

New-Item -ItemType Directory -Force $obj, $Out | Out-Null
[IO.File]::WriteAllText((Join-Path $obj 'D6Studio.rtf'), $rtf.ToString(), $cp)

$hpj = @"
[OPTIONS]
HCW=0
COMPRESS=12 Hall Zeck
LCID=0x409 0x0 0x0
REPORT=Yes
CONTENTS=main
TITLE=D6 Studio Help
COPYRIGHT=Copyright (c) 2026 iznoguuud
CNT=D6Studio.cnt
HLP=D6Studio.hlp
ERRORLOG=D6Studio.err

[FILES]
D6Studio.rtf

[WINDOWS]
main="D6 Studio Help",,28676

[CONFIG]
BrowseButtons()

[MAP]
"@
foreach ($id in ($ctx.Keys | Sort-Object)) { $hpj += "`r`n$id`t$($ctx[$id])" }
[IO.File]::WriteAllText((Join-Path $obj 'D6Studio.hpj'), $hpj + "`r`n", $cp)

# D6Studio.cnt: D6 Studio's books in Help Topics, its index D6Studio.hlp's alone
$cnt = ":Base D6Studio.hlp>main`r`n:Title D6 Studio Help`r`n:Index D6 Studio Help=D6Studio.hlp`r`n:Link D6Studio.hlp`r`n"
foreach ($l in $contents) { if ($l.Trim() -and -not $l.StartsWith(';')) { $cnt += $l.TrimEnd() + "`r`n" } }
[IO.File]::WriteAllText((Join-Path $Out 'D6Studio.cnt'), $cnt, $cp)
Copy-Item (Join-Path $Out 'D6Studio.cnt') $obj -Force
Remove-Item (Join-Path $Out 'D6Studio.toc'), (Join-Path $obj 'D6Studio.toc') -ErrorAction SilentlyContinue

if (-not $NoMap) {
  $inc = New-Object Text.StringBuilder
  [void]$inc.Append("{ Generated by source\help\build.ps1 from the topics' @f1 keys and source\help\ide-f1.txt: do not`r`n")
  [void]$inc.Append("  edit. A key is a form's or a frame's class, or a class and a component's name; Context is`r`n")
  [void]$inc.Append("  D6Studio.hlp's context number, or 0 with Keyword '-': F1 there is the IDE's own command }`r`n`r`n")
  [void]$inc.Append("const`r`n  HelpMapCount = $($f1.Count);`r`n")
  if ($f1.Count -gt 0) {
    [void]$inc.Append("  HelpMap: array[0..HelpMapCount - 1] of THelpMapEntry = (`r`n")
    $sorted = @($f1 | Sort-Object Key)
    for ($i = 0; $i -lt $sorted.Count; $i++) {
      $e = $sorted[$i]
      $kw = $e.Keyword.Replace("'", "''")
      $sep = if ($i -lt $sorted.Count - 1) { ',' } else { '' }
      [void]$inc.Append("    (Key: '$($e.Key)'; Context: $([int]$e.Context); Keyword: '$kw')$sep`r`n")
    }
    [void]$inc.Append("  );`r`n")
  }
  $new = $inc.ToString()
  $old = if (Test-Path $mapFile) { [IO.File]::ReadAllText($mapFile, $cp) } else { '' }
  if ($new -ne $old) { [IO.File]::WriteAllText($mapFile, $new, $cp); "source\ide\SdHelpMap.inc written ($($f1.Count) keys)" }
}

"$($topics.Count) topics, $($ctx.Count) with F1 keys, $($f1.Count) F1 keys"
if ($NoCompile) { return }

# the compiler: Microsoft Help Workshop's HCRTF.EXE in the installed Delphi 7's Help\Tools
# the installed Delphi 7: RootDir of its registry key, the user's, else the machine's
$delphi = $null
foreach ($k in 'HKCU:\Software\Borland\Delphi\7.0', 'HKLM:\SOFTWARE\Borland\Delphi\7.0', 'HKLM:\SOFTWARE\WOW6432Node\Borland\Delphi\7.0') {
  if (-not $delphi -and (Test-Path $k)) { $delphi = (Get-ItemProperty $k -ErrorAction SilentlyContinue).RootDir }
}
if (-not $delphi) { throw 'no Delphi 7 installation: RootDir of Software\Borland\Delphi\7.0 is missing' }
$hcrtf = Join-Path $delphi 'Help\Tools\HCRTF.EXE'
if (-not (Test-Path $hcrtf)) { throw "$hcrtf not found (Microsoft Help Workshop, which Delphi 7 installs)" }
Remove-Item (Join-Path $obj 'D6Studio.hlp'), (Join-Path $obj 'D6Studio.err') -ErrorAction SilentlyContinue
$p = Start-Process -FilePath $hcrtf -ArgumentList '-xn', 'D6Studio.hpj' -WorkingDirectory $obj -Wait -PassThru -WindowStyle Hidden
$log = Join-Path $obj 'D6Studio.err'
$report = if (Test-Path $log) { Get-Content $log } else { @() }
$bad = @($report | Where-Object { $_ -match '^(HC\d{4}: Error|HC\d{4}: Warning|Error|Warning)' -or $_ -match '\b(HC[1-5]\d{3})\b' })
if (-not (Test-Path (Join-Path $obj 'D6Studio.hlp'))) {
  $report | ForEach-Object { Write-Host $_ }
  throw "HCRTF.EXE made no D6Studio.hlp (exit $($p.ExitCode))"
}
if ($bad.Count -gt 0) { $bad | ForEach-Object { Write-Host $_ -ForegroundColor Yellow } }
Copy-Item (Join-Path $obj 'D6Studio.hlp') $Out -Force
"bin\Help\D6Studio.hlp: $((Get-Item (Join-Path $Out 'D6Studio.hlp')).Length) bytes"
