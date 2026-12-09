{**********************************************************}
{                                                          }
{     D6 Studio                                            }
{                                                          }
{     Copyright (c) 2026 iznoguuud                         }
{     Licensed under the MIT License: see LICENSE.txt      }
{     https://github.com/tony2u/d6studio                   }
{                                                          }
{**********************************************************}

unit SdHttp;

{ D6 Studio - a small HTTPS client on WinHTTP: a GET of a short answer and the download of a file,
  for the check for updates (SdUpdate).

  WinHTTP is declared here (Delphi 6 has no unit for it). It uses the system's TLS (1.2 and 1.3) and
  follows redirections (a release asset's URL redirects to its storage). A request runs synchronously
  in the calling thread - a worker thread -; Cancel, from any thread, closes the request handle, which
  makes the blocked WinHTTP call return.

  The proxy is chosen for each URL, in this order: the environment variables of git and curl
  (HTTPS_PROXY or HTTP_PROXY by the URL's scheme, else ALL_PROXY; NO_PROXY), with a user name and
  password in them for the proxy's authentication; Windows' proxy settings of the user - the
  automatic detection and the setup script (WinHttpGetProxyForUrl), else the manual proxy -; WinHTTP's
  own proxy of the machine (netsh winhttp set proxy); else none. The session itself has no proxy, as
  WINHTTP_ACCESS_TYPE_AUTOMATIC_PROXY reads neither the variables nor the machine's proxy.

  A failure of the connection, or an answer 408, 429 or 5xx, is tried again after a wait (1, 2, 4,
  8 s); a download that broke off goes on from the bytes it has (Range), or anew when the server
  sends the whole file again. }

interface

uses
  Windows, SysUtils, Classes, SyncObjs;

type
  ESdHttpError = class(Exception)
  public
    Status: Integer;    // the HTTP status of an answer that is not 2xx; 0 for a transport failure
    Code: DWORD;        // WinHTTP's or Windows' error of a transport failure; 0 otherwise
  end;

  { the request was cancelled (Cancel) }
  ESdHttpCancelled = class(Exception);

  { Done of Total bytes received (Total 0: unknown); called in the requesting thread }
  TSdHttpProgress = procedure(Done, Total: Integer) of object;

  { the proxy of a URL }
  TSdHttpProxy = record
    Proxy: string;      // WinHTTP's proxy list ('host:port', 'http=host:port;https=...'); '': none
    Bypass: string;     // the hosts WinHTTP reaches without it ('' : none)
    User: string;       // the user name and password for the proxy ('' : none given)
    Password: string;
    Source: string;     // where it was found, for the messages
    Note: string;       // why a proxy that was found is not used ('' : none)
  end;

  TSdHttp = class
  private
    FLock: TCriticalSection;
    FSession: Pointer;
    FConnect: Pointer;     // the request's connection, closed with it
    FRequest: Pointer;
    FCancelled: Boolean;
    FUserAgent: WideString;
    FProxies: TStringList; // the proxy found per scheme, host and port (TSdHttpProxyEntry)
    FVia: string;          // the proxy of the request, for the messages
    FAttempts: Integer;
    FRetryDelay: Integer;
    procedure CloseRequest;
    function CurRequest: Pointer;
    procedure Check(OK: Boolean; const What: string);
    procedure OpenSession;
    function ProxyFor(const Url: string): TSdHttpProxy;
    function SystemProxy(const Url: string; var P: TSdHttpProxy): Boolean;
    function ProxyLogin(const P: TSdHttpProxy): Boolean;
    { sends a GET of Url and receives its headers: the status; the request stays open for the body }
    function Open(const Url: string; Headers: TStrings): Integer;
    function ContentLength: Integer;
    { the first byte of a 206 answer's Content-Range; -1 without one }
    function RangeStart: Integer;
    { the body, part by part, to Stream; progress counted from Offset }
    procedure ReadBody(Stream: TStream; OnProgress: TSdHttpProgress; Offset, Total: Integer);
    { the body of a 2xx answer to a GET of Url into Stream, tried again after a failure; Resume: from
      the bytes Stream holds, else anew }
    procedure Receive(const Url: string; Headers: TStrings; Stream: TStream; Resume: Boolean;
      OnProgress: TSdHttpProgress);
    procedure Wait(MSecs: Integer);
  public
    constructor Create(const UserAgent: string);
    destructor Destroy; override;
    { the body of a 2xx answer to a GET of Url, with the header lines 'Name: value' of Headers
      (nil: none); ESdHttpError for another status or a transport failure }
    function Get(const Url: string; Headers: TStrings = nil): string;
    { the body of a GET of Url into the file FileName (made anew); OnProgress as it arrives }
    procedure Download(const Url, FileName: string; OnProgress: TSdHttpProgress);
    { from any thread: ends the request that runs; every later one raises ESdHttpCancelled }
    procedure Cancel;
    function Cancelled: Boolean;
    { how often a request is tried (5); the wait before the second try in ms (1000), doubled for each
      one after it }
    property Attempts: Integer read FAttempts write FAttempts;
    property RetryDelay: Integer read FRetryDelay write FRetryDelay;
  end;

{ the scheme, host, port and path of an http(s) URL; False when it is none }
function HttpSplitUrl(const Url: string; out Secure: Boolean; out Host: string; out Port: Integer;
  out Path: string): Boolean;
{ whether Host is reached without a proxy by the list List of NO_PROXY ('*', host names, domains with or
  without a leading dot or '*.', a port after a colon ignored, '<local>': names without a dot) }
function HttpNoProxy(const Host, List: string): Boolean;
{ the proxy the environment variables give for Url (HTTPS_PROXY / HTTP_PROXY by its scheme, else
  ALL_PROXY, as [http://][user[:password]@]host[:port], port 1080 by default; none for a host of
  NO_PROXY); False without one - P.Note then says why a proxy that was set is not used (SOCKS) }
function HttpEnvProxy(const Url: string; var P: TSdHttpProxy): Boolean;

implementation

const
  winhttp = 'winhttp.dll';

  WINHTTP_ACCESS_TYPE_DEFAULT_PROXY = 0;
  WINHTTP_ACCESS_TYPE_NO_PROXY = 1;
  WINHTTP_ACCESS_TYPE_NAMED_PROXY = 3;
  WINHTTP_FLAG_SECURE = $00800000;
  WINHTTP_QUERY_CONTENT_LENGTH = 5;
  WINHTTP_QUERY_STATUS_CODE = 19;
  WINHTTP_QUERY_CUSTOM = 65535;
  WINHTTP_QUERY_FLAG_NUMBER = $20000000;
  WINHTTP_OPTION_PROXY = 38;
  WINHTTP_OPTION_AUTOLOGON_POLICY = 77;
  WINHTTP_OPTION_SECURE_PROTOCOLS = 84;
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
  ERROR_WINHTTP_CONNECTION_ERROR = 12030;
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

  TSdHttpProxyEntry = class
    P: TSdHttpProxy;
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
  lpOptional: Pointer; dwOptionalLength, dwTotalLength: DWORD; dwContext: DWORD): BOOL; stdcall; external winhttp;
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

function NewHttpError(const Msg: string; Status: Integer; Code: DWORD): ESdHttpError;
begin
  Result := ESdHttpError.Create(Msg);
  Result.Status := Status;
  Result.Code := Code;
end;

procedure RaiseHttp(const What: string; Code: DWORD);
var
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
  raise NewHttpError(Format('%s: %s (WinHTTP %d)', [What, Msg, Code]), 0, Code);
end;

procedure RaiseStatus(Status: Integer; const Url: string);
begin
  raise NewHttpError(Format('The server answered HTTP %d for %s', [Status, Url]), Status, 0);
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

function HttpSplitUrl(const Url: string; out Secure: Boolean; out Host: string; out Port: Integer;
  out Path: string): Boolean;
var
  Rest: string;
  P: Integer;
begin
  Result := False;
  Host := '';
  Path := '';
  Secure := SameText(Copy(Url, 1, 8), 'https://');
  if Secure then
  begin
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
    Host := Copy(Rest, 1, P - 1);
  end
  else
  begin
    Path := '/';
    Host := Rest;
  end;
  P := Pos(':', Host);
  if P > 0 then
  begin
    Port := StrToIntDef(Copy(Host, P + 1, MaxInt), 0);
    Host := Copy(Host, 1, P - 1);
  end;
  Result := (Host <> '') and (Port > 0) and (Port <= 65535);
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

function HttpEnvProxy(const Url: string; var P: TSdHttpProxy): Boolean;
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
  if not HttpSplitUrl(Url, Secure, Host, Port, Path) then Exit;
  if HttpNoProxy(Host, GetEnvironmentVariable('NO_PROXY')) then Exit;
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

{ ---------------------------------------------------------------- TSdHttp }

constructor TSdHttp.Create(const UserAgent: string);
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  FUserAgent := UserAgent;
  FProxies := TStringList.Create;
  FAttempts := 5;
  FRetryDelay := 1000;
end;

destructor TSdHttp.Destroy;
var
  I: Integer;
begin
  CloseRequest;
  if FSession <> nil then WinHttpCloseHandle(FSession);
  for I := 0 to FProxies.Count - 1 do FProxies.Objects[I].Free;
  FProxies.Free;
  FLock.Free;
  inherited Destroy;
end;

procedure TSdHttp.CloseRequest;
var
  H, C: Pointer;
begin
  FLock.Enter;
  try
    H := FRequest;
    FRequest := nil;
    C := FConnect;
    FConnect := nil;
  finally
    FLock.Leave;
  end;
  if H <> nil then WinHttpCloseHandle(H);
  if C <> nil then WinHttpCloseHandle(C);
end;

procedure TSdHttp.Cancel;
begin
  FLock.Enter;
  try
    FCancelled := True;
  finally
    FLock.Leave;
  end;
  CloseRequest;
end;

function TSdHttp.Cancelled: Boolean;
begin
  FLock.Enter;
  try
    Result := FCancelled;
  finally
    FLock.Leave;
  end;
end;

{ the request handle, ESdHttpCancelled once Cancel closed it }
function TSdHttp.CurRequest: Pointer;
begin
  FLock.Enter;
  try
    Result := FRequest;
  finally
    FLock.Leave;
  end;
  if Result = nil then raise ESdHttpCancelled.Create('Cancelled.');
end;

procedure TSdHttp.Check(OK: Boolean; const What: string);
var
  Code: DWORD;
begin
  if OK then Exit;
  Code := GetLastError;
  if Cancelled or (Code = ERROR_WINHTTP_OPERATION_CANCELLED) or (Code = ERROR_INVALID_HANDLE) then
    raise ESdHttpCancelled.Create('Cancelled.');
  RaiseHttp(What + FVia, Code);
end;

procedure TSdHttp.OpenSession;
var
  Protocols: DWORD;
begin
  if FSession <> nil then Exit;
  { no proxy of the session's own: each request gets the one ProxyFor finds }
  FSession := WinHttpOpen(PWideChar(FUserAgent), WINHTTP_ACCESS_TYPE_NO_PROXY, nil, nil, 0);
  if FSession = nil then RaiseHttp('WinHttpOpen', GetLastError);
  Protocols := WINHTTP_FLAG_SECURE_PROTOCOL_TLS1_2 or WINHTTP_FLAG_SECURE_PROTOCOL_TLS1_3;
  if not WinHttpSetOption(FSession, WINHTTP_OPTION_SECURE_PROTOCOLS, @Protocols, SizeOf(Protocols)) then
  begin
    Protocols := WINHTTP_FLAG_SECURE_PROTOCOL_TLS1_2;
    WinHttpSetOption(FSession, WINHTTP_OPTION_SECURE_PROTOCOLS, @Protocols, SizeOf(Protocols));
  end;
  { resolve, connect, send; receive: the longest wait for the next part of the body }
  WinHttpSetTimeouts(FSession, 30000, 30000, 30000, 60000);
end;

{ Windows' proxy of the user for Url - the automatic detection or the setup script, else the manual
  proxy -, else WinHTTP's proxy of the machine; False: none of them names one }
function TSdHttp.SystemProxy(const Url: string; var P: TSdHttpProxy): Boolean;
var
  IE: TWinHttpCurrentUserIEProxyConfig;
  Opts: TWinHttpAutoProxyOptions;
  Info: TWinHttpProxyInfo;
  AutoUrl, Manual, ManualBypass, Proxy, Bypass: string;
  AutoDetect, Found: Boolean;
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
        Found := (Info.dwAccessType = WINHTTP_ACCESS_TYPE_NAMED_PROXY) and (Proxy <> '');
        if Found then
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

function TSdHttp.ProxyFor(const Url: string): TSdHttpProxy;
var
  Secure: Boolean;
  Host, Path, Key, Note: string;
  Port, I: Integer;
  E: TSdHttpProxyEntry;
begin
  HttpSplitUrl(Url, Secure, Host, Port, Path);
  Key := Format('%d %s:%d', [Ord(Secure), LowerCase(Host), Port]);
  I := FProxies.IndexOf(Key);
  if I >= 0 then
  begin
    Result := TSdHttpProxyEntry(FProxies.Objects[I]).P;
    Exit;
  end;
  if not HttpEnvProxy(Url, Result) then
  begin
    Note := Result.Note;
    if not HttpNoProxy(Host, GetEnvironmentVariable('NO_PROXY')) then
      SystemProxy(Url, Result);
    if Result.Proxy = '' then Result.Note := Note;
  end;
  E := TSdHttpProxyEntry.Create;
  E.P := Result;
  FProxies.AddObject(Key, E);
end;

{ gives the open request the credentials for the proxy that answered 407; False when there are none
  for its schemes }
function TSdHttp.ProxyLogin(const P: TSdHttpProxy): Boolean;
const
  Order: array[0..3] of DWORD = (WINHTTP_AUTH_SCHEME_NEGOTIATE, WINHTTP_AUTH_SCHEME_NTLM,
    WINHTTP_AUTH_SCHEME_DIGEST, WINHTTP_AUTH_SCHEME_BASIC);
var
  Supported, First, Target, Scheme, Policy: DWORD;
  I: Integer;
  User, Password: WideString;
begin
  Result := False;
  if not WinHttpQueryAuthSchemes(CurRequest, Supported, First, Target) then Exit;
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
    Result := WinHttpSetCredentials(CurRequest, WINHTTP_AUTH_TARGET_PROXY, Scheme, PWideChar(User),
      PWideChar(Password), nil);
  end
  else
  begin
    { the signed-in user's own logon, for a proxy the system's settings name }
    Policy := WINHTTP_AUTOLOGON_SECURITY_LEVEL_LOW;
    WinHttpSetOption(CurRequest, WINHTTP_OPTION_AUTOLOGON_POLICY, @Policy, SizeOf(Policy));
    Result := WinHttpSetCredentials(CurRequest, WINHTTP_AUTH_TARGET_PROXY, Scheme, nil, nil, nil);
  end;
end;

function TSdHttp.Open(const Url: string; Headers: TStrings): Integer;
var
  Secure: Boolean;
  Host, Path, Hdrs, Variable: string;
  Port, I, Logins: Integer;
  Connect, Req: Pointer;
  Flags, Size, Status: DWORD;
  W, WProxy, WBypass: WideString;
  P: TSdHttpProxy;
  Info: TWinHttpProxyInfo;
begin
  if Cancelled then raise ESdHttpCancelled.Create('Cancelled.');
  if not HttpSplitUrl(Url, Secure, Host, Port, Path) then
    raise NewHttpError(Format('Not an http(s) URL: %s', [Url]), 0, 0);
  OpenSession;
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
  if Secure then Flags := WINHTTP_FLAG_SECURE else Flags := 0;
  W := Path;
  Req := WinHttpOpenRequest(Connect, 'GET', PWideChar(W), nil, nil, nil, Flags);
  if Req = nil then
  begin
    Status := GetLastError;
    WinHttpCloseHandle(Connect);
    RaiseHttp('WinHttpOpenRequest', Status);
  end;
  FLock.Enter;
  try
    FRequest := Req;
    FConnect := Connect;
    if FCancelled then
    begin
      CloseRequest;    // the lock is re-entrant
      raise ESdHttpCancelled.Create('Cancelled.');
    end;
  finally
    FLock.Leave;
  end;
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
    Check(WinHttpSendRequest(CurRequest, nil, 0, nil, 0, 0, 0), 'Sending the request');
    Check(WinHttpReceiveResponse(CurRequest, nil), 'Receiving the response');
    Status := 0;
    Size := SizeOf(Status);
    Check(WinHttpQueryHeaders(CurRequest, WINHTTP_QUERY_STATUS_CODE or WINHTTP_QUERY_FLAG_NUMBER, nil,
      @Status, Size, nil), 'Reading the status');
    { the proxy asks who is there: once with what is known, once more after a redirection to
      another server }
    if (Status <> HTTP_STATUS_PROXY_AUTH_REQ) or (P.Proxy = '') or (Logins >= 2) or not ProxyLogin(P) then
      Break;
    Inc(Logins);
  until False;
  if Status = HTTP_STATUS_PROXY_AUTH_REQ then
  begin
    if Secure then Variable := 'HTTPS_PROXY' else Variable := 'HTTP_PROXY';
    if P.User <> '' then
      raise NewHttpError(Format('The proxy %s (%s) did not accept its user name and password.',
        [P.Proxy, P.Source]), Status, 0)
    else
      raise NewHttpError(Format('The proxy %s (%s) asks for a user name and password. Give them in the ' +
        'environment variable %s as http://user:password@host:port.', [P.Proxy, P.Source, Variable]),
        Status, 0);
  end;
  Result := Status;
end;

{ the answer's Content-Length; 0 when it has none }
function TSdHttp.ContentLength: Integer;
var
  Value, Size: DWORD;
begin
  Value := 0;
  Size := SizeOf(Value);
  if WinHttpQueryHeaders(CurRequest, WINHTTP_QUERY_CONTENT_LENGTH or WINHTTP_QUERY_FLAG_NUMBER, nil,
    @Value, Size, nil) and (Value <= DWORD(MaxInt)) then
    Result := Value
  else
    Result := 0;
end;

function TSdHttp.RangeStart: Integer;
var
  Buf: array[0..127] of WideChar;
  Size: DWORD;
  S: string;
  P: Integer;
begin
  Result := -1;
  Size := SizeOf(Buf) - SizeOf(WideChar);
  FillChar(Buf, SizeOf(Buf), 0);
  if not WinHttpQueryHeaders(CurRequest, WINHTTP_QUERY_CUSTOM, 'Content-Range', @Buf, Size, nil) then Exit;
  { bytes <first>-<last>/<length> }
  S := Trim(WideString(PWideChar(@Buf)));
  if not SameText(Copy(S, 1, 6), 'bytes ') then Exit;
  Delete(S, 1, 6);
  P := Pos('-', S);
  if P > 0 then Result := StrToIntDef(Trim(Copy(S, 1, P - 1)), -1);
end;

procedure TSdHttp.ReadBody(Stream: TStream; OnProgress: TSdHttpProgress; Offset, Total: Integer);
var
  Avail, Read: DWORD;
  Done: Integer;
  Buf: array[0..65535] of Byte;
begin
  Done := Offset;
  if Assigned(OnProgress) then OnProgress(Done, Total);
  repeat
    Avail := 0;
    Check(WinHttpQueryDataAvailable(CurRequest, Avail), 'Reading the response');
    if Avail = 0 then Break;
    if Avail > SizeOf(Buf) then Avail := SizeOf(Buf);
    Read := 0;
    Check(WinHttpReadData(CurRequest, @Buf, Avail, Read), 'Reading the response');
    if Read = 0 then Break;
    Stream.WriteBuffer(Buf, Read);
    Inc(Done, Read);
    if Assigned(OnProgress) then OnProgress(Done, Total);
  until False;
  if Cancelled then raise ESdHttpCancelled.Create('Cancelled.');
end;

{ whether a failure may pass when the request is made again: a lost or refused connection, a timeout,
  a name not resolved for now, a server busy or failing - not a refusal, a missing file or TLS }
function Retryable(E: ESdHttpError): Boolean;
begin
  if E.Status <> 0 then
    Result := (E.Status = 408) or (E.Status = 416) or (E.Status = 429) or
      ((E.Status >= 500) and (E.Status <= 599) and (E.Status <> 501) and (E.Status <> 505))
  else
    case E.Code of
      0,
      12005, 12006,                              // the URL
      12037, 12038, 12044, 12045, 12057, 12169,  // the server's certificate, a client certificate
      12175, 12179:                              // TLS
        Result := False;
    else
      Result := True;
    end;
end;

procedure TSdHttp.Wait(MSecs: Integer);
var
  Deadline: Cardinal;
begin
  Deadline := GetTickCount + Cardinal(MSecs);
  while Integer(Deadline - GetTickCount) > 0 do
  begin
    if Cancelled then raise ESdHttpCancelled.Create('Cancelled.');
    Sleep(50);
  end;
  if Cancelled then raise ESdHttpCancelled.Create('Cancelled.');
end;

procedure TSdHttp.Receive(const Url: string; Headers: TStrings; Stream: TStream; Resume: Boolean;
  OnProgress: TSdHttpProgress);
var
  Attempt, Status, Offset, Len, Total, Delay: Integer;
  Hdrs: TStringList;
begin
  Hdrs := TStringList.Create;
  try
    Attempt := 1;
    Delay := FRetryDelay;
    repeat
      Offset := Stream.Size;
      if not Resume and (Offset > 0) then
      begin
        Stream.Size := 0;
        Offset := 0;
      end;
      Hdrs.Clear;
      if Headers <> nil then Hdrs.AddStrings(Headers);
      if Offset > 0 then Hdrs.Add(Format('Range: bytes=%d-', [Offset]));
      try
        try
          Status := Open(Url, Hdrs);
          if (Offset > 0) and (Status = 206) and (RangeStart = Offset) then
            Stream.Position := Offset        // the rest after what has come
          else
          begin
            if (Status < 200) or (Status >= 300) then RaiseStatus(Status, Url);
            if Status = 206 then           // another part than the one asked for: anew
              raise NewHttpError(Format('The server answered another part of %s than the one asked for',
                [Url]), 416, 0);
            Stream.Size := 0;                // the whole body again
            Stream.Position := 0;
            Offset := 0;
          end;
          Len := ContentLength;
          if Len > 0 then Total := Offset + Len else Total := 0;
          ReadBody(Stream, OnProgress, Offset, Total);
          if (Len > 0) and (Stream.Size < Total) then
            raise NewHttpError(Format('Reading the response%s: the connection ended after %d of %d bytes ' +
              '(WinHTTP %d)', [FVia, Stream.Size, Total, ERROR_WINHTTP_CONNECTION_ERROR]), 0,
              ERROR_WINHTTP_CONNECTION_ERROR);
          Exit;
        finally
          CloseRequest;
        end;
      except
        on E: ESdHttpError do
        begin
          if (Attempt >= FAttempts) or not Retryable(E) then raise;
          if E.Status = 416 then Stream.Size := 0;   // the range asked for is not there: anew
        end;
      end;
      Wait(Delay);
      Delay := Delay * 2;
      Inc(Attempt);
    until False;
  finally
    Hdrs.Free;
  end;
end;

function TSdHttp.Get(const Url: string; Headers: TStrings): string;
var
  S: TStringStream;
begin
  S := TStringStream.Create('');
  try
    Receive(Url, Headers, S, False, nil);
    Result := S.DataString;
  finally
    S.Free;
  end;
end;

procedure TSdHttp.Download(const Url, FileName: string; OnProgress: TSdHttpProgress);
var
  F: TFileStream;
  OK: Boolean;
begin
  OK := False;
  F := TFileStream.Create(FileName, fmCreate);
  try
    Receive(Url, nil, F, True, OnProgress);
    OK := True;
  finally
    F.Free;
    if not OK then DeleteFile(FileName);
  end;
end;

end.