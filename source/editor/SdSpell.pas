{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdSpell;

{ D6 Studio - spelling: Windows' spell checker (ISpellChecker, Windows 8 and later) over the words of
  texts - comments, string literals, prose, captions.

  Windows splits a text into words and finds those its dictionary lacks and words written twice. What
  is no word of a language is left out here (SpellSkipWord): a name in CamelCase or capitals or with
  digits or underscores, a word of a path, address, e-mail address, member access, markup or format
  specifier, a name the code itself uses (Names), a word of the user's dictionary or ignored for the
  session. A text in an editor's encoding is checked in UTF-16, its findings given back as places of
  its bytes (SpellCheckText); a text of a window in UTF-16 (SpellCheckWide).

  Nothing here needs the IDE: the code editor, the Object Inspector and Check Spelling of a project
  share it. }

interface

uses
  Windows, SysUtils, Classes;

type
  { what a run of text is, which says how its words are read: a comment, a string literal (doubled
    quotes are one, an & before a letter marks a key), prose (Markdown, plain text), a caption (its &) }
  TSpellRunKind = (srComment, srString, srProse, srCaption);

  { a run of a text to check: its bytes (0-based) and kind }
  TSpellRun = record
    Start, Len: Integer;
    Kind: TSpellRunKind;
  end;
  TSpellRuns = array of TSpellRun;

  { a finding: its place (0-based; bytes of SpellCheckText's text, UTF-16 units of SpellCheckWide's),
    the word, and Repeated - the word written twice in a row, this place the second }
  TSpellIssue = record
    Start, Len: Integer;
    Word: WideString;
    Repeated: Boolean;
  end;
  TSpellIssues = array of TSpellIssue;

  { UTF-16 unit I of a decoded text -> its byte in the text (SpellDecode); one more for the end }
  TSpellMap = array of Integer;

const
  { the messages of the findings: the Error List's, the tips'; the word between the quotes }
  SpellUnknownText = 'Unknown word ''';
  SpellRepeatedText = 'Repeated word ''';

{ Windows has a spell checker for one of the languages (the first use makes them) }
function SpellAvailable: Boolean;
{ the languages Windows checks, as "tag=name" lines (en-US=English (United States)), sorted by name }
procedure SpellLanguages(List: TStrings);
{ the languages checked: their tags, ',' between them ('' when there is none) }
function SpellLanguagesInUse: string;
{ the languages a word is checked in - tags, ',' between them; '': Windows' own and English (United
  States) - and the user's dictionary (words separated by blanks); SpellGen changes when either does.
  A word is a misspelling only when it is one in every language: comments may mix two }
procedure SetSpellOptions(const Languages, Words: string);
{ a number that changes whenever what is a misspelling does: the language, the dictionary, a word
  ignored - a text checked before must be checked again }
function SpellGen: Integer;
{ Windows' suggestions for Word, at most Max, into List as IDE text; their number }
function SpellSuggestions(const Word: WideString; List: TStrings; Max: Integer): Integer;
{ Word is no misspelling until D6 Studio closes }
procedure SpellIgnore(const Word: WideString);
{ Words (the dictionary's text) with Word in it, sorted, each once }
function SpellWordsWith(const Words: string; const Word: WideString): string;
{ the dictionary's text as one word a line, and back }
function SpellWordsToLines(const Words: string): string;
function SpellLinesToWords(const Lines: string): string;

procedure AddSpellRun(var Runs: TSpellRuns; Start, Len: Integer; Kind: TSpellRunKind);

type
  { the check of a text's runs (bytes of a code page), made in steps that each take about Budget ms - a large text's
    first check (one call of Windows' checker per run, which runs in a process of its own) leaves the keyboard and
    the painting their turn. The runs' findings are remembered: a text checked again asks only for the runs that
    changed. Names: the names the text's code uses, lower case (sorted) }
  TSpellCheck = class
  private
    FText: string;
    FCodePage: Integer;
    FNext, FOffset: Integer;          // the run to check next, and how far into it
    FIssues: TSpellIssues;
    FViewCount: Integer;              // the runs InViewFirst put first
    FOrder: array of Integer;         // the issues' places as they were found (SortIssues)
    function NextPiece(out Start, Len: Integer): Boolean;
    function CompareIssues(I, J: Integer): Integer;
    procedure SwapIssues(I, J: Integer);
    procedure SortIssues;
  public
    Runs: TSpellRuns;
    Names: TStringList;
    constructor Create(const Text: string; CodePage: Integer);
    destructor Destroy; override;
    { the runs that reach into FromPos .. ToPos (the lines in view) checked first, the others after them }
    procedure InViewFirst(FromPos, ToPos: Integer);
    { another step; True when every run is checked (Issues then complete, in the text's order) }
    function Step(Budget: Cardinal): Boolean;
    { the runs InViewFirst put first are checked: Issues has their findings }
    function ViewDone: Boolean;
    property Issues: TSpellIssues read FIssues;
  end;

{ the misspellings of Runs of Text (bytes of code page CodePage), added to Issues in the order of the
  runs. Names: the names the text's code uses, lower case, sorted (nil: none) }
procedure SpellCheckText(const Text: string; CodePage: Integer; const Runs: TSpellRuns; Names: TStrings;
  var Issues: TSpellIssues);
{ the misspellings of W, read as Kind, into Issues (cleared first) }
procedure SpellCheckWide(const W: WideString; Kind: TSpellRunKind; var Issues: TSpellIssues);
{ a finding's message ('Unknown word ''teh''') }
function SpellIssueMsg(const Issue: TSpellIssue): WideString;
{ a message is a finding's; Repeated: of a word written twice }
function IsSpellMsg(const Msg: string): Boolean;
function IsRepeatedMsg(const Msg: string): Boolean;

{ the parts below need no spell checker (the tests use them) }

{ S of code page CodePage in UTF-16 (W) and where each unit's bytes start (Map: Length(W) + 1 entries,
  the last Length(S)); False when the bytes are not all characters of the code page }
function SpellDecode(const S: string; CodePage: Integer; out W: WideString; out Map: TSpellMap): Boolean;
{ W's characters of a run read as Kind taken out where they are no part of its words: a doubled quote
  of a string literal, the & of a key in a string or caption (Map follows) }
procedure SpellPrepare(var W: WideString; var Map: TSpellMap; Kind: TSpellRunKind);
{ the word of W at S (0-based), L long, is no misspelling whatever a dictionary says: its letters, the
  text around it (the run of characters it is in, up to a blank, a bracket, a quote or a comma) }
function SpellSkipWord(const W: WideString; S, L: Integer): Boolean;

implementation

uses
  ActiveX, WindowsEx, SdEncoding, SdHash;

{ --- Windows' spell checker (spellcheck.h) --- }

type
  ISpellingError = interface(IUnknown)
    ['{B7C82D61-FBE8-4B47-9B27-6C0D2E0DE0A3}']
    function get_StartIndex(out Value: ULONG): HResult; stdcall;
    function get_Length(out Value: ULONG): HResult; stdcall;
    function get_CorrectiveAction(out Value: Integer): HResult; stdcall;
    function get_Replacement(out Value: PWideChar): HResult; stdcall;
  end;

  IEnumSpellingError = interface(IUnknown)
    ['{803E3BD4-2828-4410-8290-418D1D73C762}']
    function Next(out Value: ISpellingError): HResult; stdcall;
  end;

  ISpellChecker = interface(IUnknown)
    ['{B6FD0B71-E2BC-4653-8D05-F197E412770B}']
    function get_LanguageTag(out Value: PWideChar): HResult; stdcall;
    function Check(Text: PWideChar; out Value: IEnumSpellingError): HResult; stdcall;
    function Suggest(Word: PWideChar; out Value: IEnumString): HResult; stdcall;
    function Add(Word: PWideChar): HResult; stdcall;
    function Ignore(Word: PWideChar): HResult; stdcall;
    function AutoCorrect(FromWord, ToWord: PWideChar): HResult; stdcall;
    function GetOptionValue(OptionId: PWideChar; out Value: Byte): HResult; stdcall;
    function get_OptionIds(out Value: IEnumString): HResult; stdcall;
    function get_Id(out Value: PWideChar): HResult; stdcall;
    function get_LocalizedName(out Value: PWideChar): HResult; stdcall;
    function add_SpellCheckerChanged(Handler: IUnknown; out Cookie: DWORD): HResult; stdcall;
    function remove_SpellCheckerChanged(Cookie: DWORD): HResult; stdcall;
    function GetOptionDescription(OptionId: PWideChar; out Value: IUnknown): HResult; stdcall;
    function ComprehensiveCheck(Text: PWideChar; out Value: IEnumSpellingError): HResult; stdcall;
  end;

  ISpellCheckerFactory = interface(IUnknown)
    ['{8E018A9D-2415-4677-BF08-794EA61F94BB}']
    function get_SupportedLanguages(out Value: IEnumString): HResult; stdcall;
    function IsSupported(LanguageTag: PWideChar; out Value: BOOL): HResult; stdcall;
    function CreateSpellChecker(LanguageTag: PWideChar; out Value: ISpellChecker): HResult; stdcall;
  end;

const
  CLSID_SpellCheckerFactory: TGUID = '{7AB36653-1796-484B-BDFA-E74F1DB7C1DC}';
  { CORRECTIVE_ACTION: what to do about a finding }
  CORRECTIVE_ACTION_DELETE = 3;      // a word written twice: the second goes
  LOCALE_SLOCALIZEDDISPLAYNAME = $00000002;

var
  Factory: ISpellCheckerFactory = nil;
  Checkers: array of ISpellChecker;  // the languages', the first's findings checked in the others
  FactoryTried: Boolean = False;
  CheckersTried: Boolean = False;
  Languages: string = '';            // the languages asked for ('': Windows' own and English)
  InUse: string = '';                // ... and those checked
  UserWords: TStringList = nil;      // the user's dictionary, by SpellKey
  Ignored: TStringList = nil;        // the words ignored for the session, by SpellKey
  WordsText: string = '';            // the dictionary's text they were made from
  Gen: Integer = 1;

procedure ClearRunCache; forward;

{ a word as the lists keep it: lower case, IDE text }
function SpellKey(const W: WideString): string;
begin
  Result := WideToIde(WideLowerCase(W));
end;

function NewKeyList: TStringList;
begin
  Result := TStringList.Create;
  Result.Sorted := True;
  Result.CaseSensitive := True;
  Result.Duplicates := dupIgnore;
end;

function GetFactory: ISpellCheckerFactory;
var
  HR: HResult;
begin
  if not FactoryTried and not InSendMessage then
  begin
    FactoryTried := True;
    HR := CoCreateInstance(CLSID_SpellCheckerFactory, nil, CLSCTX_INPROC_SERVER, ISpellCheckerFactory, Factory);
    if HR = CO_E_NOTINITIALIZED then
    begin
      CoInitialize(nil);
      HR := CoCreateInstance(CLSID_SpellCheckerFactory, nil, CLSCTX_INPROC_SERVER, ISpellCheckerFactory, Factory);
    end;
    if Failed(HR) then Factory := nil;
  end;
  Result := Factory;
end;

{ the strings of an enumeration (CoTaskMemAlloc'd by it) as IDE text, while List has fewer than Max }
procedure ReadEnumStrings(E: IEnumString; List: TStrings; Max: Integer);
var
  P: PWideChar;
  Fetched: Longint;
begin
  if E = nil then Exit;
  while (List.Count < Max) and (E.Next(1, P, @Fetched) = S_OK) and (Fetched = 1) do
  begin
    List.Add(WideToIde(P));
    CoTaskMemFree(P);
  end;
end;

{ the tags of the languages Windows checks }
procedure SupportedTags(F: ISpellCheckerFactory; Tags: TStrings);
var
  E: IEnumString;
begin
  if Succeeded(F.get_SupportedLanguages(E)) then ReadEnumStrings(E, Tags, MaxInt);
end;

{ the tag of Tags that is Tag (any case), else one of the same language (en-GB for en-AU); '' none }
function MatchTag(Tags: TStrings; const Tag: string): string;
var
  Lang: string;
  I: Integer;
begin
  Result := '';
  if Tag = '' then Exit;
  for I := 0 to Tags.Count - 1 do
    if SameText(Tags[I], Tag) then
    begin
      Result := Tags[I];
      Exit;
    end;
  Lang := Copy(Tag, 1, Pos('-', Tag + '-'));          // 'en-'
  for I := 0 to Tags.Count - 1 do
    if SameText(Copy(Tags[I] + '-', 1, Length(Lang)), Lang) then
    begin
      Result := Tags[I];
      Exit;
    end;
end;

{ the languages to check: those asked for, else Windows' own and English (United States) - each as
  Windows has it (MatchTag), each once; none of them: the first Windows has }
procedure ChooseLanguages(F: ISpellCheckerFactory; Chosen: TStrings);
var
  Buf: array[0..LOCALE_NAME_MAX_LENGTH] of WideChar;
  Tags, Asked: TStringList;
  I: Integer;
  T: string;
begin
  Tags := TStringList.Create;
  Asked := TStringList.Create;
  try
    SupportedTags(F, Tags);
    Asked.CommaText := Languages;
    if Asked.Count = 0 then
    begin
      FillChar(Buf, SizeOf(Buf), 0);
      if GetUserDefaultLocaleName(Buf, LOCALE_NAME_MAX_LENGTH) > 0 then Asked.Add(WideToIde(Buf));
      Asked.Add('en-US');
    end;
    for I := 0 to Asked.Count - 1 do
    begin
      T := MatchTag(Tags, Trim(Asked[I]));
      if (T <> '') and (Chosen.IndexOf(T) < 0) then Chosen.Add(T);
    end;
    if (Chosen.Count = 0) and (Tags.Count > 0) then Chosen.Add(Tags[0]);
  finally
    Asked.Free;
    Tags.Free;
  end;
end;

{ the checkers of the languages, made at the first use; False: Windows has no spell checker. Windows' checkers
  live in a process of their own: a call to them fails while the thread handles a message another process sent
  (RPC_E_CANTCALLOUT_ININPUTSYNCCALL) - they are made at a later call then }
function GetCheckers: Boolean;
var
  F: ISpellCheckerFactory;
  Chosen: TStringList;
  C: ISpellChecker;
  W: WideString;
  I: Integer;
begin
  if not CheckersTried and not InSendMessage then
  begin
    CheckersTried := True;
    Checkers := nil;
    InUse := '';
    F := GetFactory;
    if F <> nil then
    begin
      Chosen := TStringList.Create;
      try
        ChooseLanguages(F, Chosen);
        for I := 0 to Chosen.Count - 1 do
        begin
          W := IdeTextToWide(Chosen[I]);
          C := nil;
          if Succeeded(F.CreateSpellChecker(PWideChar(W), C)) and (C <> nil) then
          begin
            SetLength(Checkers, Length(Checkers) + 1);
            Checkers[High(Checkers)] := C;
            if InUse <> '' then InUse := InUse + ',';
            InUse := InUse + Chosen[I];
          end;
        end;
      finally
        Chosen.Free;
      end;
    end;
  end;
  Result := Checkers <> nil;
end;

function SpellAvailable: Boolean;
begin
  Result := GetCheckers;
end;

function SpellLanguagesInUse: string;
begin
  GetCheckers;
  Result := InUse;
end;

function LocaleDisplayName(const Tag: string): string;
var
  Buf: array[0..255] of WideChar;
  W: WideString;
begin
  W := IdeTextToWide(Tag);
  FillChar(Buf, SizeOf(Buf), 0);
  if GetLocaleInfoEx(PWideChar(W), LOCALE_SLOCALIZEDDISPLAYNAME, Buf, Length(Buf) - 1) > 0 then
    Result := WideToIde(Buf)
  else
    Result := Tag;
end;

procedure SpellLanguages(List: TStrings);
var
  F: ISpellCheckerFactory;
  Tags, Named: TStringList;
  I: Integer;
begin
  List.Clear;
  F := GetFactory;
  if F = nil then Exit;
  Tags := TStringList.Create;
  Named := TStringList.Create;
  try
    SupportedTags(F, Tags);
    for I := 0 to Tags.Count - 1 do Named.Add(LocaleDisplayName(Tags[I]) + #1 + Tags[I]);
    Named.Sort;
    for I := 0 to Named.Count - 1 do
      List.Add(Copy(Named[I], Pos(#1, Named[I]) + 1, MaxInt) + '=' + Copy(Named[I], 1, Pos(#1, Named[I]) - 1));
  finally
    Named.Free;
    Tags.Free;
  end;
end;

{ the dictionary's words: the text split at blanks and line ends }
procedure SplitWords(const Words: string; List: TStrings);
var
  I, S: Integer;
begin
  I := 1;
  while I <= Length(Words) do
  begin
    while (I <= Length(Words)) and (Words[I] <= ' ') do Inc(I);
    S := I;
    while (I <= Length(Words)) and (Words[I] > ' ') do Inc(I);
    if I > S then List.Add(Copy(Words, S, I - S));
  end;
end;

procedure SetSpellOptions(const Languages, Words: string);
var
  L: TStringList;
  I: Integer;
begin
  if not SameText(Languages, SdSpell.Languages) then
  begin
    SdSpell.Languages := Languages;
    CheckersTried := False;
    Checkers := nil;
    ClearRunCache;
    Inc(Gen);
  end;
  if (UserWords = nil) or (Words <> WordsText) then
  begin
    if UserWords = nil then UserWords := NewKeyList;
    UserWords.Clear;
    L := TStringList.Create;
    try
      SplitWords(Words, L);
      for I := 0 to L.Count - 1 do UserWords.Add(SpellKey(IdeTextToWide(L[I])));
    finally
      L.Free;
    end;
    WordsText := Words;
    Inc(Gen);
  end;
end;

function SpellGen: Integer;
begin
  Result := Gen;
end;

{ every language's, the first language's first, each once }
function SpellSuggestions(const Word: WideString; List: TStrings; Max: Integer): Integer;
var
  E: IEnumString;
  Found: TStringList;
  Start, I, K: Integer;
begin
  Start := List.Count;
  if (Word <> '') and GetCheckers then
  begin
    Found := TStringList.Create;
    try
      for I := 0 to High(Checkers) do
      begin
        E := nil;
        Found.Clear;
        if Succeeded(Checkers[I].Suggest(PWideChar(Word), E)) then ReadEnumStrings(E, Found, Max);
        for K := 0 to Found.Count - 1 do
          if (List.Count - Start < Max) and (List.IndexOf(Found[K]) < Start) then List.Add(Found[K]);
      end;
    finally
      Found.Free;
    end;
  end;
  Result := List.Count - Start;
end;

procedure SpellIgnore(const Word: WideString);
begin
  if Ignored = nil then Ignored := NewKeyList;
  Ignored.Add(SpellKey(Word));
  Inc(Gen);
end;

function SpellWordsWith(const Words: string; const Word: WideString): string;
var
  L: TStringList;
  I: Integer;
begin
  L := TStringList.Create;
  try
    L.Sorted := True;
    L.Duplicates := dupIgnore;
    SplitWords(Words, L);
    if Word <> '' then L.Add(WideToIde(Word));
    Result := '';
    for I := 0 to L.Count - 1 do
    begin
      if Result <> '' then Result := Result + ' ';
      Result := Result + L[I];
    end;
  finally
    L.Free;
  end;
end;

function SpellWordsToLines(const Words: string): string;
var
  L: TStringList;
begin
  L := TStringList.Create;
  try
    SplitWords(Words, L);
    Result := L.Text;
  finally
    L.Free;
  end;
end;

function SpellLinesToWords(const Lines: string): string;
begin
  Result := SpellWordsWith(Lines, '');
end;

procedure AddSpellRun(var Runs: TSpellRuns; Start, Len: Integer; Kind: TSpellRunKind);
var
  N: Integer;
begin
  if Len <= 0 then Exit;
  N := Length(Runs);
  { a run that goes on where the one before ends, of the same kind, is one with it }
  if (N > 0) and (Runs[N - 1].Kind = Kind) and (Runs[N - 1].Start + Runs[N - 1].Len = Start) then
  begin
    Inc(Runs[N - 1].Len, Len);
    Exit;
  end;
  SetLength(Runs, N + 1);
  Runs[N].Start := Start;
  Runs[N].Len := Len;
  Runs[N].Kind := Kind;
end;

{ --- the words --- }

function SpellDecode(const S: string; CodePage: Integer; out W: WideString; out Map: TSpellMap): Boolean;
var
  B, N, Step, Units, K: Integer;
  C: Byte;
  OK: Boolean;
begin
  Result := False;
  Map := nil;
  W := ToWide(S, CodePage, OK);
  if not OK then Exit;
  SetLength(Map, Length(W) + 1);
  N := 0;
  B := 1;
  while B <= Length(S) do
  begin
    C := Byte(S[B]);
    Units := 1;
    if CodePage = CP_UTF8 then
    begin
      if C >= $F0 then
      begin
        Step := 4;
        Units := 2;                    // beyond U+FFFF: two units of UTF-16
      end
      else if C >= $E0 then Step := 3
      else if C >= $C0 then Step := 2
      else Step := 1;
    end
    else if (B < Length(S)) and IsDBCSLeadByteEx(CodePage, C) then Step := 2
    else Step := 1;
    for K := 1 to Units do
    begin
      if N >= Length(W) then Exit;
      Map[N] := B - 1;
      Inc(N);
    end;
    Inc(B, Step);
  end;
  Map[N] := Length(S);
  Result := N = Length(W);
end;

{ unit I of W and its map entry taken out }
procedure DropUnit(var W: WideString; var Map: TSpellMap; I: Integer);
var
  K: Integer;
begin
  Delete(W, I + 1, 1);
  for K := I to High(Map) - 1 do Map[K] := Map[K + 1];
  SetLength(Map, Length(Map) - 1);
end;

function IsLetter(C: WideChar): Boolean;
begin
  Result := IsCharAlphaW(C);
end;

procedure SpellPrepare(var W: WideString; var Map: TSpellMap; Kind: TSpellRunKind);
var
  I: Integer;
begin
  if not (Kind in [srString, srCaption]) then Exit;
  I := 0;
  while I < Length(W) do
  begin
    { a doubled quote of a Pascal string is one quote: don''t }
    if (Kind = srString) and (W[I + 1] = '''') and (I + 1 < Length(W)) and (W[I + 2] = '''') then
      DropUnit(W, Map, I + 1)
    { && is an &; & before a letter marks the key: E&xit }
    else if (W[I + 1] = '&') and (I + 1 < Length(W)) then
    begin
      if W[I + 2] = '&' then DropUnit(W, Map, I + 1)
      else if IsLetter(W[I + 2]) then
      begin
        DropUnit(W, Map, I);
        Continue;
      end;
    end;
    Inc(I);
  end;
end;

{ the characters that end the run of characters a word is in }
function IsChunkEnd(C: WideChar): Boolean;
begin
  case C of
    #0..' ', '(', ')', '[', ']', '{', '}', '"', '''', ',', ';', '!', '?': Result := True;
  else
    Result := False;
  end;
end;

function SpellSkipWord(const W: WideString; S, L: Integer): Boolean;
var
  I, A, B: Integer;
  C: WideChar;
begin
  Result := True;
  if (L < 3) or (S < 0) or (S + L > Length(W)) then Exit;
  { the word: shorter than three letters (an abbreviation: ms, px), a character other than a letter, an apostrophe
    or a hyphen (a number, a name with an underscore, a list Windows read as one word: rtl,vcl; ms.), a capital after
    its first letter (CamelCase, capitals: a name, an abbreviation) }
  for I := S + 1 to S + L do
  begin
    C := W[I];
    if not IsLetter(C) and (C <> '''') and (C <> '-') and (C <> #$2019) then Exit;
    if (I > S + 1) and IsCharUpperW(C) then Exit;
  end;
  { the run it is in: a path, an address, an e-mail address, a member access (A.B), markup, a format
    specifier, an expression }
  A := S;
  while (A > 0) and not IsChunkEnd(W[A]) do Dec(A);
  B := S + L + 1;
  while (B <= Length(W)) and not IsChunkEnd(W[B]) do Inc(B);
  for I := A + 1 to B - 1 do
  begin
    C := W[I];
    case C of
      '/', '\', ':', '@', '=', '<', '>', '%', '$', '#', '^', '*', '|', '~', '`', '+', '_':
        Exit;
      '.':
        if (I > A + 1) and (I < B - 1) and IsLetter(W[I - 1]) and IsLetter(W[I + 1]) then Exit;
    end;
  end;
  Result := False;
end;

function IsKnown(List: TStrings; const Key: string): Boolean;
var
  I: Integer;
begin
  Result := (List <> nil) and (List.Count > 0) and TStringList(List).Find(Key, I);
end;

{ a finding counts: a word written twice always; an unknown word unless the user's dictionary has it, it is
  ignored or the code uses it as a name - also as a possessive (FCount's) }
function Wanted(const Word: WideString; Repeated: Boolean; Names: TStrings): Boolean;
var
  Key: string;

  function Known(const K: string): Boolean;
  begin
    Result := IsKnown(UserWords, K) or IsKnown(Ignored, K) or IsKnown(Names, K);
  end;

begin
  Result := True;
  if Repeated then Exit;
  Key := SpellKey(Word);
  if Known(Key) then Result := False
  else if (Length(Key) > 2) and (Copy(Key, Length(Key) - 1, 2) = '''s') then
    Result := not Known(Copy(Key, 1, Length(Key) - 2));
end;

type
  { Windows' finding in a prepared text: its UTF-16 units, a word written twice }
  TRawFinding = record
    S, L: Integer;
    Repeated: Boolean;
  end;
  TRawFindings = array of TRawFinding;

  { a run's findings as places of its bytes, with their words (RunCache) }
  TRunItem = record
    Start, Len: Integer;
    Word: WideString;
    Repeated: Boolean;
  end;
  TRunEntry = class
  public
    Items: array of TRunItem;
    Gen: Integer;                     // the check that used it last (RunGen)
  end;

const
  { a language's findings in a text from which on another language is tried for it (WindowsFindings) }
  ManyFindings = 3;
  { the runs' findings remembered: above it those the check under way has not used go (DropOldRuns) }
  MaxRunCache = 20000;
  { the longest run checked in one call: a longer one is cut at a line end (TSpellCheck) }
  MaxRunLen = 4096;

var
  Primary: Integer = 0;               // the language that did best in the last text: tried first
  RunCache: TStringList = nil;        // the runs checked, by kind, code page and bytes (RunKey); Objects TRunEntry
  RunGen: Integer = 0;                // the check under way: a new number for each TSpellCheck
  RunLimit: Integer = MaxRunCache;    // the cache's size at which DropOldRuns runs

procedure ClearRunCache;
var
  I: Integer;
begin
  if RunCache = nil then Exit;
  for I := 0 to RunCache.Count - 1 do RunCache.Objects[I].Free;
  RunCache.Clear;
end;

{ the cache full: the runs the check under way has not used go - those of a large text checked again stay, the
  checks after an edit find them -; when it keeps more than three quarters, it grows instead (one text's runs) }
procedure DropOldRuns;
var
  Kept: TStringList;
  I: Integer;
begin
  Kept := TStringList.Create;
  Kept.CaseSensitive := True;
  for I := 0 to RunCache.Count - 1 do
    if TRunEntry(RunCache.Objects[I]).Gen = RunGen then Kept.AddObject(RunCache[I], RunCache.Objects[I])
    else RunCache.Objects[I].Free;
  { in the old list's order: sorted as it was }
  Kept.Sorted := True;
  RunCache.Free;
  RunCache := Kept;
  RunLimit := MaxRunCache;
  if RunCache.Count * 4 > RunLimit * 3 then RunLimit := RunCache.Count * 2;
end;

{ language I's findings in W; the words SpellSkipWord leaves out dropped before more is asked of them (each
  question is a call into Windows' process) }
function LangFindings(I: Integer; const W: WideString): TRawFindings;
var
  E: IEnumSpellingError;
  Err: ISpellingError;
  S, L: ULONG;
  Action, N: Integer;
begin
  Result := nil;
  if Failed(Checkers[I].Check(PWideChar(W), E)) or (E = nil) then Exit;
  while E.Next(Err) = S_OK do
  begin
    if (Err = nil) or Failed(Err.get_StartIndex(S)) or Failed(Err.get_Length(L)) or SpellSkipWord(W, S, L) then
      Continue;
    if Failed(Err.get_CorrectiveAction(Action)) then Action := 0;
    N := Length(Result);
    SetLength(Result, N + 1);
    Result[N].S := S;
    Result[N].L := L;
    Result[N].Repeated := Action = CORRECTIVE_ACTION_DELETE;
  end;
end;

{ Word is one of a language other than Skip's }
function KnownElsewhere(Skip: Integer; const Word: WideString): Boolean;
var
  I: Integer;
  E: IEnumSpellingError;
  Err: ISpellingError;
begin
  Result := False;
  for I := 0 to High(Checkers) do
  begin
    if I = Skip then Continue;
    E := nil;
    Err := nil;
    if Succeeded(Checkers[I].Check(PWideChar(Word), E)) and (E <> nil) and (E.Next(Err) <> S_OK) then
    begin
      Result := True;
      Exit;
    end;
  end;
end;

{ the findings of W in every language: the language that did best before asked first, the others too when it
  finds many (a comment in another language) - the one that finds fewest taken -, then each unknown word another
  language knows dropped: one question of the whole text per language at most, one per word for the rest }
function WindowsFindings(const W: WideString): TRawFindings;
var
  I, K, N, P: Integer;
  F: TRawFindings;
begin
  Result := nil;
  if (W = '') or not GetCheckers then Exit;
  P := Primary;
  if P > High(Checkers) then P := 0;
  Result := LangFindings(P, W);
  if Length(Result) >= ManyFindings then
    for I := 0 to High(Checkers) do
      if I <> Primary then
      begin
        F := LangFindings(I, W);
        if Length(F) < Length(Result) then
        begin
          Result := F;
          P := I;
        end;
      end;
  Primary := P;
  N := 0;
  for K := 0 to High(Result) do
    if Result[K].Repeated or (Length(Checkers) = 1) or not KnownElsewhere(P, Copy(W, Result[K].S + 1, Result[K].L)) then
    begin
      Result[N] := Result[K];
      Inc(N);
    end;
  SetLength(Result, N);
end;

{ the findings of a run's bytes (Windows' alone: what the user's dictionary, the ignored words and the text's names
  leave out is taken out later), remembered by the run's kind, code page and bytes }
function RunFindings(const Bytes: string; CodePage: Integer; Kind: TSpellRunKind): TRunEntry;
var
  Key: string;
  W: WideString;
  Map: TSpellMap;
  F: TRawFindings;
  I, K: Integer;
begin
  Key := Chr(Ord('0') + Ord(Kind)) + IntToStr(CodePage) + #0 + Bytes;
  if RunCache = nil then
  begin
    RunCache := TStringList.Create;
    RunCache.Sorted := True;
    RunCache.CaseSensitive := True;
  end;
  if RunCache.Find(Key, I) then
  begin
    Result := TRunEntry(RunCache.Objects[I]);
    Result.Gen := RunGen;
    Exit;
  end;
  Result := TRunEntry.Create;
  Result.Gen := RunGen;
  if SpellDecode(Bytes, CodePage, W, Map) then
  begin
    SpellPrepare(W, Map, Kind);
    F := WindowsFindings(W);
    SetLength(Result.Items, Length(F));
    for K := 0 to High(F) do
    begin
      Result.Items[K].Start := Map[F[K].S];
      Result.Items[K].Len := Map[F[K].S + F[K].L] - Map[F[K].S];
      Result.Items[K].Word := Copy(W, F[K].S + 1, F[K].L);
      Result.Items[K].Repeated := F[K].Repeated;
    end;
  end;
  if RunCache.Count >= RunLimit then DropOldRuns;
  RunCache.AddObject(Key, Result);
end;

procedure AddIssue(var Issues: TSpellIssues; Start, Len: Integer; const Word: WideString; Repeated: Boolean);
var
  N: Integer;
begin
  N := Length(Issues);
  SetLength(Issues, N + 1);
  Issues[N].Start := Start;
  Issues[N].Len := Len;
  Issues[N].Word := Word;
  Issues[N].Repeated := Repeated;
end;

{ --- TSpellCheck --- }

constructor TSpellCheck.Create(const Text: string; CodePage: Integer);
begin
  inherited Create;
  Inc(RunGen);
  FText := Text;
  FCodePage := CodePage;
  Names := TStringList.Create;
  Names.Sorted := True;
  Names.CaseSensitive := True;
  Names.Duplicates := dupIgnore;
end;

destructor TSpellCheck.Destroy;
begin
  Names.Free;
  inherited;
end;

{ the run to check next: Runs[FNext] from FOffset on, at most MaxRunLen bytes - cut after a line end when longer }
function TSpellCheck.NextPiece(out Start, Len: Integer): Boolean;
var
  E, I: Integer;
begin
  Result := FNext < Length(Runs);
  if not Result then Exit;
  Start := Runs[FNext].Start + FOffset;
  E := Runs[FNext].Start + Runs[FNext].Len;
  Len := E - Start;
  if Len > MaxRunLen then
  begin
    I := Start + MaxRunLen;
    while (I > Start) and (FText[I] <> #10) do Dec(I);
    if I > Start then Len := I - Start else Len := MaxRunLen;
  end;
end;

procedure TSpellCheck.InViewFirst(FromPos, ToPos: Integer);
var
  Sorted: TSpellRuns;
  I, N: Integer;
  InView: Boolean;
begin
  SetLength(Sorted, Length(Runs));
  N := 0;
  for InView := True downto False do
    for I := 0 to High(Runs) do
      if ((Runs[I].Start < ToPos) and (Runs[I].Start + Runs[I].Len > FromPos)) = InView then
      begin
        Sorted[N] := Runs[I];
        Inc(N);
      end;
  Runs := Sorted;
  FViewCount := 0;
  while (FViewCount < Length(Runs)) and (Runs[FViewCount].Start < ToPos) and
    (Runs[FViewCount].Start + Runs[FViewCount].Len > FromPos) do Inc(FViewCount);
end;

function TSpellCheck.ViewDone: Boolean;
begin
  Result := FNext >= FViewCount;
end;

function TSpellCheck.Step(Budget: Cardinal): Boolean;
var
  T0: Cardinal;
  S, L, K: Integer;
  Entry: TRunEntry;
begin
  T0 := GetTickCount;
  while GetCheckers and NextPiece(S, L) do
  begin
    Entry := RunFindings(Copy(FText, S + 1, L), FCodePage, Runs[FNext].Kind);
    for K := 0 to High(Entry.Items) do
      with Entry.Items[K] do
        if Wanted(Word, Repeated, Names) then AddIssue(FIssues, S + Start, Len, Word, Repeated);
    Inc(FOffset, L);
    if FOffset >= Runs[FNext].Len then
    begin
      Inc(FNext);
      FOffset := 0;
    end;
    if GetTickCount - T0 >= Budget then Break;
  end;
  Result := FNext >= Length(Runs);
  { the runs checked in another order (InViewFirst): the findings in the text's again }
  if Result and (FViewCount > 0) then
  begin
    SortIssues;
    FViewCount := 0;
  end;
end;

{ the issues by their places, those of one place in the order they were found }
function TSpellCheck.CompareIssues(I, J: Integer): Integer;
begin
  Result := FIssues[I].Start - FIssues[J].Start;
  if Result = 0 then Result := FOrder[I] - FOrder[J];
end;

procedure TSpellCheck.SwapIssues(I, J: Integer);
var
  T: TSpellIssue;
  N: Integer;
begin
  T := FIssues[I];
  FIssues[I] := FIssues[J];
  FIssues[J] := T;
  N := FOrder[I];
  FOrder[I] := FOrder[J];
  FOrder[J] := N;
end;

procedure TSpellCheck.SortIssues;
var
  I: Integer;
begin
  SetLength(FOrder, Length(FIssues));
  for I := 0 to High(FOrder) do FOrder[I] := I;
  QuickSort(0, High(FIssues), CompareIssues, SwapIssues);
  FOrder := nil;
end;

procedure SpellCheckText(const Text: string; CodePage: Integer; const Runs: TSpellRuns; Names: TStrings;
  var Issues: TSpellIssues);
var
  Job: TSpellCheck;
  I: Integer;
begin
  Job := TSpellCheck.Create(Text, CodePage);
  try
    Job.Runs := Runs;
    if Names <> nil then Job.Names.AddStrings(Names);
    Job.Step(INFINITE);
    for I := 0 to High(Job.Issues) do
      AddIssue(Issues, Job.Issues[I].Start, Job.Issues[I].Len, Job.Issues[I].Word, Job.Issues[I].Repeated);
  finally
    Job.Free;
  end;
end;

procedure SpellCheckWide(const W: WideString; Kind: TSpellRunKind; var Issues: TSpellIssues);
var
  V: WideString;
  Map: TSpellMap;
  F: TRawFindings;
  I: Integer;
begin
  Issues := nil;
  if W = '' then Exit;
  V := W;
  SetLength(Map, Length(V) + 1);
  for I := 0 to Length(V) do Map[I] := I;
  SpellPrepare(V, Map, Kind);
  F := WindowsFindings(V);
  for I := 0 to High(F) do
    if Wanted(Copy(V, F[I].S + 1, F[I].L), F[I].Repeated, nil) then
      AddIssue(Issues, Map[F[I].S], Map[F[I].S + F[I].L] - Map[F[I].S], Copy(V, F[I].S + 1, F[I].L), F[I].Repeated);
end;

function SpellIssueMsg(const Issue: TSpellIssue): WideString;
begin
  if Issue.Repeated then Result := SpellRepeatedText else Result := SpellUnknownText;
  Result := Result + Issue.Word + '''';
end;

function IsRepeatedMsg(const Msg: string): Boolean;
begin
  Result := Copy(Msg, 1, Length(SpellRepeatedText)) = SpellRepeatedText;
end;

function IsSpellMsg(const Msg: string): Boolean;
begin
  Result := (Copy(Msg, 1, Length(SpellUnknownText)) = SpellUnknownText) or IsRepeatedMsg(Msg);
end;

initialization

finalization
  ClearRunCache;
  RunCache.Free;
  Checkers := nil;
  Factory := nil;
  UserWords.Free;
  Ignored.Free;
end.
