{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit AiCompileCore;

{ The parts of the harness's compile tool that do not need the IDE: reading dcc32's messages,
  rewriting the "in" paths of a project file so that its units come from a scratch copy, the
  scratch folder of a project and Delphi 6's folder. dcc32 itself runs through AiProcess.

  The compile tool compiles what the editor holds without saving it: the files with unsaved
  changes are written into the scratch folder, and the project file's copy names them with
  absolute paths (RewriteUnitPaths keeps every line where it was, so the compiler's line numbers
  stay right). }

interface

{$I ..\kit\KitCompiler.inc}

uses SdTarget,
  Windows, SysUtils, Classes, Contnrs;

type
  TAiCompilerMessage = class
  public
    FileName: string;
    Line: Integer;
    Kind: string;       // Error, Warning, Hint, Fatal
    Text: string;
  end;

  TAiCompilerMessages = class
  private
    FItems: TObjectList;
    function GetItem(Index: Integer): TAiCompilerMessage;
  public
    constructor Create;
    destructor Destroy; override;
    function Add(const AFileName: string; ALine: Integer; const AKind, AText: string): TAiCompilerMessage;
    function Count: Integer;
    function CountOf(const AKind: string): Integer;
    procedure Clear;
    property Items[Index: Integer]: TAiCompilerMessage read GetItem; default;
  end;

{ dcc32's messages from its output: 'File(Line) Kind: text', 'File(Line): Kind: text' and
  'Kind: text' }
procedure ParseCompilerOutput(const Output: string; Messages: TAiCompilerMessages);

type
  { a path in one form of several (its short and long names ...) as the one its callers compare }
  TAiPathFunc = function(const Path: string): string;

{ the project file's text (in the system code page, as ProjectDir) with every "in '<path>'" made
  absolute (relative paths against ProjectDir) and the paths of Map ('original=replacement' lines)
  replaced; comments and other text stay as they are, and so does every line break. Found (when
  given) gets the absolute paths of the project file's units. Normalize (when given) makes a path
  the form Map's originals and Found's paths are in. }
function RewriteUnitPaths(const Source, ProjectDir, Map: string; Found: TStrings = nil;
  Normalize: TAiPathFunc = nil): string;

{ the position after the comment that starts at I of S - in braces (a compiler directive too), in
  round brackets with stars, or from // up to the line's end -; I when none starts there }
function CommentEnd(const S: string; I: Integer): Integer;

type
  TAiPasToken = (ptEnd, ptSpace, ptComment, ptString, ptWord, ptSymbol);

{ the token of Pascal text S that starts at I - a comment, a string literal, a word, one white space or
  other character -, I moved after it; ptEnd past the text's end }
function NextPasToken(const S: string; var I: Integer): TAiPasToken;

{ what puts UnitName into the uses clause of the interface of the unit's text Source: Text to insert at Pos (1-based) -
  ', UnitName' before the clause's semicolon, or a new clause after the word interface; False when the clause lists
  it already. A unit counts as listed under its name without the scope too (Menus for Vcl.Menus and back) }
function UsesAddition(const Source, UnitName: string; out Pos: Integer; out Text: string): Boolean;

{ where the directive $R *.res goes into a project file's text (a 1-based position: the start of
  the line after its uses clause, else after its header 'program X;' / 'package X;'); 0 with Linked
  when the text links its .res already ($R or $RESOURCE naming *.res) }
function ProjectResPlace(const Source: string; out Linked: Boolean): Integer;

{ a folder of its own for the scratch builds of a project file (in %TEMP%) }
function ScratchFolder(const ProjectFile: string): string;

{ Delphi 6's folder from the registry (RootDir of Software\Borland\Delphi\7.0, the user's, else
  the machine's); '' when it is not installed }
function DelphiRootFromRegistry: string;

implementation

uses
  Registry, AiText;

{ ---------------------------------------------------------------- messages }

constructor TAiCompilerMessages.Create;
begin
  inherited Create;
  FItems := TObjectList.Create(True);
end;

destructor TAiCompilerMessages.Destroy;
begin
  FItems.Free;
  inherited;
end;

function TAiCompilerMessages.Add(const AFileName: string; ALine: Integer; const AKind, AText: string): TAiCompilerMessage;
begin
  Result := TAiCompilerMessage.Create;
  Result.FileName := AFileName;
  Result.Line := ALine;
  Result.Kind := AKind;
  Result.Text := AText;
  FItems.Add(Result);
end;

function TAiCompilerMessages.Count: Integer;
begin
  Result := FItems.Count;
end;

function TAiCompilerMessages.CountOf(const AKind: string): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to Count - 1 do
    if SameText(Items[I].Kind, AKind) then Inc(Result);
end;

procedure TAiCompilerMessages.Clear;
begin
  FItems.Clear;
end;

function TAiCompilerMessages.GetItem(Index: Integer): TAiCompilerMessage;
begin
  Result := TAiCompilerMessage(FItems[Index]);
end;

{ 'Error: text' at the start of S: the kind and the text }
function SplitKind(const S: string; out Kind, Text: string): Boolean;
const
  Kinds: array[0..3] of string = ('Error', 'Warning', 'Hint', 'Fatal');
var
  I: Integer;
  T: string;
begin
  Result := False;
  T := TrimLeft(S);
  if (T <> '') and (T[1] = ':') then T := TrimLeft(Copy(T, 2, MaxInt));
  for I := Low(Kinds) to High(Kinds) do
    if SameText(Copy(T, 1, Length(Kinds[I]) + 1), Kinds[I] + ':') then
    begin
      Kind := Kinds[I];
      Text := Trim(Copy(T, Length(Kinds[I]) + 2, MaxInt));
      Result := True;
      Exit;
    end;
end;

procedure ParseCompilerOutput(const Output: string; Messages: TAiCompilerMessages);
var
  L: TStringList;
  I, P, Q: Integer;
  S, Kind, Text: string;
begin
  L := TStringList.Create;
  try
    L.Text := Output;
    for I := 0 to L.Count - 1 do
    begin
      S := Trim(L[I]);
      if S = '' then Continue;
      if SplitKind(S, Kind, Text) then
      begin
        Messages.Add('', 0, Kind, Text);
        Continue;
      end;
      { File(Line) Kind: the first "(digits)" that a kind follows (a file name may hold brackets) }
      for P := 1 to Length(S) do
        if S[P] = '(' then
        begin
          Q := P + 1;
          while (Q <= Length(S)) and (S[Q] in ['0'..'9']) do Inc(Q);
          if (Q > P + 1) and (Q <= Length(S)) and (S[Q] = ')') and
            SplitKind(Copy(S, Q + 1, MaxInt), Kind, Text) then
          begin
            Messages.Add(Trim(Copy(S, 1, P - 1)), StrToIntDef(Copy(S, P + 1, Q - P - 1), 0), Kind, Text);
            Break;
          end;
        end;
    end;
  finally
    L.Free;
  end;
end;

{ ---------------------------------------------------------------- Pascal text }

function CommentEnd(const S: string; I: Integer): Integer;
var
  L: Integer;
begin
  Result := I;
  L := Length(S);
  if (I < 1) or (I > L) then Exit;
  if S[I] = '{' then
  begin
    while (Result <= L) and (S[Result] <> '}') do Inc(Result);
    Inc(Result);
  end
  else if (S[I] = '(') and (I < L) and (S[I + 1] = '*') then
  begin
    Inc(Result, 2);
    while (Result < L) and not ((S[Result] = '*') and (S[Result + 1] = ')')) do Inc(Result);
    Inc(Result, 2);
  end
  else if (S[I] = '/') and (I < L) and (S[I + 1] = '/') then
    while (Result <= L) and not (S[Result] in [#13, #10]) do Inc(Result);
  if Result > L + 1 then Result := L + 1;
end;

{ the directive that starts at I is $R or $RESOURCE naming *.res }
function LinksProjectRes(const S: string; I, EndPos: Integer): Boolean;
var
  D: string;
begin
  D := UpperCase(Copy(S, I, EndPos - I));
  Result := ((Copy(D, 1, 4) = '{$R ') or (Copy(D, 1, 11) = '{$RESOURCE ')) and (Pos('*.RES', D) > 0);
end;

function NextPasToken(const S: string; var I: Integer): TAiPasToken;
var
  Q: Integer;
begin
  if I > Length(S) then
  begin
    Result := ptEnd;
    Exit;
  end;
  Q := CommentEnd(S, I);
  if Q > I then
  begin
    I := Q;
    Result := ptComment;
    Exit;
  end;
  case S[I] of
    '''':
      begin
        { 'it''s' is two literals in a row: the same token kind twice }
        Inc(I);
        while (I <= Length(S)) and (S[I] <> '''') do Inc(I);
        Inc(I);
        if I > Length(S) + 1 then I := Length(S) + 1;
        Result := ptString;
      end;
    'A'..'Z', 'a'..'z', '_':
      begin
        while (I <= Length(S)) and (S[I] in ['A'..'Z', 'a'..'z', '0'..'9', '_']) do Inc(I);
        Result := ptWord;
      end;
    #1..' ':
      begin
        Inc(I);
        Result := ptSpace;
      end;
  else
    Inc(I);
    Result := ptSymbol;
  end;
end;

{ a unit's name without its scope, in lower case: 'menus' for Vcl.Menus }
function UnitShortName(const Name: string): string;
var
  I: Integer;
begin
  I := Length(Name);
  while (I > 0) and (Name[I] <> '.') do Dec(I);
  Result := LowerCase(Copy(Name, I + 1, MaxInt));
end;

function UsesAddition(const Source, UnitName: string; out Pos: Integer; out Text: string): Boolean;
var
  I, Start, AfterInterface, Semi: Integer;
  Word, Name, Short: string;
  InUses, Listed, Done: Boolean;
begin
  Result := False;
  Pos := 0;
  Text := '';
  Short := UnitShortName(UnitName);
  I := 1;
  AfterInterface := 0;
  Semi := 0;
  InUses := False;
  Listed := False;
  Done := False;
  Name := '';
  while not Done do
  begin
    Start := I;
    case NextPasToken(Source, I) of
      ptEnd: Done := True;
      ptWord:
        begin
          Word := LowerCase(Copy(Source, Start, I - Start));
          if AfterInterface = 0 then
          begin
            if Word = 'interface' then AfterInterface := I;
          end
          else if InUses then
          begin
            { a dotted name's parts come one by one; "X in 'X.pas'" keeps X }
            if (Name <> '') and (Name[Length(Name)] = '.') then Name := Name + Word
            else if Word <> 'in' then Name := Word;
          end
          else if Word = 'uses' then InUses := True
          else Done := True;
        end;
      ptSymbol:
        if InUses then
          case Source[Start] of
            '.': Name := Name + '.';
            ',', ';':
              begin
                if UnitShortName(Name) = Short then Listed := True;
                Name := '';
                if Source[Start] = ';' then
                begin
                  Semi := Start;
                  Done := True;
                end;
              end;
          end;
    end;
  end;
  if Listed or (AfterInterface = 0) then Exit;
  if Semi > 0 then
  begin
    Pos := Semi;
    Text := ', ' + UnitName;
  end
  else
  begin
    Pos := AfterInterface;
    Text := #13#10#13#10'uses'#13#10'  ' + UnitName + ';';
  end;
  Result := True;
end;

function ProjectResPlace(const Source: string; out Linked: Boolean): Integer;
var
  I, L, Start, AfterUses, AfterHeader: Integer;
  Word: string;
  InUses, Done: Boolean;
begin
  Result := 0;
  Linked := False;
  L := Length(Source);
  I := 1;
  InUses := False;
  Done := False;
  AfterUses := 0;
  AfterHeader := 0;
  while not Done do
  begin
    Start := I;
    case NextPasToken(Source, I) of
      ptEnd: Done := True;
      ptComment:
        if LinksProjectRes(Source, Start, I) then Linked := True;
      ptWord:
        begin
          Word := LowerCase(Copy(Source, Start, I - Start));
          if (Word = 'uses') and (AfterUses = 0) then InUses := True
          else if (Word = 'begin') or (Word = 'end') or (Word = 'exports') then Done := True;
        end;
      ptSymbol:
        if Source[Start] = ';' then
          if InUses then
          begin
            AfterUses := I;
            InUses := False;
          end
          else if AfterHeader = 0 then AfterHeader := I;
    end;
  end;
  if Linked then Exit;
  if AfterUses > 0 then Result := AfterUses else Result := AfterHeader;
  { after the rest of that line }
  if Result > 0 then
  begin
    while (Result <= L) and not (Source[Result] in [#13, #10]) do Inc(Result);
    if (Result <= L) and (Source[Result] = #13) then Inc(Result);
    if (Result <= L) and (Source[Result] = #10) then Inc(Result);
  end;
end;

{ ---------------------------------------------------------------- in-paths }

function RewriteUnitPaths(const Source, ProjectDir, Map: string; Found: TStrings; Normalize: TAiPathFunc): string;
var
  Maps: TStringList;
  I, K, L, Start, Q: Integer;
  B: TKitStringBuilder;
  Path, Full, Key, Repl: string;
  AfterIn, Done: Boolean;

  function MapIndex(const F: string): Integer;
  var
    M: Integer;
  begin
    Result := -1;
    for M := 0 to Maps.Count - 1 do
      if SameText(Maps.Names[M], F) then
      begin
        Result := M;
        Exit;
      end;
  end;

  function Quote(const S: string): string;
  begin
    Result := '''' + StringReplace(S, '''', '''''', [rfReplaceAll]) + '''';
  end;

begin
  Maps := TStringList.Create;
  B := TKitStringBuilder.Create;
  try
    Maps.Text := Map;
    L := Length(Source);
    I := 1;
    AfterIn := False;
    Done := False;
    while not Done do
    begin
      Start := I;
      case NextPasToken(Source, I) of
        ptEnd: Done := True;
        ptWord: AfterIn := (I - Start = 2) and SameText(Copy(Source, Start, 2), 'in');
        ptSpace, ptComment: ;
        ptString:
          begin
            { 'it''s' is string tokens in a row: the literal is all of them }
            while (I <= L) and (Source[I] = '''') do NextPasToken(Source, I);
            if AfterIn then
            begin
              Path := '';
              K := Start + 1;
              while K < I do
                if Source[K] <> '''' then
                begin
                  Path := Path + Source[K];
                  Inc(K);
                end
                else if (K + 1 < I) and (Source[K + 1] = '''') then
                begin
                  Path := Path + '''';
                  Inc(K, 2);
                end
                else
                  Inc(K);
              if Path <> '' then
              begin
                { the path's arithmetic on IDE strings: ExpandFileName reads them in the process code page }
                Full := IdeToSystem(KitPathAgainst(SystemToIde(ProjectDir), SystemToIde(Path)));
                if Assigned(Normalize) then Key := Normalize(Full) else Key := Full;
                if (Found <> nil) and (Found.IndexOf(Key) < 0) then Found.Add(Key);
                Q := MapIndex(Key);
                if Q >= 0 then Repl := Copy(Maps[Q], Length(Maps.Names[Q]) + 2, MaxInt) else Repl := Full;
                B.Append(Quote(Repl));
                Start := I;    // the literal is written already
              end;
            end;
            AfterIn := False;
          end;
      else
        AfterIn := False;
      end;
      { the token as it is (comments, words, white space ...) }
      if I > Start then B.Append(@Source[Start], I - Start);
    end;
    Result := B.Text;
  finally
    B.Free;
    Maps.Free;
  end;
end;

{ ---------------------------------------------------------------- scratch folder, Delphi's folder }

function ScratchFolder(const ProjectFile: string): string;
var
  Temp: array[0..MAX_PATH] of Char;
  H: Cardinal;
  I: Integer;
  S: string;
begin
  GetTempPath(MAX_PATH, Temp);
  S := LowerCase(ProjectFile);
  H := 5381;
  for I := 1 to Length(S) do H := (H * 33) xor Ord(S[I]);
  Result := IncludeTrailingPathDelimiter(Temp) + 'D6AiHarness\' +
    ChangeFileExt(ExtractFileName(ProjectFile), '') + '-' + IntToHex(H, 8) + '\';
end;

function DelphiRootFromRegistry: string;
const
  Roots: array[0..1] of HKEY = (HKEY_CURRENT_USER, HKEY_LOCAL_MACHINE);
var
  R: TRegistry;
  I: Integer;
begin
  Result := '';
  for I := Low(Roots) to High(Roots) do
  begin
    R := TRegistry.Create(KEY_READ);
    try
      R.RootKey := Roots[I];
      if R.OpenKeyReadOnly(DelphiKeyPath) then
      begin
        Result := R.ReadString('RootDir');
        R.CloseKey;
      end;
    finally
      R.Free;
    end;
    if Result <> '' then
    begin
      Result := IncludeTrailingPathDelimiter(Result);
      Exit;
    end;
  end;
end;

end.