{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdDfmConvert;

{ Form files between their binary and their text form, without the designer: the strings beyond ASCII
  of a form written as WideStrings, as Delphi 6 writes them, so that a form file stays ASCII and reads
  the same in every code page. The designer, the editor's pages, the Open Tools API and the compiles
  (the UTF-8 compiler's copies of the forms) share them. }

interface

uses
  Classes;

function DfmIsBinary(const Data: string): Boolean;
function DfmBinaryToText(const Data: string): string;
{ .dfm data (binary or text) as text, and the name and class of its form }
function DfmTextAndHeader(const Data: string; out Text, FormName, FormClass: string): Boolean;
{ the text of a form as a binary .dfm (Delphi's resource form: what it writes for binary forms) }
function DfmTextToBinary(const Text: string): string;
{ ... the binary stream alone (TPF0 ...: a component of a template, Delphi 6's delphi.dct), its
  strings beyond ASCII as WideStrings }
function DfmTextToStream(const Text: string): string;
{ the text of a form's binary stream Bin (from its signature on), its strings beyond ASCII as
  Delphi's Unicode notation }
function FormText(Bin: TStream): string;

implementation

uses
  SysUtils, SdEncoding, SdDfmText;
function DfmIsBinary(const Data: string): Boolean;
begin
  Result := (Length(Data) >= 4) and ((Copy(Data, 1, 4) = 'TPF0') or (Data[1] = #$FF));
end;

type
  TFormWriter = class(TWriter);     // its protected WritePrefix and WriteValue

{ a form's binary data (from its signature on) copied from Input to Output with every string that
  has characters beyond ASCII as a WideString. D6 Studio's text is UTF-8 (UTF-8 mode),
  and the VCL writes such a string as its bytes (TWriter.WriteString sees no difference between it
  and its UTF-8); Delphi's writer (ObjectBinaryToText) writes a WideString in Delphi's Unicode
  notation, #954#945... - as Delphi 6 writes a form with characters beyond ASCII. The form file
  stays ASCII; Delphi 6, dcc32 and programs in any
  code page read it. }
procedure StringsToWide(Input, Output: TStream);
var
  R: TReader;
  W: TFormWriter;

  procedure CopyValue; forward;

  { a string as vaWString, always: TWriter.WriteWideString writes the shorter UTF-8 form, and
    as a plain string (vaString, its bytes in the form's text) where the implicit conversion is
    UTF-8 - in UTF-8 mode, for a string with more ASCII than other characters }
  procedure WriteWide(const S: WideString);
  var
    L: Integer;
  begin
    W.WriteValue(vaWString);
    L := Length(S);
    W.Write(L, SizeOf(L));
    if L > 0 then W.Write(Pointer(S)^, L * SizeOf(WideChar));
  end;

  { properties up to the end of their list }
  procedure CopyProperties;
  begin
    while not R.EndOfList do
    begin
      W.WriteStr(R.ReadStr);
      CopyValue;
    end;
    R.ReadListEnd;
    W.WriteListEnd;
  end;

  procedure CopyValue;
  var
    S: string;
    N: Integer;
  begin
    case R.NextValue of
      vaList:
        begin
          R.ReadValue;
          W.WriteValue(vaList);
          while not R.EndOfList do CopyValue;
          R.ReadListEnd;
          W.WriteListEnd;
        end;
      vaInt8, vaInt16, vaInt32: W.WriteInteger(R.ReadInteger);
      vaInt64: W.WriteInteger(R.ReadInt64);
      vaExtended: W.WriteFloat(R.ReadFloat);
      vaSingle: W.WriteSingle(R.ReadSingle);
      vaCurrency: W.WriteCurrency(R.ReadCurrency);
      vaDate: W.WriteDate(R.ReadDate);
      vaString, vaLString:
        begin
          S := R.ReadString;
          if HasHighBytes(S) then WriteWide(IdeTextToWide(S)) else W.WriteString(S);
        end;
      vaWString, vaUTF8String: WriteWide(R.ReadWideString);
      vaIdent, vaFalse, vaTrue, vaNil, vaNull: W.WriteIdent(R.ReadIdent);
      vaBinary:
        begin
          R.ReadValue;
          R.Read(N, SizeOf(N));
          SetLength(S, N);
          if N > 0 then R.Read(S[1], N);
          W.WriteValue(vaBinary);
          W.Write(N, SizeOf(N));
          if N > 0 then W.Write(S[1], N);
        end;
      vaSet:
        begin
          R.ReadValue;
          W.WriteValue(vaSet);
          repeat
            S := R.ReadStr;
            W.WriteStr(S);
          until S = '';
        end;
      vaCollection:
        begin
          R.ReadValue;
          W.WriteValue(vaCollection);
          while not R.EndOfList do
          begin
            if R.NextValue in [vaInt8, vaInt16, vaInt32] then W.WriteInteger(R.ReadInteger);
            R.CheckValue(vaList);
            W.WriteListBegin;
            CopyProperties;
          end;
          R.ReadListEnd;
          W.WriteListEnd;
        end;
    else
      raise EReadError.Create('Invalid form data');
    end;
  end;

  procedure CopyObject;
  var
    Flags: TFilerFlags;
    Pos: Integer;
  begin
    R.ReadPrefix(Flags, Pos);
    W.WritePrefix(Flags, Pos);
    W.WriteStr(R.ReadStr);           // class
    W.WriteStr(R.ReadStr);           // name
    CopyProperties;
    while not R.EndOfList do CopyObject;
    R.ReadListEnd;
    W.WriteListEnd;
  end;

begin
  R := TReader.Create(Input, 4096);
  try
    W := TFormWriter.Create(Output, 4096);
    try
      R.ReadSignature;
      W.WriteSignature;
      CopyObject;
    finally
      W.Free;
    end;
  finally
    R.Free;
  end;
end;

function FormText(Bin: TStream): string;
var
  Wide: TMemoryStream;
  Txt: TStringStream;
begin
  Wide := TMemoryStream.Create;
  Txt := TStringStream.Create('');
  try
    StringsToWide(Bin, Wide);
    Wide.Position := 0;
    ObjectBinaryToText(Wide, Txt);
    Result := Txt.DataString;
  finally
    Txt.Free;
    Wide.Free;
  end;
end;

function DfmBinaryToText(const Data: string): string;
var
  InS: TStringStream;
begin
  InS := TStringStream.Create(Data);
  try
    if (Data <> '') and (Data[1] = #$FF) then InS.ReadResHeader;
    Result := FormText(InS);
  finally
    InS.Free;
  end;
end;

{ a form's text as a binary form file: its strings beyond ASCII as WideStrings (StringsToWide -
  the VCL's ObjectTextToResource would write them as UTF-8 bytes in UTF-8 mode), after the
  resource header that names the root's class, as ObjectTextToResource writes it. Written into a
  memory stream: FixupResourceHeader writes the size back into the header, and a TStringStream
  would cut the form off there (Delphi 6's TStringStream.Write sets the string's length to the
  end of each write) }
function DfmTextToStream(const Text: string): string;
var
  InS: TStringStream;
  Bin, Wide: TMemoryStream;
begin
  InS := TStringStream.Create(Text);
  Bin := TMemoryStream.Create;
  Wide := TMemoryStream.Create;
  try
    ObjectTextToBinary(InS, Bin);
    Bin.Position := 0;
    StringsToWide(Bin, Wide);
    SetString(Result, PChar(Wide.Memory), Wide.Size);
  finally
    InS.Free;
    Bin.Free;
    Wide.Free;
  end;
end;

function DfmTextToBinary(const Text: string): string;
var
  OutS: TMemoryStream;
  S, ObjName, ObjClass: string;
  Fixup: Integer;
begin
  S := DfmTextToStream(Text);
  OutS := TMemoryStream.Create;
  try
    if not DfmObjectHeader(Text, ObjName, ObjClass) then ObjClass := '';
    OutS.WriteResourceHeader(ObjClass, Fixup);
    if S <> '' then OutS.WriteBuffer(S[1], Length(S));
    OutS.FixupResourceHeader(Fixup);
    SetString(Result, PChar(OutS.Memory), OutS.Size);
  finally
    OutS.Free;
  end;
end;

function DfmTextAndHeader(const Data: string; out Text, FormName, FormClass: string): Boolean;
begin
  if DfmIsBinary(Data) then Text := DfmBinaryToText(Data) else Text := Data;
  FormName := '';
  FormClass := '';
  Result := DfmObjectHeader(Text, FormName, FormClass);
end;

end.
