{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

{ The IDE experts' access to the IDE through Delphi 6's Open Tools API (source\experts\kit: the AI
  harness's unit AiIde, the Git expert's GitIde) - standard ToolsAPI only, so it works in D6
  Studio and in Delphi 6's own IDE: projects, open modules, editor buffers (read with
  IOTAEditReader, changed with an undoable IOTAEditWriter), the state of the code editor. Call it
  in the IDE's main thread.
  Editor text is in the IDE's code page (UTF-8 in D6 Studio's UTF-8 mode); buffer positions are
  0-based offsets into that text, as the reader and the writer count them. RAD Studio's reader and
  writer take the buffer in UTF-8 and count its bytes: there the text is the IDE's UTF-16 and the
  positions count its characters, converted where the buffer is read or written (KitBufferPos,
  KitTextPos).
  Also an expert's self-test in the IDE: TKitSelfTest.
  The unit (interface: uses Windows, SysUtils, Classes, Forms, ExtCtrls, Menus, ToolsAPI and the expert's
  text unit of KitText.inc) includes this file in its interface with KIT_INTERFACE defined and again in its
  implementation, whose uses name Messages, StdCtrls, ComCtrls, CommCtrl, ImgList, ActnList and the expert's unit of KitUI.inc (the
  theme's switch of the self-test). }

{$IFDEF KIT_INTERFACE}

function ModuleServices: IOTAModuleServices;
function EditorServices: IOTAEditorServices;
function IdeName: string;

const
  { the Git expert's settings key under the IDE's (KitIdeRegKey): its git.exe, which the AI harness's git tools use
    too }
  KitGitSubKey = 'Git';

{ SubKey under the IDE's registry key (IOTAServices.GetBaseRegistryKey, without its leading backslash; Fallback
  where the IDE gives none), for KitReadRegString / KitWriteRegString }
function KitIdeRegKey(const SubKey, Fallback: string): string;

{ the IDE's action Name - Delphi 6's component names, which D6 Studio's actions have too (RunRunCommand ...); nil when
  the IDE has none of that name }
function KitIdeAction(const Name: string): TBasicAction;
{ the IDE's messages go on for Ms: a timer of the IDE's or the expert's fires, a window shown paints }
procedure KitPause(Ms: Cardinal);

function ProjectGroup: IOTAProjectGroup;
{ M is a project, not a project group (RAD Studio's group is an IOTAProject too), as P }
function KitAsProject(M: IOTAModule; out P: IOTAProject): Boolean;
function ActiveProject: IOTAProject;
function ProjectFolder(P: IOTAProject): string;
{ the project's source file (.dpr, .dpk): its FileName in Delphi 6; RAD Studio's FileName is its .dproj, and the source
  is the one of its files with the extension of a project file (else the .dpr or .dpk of that name); '' for nil }
function KitProjectFile(P: IOTAProject): string;
{ the file a project keeps its options in beside ProjectFile (its .dpr / .dpk): Delphi 6's .dof, RAD Studio's .dproj }
function KitProjectOptionsFile(const ProjectFile: string): string;
{ the project file first, then the files of its modules }
procedure ProjectFiles(P: IOTAProject; L: TStrings);

function FindModuleOf(const FileName: string): IOTAModule;
{ the file of module M's editor Index; '' when the IDE gives no editor there (Delphi 6's may not) }
function KitEditorFile(M: IOTAModule; Index: Integer): string;
function SourceEditorOf(Module: IOTAModule; const FileName: string): IOTASourceEditor;
function FormEditorOf(Module: IOTAModule): IOTAFormEditor;
{ the source editor of an open file; nil when it is not open }
function FindSourceEditor(const FileName: string): IOTASourceEditor;
{ the file opened in the IDE when it is not open yet (KitOpenFile); nil when it cannot be }
function OpenSourceEditor(const FileName: string): IOTASourceEditor;
{ a file opened in the IDE as its text and shown: a project, package or project group file through a
  module creator of the existing file, owned by no project (a module of its text in Delphi 6's IDE
  too) - IOTAActionServices.OpenFile opens those as projects, in a group of their own -, any other
  file with OpenFile; False: not opened }
function KitOpenFile(const FileName: string): Boolean;
{ a creator's source Text as the IDE takes it (IOTAFile) }
function KitSourceFile(const Text: string): IOTAFile;
{ a project, package or project group file (.dpr, .dpk, .bpg) }
function KitIsProjectFile(const FileName: string): Boolean;
{ the files open in the IDE; Objects[i] <> nil when the file's module has unsaved changes (its
  text or its form) }
procedure OpenFiles(L: TStrings);
{ the files open in the IDE whose module has unsaved changes }
procedure ModifiedFiles(L: TStrings);
{ one of the module's editors (its text, its form) has unsaved changes }
function ModuleModified(M: IOTAModule): Boolean;
{ the module's files (its text, its form) read again from disk, what it holds unsaved dropped: Delphi 6's
  IOTAActionServices.ReloadFile; RAD Studio's reads the text alone there, its IOTAModule.Refresh reads the form too }
procedure KitReloadModule(M: IOTAModule);

function EditorText(E: IOTASourceEditor): string;
{ replaces the text from StartPos up to EndPos (0-based offsets) with Text, undoable }
procedure ReplaceText(E: IOTASourceEditor; StartPos, EndPos: Integer; const Text: string);
{ several replacements in one undoable writer: Starts / Ends / Texts sorted by position }
procedure ReplaceTexts(E: IOTASourceEditor; Starts, Ends: array of Integer; Texts: TStrings);

{ a file's text as UTF-8: from its editor when the file is open (Modified: it has unsaved
  changes), else from disk }
function ReadFileUtf8(const FileName: string; out FromEditor, Modified: Boolean): string;
{ shows the file in the code editor with the cursor at Line, Column (1-based) }
procedure ShowFileAt(const FileName: string; Line, Column: Integer);
function TopView: IOTAEditView;
{ the offset of the cursor of View }
function CursorOffset(View: IOTAEditView): Integer;
{ the code editor's selection as a range that can be replaced: a visible stream block (the
  usual selection, inclusive or not), its offsets and text; False for no selection and for line
  and column blocks }
function SelectionOf(View: IOTAEditView; out StartPos, EndPos: Integer; out Text: string): Boolean;
{ the text of the code editor's visible selection, whatever its kind; '' when there is none }
function SelectedText(View: IOTAEditView): string;

type
  { an expert's self-test in the IDE, made by a menu command: it runs (Run) from a timer, so that
    the command returns at once. Its environment variables share a prefix: <Prefix>_LOG names the
    log (none: no log), <Prefix>_DIR the scratch folder (Dir, with a backslash), <Prefix>_DIALOGS
    asks for the pictures. The log gets PASS or FAIL for each check, an exception that ends the run
    as FAIL exception with its code address (KitAddrInfo: the package's map names the routine), and
    DONE passed=N failed=M. With <Prefix>_DIALOGS set it then gets ready for pictures
    (PrepareForPictures), writes PICTURES, shows every dialog of the expert in turn (ShowDialogs:
    each modal - the test that started it takes its picture and closes it) and writes DIALOGS.
    With <Prefix>_START set (a script runs it in Delphi 6's IDE, where nobody answers) the IDE's
    message boxes are answered while it runs: one whose text holds an expected one (Expect) with
    its answer and a line BOX <its text>, another with Yes, OK or Cancel and a FAIL line }
  TKitSelfTest = class
  private
    FTimer: TTimer;
    FPictures: Boolean;
    FViews: Boolean;
    FWatchdog: TTimer;
    FBoxes: TStringList;
    procedure Tick(Sender: TObject);
    procedure ShowForPictures;
    procedure WatchdogTick(Sender: TObject);
    function WaitPicture(const Name: string): Boolean;
  protected
    FLog: string;
    FDir: string;
    FPassed: Integer;
    FFailed: Integer;
    procedure Run; virtual; abstract;
    { what the pictures show, made ready: data in the views (the base: nothing) }
    procedure PrepareForPictures; virtual;
    { with <Prefix>_VIEWS set, after the first pictures: the views in other states, each named for its picture by
      ViewPicture (the base: none) }
    procedure ShowViews; virtual;
    { VIEW Name said, the views shown as they are now, and waited for until their picture is taken (the taker writes
      the file of the log's name with .Name after it); False: none came within 20 s }
    function ViewPicture(const Name: string): Boolean;
    { every dialog of the expert, one after the other, each with sample values: an expert's self-test
      names them all, a new dialog too }
    procedure ShowDialogs; virtual; abstract;
    { after the DONE line and the pictures: nothing }
    procedure Finished; virtual;
    procedure Say(const S: string);
    { PASS Name, else FAIL Name: Detail - its lines joined by ' | ', at most 1500 characters; Cond }
    function Check(Cond: Boolean; const Name: string; const Detail: string = ''): Boolean;
    { a message box of the IDE's whose text holds Text is answered with Answer (mrOk ...) }
    procedure Expect(const Text: string; Answer: Integer);
    { RAD Studio's IDE: its theme switched to the other one (dark after light, light after dark) as a user does it -
      Tools | Options, its Theme Manager page, Save - and back again, Forms (the expert's views, shown) checked each
      time: the form in the theme's style and its tool bars in its colour (KitThemeMisses), their icons made again for it. Nothing in an IDE
      without themes (Delphi 6's, D6 Studio) }
    procedure CheckThemeSwitch(const Forms: array of TCustomForm);
    { RAD Studio's IDE, which has no place saved for the expert's views (a scratch copy of its key): Forms, floating, at
      their designed size (KitDesignSize) and centred on the IDE's main window (KitCentredOnIde, as KitPlaceNewView puts them). Nothing in an IDE
      without themes (Delphi 6's, D6 Studio) }
    procedure CheckNewViewPlaces(const Forms: array of TCustomForm);
    { the theme Theme ('Dark', 'Light' ...) chosen through Tools | Options' Theme Manager page: True when it is then
      the IDE's }
    function SwitchTheme(const Theme: string): Boolean;
  public
    constructor Create(const Prefix: string);
    destructor Destroy; override;
  end;

  { Start called once the IDE's main window has been visible for four seconds (at most a minute after it was made):
    the IDE has opened its desktop by then - a self-test that starts itself (<Prefix>_START, a script runs the IDE) }
  TKitStarter = class
  private
    FTimer: TTimer;
    FStart: TProcedure;
    FTicks, FReady: Integer;
    procedure Tick(Sender: TObject);
  public
    constructor Create(Start: TProcedure);
    destructor Destroy; override;
  end;

{$ELSE}

function ModuleServices: IOTAModuleServices;
begin
  Result := BorlandIDEServices as IOTAModuleServices;
end;

function EditorServices: IOTAEditorServices;
begin
  Result := BorlandIDEServices as IOTAEditorServices;
end;

function IdeName: string;
begin
  Result := Application.Title;
  if Result = '' then Result := 'the Delphi IDE';
end;

function KitIdeRegKey(const SubKey, Fallback: string): string;
begin
  Result := '';
  if BorlandIDEServices <> nil then Result := (BorlandIDEServices as IOTAServices).GetBaseRegistryKey;
  if Result = '' then Result := Fallback;
  if (Result <> '') and (Result[1] = '\') then Delete(Result, 1, 1);
  Result := IncludeTrailingPathDelimiter(Result) + SubKey;
end;

function KitIdeAction(const Name: string): TBasicAction;
var
  L: TCustomActionList;
  I: Integer;
begin
  Result := nil;
  try
    L := (BorlandIDEServices as INTAServices).ActionList;
  except
    Exit;
  end;
  if L = nil then Exit;
  for I := 0 to L.ActionCount - 1 do
    if SameText(L.Actions[I].Name, Name) then
    begin
      Result := L.Actions[I];
      Exit;
    end;
end;

function ProjectGroup: IOTAProjectGroup;
var
  S: IOTAModuleServices;
  I: Integer;
begin
  Result := nil;
  S := ModuleServices;
  for I := 0 to S.ModuleCount - 1 do
    if Supports(S.Modules[I], IOTAProjectGroup, Result) then Exit;
end;

function KitAsProject(M: IOTAModule; out P: IOTAProject): Boolean;
begin
  Result := Supports(M, IOTAProject, P) and not Supports(M, IOTAProjectGroup);
  if not Result then P := nil;
end;

{ RAD Studio's own answer first; then the group's active project, else its first; else an open project of no group }
function ActiveProject: IOTAProject;
var
  G: IOTAProjectGroup;
  S: IOTAModuleServices;
  I: Integer;
begin
  {$IFDEF UNICODE}
  if KitAsProject(ModuleServices.GetActiveProject, Result) then Exit;
  {$ENDIF}
  G := ProjectGroup;
  if G <> nil then
  begin
    if KitAsProject(G.ActiveProject, Result) then Exit;
    if (G.ProjectCount > 0) and KitAsProject(G.Projects[0], Result) then Exit;
  end;
  S := ModuleServices;
  for I := 0 to S.ModuleCount - 1 do
    if KitAsProject(S.Modules[I], Result) then Exit;
  Result := nil;
end;

function ProjectFolder(P: IOTAProject): string;
begin
  if P = nil then Result := '' else Result := ExtractFilePath(P.FileName);
end;

function KitProjectFile(P: IOTAProject): string;
{$IFDEF UNICODE}
var
  I: Integer;
  F, Ext: string;
{$ENDIF}
begin
  if P = nil then
  begin
    Result := '';
    Exit;
  end;
  Result := P.FileName;
  {$IFDEF UNICODE}
  if not SameText(ExtractFileExt(Result), '.dproj') then Exit;
  for I := 0 to P.GetModuleFileCount - 1 do
  begin
    F := KitEditorFile(P, I);
    Ext := LowerCase(ExtractFileExt(F));
    if (Ext = '.dpr') or (Ext = '.dpk') then
    begin
      Result := F;
      Exit;
    end;
  end;
  if FileExists(ChangeFileExt(Result, '.dpk')) and not FileExists(ChangeFileExt(Result, '.dpr')) then
    Result := ChangeFileExt(Result, '.dpk')
  else
    Result := ChangeFileExt(Result, '.dpr');
  {$ENDIF}
end;

function KitProjectOptionsFile(const ProjectFile: string): string;
begin
  Result := ChangeFileExt(ProjectFile, {$IFDEF UNICODE}'.dproj'{$ELSE}'.dof'{$ENDIF});
end;

procedure ProjectFiles(P: IOTAProject; L: TStrings);
var
  I: Integer;
  F: string;
begin
  if P = nil then Exit;
  L.Add(KitProjectFile(P));
  for I := 0 to P.GetModuleCount - 1 do
  begin
    F := P.GetModule(I).FileName;
    if (F <> '') and (L.IndexOf(F) < 0) then L.Add(F);
  end;
end;

function FindModuleOf(const FileName: string): IOTAModule;
var
  S: IOTAModuleServices;
  I, J: Integer;
  M: IOTAModule;
begin
  Result := nil;
  if FileName = '' then Exit;
  S := ModuleServices;
  for I := 0 to S.ModuleCount - 1 do
  begin
    M := S.Modules[I];
    if SameText(M.FileName, FileName) then
    begin
      Result := M;
      Exit;
    end;
    for J := 0 to M.GetModuleFileCount - 1 do
      if SameText(KitEditorFile(M, J), FileName) then
      begin
        Result := M;
        Exit;
      end;
  end;
end;

function KitEditorFile(M: IOTAModule; Index: Integer): string;
var
  E: IOTAEditor;
begin
  E := M.GetModuleFileEditor(Index);
  if E = nil then Result := '' else Result := E.FileName;
end;

function SourceEditorOf(Module: IOTAModule; const FileName: string): IOTASourceEditor;
var
  I: Integer;
  E: IOTASourceEditor;
  First: IOTASourceEditor;
begin
  Result := nil;
  First := nil;
  if Module = nil then Exit;
  for I := 0 to Module.GetModuleFileCount - 1 do
    if Supports(Module.GetModuleFileEditor(I), IOTASourceEditor, E) then
    begin
      if (FileName <> '') and SameText(E.FileName, FileName) then
      begin
        Result := E;
        Exit;
      end;
      if First = nil then First := E;
    end;
  if FileName = '' then Result := First
  else if (First <> nil) and SameText(ExtractFileExt(FileName), ExtractFileExt(First.FileName)) and
    SameText(Module.FileName, FileName) then Result := First;
end;

function FormEditorOf(Module: IOTAModule): IOTAFormEditor;
var
  I: Integer;
begin
  Result := nil;
  if Module = nil then Exit;
  for I := 0 to Module.GetModuleFileCount - 1 do
    if Supports(Module.GetModuleFileEditor(I), IOTAFormEditor, Result) then Exit;
  Result := nil;
end;

function FindSourceEditor(const FileName: string): IOTASourceEditor;
begin
  Result := SourceEditorOf(FindModuleOf(FileName), FileName);
end;

function OpenSourceEditor(const FileName: string): IOTASourceEditor;
begin
  Result := FindSourceEditor(FileName);
  if Result <> nil then Exit;
  if not FileExists(FileName) then Exit;
  KitOpenFile(FileName);
  Result := FindSourceEditor(FileName);
end;

type
  { a creator's text (IOTAFile): its age the file's }
  TKitFile = class(TInterfacedObject, IOTAFile)
  private
    FSource: string;
    FAge: TDateTime;
  public
    constructor Create(const ASource: string; AAge: TDateTime);
    function GetSource: string;
    function GetAge: TDateTime;
  end;

  { a module creator of an existing file: the IDE opens it as a module of its text, shown, in no
    project. The text is the creator's: Delphi 6 shows a text creator's existing file with the text
    NewImplSource gives and does not read the file - with none, an empty module }
  TKitFileCreator = class(TInterfacedObject, IOTACreator, IOTAModuleCreator)
  private
    FFileName: string;
  public
    constructor Create(const AFileName: string);
    function GetCreatorType: string;
    function GetExisting: Boolean;
    function GetFileSystem: string;
    function GetOwner: IOTAModule;
    function GetUnnamed: Boolean;
    function GetAncestorName: string;
    function GetImplFileName: string;
    function GetIntfFileName: string;
    function GetFormName: string;
    function GetMainForm: Boolean;
    function GetShowForm: Boolean;
    function GetShowSource: Boolean;
    function NewFormFile(const FormIdent, AncestorIdent: string): IOTAFile;
    function NewImplSource(const ModuleIdent, FormIdent, AncestorIdent: string): IOTAFile;
    function NewIntfSource(const ModuleIdent, FormIdent, AncestorIdent: string): IOTAFile;
    procedure FormCreated(const FormEditor: IOTAFormEditor);
  end;

constructor TKitFile.Create(const ASource: string; AAge: TDateTime);
begin
  inherited Create;
  FSource := ASource;
  FAge := AAge;
end;

function TKitFile.GetSource: string;
begin
  Result := FSource;
end;

function TKitFile.GetAge: TDateTime;
begin
  Result := FAge;
end;

constructor TKitFileCreator.Create(const AFileName: string);
begin
  inherited Create;
  FFileName := AFileName;
end;

function TKitFileCreator.GetCreatorType: string; begin Result := sText; end;
function TKitFileCreator.GetExisting: Boolean; begin Result := True; end;
function TKitFileCreator.GetFileSystem: string; begin Result := ''; end;
function TKitFileCreator.GetOwner: IOTAModule; begin Result := nil; end;
function TKitFileCreator.GetUnnamed: Boolean; begin Result := False; end;
function TKitFileCreator.GetAncestorName: string; begin Result := ''; end;
function TKitFileCreator.GetImplFileName: string; begin Result := FFileName; end;
function TKitFileCreator.GetIntfFileName: string; begin Result := ''; end;
function TKitFileCreator.GetFormName: string; begin Result := ''; end;
function TKitFileCreator.GetMainForm: Boolean; begin Result := False; end;
function TKitFileCreator.GetShowForm: Boolean; begin Result := False; end;
function TKitFileCreator.GetShowSource: Boolean; begin Result := True; end;
function TKitFileCreator.NewFormFile(const FormIdent, AncestorIdent: string): IOTAFile; begin Result := nil; end;
{ the file's text as an IDE string (nil when it cannot be read) }
function TKitFileCreator.NewImplSource(const ModuleIdent, FormIdent, AncestorIdent: string): IOTAFile;
var
  E: TKitFileEncoding;
  Text: string;
  Age: Integer;
begin
  Result := nil;
  try
    Text := Utf8ToIde(ReadTextFile(FFileName, E));
  except
    on Exception do Exit;
  end;
  Age := KitFileAge(FFileName);
  if Age = -1 then Result := TKitFile.Create(Text, -1)
  else Result := TKitFile.Create(Text, FileDateToDateTime(Age));

end;

function TKitFileCreator.NewIntfSource(const ModuleIdent, FormIdent, AncestorIdent: string): IOTAFile;
begin
  Result := nil;
end;

procedure TKitFileCreator.FormCreated(const FormEditor: IOTAFormEditor); begin end;

function KitSourceFile(const Text: string): IOTAFile;
begin
  Result := TKitFile.Create(Text, -1);
end;

function KitIsProjectFile(const FileName: string): Boolean;
var
  Ext: string;
begin
  Ext := LowerCase(ExtractFileExt(FileName));
  Result := (Ext = '.dpr') or (Ext = '.dpk') or (Ext = '.bpg');
end;

function KitOpenFile(const FileName: string): Boolean;
begin
  if KitIsProjectFile(FileName) then
    Result := ModuleServices.CreateModule(TKitFileCreator.Create(FileName)) <> nil
  else
    Result := (BorlandIDEServices as IOTAActionServices).OpenFile(FileName);
end;

function ModuleModified(M: IOTAModule): Boolean;
var
  J: Integer;
  E: IOTAEditor;
begin
  Result := False;
  if M = nil then Exit;
  for J := 0 to M.GetModuleFileCount - 1 do
  begin
    { Delphi 6's IDE may give no editor for an index }
    E := M.GetModuleFileEditor(J);
    if (E <> nil) and E.Modified then
    begin
      Result := True;
      Exit;
    end;
  end;
end;

procedure KitReloadModule(M: IOTAModule);
begin
  if M = nil then Exit;
  {$IFDEF UNICODE}
  M.Refresh(True);
  {$ELSE}
  (BorlandIDEServices as IOTAActionServices).ReloadFile(M.FileName);
  {$ENDIF}
end;

procedure OpenFiles(L: TStrings);
var
  S: IOTAModuleServices;
  I, J: Integer;
  M: IOTAModule;
  SE: IOTASourceEditor;
  Changed: Boolean;
begin
  S := ModuleServices;
  for I := 0 to S.ModuleCount - 1 do
  begin
    M := S.Modules[I];
    if Supports(M, IOTAProjectGroup) then Continue;
    Changed := ModuleModified(M);
    for J := 0 to M.GetModuleFileCount - 1 do
      if Supports(M.GetModuleFileEditor(J), IOTASourceEditor, SE) and (L.IndexOf(SE.FileName) < 0) then
      begin
        if Changed then L.AddObject(SE.FileName, TObject(1)) else L.Add(SE.FileName);
      end;
  end;
end;

procedure ModifiedFiles(L: TStrings);
var
  All: TStringList;
  I: Integer;
begin
  All := TStringList.Create;
  try
    OpenFiles(All);
    for I := 0 to All.Count - 1 do
      if All.Objects[I] <> nil then L.Add(All[I]);
  finally
    All.Free;
  end;
end;

{ the buffer as the reader gives it, up to Limit bytes (-1: all): the IDE's code page, UTF-8 in RAD Studio - a
  string of bytes there }
function BufferBytes(E: IOTASourceEditor; Limit: Integer): string;
const
  { Delphi 6's edit reader takes the count as 16 bits: 65536 reads nothing, 32768 returns 32768
    whatever the text's length; up to 16384 it reads what is there }
  Chunk = 16384;
var
  R: IOTAEditReader;
  Buf: array[0..Chunk - 1] of AnsiChar;
  N, Pos, Count: Integer;
  B: TKitStringBuilder;
begin
  B := TKitStringBuilder.Create;
  try
    R := E.CreateReader;
    Pos := 0;
    while True do
    begin
      Count := Chunk;
      if (Limit >= 0) and (Limit - Pos < Count) then Count := Limit - Pos;
      if Count <= 0 then Break;
      N := R.GetText(Pos, Buf, Count);
      if N > 0 then B.AppendBytes(@Buf, N);
      Inc(Pos, N);
      if N < Count then Break;
    end;
    R := nil;     // the reader goes before any writer is made
    Result := B.Text;
  finally
    B.Free;
  end;
end;

{$IFDEF UNICODE}
{ the buffer position (UTF-8 bytes) of TextPos, the position in the text (UTF-16 code units); Utf8: the buffer's
  bytes }
function KitBufferPos(const Utf8: string; TextPos: Integer): Integer;
var
  I, Units: Integer;
  B: Byte;
begin
  I := 1;
  Units := 0;
  while (Units < TextPos) and (I <= Length(Utf8)) do
  begin
    B := Ord(Utf8[I]);
    if B < $80 then Inc(I)
    else if B >= $F0 then begin Inc(I, 4); Inc(Units); end     // a surrogate pair in UTF-16
    else if B >= $E0 then Inc(I, 3)
    else if B >= $C0 then Inc(I, 2)
    else Inc(I);
    Inc(Units);
  end;
  if I > Length(Utf8) + 1 then I := Length(Utf8) + 1;
  Result := I - 1;
end;

{ the position in the text (UTF-16 code units) of the buffer position BufPos (UTF-8 bytes) }
function KitTextPos(E: IOTASourceEditor; BufPos: Integer): Integer;
begin
  if BufPos <= 0 then Result := 0
  else Result := Length(Utf8ToWide(BufferBytes(E, BufPos)));
end;
{$ENDIF}

function EditorText(E: IOTASourceEditor): string;
begin
  {$IFDEF UNICODE}
  Result := Utf8ToIde(BufferBytes(E, -1));
  {$ELSE}
  Result := BufferBytes(E, -1);
  {$ENDIF}
end;

procedure ReplaceText(E: IOTASourceEditor; StartPos, EndPos: Integer; const Text: string);
var
  Texts: TStringList;
begin
  Texts := TStringList.Create;
  try
    Texts.Add(Text);
    ReplaceTexts(E, [StartPos], [EndPos], Texts);
  finally
    Texts.Free;
  end;
end;

procedure ReplaceTexts(E: IOTASourceEditor; Starts, Ends: array of Integer; Texts: TStrings);
var
  W: IOTAEditWriter;
  I: Integer;
  {$IFDEF UNICODE}
  Utf8: string;
  {$ENDIF}
begin
  {$IFDEF UNICODE}
  Utf8 := BufferBytes(E, -1);
  for I := Low(Starts) to High(Starts) do
  begin
    Starts[I] := KitBufferPos(Utf8, Starts[I]);
    Ends[I] := KitBufferPos(Utf8, Ends[I]);
  end;
  {$ENDIF}
  W := E.CreateUndoableWriter;
  for I := Low(Starts) to High(Starts) do
  begin
    W.CopyTo(Starts[I]);
    if Ends[I] > Starts[I] then W.DeleteTo(Ends[I]);
    {$IFDEF UNICODE}
    if Texts[I] <> '' then W.Insert(PAnsiChar(KitNarrow(IdeToUtf8(Texts[I]))));
    {$ELSE}
    if Texts[I] <> '' then W.Insert(PChar(Texts[I]));
    {$ENDIF}
  end;
  W := nil;
  E.MarkModified;
end;

function ReadFileUtf8(const FileName: string; out FromEditor, Modified: Boolean): string;
var
  E: IOTASourceEditor;
  Enc: TKitFileEncoding;
begin
  E := FindSourceEditor(FileName);
  FromEditor := E <> nil;
  if FromEditor then
  begin
    Modified := E.Modified;
    Result := IdeToUtf8(EditorText(E));
  end
  else
  begin
    Modified := False;
    if not FileExists(FileName) then raise Exception.CreateFmt('There is no file %s.', [FileName]);
    Result := ReadTextFile(FileName, Enc);
  end;
end;

function TopView: IOTAEditView;
begin
  Result := EditorServices.TopView;
end;

function ViewOf(E: IOTASourceEditor): IOTAEditView;
begin
  Result := nil;
  if (E <> nil) and (E.EditViewCount > 0) then Result := E.EditViews[0];
end;

procedure ShowFileAt(const FileName: string; Line, Column: Integer);
var
  E: IOTASourceEditor;
  V: IOTAEditView;
  P: TOTAEditPos;
begin
  E := OpenSourceEditor(FileName);
  if E = nil then raise Exception.CreateFmt('%s cannot be opened in the editor.', [FileName]);
  E.Show;
  V := ViewOf(E);
  if (V = nil) or (Line < 1) then Exit;
  if Column < 1 then Column := 1;
  P.Line := Line;
  P.Col := Column;
  V.CursorPos := P;
  V.Center(Line, Column);
  V.Paint;
end;

function CursorOffset(View: IOTAEditView): Integer;
var
  EP: TOTAEditPos;
  CP: TOTACharPos;
begin
  EP := View.CursorPos;
  CP.Line := 0;
  CP.CharIndex := 0;
  View.ConvertPos(True, EP, CP);
  Result := View.CharPosToPos(CP);
  {$IFDEF UNICODE}
  Result := KitTextPos(View.Buffer as IOTASourceEditor, Result);
  {$ENDIF}
end;

function SelectedText(View: IOTAEditView): string;
var
  B: IOTAEditBlock;
begin
  Result := '';
  if View = nil then Exit;
  B := View.Block;
  if (B <> nil) and B.IsValid and B.Visible and (B.Size > 0) then Result := B.Text;
end;

function SelectionOf(View: IOTAEditView; out StartPos, EndPos: Integer; out Text: string): Boolean;
var
  B: IOTAEditBlock;
  E: IOTASourceEditor;
begin
  Result := False;
  StartPos := 0;
  EndPos := 0;
  Text := '';
  if View = nil then Exit;
  B := View.Block;
  if (B = nil) or not B.IsValid or not B.Visible or (B.Size = 0) then Exit;
  if not (B.Style in [btNonInclusive, btInclusive]) then Exit;
  if not Supports(View.Buffer, IOTASourceEditor, E) then Exit;
  StartPos := View.CharPosToPos(E.BlockStart);
  EndPos := View.CharPosToPos(E.BlockAfter);
  {$IFDEF UNICODE}
  StartPos := KitTextPos(E, StartPos);
  EndPos := KitTextPos(E, EndPos);
  {$ENDIF}
  if B.Style = btInclusive then Inc(EndPos);
  Text := B.Text;
  Result := EndPos > StartPos;
end;

{ ---------------------------------------------------------------- TKitSelfTest }

constructor TKitSelfTest.Create(const Prefix: string);
begin
  inherited Create;
  FLog := GetEnvironmentVariable(Prefix + '_LOG');
  FDir := IncludeTrailingPathDelimiter(GetEnvironmentVariable(Prefix + '_DIR'));
  FPictures := GetEnvironmentVariable(Prefix + '_DIALOGS') <> '';
  FViews := FPictures and (GetEnvironmentVariable(Prefix + '_VIEWS') <> '');
  FBoxes := TStringList.Create;
  if GetEnvironmentVariable(Prefix + '_START') <> '' then
  begin
    FWatchdog := TTimer.Create(nil);
    FWatchdog.Interval := 500;
    FWatchdog.OnTimer := WatchdogTick;
  end;
  FTimer := TTimer.Create(nil);
  FTimer.Interval := 200;
  FTimer.OnTimer := Tick;
end;

destructor TKitSelfTest.Destroy;
begin
  FTimer.Free;
  FWatchdog.Free;
  FBoxes.Free;
  inherited;
end;

procedure TKitSelfTest.Expect(const Text: string; Answer: Integer);
begin
  FBoxes.AddObject(Text, TObject(KitNativeInt(Answer)));
end;

{ the IDE's message boxes shown now (the VCL's TMessageForm, modal; its text in the label Message) answered }
procedure TKitSelfTest.WatchdogTick(Sender: TObject);
var
  I, K: Integer;
  F: TForm;
  L: TComponent;
  S: string;
  Buf: array[0..1023] of Char;
  Known: Boolean;
begin
  for I := Screen.FormCount - 1 downto 0 do
  begin
    F := Screen.Forms[I];
    if not (F.Visible and (fsModal in F.FormState) and (F.ClassName = 'TMessageForm')) then Continue;
    L := F.FindComponent('Message');
    S := '';
    if L is TControl then
    begin
      TControl(L).GetTextBuf(Buf, Length(Buf));
      S := Buf;
    end;
    S := F.Caption + ': ' + StringReplace(S, #13#10, ' | ', [rfReplaceAll]);
    Known := False;
    for K := 0 to FBoxes.Count - 1 do
      if Pos(FBoxes[K], S) > 0 then
      begin
        Known := True;
        Say('BOX ' + S);
        F.ModalResult := Integer(KitNativeInt(FBoxes.Objects[K]));
        Break;
      end;
    if Known then Continue;
    Inc(FFailed);
    Say('FAIL a message of the IDE: ' + S);
    if F.FindComponent('Yes') <> nil then F.ModalResult := mrYes
    else if F.FindComponent('OK') <> nil then F.ModalResult := mrOk
    else F.ModalResult := mrCancel;
  end;
end;

procedure TKitSelfTest.Tick(Sender: TObject);
begin
  FTimer.Enabled := False;
  try
    Run;
  except
    on E: Exception do Say('FAIL exception: ' + E.ClassName + ': ' + E.Message + ' at ' + KitAddrInfo(ExceptAddr));
  end;
  Say(Format('DONE passed=%d failed=%d', [FPassed, FFailed]));
  if FPictures then ShowForPictures;
  Finished;
end;

procedure TKitSelfTest.ShowForPictures;
begin
  try
    PrepareForPictures;
    Say('PICTURES');
    if FViews and WaitPicture('pictures') then ShowViews;
    ShowDialogs;
    Say('DIALOGS');
  except
    on E: Exception do Say('FAIL pictures: ' + E.ClassName + ': ' + E.Message);
  end;
end;

procedure TKitSelfTest.PrepareForPictures;
begin
end;

procedure TKitSelfTest.ShowViews;
begin
end;

{ the taker's word that the picture Name is taken: the file FLog + '.' + Name, deleted then; False after 20 s }
function TKitSelfTest.WaitPicture(const Name: string): Boolean;
var
  Ack: string;
  Till: Cardinal;
begin
  Ack := FLog + '.' + Name;
  Till := GetTickCount + 20000;
  repeat
    Application.ProcessMessages;
    Result := FileExists(Ack);
    if Result then
    begin
      DeleteFile(Ack);
      Exit;
    end;
    Sleep(50);
  until GetTickCount > Till;
end;

function TKitSelfTest.ViewPicture(const Name: string): Boolean;
begin
  Say('VIEW ' + Name);
  Result := WaitPicture(Name);
end;

procedure TKitSelfTest.Finished;
begin
end;

procedure TKitSelfTest.Say(const S: string);
var
  F: TextFile;
begin
  if FLog = '' then Exit;
  AssignFile(F, FLog);
  if FileExists(FLog) then Append(F) else Rewrite(F);
  {$IFDEF UNICODE}
  SetTextCodePage(F, CP_UTF8);
  {$ENDIF}
  try
    Writeln(F, S);
  finally
    CloseFile(F);
  end;
end;

{ ---------------------------------------------------------------- RAD Studio's theme switched }

{$IFDEF UNICODE}
type
  TKitControlAccess = class(TControl);

  { Tools | Options driven from a timer while it is modal: its Theme Manager page chosen in its tree, the theme's radio
    button there, Save. When a step finds nothing for long, the dialog's controls go to Lines and it is cancelled.
    The tree (RAD Studio's TVirtualStringTree, not a class an expert reaches) is walked with the keyboard as a user
    walks it, the dialog's title (LabelTitle) naming the page each node shows, until the themes' page shows: first the
    top nodes, User Interface and IDE opened, then, when that does not find it, every node }
  TKitThemeSwitch = class
  private
    FTimer: TTimer;
    FTheme: string;
    FStep, FTicks: Integer;
    FWalk: Integer;          // 0: not yet, 1: the top nodes, 2: every node
    FKey: Char;              // the key given last: H(ome), R(ight), D(own)
    FLast: string;           // the title after it
    FTitles: string;
    procedure Tick(Sender: TObject);
    procedure WalkTree(D: TForm);
  public
    Lines: TStringList;
    constructor Create(const Theme: string);
    destructor Destroy; override;
  end;

function ControlText(C: TControl): string;
begin
  Result := StringReplace(TKitControlAccess(C).Caption, '&', '', [rfReplaceAll]);
end;

{ the modal form shown now, not a message box }
function ModalForm: TForm;
var
  I: Integer;
begin
  for I := 0 to Screen.FormCount - 1 do
  begin
    Result := Screen.Forms[I];
    if Result.Visible and (fsModal in Result.FormState) and (Result.ClassName <> 'TMessageForm') then Exit;
  end;
  Result := nil;
end;

{ the first control under Root (Root too) of the class named ClassName, or with the name Name, or a radio button whose
  caption holds Text - whichever is given; a visible one }
function FindUnder(Root: TControl; const ClassName, Name, Text: string): TControl;
var
  I: Integer;
begin
  Result := nil;
  if not Root.Visible then Exit;
  if ((ClassName <> '') and (Root.ClassName = ClassName)) or ((Name <> '') and SameText(Root.Name, Name)) or
    ((Text <> '') and (Root is TRadioButton) and (Pos(LowerCase(Text), LowerCase(ControlText(Root))) > 0)) then
  begin
    Result := Root;
    Exit;
  end;
  if Root is TWinControl then
    for I := 0 to TWinControl(Root).ControlCount - 1 do
    begin
      Result := FindUnder(TWinControl(Root).Controls[I], ClassName, Name, Text);
      if Result <> nil then Exit;
    end;
end;

{ Root's controls, one line each, indented by their depth: class, name, caption; a tree view's nodes too }
procedure DumpControls(Root: TControl; Depth: Integer; Lines: TStrings);
var
  I: Integer;
begin
  if Depth > 12 then Exit;
  Lines.Add(StringOfChar(' ', Depth * 2) + Root.ClassName + ' ' + Root.Name + ' "' + ControlText(Root) + '"' +
    Copy(' hidden', 1, 7 * Ord(not Root.Visible)));
  if Root is TTreeView then
    for I := 0 to TTreeView(Root).Items.Count - 1 do
      Lines.Add(StringOfChar(' ', Depth * 2 + 2) + '- ' + TTreeView(Root).Items[I].Text);
  if Root is TWinControl then
    for I := 0 to TWinControl(Root).ControlCount - 1 do DumpControls(TWinControl(Root).Controls[I], Depth + 1, Lines);
end;

constructor TKitThemeSwitch.Create(const Theme: string);
begin
  inherited Create;
  FTheme := Theme;
  Lines := TStringList.Create;
  FTimer := TTimer.Create(nil);
  FTimer.Interval := 250;
  FTimer.OnTimer := Tick;
end;

{ one step of the walk: the key for the page the title names now }
procedure TKitThemeSwitch.WalkTree(D: TForm);
var
  Tree, Title: TControl;
  S: string;
  Changed: Boolean;

  procedure Press(Key: Word; Name: Char);
  begin
    TWinControl(Tree).Perform(WM_KEYDOWN, Key, 0);
    FKey := Name;
  end;

  { Right opens the node (or goes into it, when open) where the walk goes into nodes; else Down }
  procedure Next;
  begin
    if (FWalk = 2) or SameText(S, 'User Interface') or SameText(S, 'IDE') then Press(VK_RIGHT, 'R')
    else Press(VK_DOWN, 'D');
  end;

begin
  Tree := FindUnder(D, 'TVirtualStringTree', '', '');
  Title := FindUnder(D, '', 'LabelTitle', '');
  if not (Tree is TWinControl) or (Title = nil) then Exit;
  S := ControlText(Title);
  { the page of the themes shown: Theme Manager, IDE Style in RAD Studio 13 }
  if FindUnder(D, 'TThemeLoaderOptionsPage', '', '') <> nil then
  begin
    FStep := 1;
    FTicks := 0;
    Exit;
  end;
  { the walk shows its own progress: the step's timeout does not count }
  FTicks := 0;
  if FWalk = 0 then
  begin
    FWalk := 1;
    FLast := #0;
    Press(VK_HOME, 'H');
    Exit;
  end;
  Changed := S <> FLast;
  FLast := S;
  if Changed then FTitles := FTitles + S + ' | ';
  case FKey of
    'H': Next;
    { Right that opened a node leaves the title: Down goes to its first child }
    'R': if Changed then Next else Press(VK_DOWN, 'D');
  else
    if Changed then Next
    else if FWalk = 1 then
    begin
      { at the end of the top nodes: every node, from the top }
      FWalk := 2;
      FLast := #0;
      Press(VK_HOME, 'H');
    end
    else
    begin
      Lines.Add('the pages walked: ' + FTitles);
      FTicks := MaxInt div 2;
    end;
  end;
end;

destructor TKitThemeSwitch.Destroy;
begin
  FTimer.Free;
  Lines.Free;
  inherited;
end;

procedure TKitThemeSwitch.Tick(Sender: TObject);
var
  D: TForm;
  C: TControl;
  I: Integer;
begin
  Inc(FTicks);
  D := ModalForm;
  if D = nil then
  begin
    if FTicks > 100 then FTimer.Enabled := False;
    Exit;
  end;
  case FStep of
    0: WalkTree(D);
    1:
      begin
        C := FindUnder(D, 'TThemeLoaderOptionsPage', '', '');
        if C <> nil then
        begin
          { not the theme Windows' setting chooses }
          C := FindUnder(C, '', 'CheckBoxAutoTheme', '');
          if C = nil then C := FindUnder(FindUnder(D, 'TThemeLoaderOptionsPage', '', ''), '', 'chAutoTheme', '');
          if (C is TCheckBox) and TCheckBox(C).Checked then TCheckBox(C).Checked := False;
          C := FindUnder(FindUnder(D, 'TThemeLoaderOptionsPage', '', ''), '', '', FTheme);
          if C <> nil then
          begin
            TRadioButton(C).Checked := True;
            FStep := 2;
            FTicks := 0;
            Exit;
          end;
        end;
      end;
    2:
      for I := 0 to D.ComponentCount - 1 do
        if (D.Components[I] is TButton) and (TButton(D.Components[I]).ModalResult = mrOk) and
          TButton(D.Components[I]).Visible then
        begin
          FTimer.Enabled := False;
          TButton(D.Components[I]).Click;
          Exit;
        end;
  end;
  if FTicks > 40 then
  begin
    FTimer.Enabled := False;
    Lines.Add(Format('step %d found nothing in %s (walk %d, key %s, tree %s, title %s; pages %s):', [FStep, D.ClassName,
      FWalk, FKey, BoolToStr(FindUnder(D, 'TVirtualStringTree', '', '') <> nil, True),
      BoolToStr(FindUnder(D, '', 'LabelTitle', '') <> nil, True), FTitles]));
    DumpControls(D, 0, Lines);
    D.ModalResult := mrCancel;
  end;
end;

{ the images of Form's tool bars, as one number: their pixels drawn on black, summed; -1 when it has no images }
function ToolBarIcons(Form: TCustomForm): Int64;
var
  Bits, P: PCardinal;
  Bmp: HBITMAP;
  DC: HDC;
  I, J, K: Integer;
  L: TCustomImageList;
begin
  Result := -1;
  DC := CreateCompatibleDC(0);
  Bmp := KitNewDib(16, 16, Bits);
  try
    SelectObject(DC, Bmp);
    for I := 0 to Form.ComponentCount - 1 do
      if (Form.Components[I] is TToolBar) and (TToolBar(Form.Components[I]).Images <> nil) then
      begin
        L := TToolBar(Form.Components[I]).Images;
        if Result < 0 then Result := 0;
        for J := 0 to L.Count - 1 do
        begin
          FillChar(Bits^, 16 * 16 * 4, 0);
          ImageList_Draw(L.Handle, J, DC, 0, 0, ILD_NORMAL);
          GdiFlush;
          P := Bits;
          for K := 1 to 256 do
          begin
            Inc(Result, ((P^ shr 16) and $FF) + ((P^ shr 8) and $FF) + (P^ and $FF));
            Inc(P);
          end;
        end;
      end;
  finally
    DeleteDC(DC);
    DeleteObject(Bmp);
  end;
end;
{$ENDIF}

procedure KitPause(Ms: Cardinal);
var
  Start: Cardinal;
begin
  Start := GetTickCount;
  repeat
    Application.ProcessMessages;
    Sleep(15);
  until GetTickCount - Start >= Ms;
end;

function TKitSelfTest.SwitchTheme(const Theme: string): Boolean;
{$IFDEF UNICODE}
var
  TS: IOTAIDEThemingServices;
  A: TBasicAction;
  S: TKitThemeSwitch;
  I: Integer;
{$ENDIF}
begin
  Result := False;
  {$IFDEF UNICODE}
  if not Supports(BorlandIDEServices, IOTAIDEThemingServices, TS) then Exit;
  A := KitIdeAction('ToolsOptionsCommand');
  if A = nil then
  begin
    Say('NOTE no action ToolsOptionsCommand');
    Exit;
  end;
  S := TKitThemeSwitch.Create(Theme);
  try
    A.Execute;
    for I := 0 to S.Lines.Count - 1 do Say('NOTE ' + S.Lines[I]);
  finally
    S.Free;
  end;
  KitPause(1500);
  Result := SameText(TS.ActiveTheme, Theme);
  {$ENDIF}
end;

procedure TKitSelfTest.CheckNewViewPlaces(const Forms: array of TCustomForm);
{$IFDEF UNICODE}
var
  I, W, H: Integer;
  F: TCustomForm;
  R: TRect;
{$ENDIF}
begin
  {$IFDEF UNICODE}
  for I := 0 to High(Forms) do
  begin
    F := Forms[I];
    if (F = nil) or not F.Floating or not KitDesignSize(F, W, H) then Continue;
    R := KitCentredOnIde(W, H);
    Check((Abs(F.Left - R.Left) <= 2) and (Abs(F.Top - R.Top) <= 2) and (Abs(F.Width - (R.Right - R.Left)) <= 2) and
      (Abs(F.Height - (R.Bottom - R.Top)) <= 2), F.ClassName + ' opens at its size, centred on the IDE',
      Format('%d,%d %dx%d, not %d,%d %dx%d', [F.Left, F.Top, F.Width, F.Height, R.Left, R.Top, R.Right - R.Left,
      R.Bottom - R.Top]));
  end;
  {$ENDIF}
end;
procedure TKitSelfTest.CheckThemeSwitch(const Forms: array of TCustomForm);
{$IFDEF UNICODE}
var
  TS: IOTAIDEThemingServices;
  Old, New, Target, Detail: string;
  IconsBefore, IconsNow: array of Int64;
  Shown: array of TCustomForm;
  I, Pass: Integer;
{$ENDIF}
begin
  {$IFDEF UNICODE}
  if not (Supports(BorlandIDEServices, IOTAIDEThemingServices, TS) and TS.IDEThemingEnabled) then Exit;
  Old := TS.ActiveTheme;
  if KitDarkTheme then New := 'Light' else New := 'Dark';
  { the views shown }
  for I := 0 to High(Forms) do
    if (Forms[I] <> nil) and Forms[I].Visible and Forms[I].HandleAllocated then
    begin
      SetLength(Shown, Length(Shown) + 1);
      Shown[High(Shown)] := Forms[I];
    end;
  SetLength(IconsBefore, Length(Shown));
  SetLength(IconsNow, Length(Shown));
  for I := 0 to High(Shown) do IconsBefore[I] := ToolBarIcons(Shown[I]);
  for Pass := 1 to 2 do
  begin
    if Pass = 1 then Target := New else Target := Old;
    Check(SwitchTheme(Target), 'the IDE''s theme switched to ' + Target + ' (Tools | Options)', 'it is ' + TS.ActiveTheme);
    for I := 0 to High(Shown) do
    begin
      { the form in the theme's style, its tool bars in its colour (KitThemeMisses) }
      Detail := KitThemeMisses(Shown[I]);
      Check(Detail = '', Shown[I].ClassName + ' takes the ' + Target + ' theme' + Copy(' again', 1, 6 * (Pass - 1)),
        Detail);
      { IntelliJ's colours of the other theme: its greys lighter on dark, its fills darker }
      IconsNow[I] := ToolBarIcons(Shown[I]);
      Detail := Format('icons %d before, %d now', [IconsBefore[I], IconsNow[I]]);
      if Pass = 1 then
        Check((IconsBefore[I] < 0) or (IconsNow[I] <> IconsBefore[I]), Shown[I].ClassName + '''s icons are made for the ' +
          Target + ' theme', Detail)
      else
        Check(IconsNow[I] = IconsBefore[I], Shown[I].ClassName + '''s icons are as before', Detail);
    end;
  end;
  {$ENDIF}
end;
{ ---------------------------------------------------------------- TKitStarter }

constructor TKitStarter.Create(Start: TProcedure);
begin
  inherited Create;
  FStart := Start;
  FTimer := TTimer.Create(nil);
  FTimer.Interval := 1000;
  FTimer.OnTimer := Tick;
end;

destructor TKitStarter.Destroy;
begin
  FTimer.Free;
  inherited;
end;

procedure TKitStarter.Tick(Sender: TObject);
var
  Menu: TMainMenu;
begin
  Inc(FTicks);
  Menu := nil;
  try
    Menu := (BorlandIDEServices as INTAServices).MainMenu;
  except
  end;
  if (Menu <> nil) and (Menu.Owner is TCustomForm) and TCustomForm(Menu.Owner).Visible then Inc(FReady);
  if (FReady < 4) and (FTicks < 60) then Exit;
  FTimer.Enabled := False;
  FStart;
end;

function TKitSelfTest.Check(Cond: Boolean; const Name: string; const Detail: string): Boolean;
var
  D: string;
begin
  Result := Cond;
  if Cond then
  begin
    Inc(FPassed);
    Say('PASS ' + Name);
  end
  else
  begin
    Inc(FFailed);
    D := StringReplace(StringReplace(Detail, #13, '', [rfReplaceAll]), #10, ' | ', [rfReplaceAll]);
    Say('FAIL ' + Name + ': ' + Copy(D, 1, 1500));
  end;
end;

{$ENDIF}