{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdFormTools;

{ D6 Studio - Search | Find in Forms and Replace in Forms for the main window: the forms a search reaches and their
  texts, the query (SdFormQuery) with what the IDE knows of the registered classes, the hits in Search Results and a
  hit's component selected on its form, and a replacement planned as a refactoring's changes in the Refactorings view
  (SdRefactorTools): a property's value - checked against the class's published properties -, a property removed, a
  class replaced together with its unit's field and uses clause and the forms that inherit the component, components
  renamed through Rename. The main form (SdMain's TAppBuilder) owns one TSdFormTools; Search | Find in Forms and
  Replace in Forms call it. }

interface

uses
  Classes, Forms, Controls, SdPasLex, SdDialogs, SdDfmText, SdFormQuery, SdRefactor, SdSciEdit;

type
  { a form a search reaches: its unit and form file, and while a replacement is planned its text read, the edits of
    that text and its unit's text before and after }
  TSdFormRef = class
  public
    Pas, DfmFile: string;
    D: TDfmText;
    E: TEdits;
    Src, NewSrc: string;
    destructor Destroy; override;
    function Edits: TEdits;          // E, made when first needed
  end;

  TSdFormTools = class
  private
    FMain: TForm;                    // the main form (TAppBuilder: this unit's interface cannot name it)
    FOpts: TFindInFormsRec;
    FMatchEdit: TSciEdit;            // the regular expressions' matcher: the code editor's search, on a text of its own
    FNewCls: TComponentClass;        // Replace Class: the new class ...
    FNewNames: TStringList;          // ... the names its form text may hold (ClassNames) ...
    FNewKnown, FNewAccepts: Boolean; // ... whether they are known, whether it holds components
    function ClassIs(const AClassName, Base: string): Boolean;
    function RegexMatch(const Value: string): Boolean;
    function NewQuery: TFormQuery;
    procedure GetForms(Forms: TStrings);
    function ReadForm(F: TSdFormRef): Boolean;
    procedure RunFind;
    procedure RunReplace;
    function PlanFormEdits(R: TRefactoring; F: TSdFormRef; Hits: TList; Changed: TStrings): Integer;
    function PlanRenames(R: TRefactoring; F: TSdFormRef; Hits: TList): Integer;
    procedure FollowDescendants(R: TRefactoring; Forms, Changed: TStrings);
    procedure DropUnreadable(R: TRefactoring; F: TSdFormRef; O: TDfmObject);
    function ValueText(O: TDfmObject; const Path, Typed: string; out Text, Error: string): Boolean;
    procedure ResultOpen(Sender: TObject; const FileName: string; Line: Integer);
  public
    constructor Create(Main: TForm);
    destructor Destroy; override;
    { Search | Find in Forms (Replace False) and Search | Replace in Forms }
    procedure FindInForms(Replace: Boolean);
    { a form file's row of Find in Forms: the form shown with the component at Line selected (a form without a unit:
      its file at that line) }
    procedure OpenHit(const FileName: string; Line: Integer);
  end;

implementation

uses
  Windows, SysUtils, SdMain, SdEditorPage, SdFileNames, SdEncoding, SdFormSrc, SdDesignHost,
  SdRefactorTools, SdHash, SdSearchResults,
  TypInfo;                         { last: its type kinds before SdPasLex's token kinds }

type
  { the names a class's DefineProperties gives (TComponent's Left and Top of a non-visual component, a list's Strings
    ...): what a form file may hold of an instance besides its published properties }
  TNameFiler = class(TFiler)
  public
    Names: TStrings;
    procedure DefineProperty(const Name: string; ReadData: TReaderProc; WriteData: TWriterProc;
      HasData: Boolean); override;
    procedure DefineBinaryProperty(const Name: string; ReadData, WriteData: TStreamProc;
      HasData: Boolean); override;
    procedure FlushBuffer; override;
  end;

  TPersistentAccess = class(TPersistent);

procedure TNameFiler.DefineProperty(const Name: string; ReadData: TReaderProc; WriteData: TWriterProc;
  HasData: Boolean);
begin
  Names.Add(Name);
end;

procedure TNameFiler.DefineBinaryProperty(const Name: string; ReadData, WriteData: TStreamProc; HasData: Boolean);
begin
  Names.Add(Name);
end;

procedure TNameFiler.FlushBuffer;
begin
end;

destructor TSdFormRef.Destroy;
begin
  D.Free;
  E.Free;
  inherited Destroy;
end;

function TSdFormRef.Edits: TEdits;
begin
  if E = nil then E := TEdits.Create;
  Result := E;
end;

function M(F: TForm): TAppBuilder;
begin
  Result := TAppBuilder(F);
end;

procedure FreeForms(Forms: TStrings);
var
  I: Integer;
begin
  for I := 0 to Forms.Count - 1 do Forms.Objects[I].Free;
  Forms.Free;
end;

procedure FreeHits(Hits: TList);
var
  I: Integer;
begin
  for I := 0 to Hits.Count - 1 do TObject(Hits[I]).Free;
  Hits.Clear;
end;

{ ---------------------------------------------------------------------------- }

constructor TSdFormTools.Create(Main: TForm);
begin
  inherited Create;
  FMain := Main;
  FOpts.Where := 0;
  FOpts.Recurse := True;
  FNewNames := TStringList.Create;
  FNewNames.Sorted := True;
  FNewNames.Duplicates := dupIgnore;
end;

destructor TSdFormTools.Destroy;
begin
  FNewNames.Free;
  inherited Destroy;
end;

{ a class of the loaded packages that is Base or derives from it - Base by its name, also an abstract one
  (TCustomEdit, TWinControl); the form's own classes are not registered }
function TSdFormTools.ClassIs(const AClassName, Base: string): Boolean;
var
  C: TClass;
begin
  Result := SameText(AClassName, Base);
  C := DesignHost.FindComponentClass(AClassName);
  while not Result and (C <> nil) do
  begin
    Result := SameText(C.ClassName, Base);
    C := C.ClassParent;
  end;
end;

function TSdFormTools.RegexMatch(const Value: string): Boolean;
var
  Hi: Integer;
  Found: TList;
  Pattern: string;
begin
  if FMatchEdit = nil then FMatchEdit := TSciEdit.Create(FMain);
  FMatchEdit.LoadFromStringAs(Value, IdeEncoding);
  Pattern := FOpts.ValueText;
  if FOpts.WholeValue then Pattern := '^(' + Pattern + ')$';
  Found := TList.Create;
  try
    Hi := -1;
    Result := FMatchEdit.FindMatches(Pattern, '', FOpts.MatchCase, False, True, False, 0, Hi, Found) > 0;
    FreeHits(Found);
  finally
    Found.Free;
  end;
end;

function TSdFormTools.NewQuery: TFormQuery;
begin
  Result := TFormQuery.Create;
  Result.ClassMask := FOpts.ClassMask;
  Result.Descendants := FOpts.Descendants and (Pos('*', FOpts.ClassMask) = 0) and (Pos('?', FOpts.ClassMask) = 0);
  Result.NameMask := FOpts.NameMask;
  Result.PropMask := FOpts.PropMask;
  Result.ValueText := FOpts.ValueText;
  Result.MatchCase := FOpts.MatchCase;
  Result.WholeValue := FOpts.WholeValue;
  Result.OnClassIs := ClassIs;
  if FOpts.RegExp and (FOpts.ValueText <> '') then Result.OnValueMatch := RegexMatch;
end;

{ the forms of the chosen place: a TSdFormRef each (the caller frees them) - a unit's form as a refactoring reads it:
  its open page's, else its form file beside it }
procedure TSdFormTools.GetForms(Forms: TStrings);
var
  Files: TStringList;
  I: Integer;
  P: TEditorPage;
  F: TSdFormRef;
  DfmFile: string;
begin
  Files := TStringList.Create;
  try
    M(FMain).Refactorings.PlaceFiles(FOpts.Where, FOpts.Directory, '*.dfm', FOpts.Recurse, Files);
    for I := 0 to Files.Count - 1 do
    begin
      if FOpts.Where = 3 then DfmFile := Files[I]
      else
      begin
        if not SameText(ExtractFileExt(Files[I]), '.pas') then Continue;
        P := M(FMain).FindPage(Files[I]);
        if (P <> nil) and P.HasForm then DfmFile := P.FormFileName
        else if (P = nil) and FileExistsU(ChangeFileExt(Files[I], '.dfm')) then DfmFile := ChangeFileExt(Files[I], '.dfm')
        else Continue;
      end;
      F := TSdFormRef.Create;
      F.DfmFile := DfmFile;
      F.Pas := ChangeFileExt(DfmFile, '.pas');
      if FOpts.Where <> 3 then F.Pas := Files[I];
      Forms.AddObject(F.DfmFile, F);
    end;
  finally
    Files.Free;
  end;
end;

{ a form's text, as the Refactorings view's Apply checks it again: the open form's, else its file's }
function TSdFormTools.ReadForm(F: TSdFormRef): Boolean;
var
  Text: string;
begin
  Result := M(FMain).Refactorings.RefCurrentText(F.DfmFile, Text);
  if Result then F.D := TDfmText.Create(Text);
end;

procedure TSdFormTools.FindInForms(Replace: Boolean);
begin
  FOpts.Replace := Replace;
  if (FOpts.Directory = '') and (M(FMain).CurrentProject <> nil) then
    FOpts.Directory := ExcludeTrailingPathDelimiter(M(FMain).CurrentProject.Dir);
  if not FindInFormsDialog(FMain, FOpts) then Exit;
  if Replace then RunReplace else RunFind;
end;

{ a hit's line of Search Results: Form1.dfm(12): Edit1: TEdit  Font.Name = 'MS Sans Serif' }
function HitText(H: TFormHit): string;
var
  O: TDfmObject;
begin
  O := H.Obj;
  if O.Name <> '' then Result := O.Name + ': ' + O.ClassName else Result := O.ClassName;
  if H.Prop <> nil then
  begin
    Result := Result + '  ' + H.Prop.Path;
    if H.Prop.Item >= 0 then Result := Result + Format(' [%d]', [H.Prop.Item]);
    if H.Prop.Kind in [dvkList, dvkCollection, dvkBinary] then Result := Result + ' = ...'
    else Result := Result + ' = ' + StringReplace(StringReplace(H.Prop.Raw, #13, ' ', [rfReplaceAll]), #10, '',
      [rfReplaceAll]);
  end;
end;

procedure TSdFormTools.RunFind;
var
  Forms: TStringList;
  Hits: TList;
  Q: TFormQuery;
  I, K, Count, Files, Unread: Integer;
  F: TSdFormRef;
  Text, Line: string;
  View: TSearchResultsView;
begin
  Forms := TStringList.Create;
  Hits := TList.Create;
  Q := NewQuery;
  View := M(FMain).SearchResults;
  Screen.Cursor := crHourGlass;
  try
    GetForms(Forms);
    Count := 0;
    Files := 0;
    Unread := 0;
    View.BeginResults(ResultOpen);
    try
      for I := 0 to Forms.Count - 1 do
      begin
        F := TSdFormRef(Forms.Objects[I]);
        if not ReadForm(F) then
        begin
          Inc(Unread);
          View.AddResult(F.DfmFile + ': could not be read', DisplayPath(F.DfmFile) + ': could not be read');
          Continue;
        end;
        Q.Find(F.D, Hits);
        if Hits.Count > 0 then Inc(Files);
        for K := 0 to Hits.Count - 1 do
        begin
          if TFormHit(Hits[K]).Prop <> nil then Line := IntToStr(TFormHit(Hits[K]).Prop.Line)
          else Line := IntToStr(TFormHit(Hits[K]).Obj.Line);
          Text := HitText(TFormHit(Hits[K]));
          View.AddResult(F.DfmFile + '(' + Line + '): ' + Text,
            DisplayPath(F.DfmFile) + WideString('(' + Line + '): ') + IdeTextToWide(Text));
          Inc(Count);
        end;
        FreeHits(Hits);
        FreeAndNil(F.D);
      end;
    finally
      View.EndResults;
    end;
    M(FMain).MainServices.ShowStatus(SearchSummary(Count, Files, Forms.Count, Unread, 'form'));
  finally
    Screen.Cursor := crDefault;
    Q.Free;
    FreeHits(Hits);
    Hits.Free;
    FreeForms(Forms);
  end;
  M(FMain).ShowBottom(BT_SEARCH);
end;

{ ---------------------------------------------------------------------------- }
{ Replace in Forms }

{ the value Typed as form text for the property Path of O's class: checked against the published properties of the
  registered class - a string quoted, an enumeration's, a set's, an integer's identifier or number, a component's
  name, a handler's -; a class D6 Studio does not know keeps the kind of the value the form has, else Typed as it is }
function TSdFormTools.ValueText(O: TDfmObject; const Path, Typed: string; out Text, Error: string): Boolean;
var
  C: TClass;
  PI: PPropInfo;
  TI: PTypeInfo;
  Seg, Rest, T, Item: string;
  P, V: Integer;
  V64: Int64;
  F: Extended;
  ToInt: TIdentToInt;
  Items: TStringList;
  Old: TDfmProp;
  Sep: Char;
begin
  Result := False;
  Text := '';
  Error := '';
  T := Trim(Typed);
  C := DesignHost.FindComponentClass(O.ClassName);
  if C = nil then
  begin
    Old := O.FindProp(Path);
    if ((Old <> nil) and (Old.Kind = dvkString)) or
      ((Old = nil) and not DfmIsName(T) and not ((T <> '') and (T[1] in ['0'..'9', '-', '[', '''', '#']))) then
      Text := DfmQuote(DfmTextWide(Typed))
    else
      Text := T;
    Result := True;
    Exit;
  end;
  { the property along the path: a published property of the class, of its objects' classes }
  Rest := Path;
  repeat
    P := Pos('.', Rest);
    if P > 0 then
    begin
      Seg := Copy(Rest, 1, P - 1);
      Rest := Copy(Rest, P + 1, MaxInt);
    end
    else
    begin
      Seg := Rest;
      Rest := '';
    end;
    PI := GetPropInfo(C, Seg);
    if PI = nil then
    begin
      Error := Format('%s has no published property %s.', [C.ClassName, Seg]);
      Exit;
    end;
    if Rest <> '' then
    begin
      if PI^.PropType^^.Kind <> tkClass then
      begin
        Error := Format('%s.%s holds no properties.', [C.ClassName, Seg]);
        Exit;
      end;
      C := GetTypeData(PI^.PropType^)^.ClassType;
    end;
  until Rest = '';
  TI := PI^.PropType^;
  case TI^.Kind of
    tkString, tkLString, tkWString:
      Text := DfmQuote(DfmTextWide(Typed));
    tkChar, tkWChar:
      if Length(DfmTextWide(Typed)) = 1 then Text := DfmQuote(DfmTextWide(Typed))
      else Error := Format('%s takes one character.', [Path]);
    tkInteger:
      begin
        ToInt := FindIdentToInt(TI);
        if Assigned(ToInt) and ToInt(T, V) then Text := T
        else if TryStrToInt(T, V) then Text := IntToStr(V)
        else Error := Format('%s takes a whole number.', [Path]);
      end;
    tkInt64:
      if TryStrToInt64(T, V64) then Text := IntToStr(V64)
      else Error := Format('%s takes a whole number.', [Path]);
    tkEnumeration:
      begin
        V := GetEnumValue(TI, T);
        if V >= 0 then Text := GetEnumName(TI, V)
        else Error := Format('%s takes one of the names of %s.', [Path, TI^.Name]);
      end;
    tkSet:
      begin
        Items := TStringList.Create;
        try
          Items.CommaText := StringReplace(StringReplace(T, '[', '', []), ']', '', []);
          for P := 0 to Items.Count - 1 do
          begin
            Item := Trim(Items[P]);
            if Item = '' then Continue;
            V := GetEnumValue(GetTypeData(TI)^.CompType^, Item);
            if V < 0 then
            begin
              Error := Format('%s is no member of %s.', [Item, TI^.Name]);
              Exit;
            end;
            if Text <> '' then Text := Text + ', ';
            Text := Text + GetEnumName(GetTypeData(TI)^.CompType^, V);
          end;
          Text := '[' + Text + ']';
        finally
          Items.Free;
        end;
      end;
    tkFloat:
      begin
        Sep := DecimalSeparator;
        DecimalSeparator := '.';
        try
          if TryStrToFloat(T, F) then Text := T
          else Error := Format('%s takes a number, with a point for its decimals.', [Path]);
        finally
          DecimalSeparator := Sep;
        end;
      end;
    tkClass:
      if not GetTypeData(TI)^.ClassType.InheritsFrom(TComponent) then
        Error := Format('%s is an object: set its properties (%s.Name).', [Path, Path])
      else if DfmIsName(T) then Text := T
      else Error := Format('%s takes the name of a component.', [Path]);
    tkMethod:
      if IsValidIdent(T) then Text := T
      else Error := Format('%s takes the name of an event handler.', [Path]);
  else
    Error := Format('Replace in Forms does not set %s (%s).', [Path, TI^.Name]);
  end;
  Result := Error = '';
end;

{ the published properties and the defined ones of an instance of C: what its form text may hold; False: no
  instance could be made }
function ClassNames(C: TComponentClass; Names: TStrings; out AcceptsControls: Boolean): Boolean;
var
  Inst: TComponent;
  Filer: TNameFiler;
  Stream: TMemoryStream;
  Props: PPropList;
  N, I: Integer;
begin
  AcceptsControls := not C.InheritsFrom(TControl);
  N := GetPropList(C.ClassInfo, tkProperties + tkMethods, nil);
  GetMem(Props, N * SizeOf(PPropInfo));
  try
    GetPropList(C.ClassInfo, tkProperties + tkMethods, Props);
    for I := 0 to N - 1 do Names.Add(Props^[I]^.Name);
  finally
    FreeMem(Props);
  end;
  try
    Inst := C.Create(nil);
    try
      if Inst is TControl then AcceptsControls := csAcceptsControls in TControl(Inst).ControlStyle;
      Stream := TMemoryStream.Create;
      Filer := TNameFiler.Create(Stream, 64);
      try
        Filer.Names := Names;
        TPersistentAccess(Inst).DefineProperties(Filer);
      finally
        Filer.Free;
        Stream.Free;
      end;
    finally
      Inst.Free;
    end;
    Result := True;
  except
    Result := False;
  end;
end;

{ Set, Remove and Replace Class of one form: the edits of its text into F.E, for a class its unit's new text
  (F.NewSrc) and 'form class'#9'component'#9'old class' into Changed; the number of components changed }
function TSdFormTools.PlanFormEdits(R: TRefactoring; F: TSdFormRef; Hits: TList; Changed: TStrings): Integer;
var
  D: TDfmText;
  Done: TPointerSet;
  I: Integer;
  O: TDfmObject;
  Pr: TDfmProp;
  Text, Error, Where, UnitName: string;
begin
  Result := 0;
  D := F.D;
  { the unit's field takes the new class: its text read only for this }
  if (FOpts.Action = fraReplaceClass) and M(FMain).Refactorings.RefGetSource(F.Pas, F.Src) then F.NewSrc := F.Src;
  Done := TPointerSet.Create;
  try
    for I := 0 to Hits.Count - 1 do
    begin
      O := TFormHit(Hits[I]).Obj;
      if Done.Has(O) then Continue;
      Done.Add(O);
      Where := ExtractFileName(F.DfmFile) + ': ' + O.Name;
      case FOpts.Action of
        fraSetValue:
          if not ValueText(O, FOpts.Target, FOpts.NewValue, Text, Error) then
            R.Notes.Add(Where + ': ' + Error)
          else
          begin
            DfmSetValue(D, O, FOpts.Target, Text, F.Edits);
            Inc(Result);
          end;
        fraRemoveProp:
          begin
            Pr := O.FindProp(FOpts.Target);
            if Pr <> nil then
            begin
              DfmRemoveProp(Pr, F.Edits);
              Inc(Result);
            end;
          end;
        fraReplaceClass:
          begin
            if (O.Parent = nil) or O.InFrame or (O.Kind <> dokObject) then
            begin
              R.Notes.Add(Where + ': left as it is - the form itself, an inherited component or a frame''s part');
              Continue;
            end;
            if SameText(O.ClassName, FNewCls.ClassName) then Continue;
            if (O.Children.Count > 0) and not FNewAccepts then
            begin
              R.Notes.Add(Format('%s: left as it is - %s holds no components', [Where, FNewCls.ClassName]));
              Continue;
            end;
            DropUnreadable(R, F, O);
            DfmSetClass(O, FNewCls.ClassName, F.Edits);
            if (F.NewSrc <> '') and not FSSetFieldType(F.NewSrc, D.Root.ClassName, O.Name, FNewCls.ClassName) then
              R.Notes.Add(Format('%s: no field %s in %s', [Where, O.Name, ExtractFileName(F.Pas)]));
            Changed.Add(D.Root.ClassName + #9 + O.Name + #9 + O.ClassName);
            Inc(Result);
          end;
      end;
    end;
    if (FOpts.Action = fraReplaceClass) and (Result > 0) and (F.NewSrc <> '') then
    begin
      UnitName := ClassUnitName(FNewCls);
      if (UnitName <> '') and not FSAddUses(F.NewSrc, UnitName, True) then
        R.Notes.Add(Format('%s: add %s to its uses clause', [ExtractFileName(F.Pas), UnitName]));
    end;
  finally
    Done.Free;
  end;
end;

{ Replace Class of O: what the new class cannot read is left out of the form text - a property it does not have, an
  event whose handler takes other parameters }
procedure TSdFormTools.DropUnreadable(R: TRefactoring; F: TSdFormRef; O: TDfmObject);
var
  K: Integer;
  Pr: TDfmProp;
  Seg, Where: string;
  OldCls: TComponentClass;
  NewPI, OldPI: PPropInfo;
begin
  Where := ExtractFileName(F.DfmFile) + ': ' + O.Name;
  if not FNewKnown then
  begin
    R.Notes.Add(Format('%s: its properties not checked - no %s could be made', [Where, FNewCls.ClassName]));
    Exit;
  end;
  OldCls := DesignHost.FindComponentClass(O.ClassName);
  for K := 0 to O.Props.Count - 1 do
  begin
    Pr := TDfmProp(O.Props[K]);
    if Pr.Item >= 0 then Continue;
    Seg := Pr.Path;
    if Pos('.', Seg) > 0 then Seg := Copy(Seg, 1, Pos('.', Seg) - 1);
    if FNewNames.IndexOf(Seg) < 0 then
    begin
      DfmRemoveProp(Pr, F.Edits);
      R.Notes.Add(Format('%s: %s left out - %s has no such property', [Where, Pr.Path, FNewCls.ClassName]));
      Continue;
    end;
    NewPI := GetPropInfo(FNewCls, Seg);
    if (NewPI <> nil) and (NewPI^.PropType^^.Kind = tkMethod) and (OldCls <> nil) then
    begin
      OldPI := GetPropInfo(OldCls, Seg);
      if (OldPI <> nil) and not SameText(OldPI^.PropType^^.Name, NewPI^.PropType^^.Name) then
      begin
        DfmRemoveProp(Pr, F.Edits);
        R.Notes.Add(Format('%s: %s left out - its handler is a %s, %s takes a %s', [Where, Pr.Path,
          OldPI^.PropType^^.Name, FNewCls.ClassName, NewPI^.PropType^^.Name]));
      end;
    end;
  end;
end;

{ a class replaced in a form: the forms of the search derived from it name the component as inherited with its old
  class - that class follows, and what the new class cannot read is left out there too }
procedure TSdFormTools.FollowDescendants(R: TRefactoring; Forms, Changed: TStrings);
var
  Files: TStringList;
  I, K: Integer;
  F: TSdFormRef;
  O: TDfmObject;
  Parts: TStringList;
begin
  Files := TStringList.Create;
  Parts := TStringList.Create;
  try
    Parts.Delimiter := #9;
    M(FMain).Refactorings.RefactorFiles(Files);
    for I := 0 to Forms.Count - 1 do
    begin
      F := TSdFormRef(Forms.Objects[I]);
      if F.D = nil then Continue;
      for K := 0 to Changed.Count - 1 do
      begin
        Parts.DelimitedText := Changed[K];
        if SameText(F.D.Root.ClassName, Parts[0]) or
          not R.ClassIs(M(FMain).CodeInsightEngine, Files, F.D.Root.ClassName, Parts[0]) then Continue;
        O := F.D.FindObject(Parts[1]);
        if (O <> nil) and (O.Kind = dokInherited) and SameText(O.ClassName, Parts[2]) then
        begin
          DropUnreadable(R, F, O);
          DfmSetClass(O, FNewCls.ClassName, F.Edits);
          R.Notes.Add(Format('%s: %s follows its ancestor''s class', [ExtractFileName(F.DfmFile), O.Name]));
        end;
      end;
    end;
  finally
    Parts.Free;
    Files.Free;
  end;
end;

{ Rename of one form's components: each through Rename (its field, the code that names it, the forms); the number
  renamed }
function TSdFormTools.PlanRenames(R: TRefactoring; F: TSdFormRef; Hits: TList): Integer;
var
  Done: TPointerSet;
  Taken: TStringList;
  I, At: Integer;
  O: TDfmObject;
  NewName, Src, Error, Where: string;
begin
  Result := 0;
  if not M(FMain).Refactorings.RefGetSource(F.Pas, Src) then
  begin
    R.Notes.Add(ExtractFileName(F.Pas) + ': could not be read');
    Exit;
  end;
  Done := TPointerSet.Create;
  Taken := TStringList.Create;
  try
    for I := 0 to Hits.Count - 1 do
    begin
      O := TFormHit(Hits[I]).Obj;
      if Done.Has(O) then Continue;
      Done.Add(O);
      Where := ExtractFileName(F.Pas) + ': ' + O.Name;
      if (O.Parent = nil) or O.InFrame or (O.Kind <> dokObject) or (O.Name = '') then Continue;
      if not MaskRename(FOpts.NameMask, FOpts.Target, O.Name, NewName) or SameText(NewName, O.Name) then Continue;
      if not IsValidIdent(NewName) then
      begin
        R.Notes.Add(Format('%s: %s is no name', [Where, NewName]));
        Continue;
      end;
      if (F.D.FindObject(NewName) <> nil) or (Taken.IndexOf(NewName) >= 0) then
      begin
        R.Notes.Add(Format('%s: left as it is - the form has a %s already', [Where, NewName]));
        Continue;
      end;
      At := FSFieldPos(Src, F.D.Root.ClassName, O.Name);
      if At < 0 then
      begin
        R.Notes.Add(Format('%s: no field %s in its unit', [Where, O.Name]));
        Continue;
      end;
      if M(FMain).Refactorings.RefRenameAt(R, F.Pas, Src, At, NewName, Error) then
      begin
        Taken.Add(NewName);
        Inc(Result);
      end
      else if Error <> '' then
        R.Notes.Add(Where + ': ' + Error);
    end;
  finally
    Taken.Free;
    Done.Free;
  end;
end;

procedure TSdFormTools.RunReplace;
var
  Forms, Changed: TStringList;
  Hits: TList;
  Q: TFormQuery;
  R: TRefactoring;
  I, Count, Found: Integer;
  F: TSdFormRef;
  NewDfm, Error: string;
  Refs: TSdRefactorTools;
begin
  FNewCls := nil;
  FNewNames.Clear;
  if FOpts.Action = fraReplaceClass then
  begin
    FNewCls := DesignHost.FindComponentClass(FOpts.Target);
    if FNewCls <> nil then FNewKnown := ClassNames(FNewCls, FNewNames, FNewAccepts);
  end;
  if (FOpts.Action = fraReplaceClass) and (FNewCls = nil) then
  begin
    MessageBox(FMain.Handle, PChar(Format('%s is no component class of the installed packages.', [FOpts.Target])),
      'Replace in Forms', MB_OK or MB_ICONERROR);
    Exit;
  end;
  Refs := M(FMain).Refactorings;
  Forms := TStringList.Create;
  Changed := TStringList.Create;
  Hits := TList.Create;
  Q := NewQuery;
  R := nil;
  Screen.Cursor := crHourGlass;
  Refs.RefBegin;
  try
    R := TRefactoring.Create(Refs.RefGetSource);
    GetForms(Forms);
    Count := 0;
    Found := 0;
    for I := 0 to Forms.Count - 1 do
    begin
      F := TSdFormRef(Forms.Objects[I]);
      if not ReadForm(F) then
      begin
        R.Notes.Add(ExtractFileName(F.DfmFile) + ': could not be read');
        Continue;
      end;
      Q.Find(F.D, Hits);
      Inc(Found, Hits.Count);
      if Hits.Count = 0 then Continue;
      if (FOpts.Action in [fraReplaceClass, fraRename]) and not FileExistsU(F.Pas) and
        (M(FMain).FindPage(F.Pas) = nil) then
        R.Notes.Add(ExtractFileName(F.DfmFile) + ': no unit beside it - left as it is')
      else if FOpts.Action = fraRename then
        Inc(Count, PlanRenames(R, F, Hits))
      else
        Inc(Count, PlanFormEdits(R, F, Hits, Changed));
      FreeHits(Hits);
    end;
    if Changed.Count > 0 then FollowDescendants(R, Forms, Changed);
    { the forms' and the units' new texts as the refactoring's changes }
    for I := 0 to Forms.Count - 1 do
    begin
      F := TSdFormRef(Forms.Objects[I]);
      if (F.E <> nil) and (F.E.Count > 0) then
      begin
        NewDfm := F.D.Text;
        F.E.Apply(NewDfm);
        if NewDfm <> F.D.Text then R.AddTextChange(F.DfmFile, F.D.Text, NewDfm);
      end;
      if F.NewSrc <> F.Src then R.AddTextChange(F.Pas, F.Src, F.NewSrc);
    end;
    case FOpts.Action of
      fraSetValue: R.Title := Format('Set %s of %s', [FOpts.Target, CountText(Count, 'component')]);
      fraRemoveProp: R.Title := Format('Remove %s of %s', [FOpts.Target, CountText(Count, 'component')]);
      fraReplaceClass: R.Title := Format('Replace the class of %s with %s', [CountText(Count, 'component'), FOpts.Target]);
      fraRename: R.Title := Format('Rename %s', [CountText(Count, 'component')]);
    end;
    if (FOpts.Action = fraReplaceClass) and (Count > 0) then
      R.Notes.Add('The code that names the old class (typecasts, other variables) is not changed.');
    Screen.Cursor := crDefault;
    if not Refs.RefFinishAndShow(R, Error) then
    begin
      if Found = 0 then Error := 'No component of the forms fits the search.'
      else if R.Notes.Count > 0 then Error := 'Nothing changes:' + #13#10#13#10 + TrimRight(R.Notes.Text)
      else Error := 'The components found need no change.';
      MessageBox(FMain.Handle, PChar(Error), 'Replace in Forms', MB_OK or MB_ICONINFORMATION);
    end;
  finally
    Screen.Cursor := crDefault;
    R.Free;
    Refs.RefEnd;
    Q.Free;
    FreeHits(Hits);
    Hits.Free;
    Changed.Free;
    FreeForms(Forms);
  end;
end;

{ ---------------------------------------------------------------------------- }

procedure TSdFormTools.ResultOpen(Sender: TObject; const FileName: string; Line: Integer);
begin
  OpenHit(FileName, Line);
end;

procedure TSdFormTools.OpenHit(const FileName: string; Line: Integer);
var
  Pas, Text: string;
  P: TEditorPage;
  D: TDfmText;
  O: TDfmObject;
  C: TComponent;
begin
  Pas := ChangeFileExt(FileName, '.pas');
  if not FileExistsU(Pas) and (M(FMain).FindPage(Pas) = nil) then
  begin
    M(FMain).ShowFileLine(FileName, Line, 1);
    Exit;
  end;
  M(FMain).NavMark;
  P := M(FMain).OpenFileView(Pas, True, True);
  if (P = nil) or (P.Designer = nil) or not M(FMain).Refactorings.RefCurrentText(FileName, Text) then Exit;
  D := TDfmText.Create(Text);
  try
    O := D.ObjectAtLine(Line);
    { a placed frame's part: the frame on the form }
    while (O <> nil) and O.InFrame do O := O.Parent;
    if O = nil then Exit;
    if O.Parent = nil then C := P.Designer.Root else C := P.Designer.Root.FindComponent(O.Name);
    if C <> nil then P.Designer.Select(C, False);
  finally
    D.Free;
  end;
end;

end.
