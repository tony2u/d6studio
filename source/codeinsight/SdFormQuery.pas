{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdFormQuery;

{ D6 Studio - Search | Find in Forms and Replace in Forms on a form's text (SdDfmText): which components and
  properties a query finds, and the edits a replacement makes of the text - a property's value set or removed, a
  component's class replaced -, the new name a pattern gives a component. Needs nothing of the IDE: what it knows of
  classes and of regular expressions it asks its caller. }

interface

uses
  Classes, SdPasLex, SdDfmText;

type
  { AClassName is Base or derives from it }
  TFormClassIs = function(const AClassName, Base: string): Boolean of object;
  { a property's value matched as the caller matches text (a regular expression) }
  TFormValueMatch = function(const Value: string): Boolean of object;

  TFormHit = class
  public
    Obj: TDfmObject;
    Prop: TDfmProp;              // the property that matched; nil when the query asks for none
  end;

  TFormQuery = class
  public
    ClassMask: string;           // '' any class; * and ? as in file names
    Descendants: Boolean;        // a class derived from ClassMask (no mask then) counts too
    NameMask: string;            // '' any name
    PropMask: string;            // '' any property, or none when ValueText is '' too
    ValueText: string;           // '' any value
    MatchCase: Boolean;
    WholeValue: Boolean;         // the value is ValueText, not only holds it
    OnClassIs: TFormClassIs;
    OnValueMatch: TFormValueMatch;   // set: it alone decides on a value
    function ObjectMatches(O: TDfmObject): Boolean;
    function PropMatches(Pr: TDfmProp): Boolean;
    function ValueMatches(const Value: string): Boolean;
    { the hits of a form's text into Hits (TFormHit, the caller frees them), in the text's order: a matching
      component once when the query names no property and no value, else each of its matching properties }
    procedure Find(D: TDfmText; Hits: TList);
  end;

{ S fits Mask (* any text, ? one character; case ignored); Star: what the first * stood for }
function MaskMatch(const Mask, S: string; out Star: string): Boolean;
function MaskMatches(const Mask, S: string): Boolean;
{ the new name of Name that NewPattern gives: its * stands for what OldMask's first * matched ('' and * alone:
  the whole name); False when Name does not fit OldMask }
function MaskRename(const OldMask, NewPattern, Name: string; out NewName: string): Boolean;

{ the edits of a form's text (into E, offsets of D's text): the property Path of O set to ValueText (form text) -
  its value replaced, or a new line before O's first component or its end -; a property's line(s) removed; O's
  class replaced }
procedure DfmSetValue(D: TDfmText; O: TDfmObject; const Path, ValueText: string; E: TEdits);
procedure DfmRemoveProp(Pr: TDfmProp; E: TEdits);
procedure DfmSetClass(O: TDfmObject; const NewClass: string; E: TEdits);

implementation

uses
  SysUtils;

{ ---------------------------------------------------------------------------- }
{ masks }

function MaskMatch(const Mask, S: string; out Star: string): Boolean;
var
  M, T: string;
  FirstStar: Integer;

  function Match(I, J: Integer): Boolean;
  var
    K: Integer;
  begin
    Result := False;
    while I <= Length(M) do
    begin
      if M[I] = '*' then
      begin
        { the shortest text first: a * stands for as little as it can }
        for K := J to Length(T) + 1 do
          if Match(I + 1, K) then
          begin
            if I = FirstStar then Star := Copy(S, J, K - J);
            Result := True;
            Exit;
          end;
        Exit;
      end;
      if (J > Length(T)) or ((M[I] <> '?') and (M[I] <> T[J])) then Exit;
      Inc(I);
      Inc(J);
    end;
    Result := J > Length(T);
  end;

begin
  Star := '';
  M := UpperCase(Mask);
  T := UpperCase(S);
  FirstStar := Pos('*', M);
  Result := Match(1, 1);
end;

function MaskMatches(const Mask, S: string): Boolean;
var
  Star: string;
begin
  Result := (Mask = '') or MaskMatch(Mask, S, Star);
end;

function MaskRename(const OldMask, NewPattern, Name: string; out NewName: string): Boolean;
var
  Star, Mask: string;
  P: Integer;
begin
  NewName := '';
  Mask := OldMask;
  if Mask = '' then Mask := '*';
  Result := MaskMatch(Mask, Name, Star);
  if not Result then Exit;
  if Pos('*', Mask) = 0 then Star := Name;
  P := Pos('*', NewPattern);
  if P = 0 then NewName := NewPattern
  else NewName := Copy(NewPattern, 1, P - 1) + Star + Copy(NewPattern, P + 1, MaxInt);
end;

{ ---------------------------------------------------------------------------- }
{ TFormQuery }

function TFormQuery.ObjectMatches(O: TDfmObject): Boolean;
begin
  Result := False;
  if ClassMask <> '' then
    if not MaskMatches(ClassMask, O.ClassName) and
      not (Descendants and Assigned(OnClassIs) and OnClassIs(O.ClassName, ClassMask)) then Exit;
  Result := MaskMatches(NameMask, O.Name);
end;

function TFormQuery.ValueMatches(const Value: string): Boolean;
begin
  if Assigned(OnValueMatch) then Result := OnValueMatch(Value)
  else if ValueText = '' then Result := True
  else if WholeValue then
  begin
    if MatchCase then Result := Value = ValueText
    else Result := WideSameText(DfmTextWide(Value), DfmTextWide(ValueText));
  end
  else if MatchCase then Result := Pos(ValueText, Value) > 0
  else Result := Pos(WideUpperCase(DfmTextWide(ValueText)), WideUpperCase(DfmTextWide(Value))) > 0;
end;

function TFormQuery.PropMatches(Pr: TDfmProp): Boolean;
begin
  Result := MaskMatches(PropMask, Pr.Path) and ((ValueText = '') or ValueMatches(Pr.Value));
end;

procedure TFormQuery.Find(D: TDfmText; Hits: TList);
var
  I, K: Integer;
  O: TDfmObject;
  H: TFormHit;
begin
  for I := 0 to D.Objects.Count - 1 do
  begin
    O := TDfmObject(D.Objects[I]);
    if not ObjectMatches(O) then Continue;
    if (PropMask = '') and (ValueText = '') then
    begin
      H := TFormHit.Create;
      H.Obj := O;
      Hits.Add(H);
      Continue;
    end;
    for K := 0 to O.Props.Count - 1 do
      if PropMatches(TDfmProp(O.Props[K])) then
      begin
        H := TFormHit.Create;
        H.Obj := O;
        H.Prop := TDfmProp(O.Props[K]);
        Hits.Add(H);
      end;
  end;
end;

{ ---------------------------------------------------------------------------- }
{ edits }

procedure DfmSetValue(D: TDfmText; O: TDfmObject; const Path, ValueText: string; E: TEdits);
var
  Pr: TDfmProp;
  At: Integer;
begin
  Pr := O.FindProp(Path);
  if Pr <> nil then
  begin
    if Pr.Raw <> ValueText then E.Add(Pr.ValueStart, Pr.ValueEnd - Pr.ValueStart, ValueText);
    Exit;
  end;
  { a property the VCL writes before the components the object holds }
  if O.Children.Count > 0 then At := TDfmObject(O.Children[0]).LineStart else At := O.EndLine;
  E.Add(At, 0, StringOfChar(' ', O.Indent + 2) + Path + ' = ' + ValueText + DetectEOL(D.Text));
end;

procedure DfmRemoveProp(Pr: TDfmProp; E: TEdits);
begin
  E.Add(Pr.LineStart, Pr.NextLine - Pr.LineStart, '');
end;

procedure DfmSetClass(O: TDfmObject; const NewClass: string; E: TEdits);
begin
  if O.ClassStart >= 0 then E.Add(O.ClassStart, Length(O.ClassName), NewClass);
end;

end.
