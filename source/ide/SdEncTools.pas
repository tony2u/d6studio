{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdEncTools;

{ D6 Studio - Edit and Continue's work for the main window, Run | Apply Code Changes: the debugged project built
  again from the editor's text into a folder of its own - the shadow build (TAppBuilder.CompileNow with ShadowDir:
  Run's debug information and a detailed map, every unit compiled; the project's program and units untouched) -, the
  routines it changed written into the program the debugger holds (TDebugger.ApplyCodeChanges, SdDbgPatch), what was
  applied and what was refused in Messages, and for what cannot be applied Program Reset and Run offered. The main
  form (SdMain's TAppBuilder) owns one. }

interface

uses
  Windows, Classes, Forms, SdProject, SdEditorPage;

type
  TSdEncTools = class
  private
    FMain: TForm;                  // the main form (TAppBuilder: this unit's interface cannot name it)
    FShadowDir: string;            // while a shadow build compiles: its folder ('' otherwise)
    FRunAgain: Boolean;            // Program Reset and Run asked for: Run when the session has ended
    FActive: Boolean;              // a debug session runs ...
    FSignature: string;            // ... the code the program has: the Pascal pages and their texts' versions
    procedure Message(const Text: string);
    { the open Pascal pages and the versions of their texts }
    function CodeSignature: string;
    function ShadowBuild(Q: TSdProject): string;
    { what to build and apply for the files Changed: the projects (Projects), the modules' paths ('' the program) }
    procedure Targets(Changed, Paths: TStrings; Projects: TList);
  public
    constructor Create(Main: TForm);
    destructor Destroy; override;
    { Run | Apply Code Changes can be given: the program stands, its project's program a Win32 one, no compile runs }
    function CanApply: Boolean;
    { Run | Apply Code Changes (BeforeGo False), or what Run and the steps do first while the program stands (BeforeGo:
      Debugger Options | Apply code changes before run or step, the code changed - CodeChanged): True when the command
      goes on - the changes applied, none, or refused and the program to go on with the code it has; False after a
      compile error or with Program Reset and Run chosen }
    function Apply(BeforeGo: Boolean): Boolean;
    { the code was edited since the program was built or the changes applied last }
    function CodeChanged: Boolean;
    { the debugger's state changed (Active: a session runs): a session's start takes the code it is built from, its
      end Runs again when Program Reset and Run was asked for }
    procedure DebugStateChanged(Active: Boolean);
    { Run | Restart Routine: the routine of the stopped thread's top frame begins again, its newest code; why not in a box }
    procedure RestartRoutine;
    { the marks of the routines applied in the session (their newest code's first line) in Page's gutter; none when no
      session runs }
    procedure ApplyMarks(Page: TEditorPage);
    { ApplyMarks for every page }
    procedure MarkPages;
    { program P was compiled (not a shadow build): the compiler builds a package of the group again with a program that
      uses it with run-time packages when its sources are on the path - with the program's options, without the room.
      A package or DLL of the group with Reserve room for Edit and Continue whose module has no room is finished as its
      own compile does (its TD32 information and map kept apart), or compiled again when it has no TD32 information }
    procedure ProgramCompiled(P: TSdProject);
    { where the shadow builds of project P go: a folder of D6 Studio's data per project }
    function ShadowFolder(P: TSdProject): string;
    { while a shadow build compiles: its folder; '' otherwise }
    property ShadowDir: string read FShadowDir;
  end;

implementation

uses
  SysUtils, SdMain, SdUI, SdFileNames, SdSettings, SdDbgEngine, SdDbgPatch, SdDbgTD32, SdPEHeader;

const
  MsgPrefix = '[Edit and Continue] ';

constructor TSdEncTools.Create(Main: TForm);
begin
  inherited Create;
  FMain := Main;
end;

destructor TSdEncTools.Destroy;
begin
  inherited Destroy;
end;

procedure TSdEncTools.ProgramCompiled(P: TSdProject);
var
  App: TAppBuilder;
  Q: TSdProject;
  I, Base: Integer;
  B, Map: string;
  R, S: Cardinal;
  Mods: TList;
begin
  if (FShadowDir <> '') or (P = nil) or P.IsPackage or P.IsLibrary then Exit;
  App := TAppBuilder(FMain);
  Mods := TList.Create;
  try
    for I := 0 to App.OpenGroup.Count - 1 do
    begin
      Q := App.OpenGroup.Project(I);
      if (Q <> nil) and (Q <> P) and (Q.IsPackage or Q.IsLibrary) and Q.EncRoom and FileExists(Q.ExeName) then
        Mods.Add(Q);
    end;
    for I := 0 to Mods.Count - 1 do
    begin
      Q := Mods[I];
      B := ReadFileU(Q.ExeName);
      if FindProgramSection(B, PatchRoomName, R, S) then Continue;
      Map := ChangeFileExt(Q.ExeName, '.map');
      if not FileExists(Map) then Map := ''
      { a map older than the module is its own earlier compile's, which would name the new code wrongly }
      else if FileDateToDateTime(FileAge(Map)) < FileDateToDateTime(FileAge(Q.ExeName)) - 3 / SecsPerDay then
      begin
        App.CompileProject(Q, False, False, False);
        Continue;
      end;
      if TD32Section(B, Base) <> 0 then
      begin
        { built with the program's Run options: its TD32 information in it - finished as its own compile does }
        FinishProgram(Q.ExeName, 0, 0, Q.OptInt('Linker', 'DebugInfo', 0) = 0, '', True, Map,
          Q.OptInt('Linker', 'MapFile', 0) <> 3);
      end
      else
        { built without debug information: compiled again with its own options }
        App.CompileProject(Q, False, False, False);
    end;
  finally
    Mods.Free;
  end;
end;
procedure TSdEncTools.Message(const Text: string);
begin
  TAppBuilder(FMain).AddMessage(MsgPrefix + Text, nil);
end;

function TSdEncTools.CanApply: Boolean;
var
  App: TAppBuilder;
  P: TSdProject;
begin
  App := TAppBuilder(FMain);
  P := App.DebugProject;
  Result := App.DebugControl.Paused and (P <> nil) and (P.Platform = spWin32) and not P.IsLibrary and
    not P.IsPackage and not App.ProjectCompiler.Running and (FShadowDir = '');
end;

function TSdEncTools.CodeSignature: string;
var
  App: TAppBuilder;
  I: Integer;
  Ext: string;
begin
  App := TAppBuilder(FMain);
  Result := '';
  for I := 0 to App.PageCount - 1 do
  begin
    Ext := LowerCase(ExtractFileExt(App.Pages[I].FileName));
    if (Ext = '.pas') or (Ext = '.dpr') or (Ext = '.inc') then
      Result := Result + App.Pages[I].FileName + '|' + IntToStr(App.Pages[I].TextVersion) + #10;
  end;
end;

function TSdEncTools.CodeChanged: Boolean;
begin
  Result := FActive and (CodeSignature <> FSignature);
end;

procedure TSdEncTools.ApplyMarks(Page: TEditorPage);
var
  Lines: array of Integer;
  N, I, K: Integer;
  Dbg: TDebugger;
  Tables: TPatchTables;
  Table: TPatchTable;
  Img: TPatchImage;
  L: TTDLine;
begin
  N := 0;
  if FActive then
  begin
    { the debugger's thread drops a table when its module unloads, all of them when the session ends }
    Dbg := TAppBuilder(FMain).DebugControl.Debugger;
    Dbg.Lock;
    try
      Tables := Dbg.Patches;
      for K := 0 to Tables.Count - 1 do
      begin
        Table := Tables[K];
        for I := 0 to High(Table.Copies) do
          with Table.Copies[I] do
          begin
            { a routine's newest code only }
            if Table.IsReplaced(Addr) or (Build >= Table.Images.Count) then Continue;
            Img := TPatchImage(Table.Images[Build]);
            if Img.TD.AddrToLine(Entry - Addr + NewStart, L) and (L.Src >= 0) and (L.Src < Img.TD.SrcCount) and
               SameText(ExtractFileName(Img.TD.SrcName[L.Src]), ExtractFileName(Page.FileName)) then
            begin
              SetLength(Lines, N + 1);
              Lines[N] := L.Line;
              Inc(N);
            end;
          end;
      end;
    finally
      Dbg.Unlock;
    end;
  end;
  Page.ShowAppliedMarks(Lines, N);
end;

procedure TSdEncTools.MarkPages;
var
  App: TAppBuilder;
  I: Integer;
begin
  App := TAppBuilder(FMain);
  for I := 0 to App.PageCount - 1 do ApplyMarks(App.Pages[I]);
end;

procedure TSdEncTools.RestartRoutine;
var
  App: TAppBuilder;
  Error: string;
begin
  App := TAppBuilder(FMain);
  if not App.DebugControl.Paused then Exit;
  if not App.DebugControl.Debugger.RestartRoutine(Error) then
    MessageBox(App.Handle, PChar('The routine cannot be restarted.'#13#10#13#10 + Error), 'Restart Routine',
      MB_OK or MB_ICONINFORMATION);
end;

procedure TSdEncTools.DebugStateChanged(Active: Boolean);
begin
  if Active and not FActive then FSignature := CodeSignature;
  if not Active and FActive then
  begin
    FActive := False;
    { the session's marks go with it }
    MarkPages;
    if FRunAgain then
    begin
      FRunAgain := False;
      { out of the debugger's notice of the session's end (TAppBuilder.WMEncRun) }
      PostMessage(FMain.Handle, WM_SDENCRUN, 0, 0);
    end;
  end;
  FActive := Active;
end;

function TSdEncTools.ShadowFolder(P: TSdProject): string;
begin
  Result := LocalDataDir('Shadow') + DataFolderName(P.FileName) + '\';
end;

{ the shadow build of project Q into its folder: its module's file there; '' after a compile error }
function TSdEncTools.ShadowBuild(Q: TSdProject): string;
var
  Dir: string;
  SR: TSearchRec;
  Compiled: Boolean;
begin
  Dir := ShadowFolder(Q);
  ForceDirectories(Dir);
  { the units of the shadow build before are not this one's: the patcher takes the units it compiled from the .dcu
    files beside it }
  if FindFirst(Dir + '*.dcu', faAnyFile, SR) = 0 then
  begin
    repeat
      DeleteFileU(Dir + SR.Name);
    until FindNext(SR) <> 0;
    FindClose(SR);
  end;
  Result := Dir + ExtractFileName(Q.ExeName);
  FShadowDir := Dir;
  try
    Compiled := TAppBuilder(FMain).CompileProject(Q, False, True, False, False);
  finally
    FShadowDir := '';
  end;
  if not Compiled then Result := '';
end;

{ the files of the signature Now that differ from the signature Before }
procedure ChangedFiles(const Before, Now: string; Files: TStrings);
var
  A, B: TStringList;
  I: Integer;
begin
  Files.Clear;
  A := TStringList.Create;
  B := TStringList.Create;
  try
    A.Text := Before;
    B.Text := Now;
    A.Sorted := True;
    for I := 0 to B.Count - 1 do
      if A.IndexOf(B[I]) < 0 then Files.Add(Copy(B[I], 1, Pos('|', B[I]) - 1));
  finally
    A.Free;
    B.Free;
  end;
end;

{ the file F is a unit of project Q }
function OwnsFile(Q: TSdProject; const F: string): Boolean;
var
  U: TProjectUnit;
begin
  U := Q.FindUnitByName(ChangeFileExt(ExtractFileName(F), ''));
  Result := (U <> nil) and SameText(ExtractFileName(U.FileName), ExtractFileName(F));
end;

procedure TSdEncTools.Targets(Changed, Paths: TStrings; Projects: TList);
var
  App: TAppBuilder;
  P, Q: TSdProject;
  G: TList;
  I, K: Integer;
  Owned, NeedProgram: Boolean;
begin
  App := TAppBuilder(FMain);
  P := App.DebugProject;
  G := TList.Create;
  try
    for I := 0 to App.OpenGroup.Count - 1 do
      if App.OpenGroup.Project(I) <> nil then G.Add(App.OpenGroup.Project(I));
    for I := 0 to App.OpenGroup.BesideCount - 1 do
      if App.OpenGroup.Beside(I) <> nil then G.Add(App.OpenGroup.Beside(I));
    { the packages and DLLs of the group whose units changed: their modules, which the program may have loaded }
    for I := 0 to G.Count - 1 do
    begin
      Q := G[I];
      if (Q = P) or not (Q.IsPackage or Q.IsLibrary) or not Q.EncRoom then Continue;
      for K := 0 to Changed.Count - 1 do
        if OwnsFile(Q, Changed[K]) then
        begin
          Projects.Add(Q);
          Paths.Add(Q.ExeName);
          Break;
        end;
    end;
    { the program: a changed file that is its unit or no package's or DLL's of these; every time when nothing is known to
      have changed (Apply Code Changes chosen anyway) }
    NeedProgram := Changed.Count = 0;
    for K := 0 to Changed.Count - 1 do
    begin
      Owned := False;
      for I := 0 to Projects.Count - 1 do
        if OwnsFile(TSdProject(Projects[I]), Changed[K]) then Owned := True;
      if not Owned or OwnsFile(P, Changed[K]) then NeedProgram := True;
    end;
    if NeedProgram then
    begin
      Projects.Add(P);
      Paths.Add('');
    end;
  finally
    G.Free;
  end;
end;

function TSdEncTools.Apply(BeforeGo: Boolean): Boolean;
var
  App: TAppBuilder;
  Exe, Text, Signature, Module: string;
  Ok: Boolean;
  Report: TPatchReport;
  Refused, Changed, Paths, Lines: TStringList;
  Projects: TList;
  I, T, Applied: Integer;

  { Messages: each target's lines once every target is compiled (a compile clears it) }
  procedure Flush;
  var
    K: Integer;
  begin
    for K := 0 to Lines.Count - 1 do App.AddMessage(Lines[K], nil);
    Lines.Clear;
  end;

begin
  Result := True;
  if not CanApply then Exit;
  App := TAppBuilder(FMain);
  Signature := CodeSignature;
  Report := TPatchReport.Create;
  Refused := TStringList.Create;
  Changed := TStringList.Create;
  Paths := TStringList.Create;
  Projects := TList.Create;
  Lines := TStringList.Create;
  try
    ChangedFiles(FSignature, Signature, Changed);
    Targets(Changed, Paths, Projects);
    Applied := 0;
    { the packages and DLLs first, then the program, which uses them }
    for T := 0 to Projects.Count - 1 do
    begin
      Exe := ShadowBuild(TSdProject(Projects[T]));
      { a compile error is in Messages with the compiler's other messages, the targets' before it after them; the
        program stands as it was }
      if Exe = '' then
      begin
        Flush;
        Result := False;
        Exit;
      end;
      if Paths[T] = '' then Module := '' else Module := ' (' + ExtractFileName(Paths[T]) + ')';
      App.ShowStatus('Applying code changes...');
      Ok := App.DebugControl.Debugger.ApplyCodeChanges(Paths[T], Exe, ChangeFileExt(Exe, '.map'), Report);
      if not Ok and (Paths[T] <> '') and (Report.Refused.Count = 1) and
         (Pos('is not loaded by the program', Report.Refused[0]) > 0) then
      begin
        { a package or DLL the program has not loaded: it loads the file on the disk, built again by the next compile }
        Lines.Add(MsgPrefix + Format('%s is not loaded: its changes take effect when the program loads it after a ' +
          'compile', [ExtractFileName(Paths[T])]));
        Continue;
      end;
      for I := 0 to Report.Applied.Count - 1 do Lines.Add(MsgPrefix + 'Applied: ' + Report.Applied[I] + Module);
      if Report.Brought.Count > 0 then
        Lines.Add(MsgPrefix + 'Brought along: ' + StringReplace(Report.Brought.CommaText, ',', ', ', [rfReplaceAll]) +
          Module);
      for I := 0 to Report.Notes.Count - 1 do Lines.Add(MsgPrefix + Report.Notes[I] + Module);
      for I := 0 to Report.Refused.Count - 1 do
      begin
        Lines.Add('[Error] Edit and Continue: ' + Report.Refused[I] + Module);
        Refused.Add(Report.Refused[I] + Module);
      end;
      { a refused module or program leaves the others to be applied: only the refused stay as they were }
      Inc(Applied, Report.Applied.Count);
    end;
    Flush;
    { the code the program has is the editor's now - or it stays as it was, by the user's choice below }
    FSignature := Signature;
    if (Refused.Count = 0) and (Applied = 0) and not BeforeGo then Message('No code changed');
    if (Refused.Count > 0) or (Applied > 0) or not BeforeGo then App.ShowBottom(BT_MESSAGES, Refused.Count = 0);
    if Applied > 0 then MarkPages;
    if Refused.Count = 0 then
    begin
      if Applied = 0 then Text := 'No code changed.'
      else if Applied = 1 then Text := 'Code changes applied: 1 routine.'
      else Text := Format('Code changes applied: %d routines.', [Applied]);
      App.ShowStatus(Text);
      Exit;
    end;
    App.ShowStatus('Code changes not applied.');
    { what cannot be applied: the program as it was, or built again and started anew }
    Text := 'The code changes cannot be applied while the program runs:' + #13#10#13#10;
    for I := 0 to Refused.Count - 1 do
      if I < 8 then Text := Text + '- ' + Refused[I] + #13#10;
    Text := Text + #13#10 + 'Reset the program, build it again and run it?';
    if BeforeGo then Text := Text + ' (No: it goes on with the code it has.)';
    if MessageBox(App.Handle, PChar(Text), 'Apply Code Changes', MB_YESNO or MB_ICONWARNING) = IDYES then
    begin
      FRunAgain := True;
      Result := False;
      App.RunResetCommand.Execute;
    end;
  finally
    Lines.Free;
    Projects.Free;
    Paths.Free;
    Changed.Free;
    Refused.Free;
    Report.Free;
  end;
end;
end.
