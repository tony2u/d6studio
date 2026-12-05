{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit SdCiReport;

{ d6build.exe's output: its lines on the console (UTF-8 when the console shows them), a compiler's or a test's
  message in the format a build server reads - Delphi's own, MSBuild's (Azure DevOps, Jenkins, TeamCity) or GitHub
  Actions' workflow commands, which put it on the line of the file -, the tests' results as JUnit XML and the
  coverage as Cobertura XML. }

interface

uses
  Classes, SdProject, SdTests, SdCoverage;

type
  { how a message is written: Delphi's "[Error] Unit1.pas(24): text", MSBuild's "file(line): error D6: text",
    GitHub Actions' "::error file=...,line=...::text" }
  TCiFormat = (cfText, cfMsBuild, cfGitHub);

  { a test project's run: its tests (Project, a node of Model, which it owns), the coverage of its run (TSdFileCoverage,
    owned), why it did not run ('' it ran) and how long it took }
  TCiTestRun = class
  public
    ProjectFile: string;
    Model: TSdTestModel;
    Project: TSdTestNode;
    Coverage: TList;
    Problem: string;
    Seconds: Double;
    constructor Create(const AProjectFile: string);
    destructor Destroy; override;
    { how many tests, failed and in error }
    procedure Counts(out Total, Failed, Errors, Skipped: Integer);
  end;

const
  CiFormatNames: array[TCiFormat] of string = ('text', 'msbuild', 'github');

{ a line on the standard output; ErrorOutput: on the error output }
procedure CiWrite(const S: string; ErrorOutput: Boolean = False);
{ a message of Kind about FileName at Line, Col (0: none) in the format Format; Text without Delphi's
  "[Kind] File(Line): " }
function CiMessage(Format: TCiFormat; Kind: TMsgKind; const FileName: string; Line, Col: Integer;
  const Text: string): string;
{ a compiler's message (TCompilerMessage) so }
function CiCompilerMessage(Format: TCiFormat; M: TCompilerMessage): string;
{ the text of a message without Delphi's "[Kind] File(Line): " }
function CiMessageBody(const Text: string): string;
{ the runs' tests as a JUnit XML file; Name: its suites' name }
procedure WriteJUnit(const FileName, Name: string; Runs: TList);
{ the runs' coverage as a Cobertura XML file, the paths relative to BaseDir }
procedure WriteCobertura(const FileName, BaseDir: string; Runs: TList);

implementation

uses
  Windows, SysUtils, SdFileNames;

var
  ConsoleOut, ConsoleErr: Boolean;      // the handles are consoles: their code page set to UTF-8

constructor TCiTestRun.Create(const AProjectFile: string);
begin
  inherited Create;
  ProjectFile := AProjectFile;
  Model := TSdTestModel.Create;
  Coverage := TList.Create;
end;

destructor TCiTestRun.Destroy;
var
  I: Integer;
begin
  for I := 0 to Coverage.Count - 1 do TObject(Coverage[I]).Free;
  Coverage.Free;
  Model.Free;
  inherited Destroy;
end;

procedure TCiTestRun.Counts(out Total, Failed, Errors, Skipped: Integer);
var
  L: TList;
  I: Integer;
begin
  Total := 0;
  Failed := 0;
  Errors := 0;
  Skipped := 0;
  if Project = nil then Exit;
  L := TList.Create;
  try
    Project.Tests(L);
    Total := L.Count;
    for I := 0 to L.Count - 1 do
      case TSdTestNode(L[I]).State of
        tsFailed: Inc(Failed);
        tsError: Inc(Errors);
        tsNone, tsMissing, tsQueued, tsRunning: Inc(Skipped);
      end;
  finally
    L.Free;
  end;
end;

procedure CiWrite(const S: string; ErrorOutput: Boolean);
var
  H: THandle;
  Line: string;
  Written: DWORD;
begin
  if ErrorOutput then H := GetStdHandle(STD_ERROR_HANDLE) else H := GetStdHandle(STD_OUTPUT_HANDLE);
  if (H = 0) or (H = INVALID_HANDLE_VALUE) then Exit;
  Line := S + #13#10;
  WriteFile(H, Line[1], Length(Line), Written, nil);
end;

function CiMessageBody(const Text: string): string;
var
  I: Integer;
begin
  Result := Text;
  if (Result <> '') and (Result[1] = '[') then
  begin
    I := Pos('] ', Result);
    if I > 0 then Result := Copy(Result, I + 2, MaxInt);
  end;
  { "File.pas(24): text": the place goes, the text stays (a message without a place keeps its text) }
  I := Pos('): ', Result);
  if (I > 0) and (Pos('(', Copy(Result, 1, I)) > 0) and (Pos(' ', Copy(Result, 1, Pos('(', Result))) = 0) then
    Result := Copy(Result, I + 3, MaxInt);
end;

{ a GitHub Actions command's data (Prop: a property's value, where ':' and ',' end it too) }
function GitHubEscape(const S: string; Prop: Boolean): string;
begin
  Result := StringReplace(S, '%', '%25', [rfReplaceAll]);
  Result := StringReplace(Result, #13, '%0D', [rfReplaceAll]);
  Result := StringReplace(Result, #10, '%0A', [rfReplaceAll]);
  if Prop then
  begin
    Result := StringReplace(Result, ':', '%3A', [rfReplaceAll]);
    Result := StringReplace(Result, ',', '%2C', [rfReplaceAll]);
  end;
end;

{ FileName relative to the current folder when it lies under it (GitHub's annotations want the repository's paths), with
  forward slashes for GitHub }
function WorkspacePath(const FileName: string): string;
var
  Base: string;
begin
  Base := GetEnvironmentVariable('GITHUB_WORKSPACE');
  if Base = '' then Base := GetCurrentDir;
  Base := IncludeTrailingPathDelimiter(Base);
  if SameText(Copy(FileName, 1, Length(Base)), Base) then Result := Copy(FileName, Length(Base) + 1, MaxInt)
  else Result := FileName;
  Result := StringReplace(Result, '\', '/', [rfReplaceAll]);
end;

function CiMessage(Format: TCiFormat; Kind: TMsgKind; const FileName: string; Line, Col: Integer;
  const Text: string): string;
const
  KindTexts: array[TMsgKind] of string = ('', 'Hint', 'Warning', 'Error', 'Fatal Error');
  MsBuildKinds: array[TMsgKind] of string = ('message', 'message', 'warning', 'error', 'error');
  GitHubKinds: array[TMsgKind] of string = ('notice', 'notice', 'warning', 'error', 'error');
var
  Place: string;
begin
  case Format of
    cfMsBuild:
      begin
        if FileName = '' then Place := 'd6build'
        else if Line <= 0 then Place := FileName
        else if Col > 0 then Place := SysUtils.Format('%s(%d,%d)', [FileName, Line, Col])
        else Place := SysUtils.Format('%s(%d)', [FileName, Line]);
        Result := SysUtils.Format('%s: %s D6: %s', [Place, MsBuildKinds[Kind], Text]);
      end;
    cfGitHub:
      begin
        Result := '::' + GitHubKinds[Kind];
        Place := '';
        if FileName <> '' then
        begin
          Place := 'file=' + GitHubEscape(WorkspacePath(FileName), True);
          if Line > 0 then Place := Place + ',line=' + IntToStr(Line);
          if Col > 0 then Place := Place + ',col=' + IntToStr(Col);
        end;
        if Place <> '' then Result := Result + ' ' + Place;
        Result := Result + '::' + GitHubEscape(Text, False);
      end;
  else
    begin
      Result := '';
      if KindTexts[Kind] <> '' then Result := '[' + KindTexts[Kind] + '] ';
      if FileName <> '' then
      begin
        Result := Result + ExtractFileName(FileName);
        if Line > 0 then Result := Result + '(' + IntToStr(Line) + ')';
        Result := Result + ': ';
      end;
      Result := Result + Text;
    end;
  end;
end;

function CiCompilerMessage(Format: TCiFormat; M: TCompilerMessage): string;
begin
  if Format = cfText then Result := M.Text
  else Result := CiMessage(Format, M.Kind, M.FileName, M.Line, M.Column, CiMessageBody(M.Text));
end;

{ ---------------------------------------------------------------- XML }

{ S as XML text: the markup characters as entities, the control characters XML does not allow left out (S is
  UTF-8, as the file) }
function Xml(const S: string): string;
var
  I: Integer;
  C: Char;
begin
  Result := '';
  for I := 1 to Length(S) do
  begin
    C := S[I];
    case C of
      '&': Result := Result + '&amp;';
      '<': Result := Result + '&lt;';
      '>': Result := Result + '&gt;';
      '"': Result := Result + '&quot;';
      #9, #10, #13: Result := Result + '&#' + IntToStr(Ord(C)) + ';';
      #0 .. #8, #11, #12, #14 .. #31: ;
    else
      Result := Result + C;
    end;
  end;
end;

function Num(const Value: Double): string;
var
  OldDecimal, OldThousand: Char;
begin
  OldDecimal := DecimalSeparator;
  OldThousand := ThousandSeparator;
  try
    DecimalSeparator := '.';
    ThousandSeparator := #0;
    Result := FormatFloat('0.###', Value);
  finally
    DecimalSeparator := OldDecimal;
    ThousandSeparator := OldThousand;
  end;
end;

function Rate(Part, Whole: Integer): string;
begin
  if Whole = 0 then Result := '1' else Result := Num(Part / Whole);
end;

procedure SaveText(const FileName: string; L: TStrings);
var
  Dir: string;
begin
  Dir := ExtractFilePath(ExpandFileName(FileName));
  if Dir <> '' then ForceDirectories(Dir);
  WriteFileU(ExpandFileName(FileName), L.Text);
end;

procedure WriteJUnit(const FileName, Name: string; Runs: TList);
var
  L, Tests: TStringList;
  Nodes: TList;
  I, J, Total, Failed, Errors, Skipped, AllTotal, AllFailed, AllErrors, AllSkipped: Integer;
  R: TCiTestRun;
  T: TSdTestNode;
  ClassName, Detail, Attrs: string;
  AllSeconds: Double;
begin
  L := TStringList.Create;
  Tests := TStringList.Create;
  Nodes := TList.Create;
  try
    AllTotal := 0;
    AllFailed := 0;
    AllErrors := 0;
    AllSkipped := 0;
    AllSeconds := 0;
    for I := 0 to Runs.Count - 1 do
    begin
      R := TCiTestRun(Runs[I]);
      R.Counts(Total, Failed, Errors, Skipped);
      { a host that did not run, or ended early, is one more test in error: the suite is not silently green }
      if R.Problem <> '' then
      begin
        Inc(Total);
        Inc(Errors);
      end;
      Inc(AllTotal, Total);
      Inc(AllFailed, Failed);
      Inc(AllErrors, Errors);
      Inc(AllSkipped, Skipped);
      AllSeconds := AllSeconds + R.Seconds;
      Tests.Add(Format('  <testsuite name="%s" tests="%d" failures="%d" errors="%d" skipped="%d" time="%s">',
        [Xml(ExtractFileName(R.ProjectFile)), Total, Failed, Errors, Skipped, Num(R.Seconds)]));
      if R.Problem <> '' then
        Tests.Add(Format('    <testcase classname="%s" name="(test host)" time="0"><error message="%s"/></testcase>',
          [Xml(ChangeFileExt(ExtractFileName(R.ProjectFile), '')), Xml(R.Problem)]));
      Nodes.Clear;
      if R.Project <> nil then R.Project.Tests(Nodes);
      for J := 0 to Nodes.Count - 1 do
      begin
        T := TSdTestNode(Nodes[J]);
        { Unit.TClass: the test's full name without the method }
        ClassName := T.FullName;
        if Pos('.', ClassName) > 0 then
          ClassName := Copy(ClassName, 1, Length(ClassName) - Length(T.Name) - 1);
        Attrs := Format('classname="%s" name="%s" time="%s"', [Xml(ClassName), Xml(T.Name), Num(T.Ms / 1000)]);
        if T.FileName <> '' then Attrs := Attrs + Format(' file="%s"', [Xml(WorkspacePath(T.FileName))]);
        if T.Line > 0 then Attrs := Attrs + Format(' line="%d"', [T.Line]);
        Detail := T.Message;
        if T.FailFile <> '' then Detail := Detail + Format(#13#10'at %s, line %d', [T.FailFile, T.FailLine]);
        case T.State of
          tsFailed:
            Tests.Add(Format('    <testcase %s><failure message="%s" type="%s">%s</failure></testcase>',
              [Attrs, Xml(T.Message), Xml(T.ErrorClass), Xml(Detail)]));
          tsError:
            Tests.Add(Format('    <testcase %s><error message="%s" type="%s">%s</error></testcase>',
              [Attrs, Xml(T.Message), Xml(T.ErrorClass), Xml(Detail)]));
          tsPassed:
            Tests.Add(Format('    <testcase %s/>', [Attrs]));
        else
          Tests.Add(Format('    <testcase %s><skipped message="%s"/></testcase>', [Attrs, Xml(TestStateText(T.State))]));
        end;
      end;
      Tests.Add('  </testsuite>');
    end;
    L.Add('<?xml version="1.0" encoding="UTF-8"?>');
    L.Add(Format('<testsuites name="%s" tests="%d" failures="%d" errors="%d" skipped="%d" time="%s">',
      [Xml(Name), AllTotal, AllFailed, AllErrors, AllSkipped, Num(AllSeconds)]));
    L.AddStrings(Tests);
    L.Add('</testsuites>');
    SaveText(FileName, L);
  finally
    Nodes.Free;
    Tests.Free;
    L.Free;
  end;
end;

procedure WriteCobertura(const FileName, BaseDir: string; Runs: TList);
var
  L, Classes: TStringList;
  I, J, K, N, Valid, Covered, AllValid, AllCovered: Integer;
  R: TCiTestRun;
  C: TSdFileCoverage;
  Base, Path: string;
  UnixMs: Int64;
  Utc: TSystemTime;
begin
  L := TStringList.Create;
  Classes := TStringList.Create;
  try
    Base := IncludeTrailingPathDelimiter(ExpandFileName(BaseDir));
    AllValid := 0;
    AllCovered := 0;
    for I := 0 to Runs.Count - 1 do
    begin
      R := TCiTestRun(Runs[I]);
      Valid := 0;
      Covered := 0;
      for J := 0 to R.Coverage.Count - 1 do
      begin
        C := TSdFileCoverage(R.Coverage[J]);
        Inc(Valid, C.Total);
        Inc(Covered, C.RunCount);
      end;
      Inc(AllValid, Valid);
      Inc(AllCovered, Covered);
      Classes.Add(Format('    <package name="%s" line-rate="%s" branch-rate="0" complexity="0">',
        [Xml(ChangeFileExt(ExtractFileName(R.ProjectFile), '')), Rate(Covered, Valid)]));
      Classes.Add('      <classes>');
      for J := 0 to R.Coverage.Count - 1 do
      begin
        C := TSdFileCoverage(R.Coverage[J]);
        Path := C.FileName;
        if SameText(Copy(Path, 1, Length(Base)), Base) then Path := Copy(Path, Length(Base) + 1, MaxInt);
        Path := StringReplace(Path, '\', '/', [rfReplaceAll]);
        Classes.Add(Format('        <class name="%s" filename="%s" line-rate="%s" branch-rate="0" complexity="0">',
          [Xml(ChangeFileExt(ExtractFileName(C.FileName), '')), Xml(Path), Rate(C.RunCount, C.Total)]));
        Classes.Add('          <methods>');
        for K := 0 to High(C.Routines) do
          Classes.Add(Format('            <method name="%s" signature="" line-rate="%s" branch-rate="0" ' +
            'complexity="0"><lines/></method>', [Xml(C.Routines[K].Name), Rate(C.Routines[K].Run, C.Routines[K].Total)]));
        Classes.Add('          </methods>');
        Classes.Add('          <lines>');
        for K := 0 to High(C.LineNos) do
        begin
          if C.LineRun[K] then N := 1 else N := 0;
          Classes.Add(Format('            <line number="%d" hits="%d" branch="false"/>', [C.LineNos[K], N]));
        end;
        Classes.Add('          </lines>');
        Classes.Add('        </class>');
      end;
      Classes.Add('      </classes>');
      Classes.Add('    </package>');
    end;
    GetSystemTime(Utc);
    UnixMs := Round((SystemTimeToDateTime(Utc) - EncodeDate(1970, 1, 1)) * 86400000);
    L.Add('<?xml version="1.0" encoding="UTF-8"?>');
    L.Add('<!DOCTYPE coverage SYSTEM "http://cobertura.sourceforge.net/xml/coverage-04.dtd">');
    L.Add(Format('<coverage line-rate="%s" branch-rate="0" lines-covered="%d" lines-valid="%d" branches-covered="0" ' +
      'branches-valid="0" complexity="0" version="d6build" timestamp="%d">', [Rate(AllCovered, AllValid), AllCovered,
      AllValid, UnixMs]));
    L.Add('  <sources>');
    L.Add(Format('    <source>%s</source>', [Xml(ExcludeTrailingPathDelimiter(Base))]));
    L.Add('  </sources>');
    L.Add('  <packages>');
    L.AddStrings(Classes);
    L.Add('  </packages>');
    L.Add('</coverage>');
    SaveText(FileName, L);
  finally
    Classes.Free;
    L.Free;
  end;
end;

{ the console shows UTF-8 (the program's own text is UTF-8: its manifest); a redirected output gets the bytes as they
  are }
procedure UseUtf8Console;
var
  Mode: DWORD;
begin
  ConsoleOut := GetConsoleMode(GetStdHandle(STD_OUTPUT_HANDLE), Mode);
  ConsoleErr := GetConsoleMode(GetStdHandle(STD_ERROR_HANDLE), Mode);
  if ConsoleOut or ConsoleErr then SetConsoleOutputCP(CP_UTF8);
end;

initialization
  UseUtf8Console;
end.
