program PkgInfoProbe;
{$APPTYPE CONSOLE}
{ Dumps the contained units and required packages of a Delphi package, using the
  metadata Delphi writes into every BPL. This is the input a .dpk generator needs
  (Borland does not ship rtl.dpk/vcl.dpk). }

uses
  Windows, SysUtils;

var
  Current: string;
  I: Integer;

procedure InfoProc(const Name: string; NameType: TNameType; Flags: Byte; Param: Pointer);
begin
  case NameType of
    ntContainsUnit:    Writeln(Current, '|unit|', IntToHex(Flags, 2), '|', Name);
    ntRequiresPackage: Writeln(Current, '|requires|', Name);
    ntDcpBpiName:      Writeln(Current, '|dcp|', Name);
  end;
end;

procedure Dump(const Path: string);
var
  M: HMODULE;
  Flags: Integer;
begin
  Current := ExtractFileName(Path);
  M := LoadLibrary(PChar(Path));
  if M = 0 then
  begin
    Writeln(Current, '|error|LoadLibrary failed: ', GetLastError);
    Exit;
  end;
  Flags := 0;
  GetPackageInfo(M, nil, Flags, InfoProc);
  Writeln(Current, '|flags|', Flags);
end;

begin
  if ParamCount < 1 then
  begin
    Writeln('usage: PkgInfoProbe <bpl> [<bpl> ...]');
    Halt(2);
  end;
  for I := 1 to ParamCount do
    Dump(ParamStr(I));
end.
