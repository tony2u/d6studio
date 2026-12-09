{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit AiUI;

{ The look of the AI harness's windows, after D6 Studio's views: flat frames and tool bars, the
  IDE's fonts, IntelliJ's images, the view's status line - ..\kit\KitUI.inc, shared with the other experts (the
  transcript is AiBlocks'). }

interface

uses
  Windows, Messages, SysUtils, Classes, Graphics, Controls, Forms, StdCtrls, ComCtrls, ImgList, CommCtrl,
  RichEdit, Menus, ActnList;

{$DEFINE KIT_INTERFACE}
{$I ..\kit\KitUI.inc}
{$UNDEF KIT_INTERFACE}

{ the harness's own: the diff lists of its dialogs, an owner-drawn list box of lines whose kinds
  (KitDiffSame, KitDiffRemoved, KitDiffAdded) are the items' objects - AiChats.DiffTexts makes
  them. ShowDiffLines puts them in, with the range of the widest; DrawDiffItem is OnDrawItem's }
procedure ShowDiffLines(List: TListBox; Lines: TStrings);
procedure DrawDiffItem(List: TListBox; Index: Integer; const Rect: TRect; State: TOwnerDrawState);
{ a diff list made ready: its rows as high as its font's lines }
procedure PrepareDiffList(List: TListBox);
{ Before and After (IDE strings) compared into the list (AiChats.DiffTexts: Context lines around the
  changes, -1 all), and the lines removed and added }
procedure ShowDiff(List: TListBox; const Before, After: string; Context: Integer; out Removed, Added: Integer);

implementation

uses
  IniFiles, ExtCtrls, TypInfo, Themes, ToolsAPI, AiText, AiChats;

const
  DiffMarkWidth = 18;          // the column of the marks, before the text
  DiffTabSize = 4;

procedure ShowDiffLines(List: TListBox; Lines: TStrings);
var
  I, W, Widest: Integer;
  S: string;
begin
  List.Items.BeginUpdate;
  try
    List.Items.Clear;
    for I := 0 to Lines.Count - 1 do
    begin
      S := Lines[I];
      if Pos(#9, S) > 0 then S := StringReplace(S, #9, StringOfChar(' ', DiffTabSize), [rfReplaceAll]);
      List.Items.AddObject(S, Lines.Objects[I]);
    end;
  finally
    List.Items.EndUpdate;
  end;
  { the horizontal range: the widest line }
  List.Canvas.Font := List.Font;
  Widest := 0;
  for I := 0 to List.Items.Count - 1 do
  begin
    W := KitTextWidthW(List.Canvas, Utf8ToWide(IdeToUtf8(List.Items[I])));
    if W > Widest then Widest := W;
  end;
  KitListRange(List, DiffMarkWidth + Widest + 8);
end;

procedure PrepareDiffList(List: TListBox);
begin
  List.Canvas.Font := List.Font;
  List.ItemHeight := List.Canvas.TextHeight('Ag') + 3;
end;

procedure ShowDiff(List: TListBox; const Before, After: string; Context: Integer; out Removed, Added: Integer);
var
  L: TStringList;
begin
  L := TStringList.Create;
  try
    DiffTexts(Before, After, Context, L, Removed, Added);
    ShowDiffLines(List, L);
  finally
    L.Free;
  end;
end;

procedure DrawDiffItem(List: TListBox; Index: Integer; const Rect: TRect; State: TOwnerDrawState);
begin
  { the lines are not chosen: no selection colour }
  KitDrawDiffLine(List.Canvas, Rect, Integer(List.Items.Objects[Index]), Utf8ToWide(IdeToUtf8(List.Items[Index])),
    DiffMarkWidth);
  { the list box draws a focus rectangle after this (XOR): drawn here first, it cancels out }
  if odFocused in State then DrawFocusRect(List.Canvas.Handle, Rect);
end;

{$I ..\kit\KitUI.inc}

end.