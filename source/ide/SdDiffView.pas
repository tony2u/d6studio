{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                }
{                                                          }
{**********************************************************}

unit SdDiffView;

{ D6 Studio - TSdDiffView: the base of the views that show two texts compared beside a tree or a list - the Refactorings
  view, the Duplicate Code view. It has the comparison (TSdDiffPane) with its menu, the text's encoding, the zoom it
  shares with the editors and the line a double click opens; the switch between inline and side by side is one for
  all of them. A form with a .dfm of its own, as TSdView. }

interface

uses
  Classes, Controls, ExtCtrls, Menus, SdBaseView, SdDiffPane, SdEncoding;

type
  { the encoding of a file's text as the IDE read it }
  TSdEncodingEvent = function(const FileName: string): TSdEncoding of object;

  TSdDiffView = class(TSdView)
  private
    FPane: TSdDiffPane;
    FOnOpen: TSdOpenEvent;
    FOnEncoding: TSdEncodingEvent;
    FOnZoom: TNotifyEvent;
    procedure PaneOpenLine(Sender: TObject);
    procedure PaneZoomed(Sender: TObject);
  protected
    { the comparison made in Host, its windows with Menu }
    procedure MakePane(Host: TPanel; Menu: TPopupMenu);
    { the pane ready for a text of FileName: its language and encoding }
    procedure PrepareFile(const FileName: string);
    { a double click, or Enter, in the comparison: its line opened (OpenCode) }
    procedure OpenPaneLine; virtual; abstract;
    { asks the IDE to open FileName at Line }
    procedure OpenCode(const FileName: string; Line: Integer);
    property Pane: TSdDiffPane read FPane;
  public
    { the editor's options changed: the comparison takes them }
    procedure OptionsChanged;
    { a line to open: a row's, the comparison's }
    property OnOpen: TSdOpenEvent read FOnOpen write FOnOpen;
    property OnEncoding: TSdEncodingEvent read FOnEncoding write FOnEncoding;
    { Ctrl+wheel in the comparison: the editors' zoom changed }
    property OnZoom: TNotifyEvent read FOnZoom write FOnZoom;
  end;

var
  { the comparison's two texts side by side, else inline (Side by Side; kept in the settings) }
  DiffSideBySide: Boolean = False;

implementation

{$R *.dfm}

procedure TSdDiffView.MakePane(Host: TPanel; Menu: TPopupMenu);
begin
  FPane := TSdDiffPane.Create(Self);
  FPane.Parent := Host;
  FPane.Align := alClient;
  FPane.OnOpenLine := PaneOpenLine;
  FPane.OnZoom := PaneZoomed;
  FPane.LeftWindow.PopupMenu := Menu;
  FPane.RightWindow.PopupMenu := Menu;
end;

procedure TSdDiffView.PrepareFile(const FileName: string);
begin
  FPane.FileName := FileName;
  if Assigned(FOnEncoding) then FPane.Encoding := FOnEncoding(FileName) else FPane.Encoding := SystemEncoding;
end;

procedure TSdDiffView.OptionsChanged;
begin
  FPane.ApplyOptions;
end;

procedure TSdDiffView.OpenCode(const FileName: string; Line: Integer);
begin
  if Assigned(FOnOpen) then FOnOpen(Self, FileName, Line);
end;

procedure TSdDiffView.PaneOpenLine(Sender: TObject);
begin
  OpenPaneLine;
end;

procedure TSdDiffView.PaneZoomed(Sender: TObject);
begin
  if Assigned(FOnZoom) then FOnZoom(Self);
end;

end.
