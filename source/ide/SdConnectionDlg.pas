{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdConnectionDlg;

{ D6 Studio - the Data Explorer's New Connection and Edit Connection: a connection's name and kind, then what the
  kind needs - ADO a connection string (Build... opens Windows' Data Link Properties), dbExpress a named connection
  of its dbxconnections.ini or one of its drivers, InterBase Express a database, the BDE an alias -, the
  parameters of the last three, a user, a password and whether the password is saved. The rows of the kinds not
  chosen are hidden and the others close up (Arrange); the lists of a kind are read when it is first chosen.
  Test Connection opens the connection as the Data Explorer would and says what happened. }

interface

uses
  Windows, Messages, SysUtils, Classes, Controls, Forms, StdCtrls, ExtCtrls, SdDataDrivers;

type
  TConnectionDlg = class(TForm)
    lblName: TLabel;
    edName: TEdit;
    lblKind: TLabel;
    cbKind: TComboBox;
    lblConnStr: TLabel;
    edConnStr: TEdit;
    btnBuild: TButton;
    lblDbxConn: TLabel;
    cbDbxConn: TComboBox;
    lblDbxDriver: TLabel;
    cbDbxDriver: TComboBox;
    lblDatabase: TLabel;
    edDatabase: TEdit;
    btnBrowse: TButton;
    lblAlias: TLabel;
    cbAlias: TComboBox;
    lblParams: TLabel;
    mmParams: TMemo;
    lblUser: TLabel;
    edUser: TEdit;
    lblPassword: TLabel;
    edPassword: TEdit;
    cbSavePassword: TCheckBox;
    pnlFooter: TPanel;
    lnFooter: TShape;
    btnTest: TButton;
    btnOK: TButton;
    btnCancel: TButton;
    btnHelp: TButton;
    procedure FormCreate(Sender: TObject);
    procedure cbKindChange(Sender: TObject);
    procedure cbDbxConnChange(Sender: TObject);
    procedure cbDbxDriverChange(Sender: TObject);
    procedure btnBuildClick(Sender: TObject);
    procedure btnBrowseClick(Sender: TObject);
    procedure btnTestClick(Sender: TObject);
    procedure btnOKClick(Sender: TObject);
  private
    FTaken: TStrings;
    FListed: TSdDataKinds;
    function Kind: TSdDataKind;
    { the rows of the kind chosen, one under another, the band under them }
    procedure Arrange;
    { the kind's lists, once: dbExpress's connections and drivers, the BDE's aliases }
    procedure FillLists;
    { Params into the parameters' box, the user and the password into their own boxes }
    procedure ShowParams(Params: TStrings);
    procedure FromDef(Def: TSdConnectionDef);
    procedure ToDef(Def: TSdConnectionDef);
    { what OK finds missing ('' nothing), and the box that lacks it }
    function Missing(var Box: TWinControl): string;
    procedure Say(const Msg: string; Flags: UINT);
  public
    { Def edited under ACaption (New Connection, Edit Connection); Taken: the other connections' names, which the
      name may not be }
    class function Execute(AOwner: TComponent; const ACaption: string; Def: TSdConnectionDef; Taken: TStrings): Boolean;
  end;

var
  ConnectionDlg: TConnectionDlg;

implementation

uses
  SdUI, SdDialogs, SdCompat;

{$R *.dfm}

const
  NoConnection = '(none)';

procedure TConnectionDlg.FormCreate(Sender: TObject);
var
  K: TSdDataKind;
begin
  UIPrepareForm(Self);
  for K := Low(TSdDataKind) to High(TSdDataKind) do cbKind.Items.Add(DataKinds[K].Title);
  cbKind.ItemIndex := 0;
  PathBox(edDatabase, False);
end;

function TConnectionDlg.Kind: TSdDataKind;
begin
  if cbKind.ItemIndex < 0 then Result := dkADO else Result := TSdDataKind(cbKind.ItemIndex);
end;

procedure TConnectionDlg.Arrange;
const
  Gap = 8;
var
  K: TSdDataKind;
  Y, Bottom: Integer;

  { a row of Kinds, Gap below the row above: its label 3 px below the box's top, its button centred on the box
    (the row from the button's top), a check box 2 px higher (its box lies 2 px inside its row) }
  procedure Row(Lbl, Box, Btn: TControl; Kinds: TSdDataKinds);
  var
    Show: Boolean;
    Top: Integer;
  begin
    Show := K in Kinds;
    if Lbl <> nil then Lbl.Visible := Show;
    Box.Visible := Show;
    if Btn <> nil then Btn.Visible := Show;
    if not Show then Exit;
    Top := Y;
    if Box is TCheckBox then Dec(Top, 2);
    if Btn <> nil then
    begin
      Btn.Top := Top;
      Inc(Top, (Btn.Height - Box.Height + 1) div 2);
      Bottom := Btn.Top + Btn.Height;
    end
    else
      Bottom := Top + Box.Height;
    Box.Top := Top;
    if Lbl <> nil then Lbl.Top := Top + 3;
    Y := Bottom + Gap;
  end;

begin
  K := Kind;
  Y := edName.Top;
  Bottom := Y;
  Row(lblName, edName, nil, [Low(TSdDataKind)..High(TSdDataKind)]);
  Row(lblKind, cbKind, nil, [Low(TSdDataKind)..High(TSdDataKind)]);
  Row(lblConnStr, edConnStr, btnBuild, [dkADO]);
  Row(lblDbxConn, cbDbxConn, nil, [dkDbExpress]);
  Row(lblDbxDriver, cbDbxDriver, nil, [dkDbExpress]);
  Row(lblDatabase, edDatabase, btnBrowse, [dkIBX]);
  Row(lblAlias, cbAlias, nil, [dkBDE]);
  Row(lblParams, mmParams, nil, [dkDbExpress, dkIBX, dkBDE]);
  Row(lblUser, edUser, nil, [Low(TSdDataKind)..High(TSdDataKind)]);
  Row(lblPassword, edPassword, nil, [Low(TSdDataKind)..High(TSdDataKind)]);
  Row(nil, cbSavePassword, nil, [Low(TSdDataKind)..High(TSdDataKind)]);
  pnlFooter.Top := Bottom + 12;
  ClientHeight := pnlFooter.Top + pnlFooter.Height;
end;

procedure TConnectionDlg.FillLists;
var
  K: TSdDataKind;
begin
  K := Kind;
  if K in FListed then Exit;
  Include(FListed, K);
  try
    case K of
      dkDbExpress:
        begin
          DbxNames(True, cbDbxConn.Items);
          cbDbxConn.Items.Insert(0, NoConnection);
          cbDbxConn.ItemIndex := 0;
          DbxNames(False, cbDbxDriver.Items);
        end;
      dkBDE: BdeAliasNames(cbAlias.Items);
    end;
  except
    on E: Exception do Say(E.Message, MB_ICONWARNING);
  end;
end;

procedure TConnectionDlg.ShowParams(Params: TStrings);
var
  I: Integer;

  { the entry Name of Params into Box, when it has a value }
  procedure Take(const Name: string; Box: TEdit);
  begin
    if Name = '' then Exit;
    I := Params.IndexOfName(Name);
    if I < 0 then Exit;
    if ValueFromIndex(Params, I) <> '' then Box.Text := ValueFromIndex(Params, I);
    Params.Delete(I);
  end;

begin
  Take(DataKinds[Kind].UserParam, edUser);
  Take(DataKinds[Kind].PasswordParam, edPassword);
  mmParams.Lines.Assign(Params);
end;

procedure TConnectionDlg.FromDef(Def: TSdConnectionDef);
var
  L: TStringList;
begin
  edName.Text := Def.Name;
  cbKind.ItemIndex := Ord(Def.Kind);
  FillLists;
  L := TStringList.Create;
  try
    case Def.Kind of
      dkADO: edConnStr.Text := Def.Props.Values['ConnectionString'];
      dkDbExpress:
        if Def.Props.Values['ConnectionName'] <> '' then
        begin
          cbDbxConn.ItemIndex := cbDbxConn.Items.IndexOf(Def.Props.Values['ConnectionName']);
          try
            DbxSection(True, Def.Props.Values['ConnectionName'], L);
          except
            L.Clear;
          end;
          cbDbxDriver.ItemIndex := cbDbxDriver.Items.IndexOf(L.Values['DriverName']);
        end
        else
          cbDbxDriver.ItemIndex := cbDbxDriver.Items.IndexOf(Def.Props.Values['DriverName']);
      dkIBX: edDatabase.Text := Def.Props.Values['DatabaseName'];
      dkBDE: cbAlias.Text := Def.Props.Values['AliasName'];
    end;
  finally
    L.Free;
  end;
  mmParams.Lines.Assign(Def.Params);
  edUser.Text := Def.UserName;
  edPassword.Text := Def.Password;
  cbSavePassword.Checked := Def.SavePassword;
end;

procedure TConnectionDlg.ToDef(Def: TSdConnectionDef);
var
  I: Integer;
  S: string;
begin
  Def.Name := Trim(edName.Text);
  Def.Kind := Kind;
  Def.Props.Clear;
  Def.Params.Clear;
  case Def.Kind of
    dkADO: Def.Props.Add('ConnectionString=' + Trim(edConnStr.Text));
    dkDbExpress:
      if cbDbxConn.ItemIndex > 0 then Def.Props.Add('ConnectionName=' + cbDbxConn.Text)
      else Def.Props.Add('DriverName=' + cbDbxDriver.Text);
    dkIBX: Def.Props.Add('DatabaseName=' + Trim(edDatabase.Text));
    dkBDE: Def.Props.Add('AliasName=' + Trim(cbAlias.Text));
  end;
  if Def.Kind <> dkADO then
    for I := 0 to mmParams.Lines.Count - 1 do
    begin
      S := Trim(mmParams.Lines[I]);
      if Pos('=', S) > 1 then Def.Params.Add(S);
    end;
  Def.UserName := Trim(edUser.Text);
  Def.Password := edPassword.Text;
  Def.SavePassword := cbSavePassword.Checked;
end;

function TConnectionDlg.Missing(var Box: TWinControl): string;
begin
  Result := '';
  Box := nil;
  if Trim(edName.Text) = '' then
  begin
    Result := 'The connection needs a name.';
    Box := edName;
  end
  else if (FTaken <> nil) and (FTaken.IndexOf(Trim(edName.Text)) >= 0) then
  begin
    Result := Format('There is a connection named %s already.', [Trim(edName.Text)]);
    Box := edName;
  end
  else
    case Kind of
      dkADO:
        if Trim(edConnStr.Text) = '' then
        begin
          Result := 'The connection needs a connection string: Build... makes one.';
          Box := edConnStr;
        end;
      dkDbExpress:
        if (cbDbxConn.ItemIndex <= 0) and (cbDbxDriver.ItemIndex < 0) then
        begin
          Result := 'Choose a connection of dbExpress or one of its drivers.';
          Box := cbDbxConn;
        end;
      dkIBX:
        if Trim(edDatabase.Text) = '' then
        begin
          Result := 'The connection needs a database: a file, or server:file.';
          Box := edDatabase;
        end;
      dkBDE:
        if Trim(cbAlias.Text) = '' then
        begin
          Result := 'The connection needs an alias of the BDE.';
          Box := cbAlias;
        end;
    end;
end;

procedure TConnectionDlg.Say(const Msg: string; Flags: UINT);
begin
  MessageBox(Handle, PChar(Msg), PChar(Caption), MB_OK or Flags);
end;

procedure TConnectionDlg.cbKindChange(Sender: TObject);
begin
  FillLists;
  Arrange;
end;

{ a named connection: its driver and its parameters }
procedure TConnectionDlg.cbDbxConnChange(Sender: TObject);
var
  L: TStringList;
begin
  if cbDbxConn.ItemIndex <= 0 then Exit;
  L := TStringList.Create;
  try
    try
      DbxSection(True, cbDbxConn.Text, L);
      cbDbxDriver.ItemIndex := cbDbxDriver.Items.IndexOf(L.Values['DriverName']);
      DbxParams(True, cbDbxConn.Text, L);
      ShowParams(L);
    except
      on E: Exception do Say(E.Message, MB_ICONWARNING);
    end;
  finally
    L.Free;
  end;
end;

{ a driver of its own: no named connection, the driver's parameters }
procedure TConnectionDlg.cbDbxDriverChange(Sender: TObject);
var
  L: TStringList;
begin
  if cbDbxDriver.ItemIndex < 0 then Exit;
  cbDbxConn.ItemIndex := 0;
  L := TStringList.Create;
  try
    try
      DbxParams(False, cbDbxDriver.Text, L);
      ShowParams(L);
    except
      on E: Exception do Say(E.Message, MB_ICONWARNING);
    end;
  finally
    L.Free;
  end;
end;

procedure TConnectionDlg.btnBuildClick(Sender: TObject);
begin
  try
    edConnStr.Text := AdoEditConnectionString(Handle, edConnStr.Text);
  except
    on E: Exception do Say(E.Message, MB_ICONWARNING);
  end;
end;

procedure TConnectionDlg.btnBrowseClick(Sender: TObject);
begin
  BrowseFile(edDatabase, 'Database', 'InterBase and Firebird databases (*.gdb;*.ib;*.fdb)|*.gdb;*.ib;*.fdb|' +
    'All files (*.*)|*.*');
end;

procedure TConnectionDlg.btnTestClick(Sender: TObject);
var
  Def: TSdConnectionDef;
  S: TSdDataSession;
  Box: TWinControl;
begin
  if not DialogValid(Self, Missing(Box), Box) then Exit;
  Def := TSdConnectionDef.Create;
  try
    ToDef(Def);
    S := TSdDataSession.Create(Def);
    Screen.Cursor := crHourGlass;
    try
      try
        S.Open;
        S.Close;
        Screen.Cursor := crDefault;
        Say('The connection works.', MB_ICONINFORMATION);
      except
        on E: Exception do
        begin
          Screen.Cursor := crDefault;
          Say('The connection does not work:'#13#10#13#10 + E.Message, MB_ICONWARNING);
        end;
      end;
    finally
      Screen.Cursor := crDefault;
      S.Free;
    end;
  finally
    Def.Free;
  end;
end;

procedure TConnectionDlg.btnOKClick(Sender: TObject);
var
  Box: TWinControl;
begin
  if DialogValid(Self, Missing(Box), Box) then ModalResult := mrOk;
end;

class function TConnectionDlg.Execute(AOwner: TComponent; const ACaption: string; Def: TSdConnectionDef;
  Taken: TStrings): Boolean;
var
  D: TConnectionDlg;
begin
  D := TConnectionDlg.Create(AOwner);
  try
    D.FTaken := Taken;
    D.Caption := ACaption;
    D.FromDef(Def);
    D.Arrange;
    Result := D.ShowModal = mrOk;
    if Result then D.ToDef(Def);
  finally
    D.Free;
  end;
end;

end.
