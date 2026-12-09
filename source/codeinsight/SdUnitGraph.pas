{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdUnitGraph;

{ D6 Studio - the units' uses graph: which unit uses which, through its interface's or its
  implementation's clause, read from the clauses' tokens (no parse) and the units found as code
  insight finds them; a project's file names its units (a program's uses, a package's contains).
  Its circular references (strongly connected components), the shortest chain of uses from one unit
  to another, and what a unit takes from a unit it uses: the names of its text that name that unit's
  declarations (UnitUseReasons; MatchUnitNames matches the names to the units of the clauses, which
  Clean Uses shares). Clean Uses walks the graph for the start-up code a unit brings into a program
  (every unit with a source followed); the Diagram tab's Units mode shows it (only the units of the
  project followed, the others ends). }

{$Q-,R-,B-,H+}

interface

uses
  SysUtils, Classes, SdPasParser, SdCodeInsight;

type
  TUnitNode = class;

  { a unit its clause names: Owner's use of Target }
  TUnitUse = class
  public
    Owner: TUnitNode;
    Name: string;              // as the clause writes it
    Target: TUnitNode;         // nil until TUnitGraph.Target finds it
    Impl: Boolean;             // the implementation's clause
    Line, Col: Integer;        // the name's place in the clause (1-based)
    Cyclic: Boolean;           // a step of a circular reference (TUnitGraph.FindCycles)
  end;

  TUnitNode = class
  public
    Name: string;
    FileName: string;          // its source ('': none found; a project's file for a project)
    IsProject: Boolean;        // a program, library or package: its file's units
    Followed: Boolean;         // its uses were read (TUnitGraph.Followed)
    UsesList: TList;           // TUnitUse (owned): the interface's in their order, then the implementation's
    Effects: Integer;          // -1 not looked at; 0 none; 1 start-up code or a resource it links, or no source to tell
    Walk: Integer;             // the walk that reached it last
    Seq: Integer;              // its index among the graph's nodes while FindCycles or Chain runs
    TextHash: Cardinal;        // the text its uses were read from (Refresh: read again when it differs)
    Stamp: string;             // its file's stamp then, for a graph kept between calls ('' not taken: Clean Uses)
    Component: Integer;        // its strongly connected component (FindCycles; -1 not looked at)
    Cyclic: Boolean;           // part of a circular reference
    constructor Create;
    destructor Destroy; override;
  end;

  TUnitGraph = class
  private
    FCI: TCodeInsight;
    FNodes: TStringList;       // by name, sorted; a project's '<' + its file
    FWalk: Integer;
    FFollowAll: Boolean;
    FOwnDirs: TStringList;
    function NewNode(const Key, Name, FileName: string): TUnitNode;
    function ByKey(const Key: string): TUnitNode;
    procedure NumberNodes;
    procedure ReadUses(N: TUnitNode);
    procedure ParseUses(N: TUnitNode; const Text: string);
    function Follows(N: TUnitNode): Boolean;
    function GetCount: Integer;
    function GetNode(I: Integer): TUnitNode;
  public
    constructor Create(CI: TCodeInsight);
    destructor Destroy; override;
    { a unit whose source is known (a project's units): its node, followed - FileName is the project's -
      whatever OwnDirs says }
    function AddUnit(const Name, FileName: string): TUnitNode;
    { the unit Name as FromFile finds it (its uses read once, when it is followed) }
    function Node(const Name, FromFile: string): TUnitNode;
    { a project's file: its units }
    function ProjectNode(const FileName: string): TUnitNode;
    { the node of the unit Name, else of a project of that name ('<' + its file: that project's); nil none yet }
    function Find(const Name: string): TUnitNode;
    { the node U names (found and kept the first time) }
    function Target(U: TUnitUse): TUnitNode;
    { the uses of the nodes followed whose source is FileName read again when its text changed since -
      the other nodes and the uses that name them stay; True: one changed (Reach and FindCycles again) }
    function Refresh(const FileName: string): Boolean;
    { the units Roots reach, not through SkipFrom's use of SkipTo, in Reached; the walk's number. Every
      use of a node reached is resolved }
    function Reach(Roots: TList; SkipFrom, SkipTo: TUnitNode; Reached: TList): Integer;
    { what N does when a program starts or is linked: an initialization or finalization part, a main
      block, a resource it links; True too when it has no source to tell }
    function HasEffects(N: TUnitNode): Boolean;
    { the circular references among the units reached so far: Cyclic of their nodes and of the uses
      between them }
    procedure FindCycles;
    { the shortest chain of uses from From to Dest (TUnitUse, From's first) in Path; False: From does
      not reach Dest through the units followed }
    function Chain(From, Dest: TUnitNode; Path: TList): Boolean;
    { the graph's number of nodes and each, in the order of their names }
    property Count: Integer read GetCount;
    property Nodes[I: Integer]: TUnitNode read GetNode; default;
    { every unit with a Pascal source is followed (True: Clean Uses); else those of AddUnit and those whose
      source lies in OwnDirs or a folder below one of them (full paths with a trailing backslash) }
    property FollowAll: Boolean read FFollowAll write FFollowAll;
    property OwnDirs: TStringList read FOwnDirs;
  end;

{ the names of U's text that make each of Units - the units of its clauses, their sources in UnitFiles
  ('' not found) - used: Names are TCodeInsight.NameUses over the text; Matches gets a TList per unit
  (the caller frees the lists, not the names) of the TCINameUse that name one of its declarations or the
  unit itself. A routine's name (its overloads) and a name code insight does not know count for every
  unit whose interface declares one of that name, and for a unit whose source is not there to tell.
  The names in the clauses and those after a dot are left out }
procedure MatchUnitNames(CI: TCodeInsight; const FileName: string; U: TUnitInfo; Units, UnitFiles: TStrings;
  Names, Matches: TList);

{ why the unit of FileName (its text Source) uses UnitName: the places of its text that name a
  declaration of that unit or the unit itself (TCIPlace, the caller frees them), in the text's order, as
  MatchUnitNames finds them. False - Error says why: the text's clauses do not name the unit, or it
  could not be read }
function UnitUseReasons(CI: TCodeInsight; const FileName, Source, UnitName: string; Places: TList;
  out Error: string): Boolean;

implementation

uses
  SdPasLex, SdFormSrc, SdRefactor, SdHash;

constructor TUnitNode.Create;
begin
  inherited Create;
  UsesList := TList.Create;
  Effects := -1;
  Component := -1;
end;

destructor TUnitNode.Destroy;
begin
  FreeObjects(UsesList);
  UsesList.Free;
  inherited Destroy;
end;

{ ---------------------------------------------------------------- TUnitGraph }

constructor TUnitGraph.Create(CI: TCodeInsight);
begin
  inherited Create;
  FCI := CI;
  FNodes := TStringList.Create;
  FNodes.Sorted := True;
  FOwnDirs := TStringList.Create;
end;

destructor TUnitGraph.Destroy;
var
  I: Integer;
begin
  for I := 0 to FNodes.Count - 1 do FNodes.Objects[I].Free;
  FNodes.Free;
  FOwnDirs.Free;
  inherited Destroy;
end;

function TUnitGraph.GetCount: Integer;
begin
  Result := FNodes.Count;
end;

function TUnitGraph.GetNode(I: Integer): TUnitNode;
begin
  Result := TUnitNode(FNodes.Objects[I]);
end;

function TUnitGraph.NewNode(const Key, Name, FileName: string): TUnitNode;
begin
  Result := TUnitNode.Create;
  Result.Name := Name;
  Result.FileName := FileName;
  FNodes.AddObject(Key, Result);
end;

function TUnitGraph.ByKey(const Key: string): TUnitNode;
var
  I: Integer;
begin
  if FNodes.Find(Key, I) then Result := TUnitNode(FNodes.Objects[I]) else Result := nil;
end;

function TUnitGraph.Find(const Name: string): TUnitNode;
var
  I: Integer;
begin
  Result := ByKey(Name);
  if Result <> nil then Exit;
  for I := 0 to FNodes.Count - 1 do
  begin
    Result := TUnitNode(FNodes.Objects[I]);
    if Result.IsProject and SameText(Result.Name, Name) then Exit;
  end;
  Result := nil;
end;

{ a unit's source is read when every unit is, or it lies in one of the folders of the project's own }
function TUnitGraph.Follows(N: TUnitNode): Boolean;
var
  I: Integer;
  F: string;
begin
  Result := (N.FileName <> '') and SameText(ExtractFileExt(N.FileName), '.pas');
  if not Result or FFollowAll then Exit;
  F := ExpandFileName(N.FileName);
  for I := 0 to FOwnDirs.Count - 1 do
    if SameText(Copy(F, 1, Length(FOwnDirs[I])), FOwnDirs[I]) then Exit;
  Result := False;
end;

{ the names its clauses give, each a use with its place }
procedure TUnitGraph.ReadUses(N: TUnitNode);
var
  Text: string;
begin
  N.Followed := True;
  if not FCI.ReadText(N.FileName, Text) then Exit;
  N.TextHash := TextHash(Text);
  ParseUses(N, Text);
end;

procedure TUnitGraph.ParseUses(N: TUnitNode; const Text: string);
var
  Intf, Impl: TStringList;
  I: Integer;

  procedure AddUses(L: TStrings; IsImpl: Boolean);
  var
    K, P: Integer;
    U: TUnitUse;
  begin
    for K := 0 to L.Count - 1 do
    begin
      U := TUnitUse.Create;
      U.Owner := N;
      U.Name := L[K];
      U.Impl := IsImpl;
      P := Integer(L.Objects[K]);
      U.Line := P shr 10;
      U.Col := P and 1023;
      N.UsesList.Add(U);
    end;
  end;

begin
  Intf := TStringList.Create;
  Impl := TStringList.Create;
  try
    UsesClauseNames(Text, Intf, Impl);
    { a name listed twice (both sides of a conditional directive) is one use }
    for I := Intf.Count - 1 downto 1 do
      if Intf.IndexOf(Intf[I]) < I then Intf.Delete(I);
    for I := Impl.Count - 1 downto 0 do
      if (Intf.IndexOf(Impl[I]) >= 0) or (Impl.IndexOf(Impl[I]) < I) then Impl.Delete(I);
    AddUses(Intf, False);
    AddUses(Impl, True);
  finally
    Impl.Free;
    Intf.Free;
  end;
end;

function TUnitGraph.AddUnit(const Name, FileName: string): TUnitNode;
begin
  Result := ByKey(Name);
  if Result <> nil then Exit;
  Result := NewNode(Name, Name, FileName);
  if (FileName <> '') and SameText(ExtractFileExt(FileName), '.pas') then ReadUses(Result);
end;

function TUnitGraph.Node(const Name, FromFile: string): TUnitNode;
begin
  Result := ByKey(Name);
  if Result <> nil then Exit;
  Result := NewNode(Name, Name, FCI.FindUnitFile(Name, FromFile));
  if Follows(Result) then ReadUses(Result);
end;

function TUnitGraph.ProjectNode(const FileName: string): TUnitNode;
begin
  Result := ByKey('<' + FileName);
  if Result <> nil then Exit;
  Result := NewNode('<' + FileName, ChangeFileExt(ExtractFileName(FileName), ''), FileName);
  Result.IsProject := True;
  Result.Effects := 0;
  ReadUses(Result);
end;

function TUnitGraph.Refresh(const FileName: string): Boolean;
var
  I: Integer;
  N: TUnitNode;
  Text: string;
  Hash: Cardinal;
begin
  Result := False;
  for I := 0 to FNodes.Count - 1 do
  begin
    N := Nodes[I];
    if not N.Followed or not SameText(N.FileName, FileName) then Continue;
    if not FCI.ReadText(FileName, Text) then Continue;
    Hash := TextHash(Text);
    if Hash = N.TextHash then Continue;
    N.TextHash := Hash;
    FreeObjects(N.UsesList);
    N.UsesList.Clear;
    ParseUses(N, Text);
    Result := True;
  end;
end;

function TUnitGraph.Target(U: TUnitUse): TUnitNode;
begin
  if U.Target = nil then U.Target := Node(U.Name, U.Owner.FileName);
  Result := U.Target;
end;

function TUnitGraph.Reach(Roots: TList; SkipFrom, SkipTo: TUnitNode; Reached: TList): Integer;
var
  Stack: TList;
  N, M: TUnitNode;
  I: Integer;
begin
  Inc(FWalk);
  Result := FWalk;
  Reached.Clear;
  Stack := TList.Create;
  try
    for I := 0 to Roots.Count - 1 do
    begin
      N := TUnitNode(Roots[I]);
      if N.Walk = FWalk then Continue;
      N.Walk := FWalk;
      Reached.Add(N);
      Stack.Add(N);
    end;
    while Stack.Count > 0 do
    begin
      N := TUnitNode(Stack[Stack.Count - 1]);
      Stack.Delete(Stack.Count - 1);
      for I := 0 to N.UsesList.Count - 1 do
      begin
        M := Target(TUnitUse(N.UsesList[I]));
        if (M.Walk = FWalk) or ((N = SkipFrom) and (M = SkipTo)) then Continue;
        M.Walk := FWalk;
        Reached.Add(M);
        Stack.Add(M);
      end;
    end;
  finally
    Stack.Free;
  end;
end;

function TUnitGraph.HasEffects(N: TUnitNode): Boolean;
var
  Text, T: string;
  L: TPasLexer;
  U: TUnitInfo;
begin
  if N.Effects < 0 then
  begin
    N.Effects := 1;
    if (N.FileName <> '') and FCI.ReadText(N.FileName, Text) then
    begin
      U := TUnitInfo.Create;
      try
        ParseSource(U, Text, False, FCI.Defines, nil);
        if (U.InitOfs = 0) and (U.FinalOfs = 0) and (U.MainBegin = 0) then N.Effects := 0;
      finally
        U.Free;
      end;
      { a resource it links: $R and a file's name (not the switch $R+ / $R-) }
      if N.Effects = 0 then
      begin
        L := TPasLexer.Create(Text);
        try
          L.ProcessDirectives := False;
          L.ReturnComments := True;
          L.Next;
          while (L.Tok.Kind <> tkEOF) and (N.Effects = 0) do
          begin
            if (L.Tok.Kind = tkComment) and (L.Tok.PLen > 4) and (L.Tok.Ptr[0] = '{') and (L.Tok.Ptr[1] = '$') then
            begin
              SetString(T, L.Tok.Ptr, L.Tok.PLen);
              T := UpperCase(T);
              if (Copy(T, 1, 4) = '{$R ') or (Copy(T, 1, 11) = '{$RESOURCE ') then N.Effects := 1;
            end;
            L.Next;
          end;
        finally
          L.Free;
        end;
      end;
    end;
  end;
  Result := N.Effects = 1;
end;

{ every node's Seq its index (FindCycles, Chain: arrays by node) }
procedure TUnitGraph.NumberNodes;
var
  I: Integer;
begin
  for I := 0 to FNodes.Count - 1 do Nodes[I].Seq := I;
end;

{ Tarjan's strongly connected components over the uses whose targets are known, without recursion: a
  component of more than one unit is a circular reference }
procedure TUnitGraph.FindCycles;
var
  Index, Low: array of Integer;
  OnStack: array of Boolean;
  Stack, Work, WorkEdge: TList;
  Next, Comp, I, K, V, W: Integer;
  N, M: TUnitNode;
  U: TUnitUse;
  Size: Integer;

  function Idx(Node: TUnitNode): Integer;
  begin
    Result := Node.Seq;
  end;

begin
  NumberNodes;
  SetLength(Index, FNodes.Count);
  SetLength(Low, FNodes.Count);
  SetLength(OnStack, FNodes.Count);
  for I := 0 to FNodes.Count - 1 do
  begin
    N := Nodes[I];
    N.Component := -1;
    N.Cyclic := False;
    Index[I] := -1;
    OnStack[I] := False;
  end;
  Stack := TList.Create;
  Work := TList.Create;
  WorkEdge := TList.Create;
  try
    Next := 0;
    Comp := 0;
    for I := 0 to FNodes.Count - 1 do
    begin
      if Index[I] >= 0 then Continue;
      Work.Add(Nodes[I]);
      WorkEdge.Add(nil);
      Index[I] := Next;
      Low[I] := Next;
      Inc(Next);
      Stack.Add(Nodes[I]);
      OnStack[I] := True;
      while Work.Count > 0 do
      begin
        N := TUnitNode(Work[Work.Count - 1]);
        V := Idx(N);
        K := Integer(WorkEdge[WorkEdge.Count - 1]);
        if K < N.UsesList.Count then
        begin
          WorkEdge[WorkEdge.Count - 1] := Pointer(K + 1);
          M := TUnitUse(N.UsesList[K]).Target;
          if M = nil then Continue;
          W := Idx(M);
          if Index[W] < 0 then
          begin
            Index[W] := Next;
            Low[W] := Next;
            Inc(Next);
            Stack.Add(M);
            OnStack[W] := True;
            Work.Add(M);
            WorkEdge.Add(nil);
          end
          else if OnStack[W] and (Index[W] < Low[V]) then
            Low[V] := Index[W];
          Continue;
        end;
        { all of N's uses looked at: N closes a component when it is its root }
        Work.Delete(Work.Count - 1);
        WorkEdge.Delete(WorkEdge.Count - 1);
        if Work.Count > 0 then
        begin
          W := Idx(TUnitNode(Work[Work.Count - 1]));
          if Low[V] < Low[W] then Low[W] := Low[V];
        end;
        if Low[V] = Index[V] then
        begin
          Size := 0;
          repeat
            M := TUnitNode(Stack[Stack.Count - 1]);
            Stack.Delete(Stack.Count - 1);
            OnStack[Idx(M)] := False;
            M.Component := Comp;
            Inc(Size);
          until M = N;
          if Size > 1 then
            for K := 0 to FNodes.Count - 1 do
              if Nodes[K].Component = Comp then Nodes[K].Cyclic := True;
          Inc(Comp);
        end;
      end;
    end;
  finally
    WorkEdge.Free;
    Work.Free;
    Stack.Free;
  end;
  for I := 0 to FNodes.Count - 1 do
  begin
    N := Nodes[I];
    for K := 0 to N.UsesList.Count - 1 do
    begin
      U := TUnitUse(N.UsesList[K]);
      U.Cyclic := N.Cyclic and (U.Target <> nil) and (U.Target.Component = N.Component);
    end;
  end;
end;

{ breadth first over the uses already resolved, each node's use that first reached it kept }
function TUnitGraph.Chain(From, Dest: TUnitNode; Path: TList): Boolean;
var
  Queue: TList;
  Via: array of TUnitUse;
  Seen: array of Boolean;
  Q, I, K: Integer;
  N, M: TUnitNode;
  U: TUnitUse;
begin
  Path.Clear;
  Result := False;
  if (From = nil) or (Dest = nil) or (From = Dest) then Exit;
  NumberNodes;
  SetLength(Via, FNodes.Count);
  SetLength(Seen, FNodes.Count);
  for I := 0 to FNodes.Count - 1 do
  begin
    Via[I] := nil;
    Seen[I] := False;
  end;
  Queue := TList.Create;
  try
    Queue.Add(From);
    Seen[From.Seq] := True;
    Q := 0;
    while (Q < Queue.Count) and not Seen[Dest.Seq] do
    begin
      N := TUnitNode(Queue[Q]);
      Inc(Q);
      for K := 0 to N.UsesList.Count - 1 do
      begin
        U := TUnitUse(N.UsesList[K]);
        M := U.Target;
        if (M = nil) or Seen[M.Seq] then Continue;
        Seen[M.Seq] := True;
        Via[M.Seq] := U;
        Queue.Add(M);
      end;
    end;
  finally
    Queue.Free;
  end;
  if not Seen[Dest.Seq] then Exit;
  N := Dest;
  while N <> From do
  begin
    U := Via[N.Seq];
    Path.Insert(0, U);
    N := U.Owner;
  end;
  Result := True;
end;

{ ---------------------------------------------------------------- the names a unit takes }

procedure MatchUnitNames(CI: TCodeInsight; const FileName: string; U: TUnitInfo; Units, UnitFiles: TStrings;
  Names, Matches: TList);
var
  FileIdx, Pending: TStringList;
  PendingMap: TTextMap;          // Pending's names (any case) -> their lists
  KeyFiles: TExpandedNames;      // the files of the keys expanded
  Hits: TList;
  NU: TCINameUse;
  I, J, K: Integer;
  KF, LastKey: string;
  L: TList;

  function InClause(Ofs: Integer): Boolean;
  begin
    Result := ((U.IntfUsesEnd > 0) and (Ofs >= U.IntfUsesStart) and (Ofs <= U.IntfUsesEnd)) or
      ((U.ImplUsesEnd > 0) and (Ofs >= U.ImplUsesStart) and (Ofs <= U.ImplUsesEnd));
  end;

  procedure Add(J: Integer; NU: TCINameUse);
  begin
    if TList(Matches[J]).IndexOf(NU) < 0 then TList(Matches[J]).Add(NU);
  end;

  { a name whose declaring units count as used - a routine (its overloads), a name code insight does
    not know -: its uses in Pending, asked for once }
  procedure Lookup(NU: TCINameUse);
  var
    Obj: TObject;
  begin
    if not PendingMap.Find(NU.Name, Obj) then
    begin
      Obj := TList.Create;
      PendingMap.Add(NU.Name, Obj);
      Pending.AddObject(NU.Name, Obj);
    end;
    TList(Obj).Add(NU);
  end;

begin
  Matches.Clear;
  for J := 0 to Units.Count - 1 do Matches.Add(TList.Create);
  FileIdx := TStringList.Create;
  Pending := TStringList.Create;
  PendingMap := TTextMap.Create(256);
  KeyFiles := TExpandedNames.Create;
  Hits := TList.Create;
  try
    FileIdx.Sorted := True;
    FileIdx.Duplicates := dupAccept;
    for I := 0 to UnitFiles.Count - 1 do
      if UnitFiles[I] <> '' then FileIdx.AddObject(ExpandFileName(UnitFiles[I]), TObject(I));
    for I := 0 to Names.Count - 1 do
    begin
      NU := TCINameUse(Names[I]);
      if NU.Qualified or InClause(NU.Start) then Continue;
      if NU.Kind = ckUnit then
      begin
        J := Units.IndexOf(NU.Name);
        if J >= 0 then Add(J, NU);
      end
      else if (NU.Key <> '') and (NU.Key <> 'RESULT') and (NU.Key <> 'SELF') then
      begin
        { the unit of its declaration (each file of the keys expanded once) }
        if KeyFile(NU.Key) <> LastKey then
        begin
          LastKey := KeyFile(NU.Key);
          KF := KeyFiles.Expand(LastKey);
        end;
        if FileIdx.Find(KF, J) then
          while (J < FileIdx.Count) and SameText(FileIdx[J], KF) do
          begin
            Add(Integer(FileIdx.Objects[J]), NU);
            Inc(J);
          end;
        if IsRoutineKind(NU.Kind) then Lookup(NU);
      end
      else if NU.Kind = ckUnknown then
        Lookup(NU);
    end;
    { the units that declare such a name, asked once for all the names; a unit whose source is not
      there to tell counts as one }
    if Pending.Count > 0 then
    begin
      CI.UnitsDeclare(FileName, Units, Pending, Hits);
      for J := 0 to Units.Count - 1 do
        for K := 0 to Pending.Count - 1 do
          if (Hits[J] = nil) or TBits(Hits[J]).Bits[K] then
          begin
            L := TList(Pending.Objects[K]);
            for I := 0 to L.Count - 1 do Add(J, TCINameUse(L[I]));
          end;
    end;
  finally
    FreeObjects(Hits);
    Hits.Free;
    KeyFiles.Free;
    PendingMap.Free;
    for I := 0 to Pending.Count - 1 do Pending.Objects[I].Free;
    Pending.Free;
    FileIdx.Free;
  end;
end;

function CompareNameStart(A, B: Pointer): Integer;
begin
  Result := TCINameUse(A).Start - TCINameUse(B).Start;
end;

function UnitUseReasons(CI: TCodeInsight; const FileName, Source, UnitName: string; Places: TList;
  out Error: string): Boolean;
var
  U: TUnitInfo;
  Units, UnitFiles: TStringList;
  Names, Matches, L: TList;
  I, J, LS, Col: Integer;
  NU: TCINameUse;
  P: TCIPlace;
begin
  Result := False;
  Error := '';
  U := ParseText(CI, FileName, Source);
  Units := TStringList.Create;
  UnitFiles := TStringList.Create;
  Names := TList.Create;
  Matches := TList.Create;
  try
    Units.AddStrings(U.IntfUses);
    Units.AddStrings(U.ImplUses);
    J := Units.IndexOf(UnitName);
    if J < 0 then
    begin
      Error := Format('%s does not name %s in its uses clauses', [ExtractFileName(FileName), UnitName]);
      Exit;
    end;
    for I := 0 to Units.Count - 1 do UnitFiles.Add(CI.FindUnitFile(Units[I], FileName));
    if not CI.NameUses(FileName, Source, 0, Length(Source), Names) then
    begin
      Error := 'Code insight could not read ' + ExtractFileName(FileName);
      Exit;
    end;
    MatchUnitNames(CI, FileName, U, Units, UnitFiles, Names, Matches);
    L := TList(Matches[J]);
    L.Sort(CompareNameStart);
    for I := 0 to L.Count - 1 do
    begin
      NU := TCINameUse(L[I]);
      P := TCIPlace.Create;
      P.FileName := FileName;
      P.Start := NU.Start;
      P.Len := NU.Len;
      P.Line := U.LineOfOffset(NU.Start, Col);
      P.Col := Col;
      LS := LineStartOf(Source, NU.Start);
      P.LineText := Copy(Source, LS + 1, LineEndOf(Source, LS) - LS);
      Places.Add(P);
    end;
    Result := True;
  finally
    FreeObjects(Matches);
    Matches.Free;
    FreeObjects(Names);
    Names.Free;
    UnitFiles.Free;
    Units.Free;
    U.Free;
  end;
end;

end.