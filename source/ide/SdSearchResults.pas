{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdSearchResults;

{ D6 Studio - the Search Results view (Find in Files): a row per line found, "file(line): text".
  The item keeps the file name as it can be opened (the double click opens it there); the row shows
  the line in Unicode as it was found. A view made once (TSdView: its list in the .dfm), docked by
  the IDE. Its menu is the Messages view's (TAppBuilder's MsgPopup, whose
  commands act on either view), given to its list in code. }

interface

uses
  Windows, Messages, SysUtils, Classes, Graphics, Controls, Forms, StdCtrls,
  SdUI, SdEncoding, SdFileNames, SdBaseView;

type
  { a row opened: the file and line it names }
  TSearchOpenEvent = TSdOpenEvent;

  TSearchResultsView = class(TSdView)
    SearchList: TListBox;
    procedure SearchListDblClick(Sender: TObject);
    procedure SearchListDrawItem(Control: TWinControl; Index: Integer; Rect: TRect; State: TOwnerDrawState);
  private
    FText: array of WideString;        // the rows as shown: real file names, each file's text in Unicode
    FOnOpen: TSearchOpenEvent;
    FOpener: TSearchOpenEvent;          // the results' own way of opening a row (BeginResults); nil: OnOpen
    function ShownRow(Index: Integer): WideString;
  public
    procedure Clear;
    { a new list of results: BeginResults empties the list - Opener: how its rows open, else OnOpen -, AddResult adds a
      row (Item the text the list keeps, Shown the row as it is drawn), EndResults ends the update }
    procedure BeginResults(Opener: TSearchOpenEvent = nil);
    procedure AddResult(const Item: string; const Shown: WideString);
    procedure EndResults;
    { a row's text as it is shown (UIListText) }
    function RowText(Index: Integer): string;
    property OnOpen: TSearchOpenEvent read FOnOpen write FOnOpen;
  end;

{ a search's status line: 'N matches in H files of T files.', and how many could not be read (Noun: file, form) }
function SearchSummary(Matches, Hit, Total, Unread: Integer; const Noun: string): string;

implementation

uses
  SdHash;

{$R *.dfm}

function SearchSummary(Matches, Hit, Total, Unread: Integer; const Noun: string): string;
begin
  if Matches = 1 then Result := '1 match' else Result := IntToStr(Matches) + ' matches';
  Result := Format('%s in %s of %s.', [Result, CountText(Hit, Noun), CountText(Total - Unread, Noun)]);
  if Unread > 0 then Result := Result + ' ' + CountText(Unread, Noun) + ' could not be read.';
end;


procedure TSearchResultsView.Clear;
begin
  SearchList.Items.Clear;
  FText := nil;
  FOpener := nil;
end;

procedure TSearchResultsView.BeginResults(Opener: TSearchOpenEvent);
begin
  SearchList.Items.BeginUpdate;
  Clear;
  FOpener := Opener;
end;

{ the shown rows grow by doubling (trimmed in EndResults) }
procedure TSearchResultsView.AddResult(const Item: string; const Shown: WideString);
var
  N: Integer;
begin
  N := SearchList.Items.Add(Item);
  if N >= Length(FText) then SetLength(FText, 2 * N + 64);
  FText[N] := Shown;
end;

procedure TSearchResultsView.EndResults;
begin
  SetLength(FText, SearchList.Items.Count);
  SearchList.Items.EndUpdate;
end;

{ "C:\path\File.pas(123): text": that file at that line }
procedure TSearchResultsView.SearchListDblClick(Sender: TObject);
var
  S, F: string;
  P, Q, Line: Integer;
begin
  P := UIListChosen(SearchList);
  if P < 0 then Exit;
  S := SearchList.Items[P];
  P := Pos('): ', S);
  if P = 0 then Exit;
  Q := P - 1;
  while (Q > 0) and (S[Q] in ['0'..'9']) do Dec(Q);
  if (Q = 0) or (S[Q] <> '(') then Exit;
  F := Copy(S, 1, Q - 1);
  Line := StrToIntDef(Copy(S, Q + 1, P - Q - 1), 1);
  if Assigned(FOpener) then FOpener(Self, F, Line)
  else if Assigned(FOnOpen) then FOnOpen(Self, F, Line);
end;

function TSearchResultsView.ShownRow(Index: Integer): WideString;
begin
  if Index < Length(FText) then Result := FText[Index] else Result := ToWide(SearchList.Items[Index], CP_ACP);
end;

function TSearchResultsView.RowText(Index: Integer): string;
begin
  Result := WideToIde(ShownRow(Index));
end;

{ each row as found, in Unicode (FText); its width for the list's horizontal tracking }
procedure TSearchResultsView.SearchListDrawItem(Control: TWinControl; Index: Integer; Rect: TRect;
  State: TOwnerDrawState);
var
  C: TCanvas;
  W: WideString;
begin
  C := SearchList.Canvas;
  C.FillRect(Rect);
  W := ShownRow(Index);
  Inc(Rect.Left, 2);
  SetBkMode(C.Handle, TRANSPARENT);
  DrawTextUnicode(C, W, Rect, DT_SINGLELINE or DT_VCENTER or DT_NOPREFIX or DT_END_ELLIPSIS);
  UIListRowWidth(SearchList, Rect.Left + TextWidthUnicode(C, W));   // not the item's ANSI string
end;

end.