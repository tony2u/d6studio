{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit SdCompat;

{ D6 Studio - the Delphi 7 RTL/VCL members that Delphi 6 does not have, as
  functions of the IDE's own.

  The modernized RTL/VCL may only append to Delphi 6's units: a member added to
  an existing class would make Delphi 6 reject every DCU compiled against the
  original class ("compiled with a different version of ..."), which is what
  the patch must not do. So where the IDE was written against a D7-only member
  of an existing class, the shim lives here. }

interface

uses
  Classes;

{ TStrings.ValueFromIndex[Index] of Delphi 7: the text after the first '=' of
  the line at Index, '' when the line has no '=' or Index is not in the list. }
function ValueFromIndex(Strings: TStrings; Index: Integer): string;

implementation

function ValueFromIndex(Strings: TStrings; Index: Integer): string;
begin
  if Index >= 0 then
    Result := Copy(Strings[Index], Length(Strings.Names[Index]) + 2, MaxInt)
  else
    Result := '';
end;

end.