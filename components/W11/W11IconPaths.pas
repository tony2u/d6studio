{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{                                                          }
{**********************************************************}

unit W11IconPaths;

{ The icons' shapes where Windows has no icon font. Segoe Fluent Icons (Windows 11) and Segoe MDL2 Assets
  (Windows 10) hold the glyphs the components draw; Windows before 10 has neither. There TW11Painter.Glyph
  fills these shapes instead: Microsoft's Fluent UI System Icons (MIT License, Copyright (c) 2020 Microsoft
  Corporation), the design Windows 11's own icons follow, one for every glyph code the components and
  W11Demo use (W11IconPaths.inc). A code not in the table draws nothing there. }

interface

{ The figures of glyph Code, '' for none: in hundredths of a 20 x 20 box, M x y (a figure begins), L x y (a line),
  C x1 y1 x2 y2 x y (a cubic Bezier curve), Z (the figure closes); '|' ends a path, which is filled by itself
  (filled with the even-odd rule, the separate paths may overlap). }
function W11IconPathData(Code: Word): string;

implementation

type
  TIconPathEntry = record
    Code: Word;
    Data: string;
  end;

{$I W11IconPaths.inc}

function W11IconPathData(Code: Word): string;
var
  Lo, Hi, Mid: Integer;
begin
  { the table is in code order }
  Lo := 0;
  Hi := IconPathCount - 1;
  while Lo <= Hi do
  begin
    Mid := (Lo + Hi) div 2;
    if IconPathTable[Mid].Code = Code then
    begin
      Result := IconPathTable[Mid].Data;
      Exit;
    end;
    if IconPathTable[Mid].Code < Code then
      Lo := Mid + 1
    else
      Hi := Mid - 1;
  end;
  Result := '';
end;

end.
