{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit AiHistory;

{ The messages the user sent, for the message box's Up and Down: newest first, each once (an earlier copy of a message
  sent again goes), at most MaxHistory, kept for every chat and session in the harness's folder (history.json, an
  array of strings, UTF-8). Older and Newer walk them as a command prompt does: the text in the box when the walk
  began comes back after the newest. Without an IDE: the core's tests check it. }

interface

{$I ..\kit\KitCompiler.inc}

uses
  Classes;

const
  MaxHistory = 100;

type
  TAiInputHistory = class
  private
    FItems: TStringList;      // UTF-8, newest first
    FFileName: string;        // '' kept in memory only
    FPos: Integer;            // the item shown; -1 none: no walk
    FDraft: string;           // the box's text when the walk began (UTF-8)
    procedure Load;
    procedure Save;
  public
    { the history of FileName (an IDE string; '' none: not kept) }
    constructor Create(const FileName: string);
    destructor Destroy; override;
    { Utf8 sent: the newest, its earlier copy gone; the walk ends }
    procedure Add(const Utf8: string);
    { the message before the one shown - the newest when no walk runs, Current (UTF-8) then kept as the draft -;
      False at the oldest }
    function Older(const Current: string; out Text: string): Boolean;
    { the message after the one shown, the draft after the newest; False when no walk runs }
    function Newer(out Text: string): Boolean;
    { the walk ends (the user changed the text) }
    procedure Reset;
    function Count: Integer;
    { the walk runs: an item (or the draft after it) is shown }
    function Walking: Boolean;
    property Items: TStringList read FItems;
  end;

{ the user's history file: %LOCALAPPDATA%\D7AiHarness\history.json (an IDE string) }
function HistoryFile: string;

implementation

uses
  SysUtils, AiText, AiJson, AiCore;

function HistoryFile: string;
begin
  Result := HarnessDataFolder + 'history.json';
end;

constructor TAiInputHistory.Create(const FileName: string);
begin
  inherited Create;
  FItems := TStringList.Create;
  FFileName := FileName;
  FPos := -1;
  Load;
end;

destructor TAiInputHistory.Destroy;
begin
  FItems.Free;
  inherited;
end;

{ a file that cannot be read or is no array leaves the history empty }
procedure TAiInputHistory.Load;
var
  J: TJson;
  I: Integer;
  Enc: TKitFileEncoding;
begin
  if (FFileName = '') or not FileExists(FFileName) then Exit;
  try
    J := TJson.Parse(ReadTextFile(FFileName, Enc));
  except
    Exit;
  end;
  try
    if J.IsArray then
      for I := 0 to J.Count - 1 do
        if J.Item(I).IsString and (Trim(J.Item(I).AsString) <> '') and (FItems.Count < MaxHistory) then
          FItems.Add(J.Item(I).AsString);
  finally
    J.Free;
  end;
end;

{ a history that cannot be written stays in memory }
procedure TAiInputHistory.Save;
var
  J: TJson;
  I: Integer;
begin
  if FFileName = '' then Exit;
  J := TJson.NewArray;
  try
    for I := 0 to FItems.Count - 1 do J.AddString(FItems[I]);
    try
      ForceDirectories(ExtractFileDir(FFileName));
      WriteFileBytes(FFileName, J.ToJson);
    except
    end;
  finally
    J.Free;
  end;
end;

procedure TAiInputHistory.Add(const Utf8: string);
var
  I: Integer;
begin
  Reset;
  if Trim(Utf8) = '' then Exit;
  I := FItems.IndexOf(Utf8);
  if I >= 0 then FItems.Delete(I);
  FItems.Insert(0, Utf8);
  while FItems.Count > MaxHistory do FItems.Delete(FItems.Count - 1);
  Save;
end;

function TAiInputHistory.Older(const Current: string; out Text: string): Boolean;
begin
  Result := FPos + 1 < FItems.Count;
  if not Result then Exit;
  if FPos < 0 then FDraft := Current;
  Inc(FPos);
  Text := FItems[FPos];
end;

function TAiInputHistory.Newer(out Text: string): Boolean;
begin
  Result := FPos >= 0;
  if not Result then Exit;
  Dec(FPos);
  if FPos < 0 then Text := FDraft else Text := FItems[FPos];
end;

procedure TAiInputHistory.Reset;
begin
  FPos := -1;
  FDraft := '';
end;

function TAiInputHistory.Count: Integer;
begin
  Result := FItems.Count;
end;

function TAiInputHistory.Walking: Boolean;
begin
  Result := FPos >= 0;
end;

end.
