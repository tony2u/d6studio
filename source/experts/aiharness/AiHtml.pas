{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit AiHtml;

{ A web page as text for a model (fetch_url): its title, then its text in Markdown's manner - headings as '#', list
  items as '- ', a link as its text with its address after it, preformatted text as it is - without scripts, styles
  and the head's other parts. The bytes are read in the charset the answer's Content-Type or the page's own meta tag
  names, else as UTF-8 when they are, else as Windows-1252. Entities are decoded. No IDE: the core's tests check it. }

interface

{$I ..\kit\KitCompiler.inc}

{ the page's bytes as UTF-8 text by their charset (ContentType: the answer's header; '' none) }
function DecodePage(const Bytes, ContentType: string): string;
{ the page (UTF-8 HTML) as text (UTF-8); Title: its title ('' none). Base: its address, against which relative
  links are given }
function HtmlToText(const Html, Base: string; out Title: string): string;
{ Href against the page Base: an absolute http(s) address as it is, a path from the root or relative made absolute;
  '' for another scheme (mailto:, javascript:) or a link inside the page (#...) }
function ResolveLink(const Base, Href: string): string;

implementation

uses
  Windows, SysUtils, AiText, AiHttp;

{ the charset that S names after 'charset=' ('' none), lower case }
function CharsetOf(const S: string): string;
var
  P, E: Integer;
begin
  Result := '';
  P := Pos('charset=', LowerCase(S));
  if P = 0 then Exit;
  Inc(P, 8);
  while (P <= Length(S)) and (S[P] in ['"', '''', ' ']) do Inc(P);
  E := P;
  while (E <= Length(S)) and (S[E] in ['A'..'Z', 'a'..'z', '0'..'9', '-', '_', ':', '.']) do Inc(E);
  Result := LowerCase(Copy(S, P, E - P));
end;

{ the Windows code page of a charset; 0 unknown }
function CodePageOf(const Charset: string): Cardinal;
begin
  if (Charset = 'utf-8') or (Charset = 'utf8') then Result := CP_UTF8
  else if (Charset = 'iso-8859-1') or (Charset = 'latin1') or (Charset = 'us-ascii') then Result := 28591
  else if Copy(Charset, 1, 8) = 'windows-' then Result := StrToIntDef(Copy(Charset, 9, MaxInt), 0)
  else if Copy(Charset, 1, 9) = 'iso-8859-' then Result := 28590 + Cardinal(StrToIntDef(Copy(Charset, 10, MaxInt), 0))
  else if (Charset = 'shift_jis') or (Charset = 'shift-jis') then Result := 932
  else if (Charset = 'gb2312') or (Charset = 'gbk') then Result := 936
  else if Charset = 'big5' then Result := 950
  else if Charset = 'euc-kr' then Result := 949
  else if Charset = 'koi8-r' then Result := 20866
  else Result := 0;
end;

function DecodePage(const Bytes, ContentType: string): string;
var
  CS: string;
  CP: Cardinal;
  P: Integer;
begin
  CS := CharsetOf(ContentType);
  if CS = '' then
  begin
    { the page's own <meta charset> or http-equiv, in its first bytes }
    P := Pos('charset=', LowerCase(Copy(Bytes, 1, 4096)));
    if P > 0 then CS := CharsetOf(Copy(Bytes, P, 64));
  end;
  CP := CodePageOf(CS);
  if (CP = 0) or (CP = CP_UTF8) then
  begin
    if IsValidUtf8(Bytes) then
    begin
      Result := Bytes;
      Exit;
    end;
    if CP = 0 then CP := 1252;
    if CP = CP_UTF8 then
    begin
      Result := SanitizeUtf8(Bytes);
      Exit;
    end;
  end;
  Result := WideToUtf8(CodePageToWide(Bytes, CP));
end;

function ResolveLink(const Base, Href: string): string;
var
  Secure: Boolean;
  Host, Path, H, Dir: string;
  Port, P: Integer;
begin
  Result := '';
  H := Trim(Href);
  if (H = '') or (H[1] = '#') then Exit;
  if IsHttpUrl(H) then
  begin
    Result := H;
    Exit;
  end;
  if Pos(':', Copy(H, 1, Pos('/', H + '/') - 1)) > 0 then Exit;   // another scheme
  if not SplitUrl(Base, Secure, Host, Port, Path) then Exit;
  if Secure then Result := 'https://' else Result := 'http://';
  Result := Result + Host;
  if (Secure and (Port <> 443)) or (not Secure and (Port <> 80)) then Result := Result + ':' + IntToStr(Port);
  if Copy(H, 1, 2) = '//' then
  begin
    if Secure then Result := 'https:' + H else Result := 'http:' + H;
    Exit;
  end;
  if H[1] = '/' then
  begin
    Result := Result + H;
    Exit;
  end;
  { relative: against the base's folder }
  P := Pos('?', Path);
  if P > 0 then Path := Copy(Path, 1, P - 1);
  Dir := Path;
  while (Dir <> '') and (Dir[Length(Dir)] <> '/') do SetLength(Dir, Length(Dir) - 1);
  if Dir = '' then Dir := '/';
  Result := Result + Dir + H;
end;

{ the entity at S[P] ('&...;') as UTF-8, P after it; False when it is none }
function TakeEntity(const S: string; var P: Integer; out Utf8: string): Boolean;
var
  E, Code: Integer;
  Name: string;
begin
  Result := False;
  E := P + 1;
  while (E <= Length(S)) and (E - P <= 10) and (S[E] <> ';') and (S[E] <> '&') and (S[E] > ' ') do Inc(E);
  if (E > Length(S)) or (S[E] <> ';') then Exit;
  Name := Copy(S, P + 1, E - P - 1);
  Code := -1;
  if (Name <> '') and (Name[1] = '#') then
  begin
    if (Length(Name) > 1) and (Name[2] in ['x', 'X']) then Code := StrToIntDef('$' + Copy(Name, 3, 8), -1)
    else Code := StrToIntDef(Copy(Name, 2, 8), -1);
  end
  else if Name = 'amp' then Code := Ord('&')
  else if Name = 'lt' then Code := Ord('<')
  else if Name = 'gt' then Code := Ord('>')
  else if Name = 'quot' then Code := Ord('"')
  else if Name = 'apos' then Code := Ord('''')
  else if Name = 'nbsp' then Code := 32
  else if Name = 'copy' then Code := $A9
  else if Name = 'reg' then Code := $AE
  else if Name = 'mdash' then Code := $2014
  else if Name = 'ndash' then Code := $2013
  else if Name = 'hellip' then Code := $2026
  else if Name = 'laquo' then Code := $AB
  else if Name = 'raquo' then Code := $BB
  else if Name = 'rsquo' then Code := $2019
  else if Name = 'lsquo' then Code := $2018
  else if Name = 'rdquo' then Code := $201D
  else if Name = 'ldquo' then Code := $201C;
  if (Code <= 0) or (Code > $10FFFF) then Exit;
  if Code < $10000 then Utf8 := WideToUtf8(WideChar(Code))
  else Utf8 := WideToUtf8(WideString(WideChar($D800 + (Code - $10000) shr 10)) + WideChar($DC00 + (Code - $10000) and $3FF));
  P := E + 1;
  Result := True;
end;

{ Text with its entities decoded }
function DecodeEntities(const Text: string): string;
var
  P: Integer;
  U: string;
  B: TKitStringBuilder;
begin
  if Pos('&', Text) = 0 then
  begin
    Result := Text;
    Exit;
  end;
  B := TKitStringBuilder.Create;
  try
    P := 1;
    while P <= Length(Text) do
      if (Text[P] = '&') and TakeEntity(Text, P, U) then B.Append(U)
      else
      begin
        B.AppendChar(Text[P]);
        Inc(P);
      end;
    Result := B.Text;
  finally
    B.Free;
  end;
end;

{ the value of attribute Name in the tag's text Tag ('' none) }
function AttrOf(const Tag, Name: string): string;
var
  L: string;
  P, E: Integer;
  Q: Char;
begin
  Result := '';
  L := LowerCase(Tag);
  P := Pos(' ' + Name + '=', L);
  if P = 0 then Exit;
  Inc(P, Length(Name) + 2);
  if P > Length(Tag) then Exit;
  if Tag[P] in ['"', ''''] then
  begin
    Q := Tag[P];
    Inc(P);
    E := P;
    while (E <= Length(Tag)) and (Tag[E] <> Q) do Inc(E);
  end
  else
  begin
    E := P;
    while (E <= Length(Tag)) and not (Tag[E] in [' ', '>', #9, #10, #13]) do Inc(E);
  end;
  Result := DecodeEntities(Copy(Tag, P, E - P));
end;

function HtmlToText(const Html, Base: string; out Title: string): string;
var
  Out_: TKitStringBuilder;
  P, E, Pre, Skip, Breaks: Integer;
  Tag, Name, Href, LinkText: string;
  Closing, InLink, InTitle, Space: Boolean;
  Tail: Char;

  { S appended: what the text ends with kept, and a link's text }
  procedure Emit(const S: string);
  var
    I: Integer;
  begin
    if S = '' then Exit;
    Out_.Append(S);
    if InLink then LinkText := LinkText + S;
    I := Length(S);
    while (I > 0) and (S[I] = #10) do Dec(I);
    if I = 0 then Inc(Breaks, Length(S))
    else
    begin
      Breaks := Length(S) - I;
      Tail := S[Length(S)];
    end;
  end;

  { a line break, at most Lines - 1 empty lines in a row, none at the start }
  procedure LineBreak(Lines: Integer);
  begin
    while (Breaks < Lines) and (Out_.Length > 0) do Emit(#10);
    Space := False;
  end;

  procedure Add(const Text: string);
  var
    I: Integer;
    C: Char;
  begin
    if InTitle then
    begin
      Title := Title + Text;
      Exit;
    end;
    if Pre > 0 then
    begin
      Emit(Text);
      Exit;
    end;
    for I := 1 to Length(Text) do
    begin
      C := Text[I];
      if C in [#9, #10, #13, ' '] then Space := True
      else
      begin
        if Space and (Out_.Length > 0) and (Breaks = 0) and (Tail <> ' ') then Emit(' ');
        Space := False;
        Emit(C);
      end;
    end;
  end;

begin
  Title := '';
  Out_ := TKitStringBuilder.Create;
  try
    P := 1;
    Pre := 0;
    Skip := 0;
    Breaks := 0;
    Tail := #0;
    InLink := False;
    InTitle := False;
    Space := False;
    Href := '';
    LinkText := '';
    while P <= Length(Html) do
    begin
      if Html[P] <> '<' then
      begin
        E := P;
        while (E <= Length(Html)) and (Html[E] <> '<') do Inc(E);
        if Skip = 0 then Add(DecodeEntities(Copy(Html, P, E - P)));
        P := E;
        Continue;
      end;
      { a comment }
      if Copy(Html, P, 4) = '<!--' then
      begin
        E := PosFrom('-->', Html, P + 4);
        if E = 0 then Break;
        P := E + 3;
        Continue;
      end;
      E := P + 1;
      while (E <= Length(Html)) and (Html[E] <> '>') do Inc(E);
      Tag := Copy(Html, P, E - P + 1);
      P := E + 1;
      Closing := (Length(Tag) > 1) and (Tag[2] = '/');
      if Closing then Name := Copy(Tag, 3, MaxInt) else Name := Copy(Tag, 2, MaxInt);
      E := 1;
      while (E <= Length(Name)) and (Name[E] in ['A'..'Z', 'a'..'z', '0'..'9']) do Inc(E);
      Name := LowerCase(Copy(Name, 1, E - 1));
      if (Name = 'script') or (Name = 'style') or (Name = 'noscript') or (Name = 'svg') or (Name = 'template') then
      begin
        if Closing then
        begin
          if Skip > 0 then Dec(Skip);
        end
        else if (Length(Tag) < 2) or (Tag[Length(Tag) - 1] <> '/') then Inc(Skip);
        Continue;
      end;
      if Skip > 0 then Continue;
      if Name = 'title' then InTitle := not Closing
      else if Name = 'br' then LineBreak(1)
      else if (Length(Name) = 2) and (Name[1] = 'h') and (Name[2] in ['1'..'6']) then
      begin
        LineBreak(2);
        if not Closing then Emit(StringOfChar('#', Ord(Name[2]) - Ord('0')) + ' ');
      end
      else if Name = 'li' then
      begin
        LineBreak(1);
        if not Closing then Emit('- ');
      end
      else if Name = 'pre' then
      begin
        LineBreak(2);
        if Closing then
        begin
          if Pre > 0 then Dec(Pre);
        end
        else Inc(Pre);
      end
      else if (Name = 'p') or (Name = 'div') or (Name = 'section') or (Name = 'article') or (Name = 'table') or
        (Name = 'ul') or (Name = 'ol') or (Name = 'blockquote') or (Name = 'header') or (Name = 'footer') or
        (Name = 'nav') or (Name = 'main') or (Name = 'aside') or (Name = 'dl') or (Name = 'figure') then
        LineBreak(2)
      else if (Name = 'tr') or (Name = 'dt') or (Name = 'dd') or (Name = 'hr') then LineBreak(1)
      else if (Name = 'td') or (Name = 'th') then
      begin
        if not Closing and (Breaks = 0) and (Out_.Length > 0) then Emit(' | ');
      end
      else if Name = 'a' then
      begin
        if not Closing then
        begin
          Href := ResolveLink(Base, AttrOf(Tag, 'href'));
          InLink := Href <> '';
          LinkText := '';
        end
        else if InLink then
        begin
          InLink := False;
          if (Trim(LinkText) <> '') and (Trim(LinkText) <> Href) then Emit(' (' + Href + ')');
        end;
      end;
    end;
    Result := Trim(Out_.Text);
    Title := Trim(Title);
  finally
    Out_.Free;
  end;
end;

end.
