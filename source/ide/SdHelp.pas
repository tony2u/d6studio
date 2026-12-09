{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdHelp;

{ D6 Studio's help: D6Studio.hlp, a WinHelp file in Delphi 6's Help folder - its Help Topics and
  index D6 Studio's topics alone, its contents file including Delphi 6's link lists so that links
  reach Delphi 6's topics -, and F1 in the IDE's dialogs, Options pages and views.

  F1 finds a key for the control that has the keyboard, walking up from it through its parents:
  - a form, frame or control that implements ISdHelpKey gives its own (the Options dialog: the
    page it shows);
  - a page control: its active sheet's key;
  - a named control: its owner's class and its name - an Options page, a tab sheet owned by its
    frame ("TEnvOptionsFrame.tsPreferences"), a view that is one control of the main form
    ("TAppBuilder.ErrorList");
  - any control: its class ("TFindInFilesDlg", "TProjectManagerView").
  The first key the help map knows decides (SdHelpMap.inc, generated with the help file from its
  topics): a topic of D6Studio.hlp (its context number), a keyword of Delphi 6's help (the dialogs
  that are Delphi 6's), or "the IDE's own F1" (the code editor's topic search), which ends the
  walk unanswered. }

interface

uses
  Windows, Classes, Controls, Forms;

type
  THelpMapEntry = record
    Key: string;
    Context: Integer;
    Keyword: string;
  end;

  { a form, frame or control whose help key depends on what it shows }
  ISdHelpKey = interface
    ['{6B0C2E51-3F3A-4C8E-9F43-0A7D2E5C1B19}']
    function HelpKey: string;
  end;

  THelpTarget = (htNone, htTopic, htDelphiKeyword, htIdeOwn);

{ D6Studio.hlp: in Delphi 6's Help folder (Setup installs it there), else in Help beside the EXE;
  '' when neither has it }
function HelpFileName(const DelphiRoot: string): string;

{ the help F1 gives for a control: a topic's context number, or a keyword of Delphi 6's help;
  htIdeOwn where F1 is the IDE's own command, htNone where the map knows no key of the walk }
function HelpTargetFor(Control: TControl; var Context: Integer; var Keyword: string): THelpTarget;

{ the entry of a key, False when the map has none }
function FindHelpEntry(const Key: string; var Entry: THelpMapEntry): Boolean;

var
  { what F1 does in a window of the IDE (the main form sets it): the help of the window's control }
  ContextHelpHandler: function(Wnd: HWND): Boolean of object;

{ a dialog's Help button: the help F1 gives in Control, or at the window Wnd (one the VCL does not know - a combo
  box's edit - counts as its parent) }
procedure ShowHelpFor(Control: TWinControl);
procedure ShowHelpAt(Wnd: HWND);

{ WinHelp's macro that shows the index entry Keyword of a file the contents file links (Delphi$16's help files): KLink, as the topics' links into Delphi 6's help }
function KeywordMacro(const Keyword: string): string;

const
  { Delphi 6's help files about its language and what relates to it - the language, the compiler's
    messages, options and directives, the RTL/VCL reference, the developer's guides -, in its Help
    folder: the Help menu opens each (an action's Tag is its index), Topic Search looks words up in
    them. D6 Studio opens the files of the installed Delphi 6 and copies nothing of them }
  LanguageHelpCount = 10;
  LanguageHelpFiles: array[1..LanguageHelpCount] of string = (
    'd7dlr.hlp', 'd7derrs.hlp', 'd7dopts.hlp', 'd7vcl.hlp', 'd7ref.hlp',
    'd7prog.hlp', 'd7dbd.hlp', 'd7dap.hlp', 'd7cw.hlp', 'd7com.hlp');

{ the language help file of HelpDir (Delphi 6's Help folder, with a trailing backslash) whose index
  has Word, in Topic Search's order - the language, the VCL and object references, the compiler's
  options and messages, the guides -; else the first whose index has an entry beginning with Word;
  '' when none has (the files' indexes are read once, when first needed) }
function LanguageHelpFor(const HelpDir, Word: string): string;

{ the index entries (K keywords) of a WinHelp file into List; False when it cannot be read }
function ReadHelpKeywords(const FileName: string; List: TStrings): Boolean;

implementation

uses
  SysUtils, ComCtrls;

{$I SdHelpMap.inc}

procedure ShowHelpFor(Control: TWinControl);
begin
  if Control.HandleAllocated then ShowHelpAt(Control.Handle);
end;

procedure ShowHelpAt(Wnd: HWND);
begin
  if Assigned(ContextHelpHandler) and (Wnd <> 0) then ContextHelpHandler(Wnd);
end;

const
  HelpFile = 'D6Studio.hlp';

function HelpFileName(const DelphiRoot: string): string;
begin
  Result := '';
  if (DelphiRoot <> '') and FileExists(IncludeTrailingPathDelimiter(DelphiRoot) + 'Help\' + HelpFile) then
    Result := IncludeTrailingPathDelimiter(DelphiRoot) + 'Help\' + HelpFile
  else if FileExists(ExtractFilePath(ParamStr(0)) + 'Help\' + HelpFile) then
    Result := ExtractFilePath(ParamStr(0)) + 'Help\' + HelpFile;
end;

function FindHelpEntry(const Key: string; var Entry: THelpMapEntry): Boolean;
var
  I: Integer;
begin
  Result := False;
  if Key = '' then Exit;
  for I := Low(HelpMap) to High(HelpMap) do
    if CompareText(HelpMap[I].Key, Key) = 0 then
    begin
      Entry := HelpMap[I];
      Result := True;
      Exit;
    end;
end;

{ the keys of one control, most particular first }
procedure ControlKeys(C: TControl; Keys: TStrings);
var
  K: ISdHelpKey;
  S: TTabSheet;
begin
  if Supports(C, ISdHelpKey, K) then Keys.Add(K.HelpKey);
  if C is TPageControl then
  begin
    S := TPageControl(C).ActivePage;
    if (S <> nil) and (S.Owner <> nil) then Keys.Add(S.Owner.ClassName + '.' + S.Name);
  end;
  if (C.Name <> '') and (C.Owner <> nil) then Keys.Add(C.Owner.ClassName + '.' + C.Name);
  Keys.Add(C.ClassName);
end;

function HelpTargetFor(Control: TControl; var Context: Integer; var Keyword: string): THelpTarget;
var
  Keys: TStringList;
  E: THelpMapEntry;
  I: Integer;
begin
  Result := htNone;
  Context := 0;
  Keyword := '';
  Keys := TStringList.Create;
  try
    while Control <> nil do
    begin
      Keys.Clear;
      ControlKeys(Control, Keys);
      for I := 0 to Keys.Count - 1 do
        if FindHelpEntry(Keys[I], E) then
        begin
          if E.Context > 0 then
          begin
            Context := E.Context;
            Result := htTopic;
          end
          else if E.Keyword = '-' then Result := htIdeOwn
          else
          begin
            Keyword := E.Keyword;
            Result := htDelphiKeyword;
          end;
          Exit;
        end;
      Control := Control.Parent;
    end;
  finally
    Keys.Free;
  end;
end;

function KeywordMacro(const Keyword: string): string;
begin
  Result := 'KL(`' + StringReplace(Keyword, '''', '\''', [rfReplaceAll]) + ''',1)';
end;

{ --- the index of a WinHelp file. A .hlp file holds its internal files in a B-tree (its
  directory); "|KWBTREE", the K keywords, is a B-tree too. Each has a header of 38 bytes - the page
  size at 4, the root page at 26, the number of levels at 32 - and its pages after it; an index
  page's first child is at 4, a leaf page has its entry count at 2, the next leaf at 6 (-1: none)
  and its entries from 8: a key ending with #0, then the entry's data (the directory: the file's
  offset, 4 bytes; the keywords: a count and an offset, 6 bytes). An internal file begins with a
  header of 9 bytes. --- }

const
  HlpMagic = $00035F3F;
  BTreeMagic = $293B;
  BTreeHeaderSize = 38;
  FileHeaderSize = 9;

type
  PSmall = ^SmallInt;

  TBTreeInfo = record
    PageSize: Integer;
    FirstLeaf: Integer;
    PagesAt: Integer;                    // the file position of page 0
  end;

function ReadBuf(S: TStream; Pos: Integer; var Buf; Count: Integer): Boolean;
begin
  Result := False;
  if (Pos < 0) or (Count <= 0) or (Pos + Count > S.Size) then Exit;
  S.Position := Pos;
  Result := S.Read(Buf, Count) = Count;
end;

{ the B-tree whose header is at Pos: its page size and its first leaf }
function OpenBTree(S: TStream; Pos: Integer; var Info: TBTreeInfo): Boolean;
var
  H: array[0..BTreeHeaderSize - 1] of Byte;
  P: array[0..5] of Byte;
  Page, Levels, L: Integer;
begin
  Result := False;
  if not ReadBuf(S, Pos, H, SizeOf(H)) or (PWord(@H[0])^ <> BTreeMagic) then Exit;
  Info.PageSize := PWord(@H[4])^;
  Info.PagesAt := Pos + BTreeHeaderSize;
  Page := PSmall(@H[26])^;
  Levels := PWord(@H[32])^;
  for L := 1 to Levels - 1 do
  begin
    if not ReadBuf(S, Info.PagesAt + Page * Info.PageSize, P, SizeOf(P)) then Exit;
    Page := PSmall(@P[4])^;
  end;
  Info.FirstLeaf := Page;
  Result := (Info.PageSize > 8) and (Page >= 0);
end;

{ the keys of every leaf entry into Keys; DataSize 4: the entry's data, a file offset, as its object }
function ReadLeaves(S: TStream; const Info: TBTreeInfo; DataSize: Integer; Keys: TStrings): Boolean;
var
  Buf: array of Byte;
  Page, Pages, N, I, P, Q: Integer;
  K: string;
begin
  Result := False;
  SetLength(Buf, Info.PageSize);
  Page := Info.FirstLeaf;
  Pages := 0;
  while Page <> -1 do
  begin
    Inc(Pages);
    if (Pages > 65536) or not ReadBuf(S, Info.PagesAt + Page * Info.PageSize, Buf[0], Info.PageSize) then Exit;
    N := PSmall(@Buf[2])^;
    P := 8;
    for I := 1 to N do
    begin
      Q := P;
      while (Q < Info.PageSize) and (Buf[Q] <> 0) do Inc(Q);
      if Q + 1 + DataSize > Info.PageSize then Exit;
      SetString(K, PChar(@Buf[P]), Q - P);
      if DataSize = 4 then Keys.AddObject(K, TObject(PInteger(@Buf[Q + 1])^)) else Keys.Add(K);
      P := Q + 1 + DataSize;
    end;
    Page := PSmall(@Buf[6])^;
  end;
  Result := True;
end;

function ReadHelpKeywords(const FileName: string; List: TStrings): Boolean;
var
  S: TFileStream;
  Hdr: array[0..3] of Integer;
  Info: TBTreeInfo;
  Dir: TStringList;
  I: Integer;
begin
  Result := False;
  if not FileExists(FileName) then Exit;
  try
    S := TFileStream.Create(FileName, fmOpenRead or fmShareDenyNone);
  except
    Exit;
  end;
  Dir := TStringList.Create;
  try
    if not ReadBuf(S, 0, Hdr, SizeOf(Hdr)) or (Hdr[0] <> HlpMagic) then Exit;
    if not OpenBTree(S, Hdr[1] + FileHeaderSize, Info) or not ReadLeaves(S, Info, 4, Dir) then Exit;
    I := Dir.IndexOf('|KWBTREE');
    if I < 0 then Exit;
    if not OpenBTree(S, Integer(Dir.Objects[I]) + FileHeaderSize, Info) then Exit;
    Result := ReadLeaves(S, Info, 6, List);
  finally
    Dir.Free;
    S.Free;
  end;
end;

const
  { Topic Search's order of LanguageHelpFiles: the language, the VCL and object references, the
    compiler's options and messages, the guides }
  TopicSearchOrder: array[1..LanguageHelpCount] of Integer = (1, 4, 5, 3, 2, 6, 7, 8, 9, 10);

var
  { a help file's name -> its index entries, sorted (TStringList); read when first needed }
  KeywordCache: TStringList = nil;

function KeywordsOf(const FileName: string): TStringList;
var
  I: Integer;
begin
  if KeywordCache = nil then
  begin
    KeywordCache := TStringList.Create;
    KeywordCache.Sorted := True;
  end;
  if KeywordCache.Find(FileName, I) then
  begin
    Result := TStringList(KeywordCache.Objects[I]);
    Exit;
  end;
  Result := TStringList.Create;
  ReadHelpKeywords(FileName, Result);    // a missing file: no entries
  Result.Duplicates := dupIgnore;
  Result.Sorted := True;
  KeywordCache.AddObject(FileName, Result);
end;

function LanguageHelpFor(const HelpDir, Word: string): string;
var
  I, K: Integer;
  L: TStringList;
begin
  Result := '';
  if Word = '' then Exit;
  { an entry with entries under it is stored with a comma after it ("TForm,", "TForm,Tile") }
  for I := 1 to LanguageHelpCount do
    if KeywordsOf(HelpDir + LanguageHelpFiles[TopicSearchOrder[I]]).Find(Word, K) or
      KeywordsOf(HelpDir + LanguageHelpFiles[TopicSearchOrder[I]]).Find(Word + ',', K) then
    begin
      Result := HelpDir + LanguageHelpFiles[TopicSearchOrder[I]];
      Exit;
    end;
  for I := 1 to LanguageHelpCount do
  begin
    L := KeywordsOf(HelpDir + LanguageHelpFiles[TopicSearchOrder[I]]);
    L.Find(Word, K);
    if (K < L.Count) and (AnsiCompareText(Copy(L[K], 1, Length(Word)), Word) = 0) then
    begin
      Result := HelpDir + LanguageHelpFiles[TopicSearchOrder[I]];
      Exit;
    end;
  end;
end;

procedure FreeKeywordCache;
var
  I: Integer;
begin
  if KeywordCache = nil then Exit;
  for I := 0 to KeywordCache.Count - 1 do KeywordCache.Objects[I].Free;
  FreeAndNil(KeywordCache);
end;

initialization

finalization
  FreeKeywordCache;

end.
