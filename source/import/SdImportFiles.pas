{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdImportFiles;

{ Import Delphi 6 Settings - the files of Delphi 6's Bin that D6 Studio keeps a copy of its own of:
  the default project options (defproj.dof, D6Studio.dof) and the message hints (msginfo70.ini,
  D6Studio.msginfo.ini). D6 Studio reads Delphi 6's as long as it has no own file in their place:
  only an own file gets Delphi 6's values merged in. The files D6 Studio shares with Delphi 6 (its
  code, menu and component templates, its Object Repository) need no import. }

interface

procedure ImportFiles;

implementation

uses
  SysUtils, Classes, IniFiles, SdDelphiDir, SdImportCore;

{ a file or folder of Delphi 6's that is left out (Excluded): said so }
function Excluded(const Name: string): Boolean;
begin
  Result := IsExcluded(Name);
  if Result then Say('left out: ' + Name);
end;

{ D6 Studio has a file of its own (Own, beside D6Studio.ini) in the place of Delphi 6's
  Bin\DelphiName; when it has none it takes Delphi 6's (said so) and there is nothing to merge }
function HasOwnFile(const Own, DelphiName, Title: string): Boolean;
begin
  Result := FileExists(SettingsDir + '\' + Own);
  if not Result then
    Say(Format('%s: D6 Studio has no %s of its own and takes Delphi 6''s Bin\%s', [Title, Own, DelphiName]));
end;

{ an ini file of Delphi 6's Bin merged into D6 Studio's own (Own beside D6Studio.ini): Delphi 6's
  values replace D6 Studio's; PathSection: a section whose values are folder lists }
procedure MergeIniFile(const DelphiName, Own, PathSection, Title: string);
var
  Dst, Src: TMemIniFile;
  Secs, Keys, L: TStringList;
  I, K, Changed: Integer;
  V: string;
begin
  if not FileExists(DelphiBin + DelphiName) or Excluded(DelphiName) then Exit;
  if not HasOwnFile(Own, DelphiName, Title) then Exit;
  Dst := TMemIniFile.Create(SettingsDir + '\' + Own);
  Src := TMemIniFile.Create(DelphiBin + DelphiName);
  Secs := TStringList.Create;
  Keys := TStringList.Create;
  L := TStringList.Create;
  try
    Changed := 0;
    Src.ReadSections(Secs);
    for I := 0 to Secs.Count - 1 do
    begin
      Src.ReadSection(Secs[I], Keys);
      for K := 0 to Keys.Count - 1 do
      begin
        V := Src.ReadString(Secs[I], Keys[K], '');
        if SameText(Secs[I], PathSection) then V := StudioPathList(V);
        if Dst.ValueExists(Secs[I], Keys[K]) and (Dst.ReadString(Secs[I], Keys[K], '') = V) then Continue;
        Dst.WriteString(Secs[I], Keys[K], V);
        Inc(Changed);
      end;
    end;
    if Changed = 0 then
    begin
      Say(Title + ': D6 Studio has Delphi 6''s already');
      Exit;
    end;
    Dst.GetStrings(L);
    WriteTextFile(SettingsDir + '\' + Own, L.Text);
    Inc(SettingsChanged);
    Say(Format('%s\%s: %d values of Delphi 6 (%s)', [SettingsDir, Own, Changed, Title]));
  finally
    L.Free;
    Keys.Free;
    Secs.Free;
    Src.Free;
    Dst.Free;
  end;
end;

procedure ImportFiles;
var
  F: TSearchRec;
  Names: string;
  N: Integer;
begin
  Part('Files (default project options, message hints)');
  if not DirectoryExists(DelphiRoot) then
  begin
    Say('Delphi 6''s folder is not there: no files to import');
    Exit;
  end;
  if Wanted('files.projectoptions') then
    MergeIniFile('defproj.dof', 'D6Studio.dof', 'Directories', 'default project options');
  if Wanted('files.messagehints') then MergeIniFile('msginfo70.ini', 'D6Studio.msginfo.ini', '', 'message hints');
  Names := '';
  N := 0;
  if FindFirst(DelphiBin + '*.dst', faAnyFile, F) = 0 then
  try
    repeat
      if Names <> '' then Names := Names + ', ';
      Names := Names + ChangeFileExt(F.Name, '');
      Inc(N);
    until FindNext(F) <> 0;
  finally
    FindClose(F);
  end;
  if N > 0 then
    Say(Format('Delphi 6''s desktops (%s) are not imported: D6 Studio lays out its views differently', [Names]));
end;

end.