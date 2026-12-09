{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit AiHttp;

{ HTTPS for the AI harness: an abstract client (TAiHttpClient) and its WinHTTP implementation
  (TAiWinHttpClient), plus a parser of server-sent events (TAiSseParser) for streamed
  responses.

  WinHTTP is declared here (Delphi 6 has no unit for it). It uses the system's TLS (TLS 1.2 and
  1.3 on Windows 10 and 11). A request runs synchronously in the calling thread - the harness
  calls it from its worker thread - and Cancel, from any thread, closes the request handle, which
  makes the blocked WinHTTP call return.

  The proxy is chosen for each URL, in this order: none for this machine itself (localhost,
  127.x, ::1 - a local model server); the environment variables of git and curl (HTTPS_PROXY or
  HTTP_PROXY by the URL's scheme, else ALL_PROXY; NO_PROXY), with a user name and password in
  them for the proxy's authentication; Windows' proxy settings of the user - the automatic
  detection and the setup script (WinHttpGetProxyForUrl), else the manual proxy -; WinHTTP's own
  proxy of the machine (netsh winhttp set proxy); else none. The session itself has no proxy, as
  WINHTTP_ACCESS_TYPE_AUTOMATIC_PROXY reads neither the variables nor the machine's proxy. }

interface

{$I ..\kit\KitCompiler.inc}

uses
  Windows, SysUtils, Classes, SyncObjs, AiText;

type
  EAiHttpError = class(Exception)
  public
    ErrorCode: DWORD;
  end;

  { the request was cancelled (Cancel, or the session's Stop) }
  EAiCancelled = class(Exception);

  { a part of the response body, as it arrives }
  TAiHttpDataEvent = procedure(const Data: string) of object;

  TAiHttpResponse = class
  public
    Status: Integer;
    RawHeaders: string;    // the response's header lines, CR LF separated
    Body: string;          // the body, unless it went to OnData
    procedure Clear;
    { the value of the header Name ('' when absent) }
    function Header(const Name: string): string;
  end;

  TAiHttpClient = class
  public
    { False: a redirection is not followed - the 3xx answer comes back with its Location (True by default) }
    FollowRedirects: Boolean;
    { the most of a body read, in bytes; the rest is left unread (0: all) }
    MaxBody: Integer;
    constructor Create;
    { POSTs Body (bytes) to Url with the headers 'Name: value' of Headers. A 2xx body goes to
      OnData in parts when OnData is set; any other body is collected in Response.Body.
      Raises EAiHttpError for transport failures and EAiCancelled after Cancel. }
    procedure Post(const Url: string; Headers: TStrings; const Body: string; OnData: TAiHttpDataEvent;
      Response: TAiHttpResponse); virtual; abstract;
    { GETs Url; the body goes to Response.Body. A client that cannot raises EAiHttpError. }
    procedure Get(const Url: string; Headers: TStrings; Response: TAiHttpResponse); virtual;
    { from any thread: ends the request that runs }
    procedure Cancel; virtual; abstract;
    { the next Post may run (after a Cancel) }
    procedure ResetCancel; virtual; abstract;
    function Cancelled: Boolean; virtual; abstract;
  end;

  { the proxy of a URL }
  TAiHttpProxy = record
    Proxy: string;      // WinHTTP's proxy list ('host:port', 'http=host:port;https=...'); '': none
    Bypass: string;     // the hosts WinHTTP reaches without it ('' : none)
    User: string;       // the user name and password for the proxy ('' : none given)
    Password: string;
    Source: string;     // where it was found, for the messages
    Note: string;       // why a proxy that was found is not used ('' : none)
  end;

  TAiWinHttpClient = class(TAiHttpClient)
  private
    FLock: TCriticalSection;
    FSession: Pointer;
    FRequest: Pointer;
    FCancelled: Boolean;
    FUserAgent: WideString;
    FProxies: TStringList; // the proxy found per scheme, host and port (TAiHttpProxyEntry)
    FVia: string;          // the proxy of the request, for the messages
    function ProxyFor(const Url: string): TAiHttpProxy;
    function SystemProxy(const Url: string; var P: TAiHttpProxy): Boolean;
    function ProxyLogin(Req: Pointer; const P: TAiHttpProxy): Boolean;
    procedure CloseRequest;
    procedure Request(const Verb, Url: string; Headers: TStrings; const Body: string; OnData: TAiHttpDataEvent;
      Response: TAiHttpResponse; Timeout: Integer);
  public
    GetTimeout: Integer;    // the longest wait of a GET in ms (30000)
    constructor Create(const UserAgent: string);
    destructor Destroy; override;
    procedure Post(const Url: string; Headers: TStrings; const Body: string; OnData: TAiHttpDataEvent;
      Response: TAiHttpResponse); override;
    { a small answer: waited for GetTimeout ms at most }
    procedure Get(const Url: string; Headers: TStrings; Response: TAiHttpResponse); override;
    procedure Cancel; override;
    procedure ResetCancel; override;
    function Cancelled: Boolean; override;
  end;

  { server-sent events: feed the bytes as they come, get each event (its name and its data
    lines joined with LF) }
  TAiSseEvent = procedure(const EventName, Data: string) of object;

  TAiSseParser = class
  private
    FBuffer: string;
    FEventName: string;
    FData: string;
    FHasData: Boolean;
    FOnEvent: TAiSseEvent;
    FSawField: Boolean;         // a line of the protocol came (a field it knows, a comment)
    FPlain: string;             // the body until then
    FPlainBody: Boolean;
    procedure Line(const S: string);
  public
    procedure Feed(const Bytes: string);
    { the event that a missing final blank line left open; a body that held no line of the protocol
      (a JSON answer of a server that does not stream) is handed over whole as one event of no name }
    procedure Finish;
    procedure Reset;
    property OnEvent: TAiSseEvent read FOnEvent write FOnEvent;
    { after Finish: the body was no stream, and what it was (trimmed) }
    property PlainBody: Boolean read FPlainBody;
    property Plain: string read FPlain;
  end;

{ the parts of an http(s) URL; False when it is not one }
function SplitUrl(const Url: string; out Secure: Boolean; out Host: string; out Port: Integer;
  out Path: string): Boolean;
{ an http(s) URL with a host and a valid port (SplitUrl) }
function IsHttpUrl(const Url: string): Boolean;
{ Url trimmed, without the slashes at its end }
function TrimUrl(const Url: string): string;
{ whether Host is this machine: localhost, 127.x, ::1 }
function IsLoopbackHost(const Host: string): Boolean;
{ whether Host is reached without a proxy by the list List of NO_PROXY ('*', host names, domains with or
  without a leading dot or '*.', a port after a colon ignored, '<local>': names without a dot) }
function HttpNoProxy(const Host, List: string): Boolean;
{ the proxy the environment variables give for Url (HTTPS_PROXY / HTTP_PROXY by its scheme, else
  ALL_PROXY, as [http://][user[:password]@]host[:port], port 1080 by default; none for this machine or
  a host of NO_PROXY); False without one - P.Note then says why a proxy that was set is not used (SOCKS) }
function HttpEnvProxy(const Url: string; var P: TAiHttpProxy): Boolean;

implementation

const
  winhttp = 'winhttp.dll';

  WINHTTP_ACCESS_TYPE_NO_PROXY = 1;
  WINHTTP_ACCESS_TYPE_NAMED_PROXY = 3;
  WINHTTP_FLAG_SECURE = $00800000;
  WINHTTP_QUERY_STATUS_CODE = 19;
  WINHTTP_QUERY_RAW_HEADERS_CRLF = 22;
  WINHTTP_QUERY_FLAG_NUMBER = $20000000;
  WINHTTP_OPTION_PROXY = 38;
  WINHTTP_OPTION_AUTOLOGON_POLICY = 77;
  WINHTTP_OPTION_SECURE_PROTOCOLS = 84;
  WINHTTP_OPTION_DISABLE_FEATURE = 63;
  WINHTTP_DISABLE_REDIRECTS = $00000002;
  WINHTTP_AUTOLOGON_SECURITY_LEVEL_LOW = 1;
  WINHTTP_FLAG_SECURE_PROTOCOL_TLS1_2 = $00000800;
  WINHTTP_FLAG_SECURE_PROTOCOL_TLS1_3 = $00002000;
  WINHTTP_ADDREQ_FLAG_ADD = $20000000;
  WINHTTP_ADDREQ_FLAG_REPLACE = $80000000;
  WINHTTP_AUTOPROXY_AUTO_DETECT = 1;
  WINHTTP_AUTOPROXY_CONFIG_URL = 2;
  WINHTTP_AUTO_DETECT_TYPE_DHCP = 1;
  WINHTTP_AUTO_DETECT_TYPE_DNS_A = 2;
  WINHTTP_AUTH_SCHEME_BASIC = 1;
  WINHTTP_AUTH_SCHEME_NTLM = 2;
  WINHTTP_AUTH_SCHEME_DIGEST = 8;
  WINHTTP_AUTH_SCHEME_NEGOTIATE = 16;
  WINHTTP_AUTH_TARGET_PROXY = 1;
  ERROR_WINHTTP_OPERATION_CANCELLED = 12017;
  ERROR_INVALID_HANDLE_ = 6;
  HTTP_STATUS_PROXY_AUTH_REQ = 407;

type
  TWinHttpProxyInfo = record
    dwAccessType: DWORD;
    lpszProxy: PWideChar;
    lpszProxyBypass: PWideChar;
  end;

  TWinHttpCurrentUserIEProxyConfig = record
    fAutoDetect: BOOL;
    lpszAutoConfigUrl: PWideChar;
    lpszProxy: PWideChar;
    lpszProxyBypass: PWideChar;
  end;

  TWinHttpAutoProxyOptions = record
    dwFlags: DWORD;
    dwAutoDetectFlags: DWORD;
    lpszAutoConfigUrl: PWideChar;
    lpvReserved: Pointer;
    dwReserved: DWORD;
    fAutoLogonIfChallenged: BOOL;
  end;

  TAiHttpProxyEntry = class
    P: TAiHttpProxy;
  end;

function WinHttpOpen(pwszUserAgent: PWideChar; dwAccessType: DWORD; pwszProxyName,
  pwszProxyBypass: PWideChar; dwFlags: DWORD): Pointer; stdcall; external winhttp;
function WinHttpConnect(hSession: Pointer; pswzServerName: PWideChar; nServerPort: Word;
  dwReserved: DWORD): Pointer; stdcall; external winhttp;
function WinHttpOpenRequest(hConnect: Pointer; pwszVerb, pwszObjectName, pwszVersion,
  pwszReferrer: PWideChar; ppwszAcceptTypes: Pointer; dwFlags: DWORD): Pointer; stdcall; external winhttp;
function WinHttpAddRequestHeaders(hRequest: Pointer; pwszHeaders: PWideChar; dwHeadersLength: DWORD;
  dwModifiers: DWORD): BOOL; stdcall; external winhttp;
function WinHttpSendRequest(hRequest: Pointer; pwszHeaders: PWideChar; dwHeadersLength: DWORD;
  lpOptional: Pointer; dwOptionalLength, dwTotalLength: DWORD; dwContext: KitNativeUInt): BOOL; stdcall; external winhttp;
function WinHttpReceiveResponse(hRequest: Pointer; lpReserved: Pointer): BOOL; stdcall; external winhttp;
function WinHttpQueryHeaders(hRequest: Pointer; dwInfoLevel: DWORD; pwszName: PWideChar;
  lpBuffer: Pointer; var lpdwBufferLength: DWORD; lpdwIndex: Pointer): BOOL; stdcall; external winhttp;
function WinHttpQueryDataAvailable(hRequest: Pointer; var lpdwNumberOfBytesAvailable: DWORD): BOOL; stdcall;
  external winhttp;
function WinHttpReadData(hRequest: Pointer; lpBuffer: Pointer; dwNumberOfBytesToRead: DWORD;
  var lpdwNumberOfBytesRead: DWORD): BOOL; stdcall; external winhttp;
function WinHttpCloseHandle(hInternet: Pointer): BOOL; stdcall; external winhttp;
function WinHttpSetTimeouts(hInternet: Pointer; nResolveTimeout, nConnectTimeout, nSendTimeout,
  nReceiveTimeout: Integer): BOOL; stdcall; external winhttp;
function WinHttpSetOption(hInternet: Pointer; dwOption: DWORD; lpBuffer: Pointer;
  dwBufferLength: DWORD): BOOL; stdcall; external winhttp;
function WinHttpGetIEProxyConfigForCurrentUser(var pProxyConfig: TWinHttpCurrentUserIEProxyConfig): BOOL;
  stdcall; external winhttp;
function WinHttpGetProxyForUrl(hSession: Pointer; lpcwszUrl: PWideChar;
  var pAutoProxyOptions: TWinHttpAutoProxyOptions; var pProxyInfo: TWinHttpProxyInfo): BOOL; stdcall;
  external winhttp;
function WinHttpGetDefaultProxyConfiguration(var pProxyInfo: TWinHttpProxyInfo): BOOL; stdcall;
  external winhttp;
function WinHttpQueryAuthSchemes(hRequest: Pointer; var lpdwSupportedSchemes, lpdwFirstScheme,
  pdwAuthTarget: DWORD): BOOL; stdcall; external winhttp;
function WinHttpSetCredentials(hRequest: Pointer; AuthTargets, AuthScheme: DWORD; pwszUserName,
  pwszPassword: PWideChar; pAuthParams: Pointer): BOOL; stdcall; external winhttp;

function SplitUrl(const Url: string; out Secure: Boolean; out Host: string; out Port: Integer;
  out Path: string): Boolean;
var
  Rest: string;
  P: Integer;
begin
  Result := False;
  Secure := False;
  Host := '';
  Path := '/';
  Port := 0;
  if SameText(Copy(Url, 1, 8), 'https://') then
  begin
    Secure := True;
    Rest := Copy(Url, 9, MaxInt);
    Port := 443;
  end
  else if SameText(Copy(Url, 1, 7), 'http://') then
  begin
    Rest := Copy(Url, 8, MaxInt);
    Port := 80;
  end
  else Exit;
  P := Pos('/', Rest);
  if P > 0 then
  begin
    Path := Copy(Rest, P, MaxInt);
    Rest := Copy(Rest, 1, P - 1);
  end;
  { an IPv6 address is in brackets - kept: WinHTTP takes it so -, its port after them }
  if (Rest <> '') and (Rest[1] = '[') then
  begin
    P := Pos(']', Rest);
    if P = 0 then Exit;
    Host := Copy(Rest, 1, P);
    Rest := Copy(Rest, P + 1, MaxInt);
    if (Rest <> '') and (Rest[1] <> ':') then Exit;
    P := Pos(':', Rest);
  end
  else
  begin
    P := Pos(':', Rest);
    if P > 0 then Host := Copy(Rest, 1, P - 1) else Host := Rest;
  end;
  if P > 0 then
  begin
    Port := StrToIntDef(Copy(Rest, P + 1, MaxInt), 0);
    if (Port <= 0) or (Port > 65535) then Exit;
  end;
  Result := Host <> '';
end;

function IsHttpUrl(const Url: string): Boolean;
var
  Secure: Boolean;
  Host, Path: string;
  Port: Integer;
begin
  Result := SplitUrl(Url, Secure, Host, Port, Path);
end;

function TrimUrl(const Url: string): string;
begin
  Result := Trim(Url);
  while (Result <> '') and (Result[Length(Result)] = '/') do SetLength(Result, Length(Result) - 1);
end;

function IsLoopbackHost(const Host: string): Boolean;
var
  H: string;
  I: Integer;
begin
  H := LowerCase(Host);
  Result := (H = 'localhost') or (H = '::1') or (H = '[::1]');
  if not Result and (Copy(H, 1, 4) = '127.') then
  begin
    Result := True;                       // an IPv4 address of 127.0.0.0/8, not a name
    for I := 5 to Length(H) do
      if not (H[I] in ['0'..'9', '.']) then Result := False;
  end;
end;

function HttpNoProxy(const Host, List: string): Boolean;
var
  H, Rest, E: string;
  P: Integer;
begin
  Result := False;
  H := LowerCase(Host);
  Rest := StringReplace(List, ' ', ',', [rfReplaceAll]);
  Rest := StringReplace(Rest, ';', ',', [rfReplaceAll]);
  while (Rest <> '') and not Result do
  begin
    P := Pos(',', Rest);
    if P = 0 then P := Length(Rest) + 1;
    E := LowerCase(Trim(Copy(Rest, 1, P - 1)));
    Delete(Rest, 1, P);
    if E = '' then Continue;
    if E = '*' then
    begin
      Result := True;
      Break;
    end;
    if E = '<local>' then
    begin
      Result := Pos('.', H) = 0;
      Continue;
    end;
    P := Pos(':', E);              // host:port - the port is not compared
    if P > 0 then SetLength(E, P - 1);
    if Copy(E, 1, 2) = '*.' then Delete(E, 1, 1);
    if (E = '') or (E = '.') then Continue;
    if E[1] = '.' then
      Result := (H = Copy(E, 2, MaxInt)) or
        ((Length(H) > Length(E)) and (Copy(H, Length(H) - Length(E) + 1, MaxInt) = E))
    else
      Result := (H = E) or
        ((Length(H) > Length(E) + 1) and (Copy(H, Length(H) - Length(E), MaxInt) = '.' + E));
  end;
end;

{ %XX of a URL's user name or password as its byte }
function PercentDecode(const S: string): string;
var
  I, V: Integer;
begin
  Result := '';
  I := 1;
  while I <= Length(S) do
  begin
    if (S[I] = '%') and (I + 2 <= Length(S)) and TryStrToInt('$' + Copy(S, I + 1, 2), V) then
    begin
      Result := Result + Chr(V);
      Inc(I, 3);
    end
    else
    begin
      Result := Result + S[I];
      Inc(I);
    end;
  end;
end;

function HttpEnvProxy(const Url: string; var P: TAiHttpProxy): Boolean;
var
  Secure: Boolean;
  Host, Path, Name, V, Scheme, Login: string;
  Port, I: Integer;
begin
  Result := False;
  P.Proxy := '';
  P.Bypass := '';
  P.User := '';
  P.Password := '';
  P.Source := '';
  P.Note := '';
  if not SplitUrl(Url, Secure, Host, Port, Path) then Exit;
  if IsLoopbackHost(Host) or HttpNoProxy(Host, GetEnvironmentVariable('NO_PROXY')) then Exit;
  if Secure then Name := 'HTTPS_PROXY' else Name := 'HTTP_PROXY';
  V := Trim(GetEnvironmentVariable(Name));
  if V = '' then
  begin
    Name := 'ALL_PROXY';
    V := Trim(GetEnvironmentVariable(Name));
  end;
  if V = '' then Exit;
  I := Pos('://', V);
  if I > 0 then
  begin
    Scheme := LowerCase(Copy(V, 1, I - 1));
    Delete(V, 1, I + 2);
  end
  else Scheme := 'http';
  { WinHTTP speaks to a proxy in plain HTTP only; an https:// proxy is taken as one, as the variable is
    often written so for a plain proxy }
  if (Scheme <> 'http') and (Scheme <> 'https') then
  begin
    P.Note := Format('WinHTTP cannot use the %s proxy of %s', [Scheme, Name]);
    Exit;
  end;
  I := Pos('/', V);
  if I > 0 then SetLength(V, I - 1);
  I := LastDelimiter('@', V);
  if I > 0 then
  begin
    Login := Copy(V, 1, I - 1);
    Delete(V, 1, I);
    I := Pos(':', Login);
    if I > 0 then
    begin
      P.User := PercentDecode(Copy(Login, 1, I - 1));
      P.Password := PercentDecode(Copy(Login, I + 1, MaxInt));
    end
    else P.User := PercentDecode(Login);
  end;
  if V = '' then Exit;
  if V[1] = '[' then                      // [IPv6]:port
  begin
    if Pos(']:', V) = 0 then V := V + ':1080';
  end
  else if Pos(':', V) = 0 then V := V + ':1080';
  P.Proxy := V;
  P.Source := Name;
  Result := True;
end;

{ a string WinHTTP made, freed }
function TakeWinHttpString(P: PWideChar): string;
begin
  if P = nil then
    Result := ''
  else
  begin
    Result := WideString(P);
    GlobalFree(HGLOBAL(P));
  end;
end;

procedure RaiseHttp(const What: string; Code: DWORD);
var
  E: EAiHttpError;
  Msg: string;
begin
  case Code of
    12002: Msg := 'the connection timed out';
    12007: Msg := 'the server name could not be resolved';
    12029: Msg := 'the connection to the server failed';
    12030: Msg := 'the connection with the server was ended';
    12152: Msg := 'the server returned an invalid response';
    12175: Msg := 'a security (TLS) error occurred';
  else
    Msg := SysErrorMessage(Code);
    if Msg = '' then Msg := 'error ' + IntToStr(Code);
  end;
  E := EAiHttpError.CreateFmt('%s: %s (WinHTTP %d)', [What, Msg, Code]);
  E.ErrorCode := Code;
  raise E;
end;

{ ---------------------------------------------------------------- TAiHttpResponse }

procedure TAiHttpResponse.Clear;
begin
  Status := 0;
  RawHeaders := '';
  Body := '';
end;

function TAiHttpResponse.Header(const Name: string): string;
var
  L: TStringList;
  I, P: Integer;
begin
  Result := '';
  L := TStringList.Create;
  try
    L.Text := RawHeaders;
    for I := 0 to L.Count - 1 do
    begin
      P := Pos(':', L[I]);
      if (P > 0) and SameText(Trim(Copy(L[I], 1, P - 1)), Name) then
      begin
        Result := Trim(Copy(L[I], P + 1, MaxInt));
        Exit;
      end;
    end;
  finally
    L.Free;
  end;
end;

procedure TAiHttpClient.Get(const Url: string; Headers: TStrings; Response: TAiHttpResponse);
begin
  raise EAiHttpError.Create('This HTTP client cannot GET.');
end;

{ ---------------------------------------------------------------- TAiWinHttpClient }

constructor TAiWinHttpClient.Create(const UserAgent: string);
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  FUserAgent := UserAgent;
  FProxies := TStringList.Create;
  GetTimeout := 30000;
end;

constructor TAiHttpClient.Create;
begin
  inherited Create;
  FollowRedirects := True;
end;

destructor TAiWinHttpClient.Destroy;
var
  I: Integer;
begin
  Cancel;
  if FSession <> nil then WinHttpCloseHandle(FSession);
  for I := 0 to FProxies.Count - 1 do FProxies.Objects[I].Free;
  FProxies.Free;
  FLock.Free;
  inherited;
end;

{ Windows' proxy of the user for Url - the automatic detection or the setup script, else the manual
  proxy -, else WinHTTP's proxy of the machine; False: none of them names one }
function TAiWinHttpClient.SystemProxy(const Url: string; var P: TAiHttpProxy): Boolean;
var
  IE: TWinHttpCurrentUserIEProxyConfig;
  Opts: TWinHttpAutoProxyOptions;
  Info: TWinHttpProxyInfo;
  AutoUrl, Manual, ManualBypass, Proxy, Bypass: string;
  AutoDetect: Boolean;
  W: WideString;
begin
  Result := False;
  FillChar(IE, SizeOf(IE), 0);
  if WinHttpGetIEProxyConfigForCurrentUser(IE) then
  begin
    AutoDetect := IE.fAutoDetect;
    AutoUrl := TakeWinHttpString(IE.lpszAutoConfigUrl);
    Manual := TakeWinHttpString(IE.lpszProxy);
    ManualBypass := TakeWinHttpString(IE.lpszProxyBypass);
    if AutoDetect or (AutoUrl <> '') then
    begin
      FillChar(Opts, SizeOf(Opts), 0);
      W := AutoUrl;
      if AutoUrl <> '' then
      begin
        Opts.dwFlags := WINHTTP_AUTOPROXY_CONFIG_URL;
        Opts.lpszAutoConfigUrl := PWideChar(W);
      end;
      if AutoDetect then
      begin
        Opts.dwFlags := Opts.dwFlags or WINHTTP_AUTOPROXY_AUTO_DETECT;
        Opts.dwAutoDetectFlags := WINHTTP_AUTO_DETECT_TYPE_DHCP or WINHTTP_AUTO_DETECT_TYPE_DNS_A;
      end;
      Opts.fAutoLogonIfChallenged := True;
      FillChar(Info, SizeOf(Info), 0);
      if WinHttpGetProxyForUrl(FSession, PWideChar(WideString(Url)), Opts, Info) then
      begin
        Proxy := TakeWinHttpString(Info.lpszProxy);
        Bypass := TakeWinHttpString(Info.lpszProxyBypass);
        if (Info.dwAccessType = WINHTTP_ACCESS_TYPE_NAMED_PROXY) and (Proxy <> '') then
        begin
          P.Proxy := Proxy;
          P.Bypass := Bypass;
          P.Source := 'Windows'' automatic proxy settings';
        end;
        Result := True;           // the script's answer, a proxy or none
        Exit;
      end;
      { no script found or none answered: the manual proxy, then the machine's }
    end;
    if Manual <> '' then
    begin
      P.Proxy := Manual;
      P.Bypass := ManualBypass;
      P.Source := 'Windows'' proxy settings';
      Result := True;
      Exit;
    end;
  end;
  FillChar(Info, SizeOf(Info), 0);
  if WinHttpGetDefaultProxyConfiguration(Info) then
  begin
    Proxy := TakeWinHttpString(Info.lpszProxy);
    Bypass := TakeWinHttpString(Info.lpszProxyBypass);
    if (Info.dwAccessType = WINHTTP_ACCESS_TYPE_NAMED_PROXY) and (Proxy <> '') then
    begin
      P.Proxy := Proxy;
      P.Bypass := Bypass;
      P.Source := 'WinHTTP''s proxy of the machine';
      Result := True;
    end;
  end;
end;

function TAiWinHttpClient.ProxyFor(const Url: string): TAiHttpProxy;
var
  Secure: Boolean;
  Host, Path, Key, Note: string;
  Port, I: Integer;
  E: TAiHttpProxyEntry;
begin
  SplitUrl(Url, Secure, Host, Port, Path);
  Key := Format('%d %s:%d', [Ord(Secure), LowerCase(Host), Port]);
  I := FProxies.IndexOf(Key);
  if I >= 0 then
  begin
    Result := TAiHttpProxyEntry(FProxies.Objects[I]).P;
    Exit;
  end;
  if not HttpEnvProxy(Url, Result) then
  begin
    Note := Result.Note;
    if not IsLoopbackHost(Host) and not HttpNoProxy(Host, GetEnvironmentVariable('NO_PROXY')) then
      SystemProxy(Url, Result);
    if Result.Proxy = '' then Result.Note := Note;
  end;
  E := TAiHttpProxyEntry.Create;
  E.P := Result;
  FProxies.AddObject(Key, E);
end;

{ gives the request Req the credentials for the proxy that answered 407; False when there are none for
  its schemes }
function TAiWinHttpClient.ProxyLogin(Req: Pointer; const P: TAiHttpProxy): Boolean;
const
  Order: array[0..3] of DWORD = (WINHTTP_AUTH_SCHEME_NEGOTIATE, WINHTTP_AUTH_SCHEME_NTLM,
    WINHTTP_AUTH_SCHEME_DIGEST, WINHTTP_AUTH_SCHEME_BASIC);
var
  Supported, First, Target, Scheme, Policy: DWORD;
  I: Integer;
  User, Password: WideString;
begin
  Result := False;
  if not WinHttpQueryAuthSchemes(Req, Supported, First, Target) then Exit;
  Scheme := 0;
  for I := Low(Order) to High(Order) do
    if (Supported and Order[I] <> 0) and
      ((P.User <> '') or (Order[I] = WINHTTP_AUTH_SCHEME_NEGOTIATE) or (Order[I] = WINHTTP_AUTH_SCHEME_NTLM)) then
    begin
      Scheme := Order[I];
      Break;
    end;
  if Scheme = 0 then Exit;
  if P.User <> '' then
  begin
    User := P.User;
    Password := P.Password;
    Result := WinHttpSetCredentials(Req, WINHTTP_AUTH_TARGET_PROXY, Scheme, PWideChar(User),
      PWideChar(Password), nil);
  end
  else
  begin
    { the signed-in user's own logon, for a proxy the system's settings name }
    Policy := WINHTTP_AUTOLOGON_SECURITY_LEVEL_LOW;
    WinHttpSetOption(Req, WINHTTP_OPTION_AUTOLOGON_POLICY, @Policy, SizeOf(Policy));
    Result := WinHttpSetCredentials(Req, WINHTTP_AUTH_TARGET_PROXY, Scheme, nil, nil, nil);
  end;
end;

procedure TAiWinHttpClient.CloseRequest;
var
  H: Pointer;
begin
  FLock.Enter;
  try
    H := FRequest;
    FRequest := nil;
  finally
    FLock.Leave;
  end;
  if H <> nil then WinHttpCloseHandle(H);
end;

procedure TAiWinHttpClient.Cancel;
begin
  FLock.Enter;
  try
    FCancelled := True;
  finally
    FLock.Leave;
  end;
  CloseRequest;
end;

procedure TAiWinHttpClient.ResetCancel;
begin
  FLock.Enter;
  try
    FCancelled := False;
  finally
    FLock.Leave;
  end;
end;

function TAiWinHttpClient.Cancelled: Boolean;
begin
  FLock.Enter;
  try
    Result := FCancelled;
  finally
    FLock.Leave;
  end;
end;

procedure TAiWinHttpClient.Post(const Url: string; Headers: TStrings; const Body: string;
  OnData: TAiHttpDataEvent; Response: TAiHttpResponse);
begin
  Request('POST', Url, Headers, Body, OnData, Response, 0);
end;

procedure TAiWinHttpClient.Get(const Url: string; Headers: TStrings; Response: TAiHttpResponse);
begin
  Request('GET', Url, Headers, '', nil, Response, GetTimeout);
end;

{ Timeout: the longest wait in ms to connect, send and receive; 0: the session's }
procedure TAiWinHttpClient.Request(const Verb, Url: string; Headers: TStrings; const Body: string;
  OnData: TAiHttpDataEvent; Response: TAiHttpResponse; Timeout: Integer);
var
  Secure: Boolean;
  Host, Path, Chunk, Hdrs, Variable: string;
  Port, I, Logins: Integer;
  Connect, Req: Pointer;
  Flags, Protocols, Size, Read, Status, Avail: DWORD;
  W, WVerb, WProxy, WBypass: WideString;
  Buf: array[0..16383] of AnsiChar;   // bytes
  Raw: KitBytes;
  Streaming: Boolean;
  Collected: TKitStringBuilder;
  P: TAiHttpProxy;
  Info: TWinHttpProxyInfo;

  procedure Check(OK: Boolean; const What: string);
  var
    Code: DWORD;
  begin
    if OK then Exit;
    Code := GetLastError;
    if Cancelled or (Code = ERROR_WINHTTP_OPERATION_CANCELLED) or (Code = ERROR_INVALID_HANDLE_) then
      raise EAiCancelled.Create('Cancelled.');
    RaiseHttp(What + FVia, Code);
  end;

  { the request handle, nil once Cancel closed it }
  function CurRequest: Pointer;
  begin
    FLock.Enter;
    try
      Result := FRequest;
    finally
      FLock.Leave;
    end;
    if Result = nil then raise EAiCancelled.Create('Cancelled.');
  end;

begin
  Response.Clear;
  if Cancelled then raise EAiCancelled.Create('Cancelled.');
  if not SplitUrl(Url, Secure, Host, Port, Path) then
    raise EAiHttpError.CreateFmt('Not an http(s) URL: %s', [Url]);
  if FSession = nil then
  begin
    { no proxy of the session's own: each request gets the one ProxyFor finds }
    FSession := WinHttpOpen(PWideChar(FUserAgent), WINHTTP_ACCESS_TYPE_NO_PROXY, nil, nil, 0);
    if FSession = nil then RaiseHttp('WinHttpOpen', GetLastError);
    Protocols := WINHTTP_FLAG_SECURE_PROTOCOL_TLS1_2 or WINHTTP_FLAG_SECURE_PROTOCOL_TLS1_3;
    if not WinHttpSetOption(FSession, WINHTTP_OPTION_SECURE_PROTOCOLS, @Protocols, SizeOf(Protocols)) then
    begin
      Protocols := WINHTTP_FLAG_SECURE_PROTOCOL_TLS1_2;
      WinHttpSetOption(FSession, WINHTTP_OPTION_SECURE_PROTOCOLS, @Protocols, SizeOf(Protocols));
    end;
    { resolve, connect, send; receive: the longest wait between two parts of a stream }
    WinHttpSetTimeouts(FSession, 30000, 30000, 120000, 600000);
  end;
  P := ProxyFor(Url);
  if P.Proxy <> '' then
    FVia := Format(' through the proxy %s (%s)', [P.Proxy, P.Source])
  else if P.Note <> '' then
    FVia := ' (' + P.Note + ')'
  else
    FVia := '';
  W := Host;
  Connect := WinHttpConnect(FSession, PWideChar(W), Port, 0);
  if Connect = nil then RaiseHttp('WinHttpConnect', GetLastError);
  try
    if Secure then Flags := WINHTTP_FLAG_SECURE else Flags := 0;
    W := Path;
    WVerb := Verb;
    Req := WinHttpOpenRequest(Connect, PWideChar(WVerb), PWideChar(W), nil, nil, nil, Flags);
    if Req = nil then RaiseHttp('WinHttpOpenRequest', GetLastError);
    if Timeout > 0 then WinHttpSetTimeouts(Req, Timeout, Timeout, Timeout, Timeout);
    if not FollowRedirects then
    begin
      Avail := WINHTTP_DISABLE_REDIRECTS;
      WinHttpSetOption(Req, WINHTTP_OPTION_DISABLE_FEATURE, @Avail, SizeOf(Avail));
    end;
    FLock.Enter;
    try
      FRequest := Req;
      if FCancelled then
      begin
        FRequest := nil;
        WinHttpCloseHandle(Req);
        raise EAiCancelled.Create('Cancelled.');
      end;
    finally
      FLock.Leave;
    end;
    try
      if P.Proxy <> '' then
      begin
        WProxy := P.Proxy;
        WBypass := P.Bypass;
        Info.dwAccessType := WINHTTP_ACCESS_TYPE_NAMED_PROXY;
        Info.lpszProxy := PWideChar(WProxy);
        if WBypass <> '' then Info.lpszProxyBypass := PWideChar(WBypass) else Info.lpszProxyBypass := nil;
        Check(WinHttpSetOption(CurRequest, WINHTTP_OPTION_PROXY, @Info, SizeOf(Info)), 'Setting the proxy');
      end;
      Hdrs := '';
      if Headers <> nil then
        for I := 0 to Headers.Count - 1 do
          if Trim(Headers[I]) <> '' then Hdrs := Hdrs + Headers[I] + #13#10;
      if Hdrs <> '' then
      begin
        W := Hdrs;
        Check(WinHttpAddRequestHeaders(CurRequest, PWideChar(W), Length(W),
          WINHTTP_ADDREQ_FLAG_ADD or WINHTTP_ADDREQ_FLAG_REPLACE), 'Request headers');
      end;
      Logins := 0;
      repeat
        Raw := KitNarrow(Body);
        if Raw <> '' then
          Check(WinHttpSendRequest(CurRequest, nil, 0, PAnsiChar(Raw), Length(Raw), Length(Raw), 0), 'Sending the request')
        else
          Check(WinHttpSendRequest(CurRequest, nil, 0, nil, 0, 0, 0), 'Sending the request');
        Check(WinHttpReceiveResponse(CurRequest, nil), 'Receiving the response');
        Status := 0;
        Size := SizeOf(Status);
        Check(WinHttpQueryHeaders(CurRequest, WINHTTP_QUERY_STATUS_CODE or WINHTTP_QUERY_FLAG_NUMBER, nil,
          @Status, Size, nil), 'Reading the status');
        { the proxy asks who is there: once with what is known, once more after a redirection to
          another server }
        if (Status <> HTTP_STATUS_PROXY_AUTH_REQ) or (P.Proxy = '') or (Logins >= 2) or
          not ProxyLogin(CurRequest, P) then
          Break;
        Inc(Logins);
      until False;
      if (Status = HTTP_STATUS_PROXY_AUTH_REQ) and (P.Proxy <> '') then
      begin
        if Secure then Variable := 'HTTPS_PROXY' else Variable := 'HTTP_PROXY';
        if P.User <> '' then
          raise EAiHttpError.CreateFmt('The proxy %s (%s) did not accept its user name and password.',
            [P.Proxy, P.Source])
        else
          raise EAiHttpError.CreateFmt('The proxy %s (%s) asks for a user name and password. Give them in ' +
            'the environment variable %s as http://user:password@host:port.', [P.Proxy, P.Source, Variable]);
      end;
      Response.Status := Status;
      Size := 0;
      WinHttpQueryHeaders(CurRequest, WINHTTP_QUERY_RAW_HEADERS_CRLF, nil, nil, Size, nil);
      if Size > 0 then
      begin
        SetLength(W, Size div 2);
        if WinHttpQueryHeaders(CurRequest, WINHTTP_QUERY_RAW_HEADERS_CRLF, nil, PWideChar(W), Size, nil) then
          Response.RawHeaders := WideCharLenToString(PWideChar(W), Size div 2);
      end;
      Streaming := Assigned(OnData) and (Status >= 200) and (Status < 300);
      Collected := TKitStringBuilder.Create;
      try
        { a synchronous WinHttpReadData waits until its buffer is full: it reads what has arrived,
          so that a stream's parts are handed on as they come }
        repeat
          Avail := 0;
          Check(WinHttpQueryDataAvailable(CurRequest, Avail), 'Reading the response');
          if Avail = 0 then Break;
          if Avail > SizeOf(Buf) then Avail := SizeOf(Buf);
          Read := 0;
          Check(WinHttpReadData(CurRequest, @Buf, Avail, Read), 'Reading the response');
          if Read = 0 then Break;
          if Streaming then
          begin
            Chunk := KitWidenBuf(@Buf, Read);
            OnData(Chunk);
          end
          else Collected.AppendBytes(@Buf, Read);
        until (MaxBody > 0) and not Streaming and (Collected.Length >= MaxBody);
        Response.Body := Collected.Text;
      finally
        Collected.Free;
      end;
      if Cancelled then raise EAiCancelled.Create('Cancelled.');
    finally
      CloseRequest;
    end;
  finally
    WinHttpCloseHandle(Connect);
  end;
end;

{ ---------------------------------------------------------------- TAiSseParser }

procedure TAiSseParser.Reset;
begin
  FBuffer := '';
  FEventName := '';
  FData := '';
  FHasData := False;
  FSawField := False;
  FPlain := '';
  FPlainBody := False;
end;

procedure TAiSseParser.Line(const S: string);
var
  P: Integer;
  Field, Value: string;
begin
  if S = '' then
  begin
    { a blank line dispatches the event }
    if FHasData and Assigned(FOnEvent) then FOnEvent(FEventName, FData);
    FEventName := '';
    FData := '';
    FHasData := False;
    Exit;
  end;
  if S[1] = ':' then
  begin
    FSawField := True;        // a comment
    Exit;
  end;
  P := Pos(':', S);
  if P > 0 then
  begin
    Field := Copy(S, 1, P - 1);
    Value := Copy(S, P + 1, MaxInt);
    if (Value <> '') and (Value[1] = ' ') then Delete(Value, 1, 1);
  end
  else
  begin
    Field := S;
    Value := '';
  end;
  if (Field = 'event') or (Field = 'data') or (Field = 'id') or (Field = 'retry') then FSawField := True;
  if Field = 'event' then FEventName := Value
  else if Field = 'data' then
  begin
    if FHasData then FData := FData + #10 + Value else FData := Value;
    FHasData := True;
  end;
end;

procedure TAiSseParser.Feed(const Bytes: string);
var
  I, Start, L, N: Integer;
begin
  if not FSawField and (Length(FPlain) < 4 * 1024 * 1024) then FPlain := FPlain + Bytes;
  FBuffer := FBuffer + Bytes;
  { every complete line, then the rest kept for the next part (one deletion per part) }
  Start := 1;
  L := Length(FBuffer);
  for I := 1 to L do
    if FBuffer[I] = #10 then
    begin
      N := I - Start;
      if (N > 0) and (FBuffer[Start + N - 1] = #13) then Dec(N);
      Line(Copy(FBuffer, Start, N));
      Start := I + 1;
    end;
  if Start > 1 then Delete(FBuffer, 1, Start - 1);
end;

procedure TAiSseParser.Finish;
begin
  if FBuffer <> '' then
  begin
    Line(FBuffer);
    FBuffer := '';
  end;
  Line('');
  if FSawField then FPlain := ''
  else
  begin
    FPlain := Trim(FPlain);
    FPlainBody := FPlain <> '';
    if FPlainBody and Assigned(FOnEvent) then FOnEvent('', FPlain);
  end;
end;

end.