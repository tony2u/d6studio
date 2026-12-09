{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdRemoteDeploy;

{ D6 Studio - what a remote Run sends to D6 Studio Remote Debugger's machine before it starts the
  program: the program (or the host application) at its remote path, the project's own DLL or package
  beside it when the program is its host, and the run-time packages and borlndmm.dll they import -
  the packages' own imports followed too -, found here where the program finds them (the folders
  given - for a Win64 program RAD Studio's bin64 among them -, then, for a 32-bit program, Windows'
  system folder). Windows' own DLLs never go. A file goes only when the one
  there differs: its size and its contents' hash (SdHash.TextHash). }

interface

uses
  Classes, SdDbgRemote;

type
  { a line for the Event Log }
  TDeployLog = procedure(const Line: string) of object;

{ the files a remote Run needs: Local the files here, Remote where each goes there (in the same order) -
  LocalExe at RemoteExe, Own (the project's output, when the program is its host) and the imported
  packages beside it; Dirs the folders here where the packages are looked for }
procedure DeployFiles(const LocalExe, RemoteExe, Own: string; Dirs, Local, Remote: TStrings);
{ each file sent when the one there differs, a line for each in Log; False, with Error, when one cannot
  be read here or written there }
function DeployRemote(Target: TDbgRemoteTarget; Local, Remote: TStrings; Log: TDeployLog;
  out Error: string): Boolean;

implementation

uses
  Windows, SysUtils, SdDbgTD32, SdFileNames, SdEncoding, SdHash, SdRdProto;

{ a package or the shared memory manager: what the program takes from Delphi 6, not from Windows }
function Deployable(const Name: string): Boolean;
begin
  Result := SameText(ExtractFileExt(Name), '.bpl') or SameText(Name, 'borlndmm.dll');
end;

{ the image at FileName is a 64-bit one (PE32+) }
function Is64BitImage(const FileName: string): Boolean;
var
  Data: string;
  H: TPEHeaderInfo;
begin
  Data := ReadFileStart(FileName, 4096);
  Result := (Data <> '') and ParsePEHeader(PChar(Data)^, Length(Data), H) and H.Is64;
end;

{ Name in the folders Dirs, then in Windows' system folder when SystemDir - this 32-bit process's, which only a
  32-bit program's files may come from; '' nowhere }
function FindHere(const Name: string; Dirs: TStrings; SystemDir: Boolean): string;
var
  I: Integer;
  Sys: array[0..MAX_PATH] of Char;
begin
  for I := 0 to Dirs.Count - 1 do
  begin
    Result := IncludeTrailingPathDelimiter(Dirs[I]) + Name;
    if (Dirs[I] <> '') and FileExistsU(Result) then Exit;
  end;
  Result := '';
  if not SystemDir then Exit;
  GetSystemDirectory(Sys, SizeOf(Sys));
  Result := IncludeTrailingPathDelimiter(Sys) + Name;
  if not FileExistsU(Result) then Result := '';
end;

procedure DeployFiles(const LocalExe, RemoteExe, Own: string; Dirs, Local, Remote: TStrings);
var
  Folder, F: string;
  Names, Imports: TStringList;
  I, J: Integer;
  Win32: Boolean;

  procedure Add(const LocalFile, RemoteFile: string);
  begin
    Local.Add(LocalFile);
    Remote.Add(RemoteFile);
    Names.Add(ExtractFileName(LocalFile));
  end;

begin
  Local.Clear;
  Remote.Clear;
  Folder := ExtractFilePath(RemoteExe);
  Win32 := not Is64BitImage(LocalExe);
  Names := TStringList.Create;
  Imports := TStringList.Create;
  try
    Names.CaseSensitive := False;
    Add(LocalExe, RemoteExe);
    if (Own <> '') and not SameText(Own, LocalExe) and FileExistsU(Own) then Add(Own, Folder + ExtractFileName(Own));
    I := 0;
    while I < Local.Count do
    begin
      Imports.Clear;
      PEImports(Local[I], Imports);
      for J := 0 to Imports.Count - 1 do
        if Deployable(Imports[J]) and (Names.IndexOf(Imports[J]) < 0) then
        begin
          F := FindHere(Imports[J], Dirs, Win32);
          if F <> '' then Add(F, Folder + Imports[J]);
        end;
      Inc(I);
    end;
  finally
    Imports.Free;
    Names.Free;
  end;
end;

function DeployRemote(Target: TDbgRemoteTarget; Local, Remote: TStrings; Log: TDeployLog;
  out Error: string): Boolean;
var
  I, Same: Integer;
  Data: string;
  Exists: Boolean;
  Size: Int64;
  Hash: Cardinal;
begin
  Result := False;
  Error := '';
  Same := 0;
  for I := 0 to Local.Count - 1 do
  begin
    try
      Data := ReadFileU(Local[I]);
    except
      on E: Exception do
      begin
        Error := E.Message;
        Exit;
      end;
    end;
    { a message's limit (the file and its frame): a clear refusal rather than a dropped connection }
    if Length(Data) > RdMaxFrame - 65536 then
    begin
      Error := Format('%s: too large to send (%d MB; at most %d MB)', [Local[I], Length(Data) div (1024 * 1024),
        (RdMaxFrame - 65536) div (1024 * 1024)]);
      Exit;
    end;
    if not Target.FileInfo(IdeTextToWide(Remote[I]), Exists, Size, Hash) then
    begin
      Error := Format('%s: the remote debugger cannot read it (%s)', [Remote[I], SysErrorMessage(GetLastError)]);
      Exit;
    end;
    if Exists and (Size = Length(Data)) and (Hash = TextHash(Data)) then
    begin
      Inc(Same);
      Continue;
    end;
    if not Target.PutFile(IdeTextToWide(Remote[I]), Data, Error) then
    begin
      Error := Format('%s: %s', [Remote[I], Error]);
      Exit;
    end;
    Log(Format('Remote: %s sent (%d KB)', [Remote[I], (Length(Data) + 1023) div 1024]));
  end;
  if Same > 0 then Log(Format('Remote: %d file(s) there already the same', [Same]));
  Result := True;
end;

end.
