unit llex;
(*
** Lexical Analyzer
** See Copyright Notice in fp_lua.pas
*)
{$i defines.inc}

interface

uses
  fplua_common, fplua_types, fplua_lp_common, lzio;

// TODO
//LUAI_FUNC void luaX_init (lua_State *L);
//LUAI_FUNC void luaX_setinput (lua_State *L, LexState *ls, ZIO *z,
//                              TString *source, int firstchar);
//LUAI_FUNC TString *luaX_newstring (LexState *ls, const char *str, size_t l);
//LUAI_FUNC void luaX_next (LexState *ls);
//LUAI_FUNC int luaX_lookahead (LexState *ls);
//LUAI_FUNC l_noret luaX_syntaxerror (LexState *ls, const char *s);
//LUAI_FUNC const char *luaX_token2str (LexState *ls, int token);
procedure luaX_init(const L: Plua_State);
procedure luaX_setinput(const L: Plua_State; const ls: PLexState; const z: PZIO;
  const source: PTString; const firstchar: Integer);
function luaX_newstring(const ls: PLexState; const str: PChar; const len: SizeUInt): PTString;
procedure luaX_next(const ls: PLexState);
function luaX_lookahead(const ls: PLexState): Integer;
procedure luaX_syntaxerror(const ls: PLexState; const msg: PChar);
function luaX_token2str(const ls: PLexState; const token: Integer): PChar;

implementation

uses
  lctype,
  ldebug, ldo, lgc, lobject, lstate, lstring, ltable;


//#define next(ls) (ls->current = zgetc(ls->z))
procedure next(const ls: PLexState);
begin
  ls^.current := zgetc(ls^.z^);
end;

//#define currIsNewline(ls)	(ls->current == '\n' || ls->current == '\r')
function currIsNewline(const ls: PLexState): Boolean;
begin
  Result := (ls^.current = ESC_ni) or (ls^.current = ESC_ri);
end;

(* ORDER RESERVED *)
const
  luaX_tokens_last = 36;
  luaX_tokens: array[0..luaX_tokens_last] of PChar = (
    'and', 'break', 'do', 'else', 'elseif',
    'end', 'false', 'for', 'function', 'goto', 'if',
    'in', 'local', 'nil', 'not', 'or', 'repeat',
    'return', 'then', 'true', 'until', 'while',
    '//', '..', '...', '==', '>=', '<=', '~=',
    '<<', '>>', '::', '<eof>',
    '<number>', '<integer>', '<name>', '<string>'
  );


//#define save_and_next(ls) (save(ls, ls->current), next(ls))
procedure save_and_next(const ls: PLexState); forward;

//static l_noret lexerror (LexState *ls, const char *msg, int token);
procedure lexerror(const ls: PLexState; msg: PChar; const token: Integer); forward;

//static void save (LexState *ls, int c)
procedure save(const ls: PLexState; const c: Integer); overload;
var
  b: PMbuffer;
  newsize: SizeUInt;
begin
  b := ls^.buff;
  if (luaZ_bufflen(b) + 1) > luaZ_sizebuffer(b) then
  begin
    if luaZ_sizebuffer(b) >= (MAX_SIZE div 2) then
      lexerror(ls, 'lexical element too long', 0);
    newsize := luaZ_sizebuffer(b) * 2;
    luaZ_resizebuffer(ls^.L, b^, newsize);
  end;
  b^.buffer[luaZ_bufflen(b)] := chr(c);
  inc(b^.n); // luaZ_bufflen(b)++
end;
procedure save(const ls: PLexState; const c: char); overload;
begin
  save(ls, ord(c));
end;

// forward declared macro
procedure save_and_next(const ls: PLexState);
begin
  save(ls, ls^.current);
  next(ls);
end;

//static const char *txtToken (LexState *ls, int token)
function txtToken(const ls: PLexState; const token: Integer): PChar;
begin
  case (token) of
    TK_NAME, TK_STRING,
    TK_FLT, TK_INT: begin
      save(ls, 0);
      Result := luaO_pushfstring(ls^.L, '''%s''', [luaZ_buffer(ls^.buff)]);
    end;
    else
      Result := luaX_token2str(ls, token);
  end;
end;


//static l_noret lexerror (LexState *ls, const char *msg, int token)
procedure lexerror(const ls: PLexState; msg: PChar; const token: Integer);
begin
  msg := luaG_addinfo(ls^.L, msg, ls^.source, ls^.linenumber);
  if (token <> 0) then
    luaO_pushfstring(ls^.L, '%s near %s', [msg, txtToken(ls, token)]);
  luaD_throw(ls^.L, LUA_ERRSYNTAX);
end;


(*
** increment line number and skips newline sequence (any of
** \n, \r, \n\r, or \r\n)
*)
//static void inclinenumber (LexState *ls)
procedure inclinenumber(const ls: PLexState);
var
  old: Integer;
begin
  old := ls^.current;
  lua_assert(currIsNewline(ls));
  next(ls);  //* skip '\n' or '\r' */
  if currIsNewline(ls) and (ls^.current <> old) then
    next(ls);  //* skip '\n\r' or '\r\n' */
  inc(ls^.linenumber);
  if (ls^.linenumber >= MAX_INT) then
    lexerror(ls, 'chunk has too many lines', 0);
end;


(*
** =======================================================
** LEXICAL ANALYZER
** =======================================================
*)


//static int check_next1 (LexState *ls, int c)
function check_next1(const ls: PLexState; const c: Integer): Boolean; overload;
begin
  if (ls^.current = c) then
  begin
    next(ls);
    Result := True;
  end
  else Result := False;
end;
function check_next1(const ls: PLexState; const c: char): Boolean; overload;
begin
  if (ls^.current = ord(c)) then
  begin
    next(ls);
    Result := True;
  end
  else Result := False;
end;


(*
** Check whether current char is in set 'set' (with two chars) and
** saves it
*)
//static int check_next2 (LexState *ls, const char *set)
function check_next2(const ls: PLexState; const cset: PChar): Boolean;
begin
  lua_assert(cset[2] = #0);
  if (ls^.current = ord(cset[0])) or (ls^.current = ord(cset[1])) then
  begin
    save_and_next(ls);
    Result := True;
  end
  else Result := False;
end;


(* LUA_NUMBER *)
(*
** this function is quite liberal in what it accepts, as 'luaO_str2num'
** will reject ill-formed numerals.
*)
//static int read_numeral (LexState *ls, SemInfo *seminfo)
function read_numeral(const ls: PLexState; var seminfo: SemInfo): Integer;
var
  obj: TValue;
  expo: PChar;
  first: Integer;
begin
  expo := 'Ee';
  first := ls^.current;
  lua_assert(lisdigit(ls^.current));
  save_and_next(ls);
  if (first = ord('0')) and check_next2(ls, 'xX') then  //* hexadecimal? */
    expo := 'Pp';
  while (True) do
  begin
    if (check_next2(ls, expo)) then //* exponent part? */
      check_next2(ls, '-+');  //* optional exponent sign */
    if (lisxdigit(ls^.current)) then
      save_and_next(ls)
    else if (ls^.current = ord('.')) then
      save_and_next(ls)
    else break;
  end;
  save(ls, 0);
  if (luaO_str2num(luaZ_buffer(ls^.buff), @obj) = 0) then //* format error? */
    lexerror(ls, 'malformed number', TK_FLT);
  if (ttisinteger(@obj)) then
  begin
    seminfo.i := ivalue(@obj);
    Result := TK_INT;
  end
  else
  begin
    lua_assert(ttisfloat(@obj));
    seminfo.r := fltvalue(@obj);
    Result := TK_FLT;
  end;
end;


(*
** reads a sequence '[=*[' or ']=*]', leaving the last bracket.
** If sequence is well formed, return its number of '='s + 2; otherwise,
** return 1 if there is no '='s or 0 otherwise (an unfinished '[==...').
*)
//static size_t skip_sep (LexState *ls)
function skip_sep(const ls: PLexState): SizeUInt;
var
  count: SizeUInt;
  s: Integer;
begin
  count := 0;
  s := ls^.current;
  lua_assert((s = ord('[')) or (s = ord(']')));
  save_and_next(ls);
  while (ls^.current = ord('=')) do
  begin
    save_and_next(ls);
    inc(count);
  end;
  if (ls^.current = s) then
    Result := count + 2
  else if (count = 0) then
    Result := 1
  else
    Result := 0;
end;


//static void read_long_string (LexState *ls, SemInfo *seminfo, size_t sep)
procedure read_long_string(const ls: PLexState; const seminfo: PSemInfo; const sep: SizeUInt);
var
  line: Integer;
  what, msg: PChar;
begin
  line := ls^.linenumber;  //* initial line (for error message) */
  save_and_next(ls);  //* skip 2nd '[' */
  if (currIsNewline(ls)) then //* string starts with a newline? */
    inclinenumber(ls);  //* skip it */
  while true do
  begin
    case (ls^.current) of
      EOZ: begin  //* error */
        if seminfo <> nil then
          what := 'string'
        else
          what := 'comment';
        msg := luaO_pushfstring(ls^.L,
                     'unfinished long %s (starting at line %d)', [what, line]);
        lexerror(ls, msg, TK_EOS);
      end;
      ord(']'): begin
        if (skip_sep(ls) = sep) then
        begin
          save_and_next(ls);  //* skip 2nd ']' */
          Break;
        end;
      end;
      ESC_ni, ESC_ri: begin
        save(ls, ESC_ni);
        inclinenumber(ls);
        if (seminfo = nil) then
          luaZ_resetbuffer(ls^.buff);  //* avoid wasting space */
      end;
      else begin
        if (seminfo <> nil) then
          save_and_next(ls)
        else
          next(ls);
      end;
    end;
  end;
  if (seminfo <> nil) then
    seminfo^.ts := luaX_newstring(ls, luaZ_buffer(ls^.buff) + sep,
                                     luaZ_bufflen(ls^.buff) - 2 * sep);
end;


//static void esccheck (LexState *ls, int c, const char *msg)
procedure esccheck(const ls: PLexState; const c: Boolean; const msg: PChar);
begin
  if (not c) then
  begin
    if (ls^.current <> EOZ) then
      save_and_next(ls);  //* add current to buffer for error message */
    lexerror(ls, msg, TK_STRING);
  end;
end;


//static int gethexa (LexState *ls)
function gethexa(const ls: PLexState): Integer;
begin
  save_and_next(ls);
  esccheck (ls, lisxdigit(ls^.current), 'hexadecimal digit expected');
  Result := luaO_hexavalue(ls^.current);
end;


//static int readhexaesc (LexState *ls)
function readhexaesc(const ls: PLexState): Integer;
begin
  Result := gethexa(ls);
  Result := (Result shl 4) + gethexa(ls);
  luaZ_buffremove(ls^.buff, 2);  //* remove saved chars from buffer */
end;


//static unsigned long readutf8esc (LexState *ls)
function readutf8esc(const ls: PLexState): Cardinal;
var
  i: Integer;
begin
  i := 4;  //* chars to be removed: '\', 'u', '{', and first digit */
  save_and_next(ls);  //* skip 'u' */
  esccheck(ls, ls^.current = ord('{'), 'missing "{"');
  Result := gethexa(ls);  //* must have at least one digit */
  save_and_next(ls);
  while lisxdigit(ls^.current) do
  begin
    inc(i);
    Result := (Result shl 4) + luaO_hexavalue(ls^.current);
    esccheck(ls, Result <= $10FFFF, 'UTF-8 value too large');
    save_and_next(ls);
  end;
  esccheck(ls, ls^.current = ord('}'), 'missing "}"');
  next(ls);  //* skip '}' */
  luaZ_buffremove(ls^.buff, i);  //* remove saved chars from buffer */
end;


//static void utf8esc (LexState *ls)
procedure utf8esc(const ls: PLexState);
var
  buff: array [0..UTF8BUFFSZ-1] of char;
  n: Integer;
begin
  n := luaO_utf8esc(@buff[0], readutf8esc(ls));
  while (n > 0) do //* add 'buff' to string */
  begin
    save(ls, buff[UTF8BUFFSZ - n]);
    dec(n);
  end;
end;


//static int readdecesc (LexState *ls)
function readdecesc(const ls: PLexState): Integer;
var
  i: Integer;
begin
  Result := 0;  //* result accumulator */
  i := 0;
  while (i < 3) and lisdigit(ls^.current) do  //* read up to 3 digits */
  begin
    Result := 10*Result + ls^.current - ord('0');
    save_and_next(ls);
    inc(i);
  end;
  esccheck(ls, Result <= UCHAR_MAX, 'decimal escape too large');
  luaZ_buffremove(ls^.buff, i);  //* remove read digits from buffer */
end;


//static void read_string (LexState *ls, int del, SemInfo *seminfo)
procedure read_string(const ls: PLexState; const del: Integer; var seminfo: SemInfo);
label no_save, only_save;
var
  c: Integer;
begin
  save_and_next(ls);  //* keep delimiter (for error messages) */
  while (ls^.current <> del) do
  begin
    case (ls^.current) of
      EOZ:
        lexerror(ls, 'unfinished string', TK_EOS);
      ESC_ni,
      ESC_ri:
        lexerror(ls, 'unfinished string', TK_STRING);
      ord('\'): begin //* escape sequences */
        //int c;  //* final character to be saved */
        save_and_next(ls);  //* keep '\\' for error messages */
        case (ls^.current) of
          ord('a'): c := ESC_ai; //goto read_save; //just exit case normally
          ord('b'): c := ESC_bi; //goto read_save;
          ord('f'): c := ESC_fi; //goto read_save;
          ord('n'): c := ESC_ni; //goto read_save;
          ord('r'): c := ESC_ri; //goto read_save;
          ord('t'): c := ESC_ti; //goto read_save;
          ord('v'): c := ESC_vi; //goto read_save;
          ord('x'): c := readhexaesc(ls); //goto read_save;
          ord('u'): begin
            utf8esc(ls);
            goto no_save;
          end;
          ESC_ni, ESC_ri: begin
            inclinenumber(ls);
            c := ESC_ni;
            goto only_save;
          end;
          ord('\'), ord('"'), ord(''''):
            c := ls^.current; //goto read_save;
          EOZ: goto no_save;  //* will raise an error next loop */
          ord('z'): begin  //* zap following span of spaces */
            luaZ_buffremove(ls^.buff, 1);  //* remove '\\' */
            next(ls);  //* skip the 'z' */
            while (lisspace(ls^.current)) do
            begin
              if (currIsNewline(ls)) then
                inclinenumber(ls)
              else
                next(ls);
            end;
            goto no_save;
          end;
          else
          begin
            esccheck(ls, lisdigit(ls^.current), 'invalid escape sequence');
            c := readdecesc(ls);  //* digital escape '\ddd' */
            goto only_save;
          end;
        end;
      //read_save:
        next(ls);
        //* go through */
      only_save:
        luaZ_buffremove(ls^.buff, 1);  //* remove '\\' */
        save(ls, c);
        //* go through */
      no_save:
      end;
      else
        save_and_next(ls);
    end;
  end;
  save_and_next(ls);  //* skip delimiter */
  seminfo.ts := luaX_newstring(ls, luaZ_buffer(ls^.buff) + 1,
                                   luaZ_bufflen(ls^.buff) - 2);
end;


//static int llex (LexState *ls, SemInfo *seminfo)
function llex_(const ls: PLexState; var seminfo: SemInfo): Integer;
var
  sep: SizeUInt;
  ts: PTString;
  c: Integer;
begin
  luaZ_resetbuffer(ls^.buff);
  while true do
  begin
    case (ls^.current) of
      ESC_ni, ESC_ri:   //* line breaks */
        inclinenumber(ls);

      ord(' '), ESC_fi, ESC_ti, ESC_vi:  //* spaces */
        next(ls);

      ord('-'): begin  //* '-' or '--' (comment) */
        next(ls);
        if (ls^.current <> ord('-')) then
          Exit(ord('-'));
        //* else is a comment */
        next(ls);
        if (ls^.current = ord('[')) then  //* long comment? */
        begin
          sep := skip_sep(ls);
          luaZ_resetbuffer(ls^.buff);  //* 'skip_sep' may dirty the buffer */
          if (sep >= 2) then
          begin
            read_long_string(ls, Nil, sep);  //* skip long comment */
            luaZ_resetbuffer(ls^.buff);  //* previous call may dirty the buff. */
            Continue; // jump back to while true loop
          end;
        end;
        //* else short comment */
        while not currIsNewline(ls) and (ls^.current <> EOZ) do
          next(ls);  //* skip until end of line (or end of file) */
      end;
      ord('['): begin  //* long string or simply '[' */
        sep := skip_sep(ls);
        if (sep >= 2) then
        begin
          read_long_string(ls, @seminfo, sep);
          Exit(TK_STRING);
        end
        else if (sep = 0) then //* '[=...' missing second bracket */
          lexerror(ls, 'invalid long string delimiter', TK_STRING);
        exit(ord('['));
      end;
      ord('='): begin
        next(ls);
        if (check_next1(ls, '=')) then Exit(TK_EQ)
        else Exit(ord('='));
      end;
      ord('<'): begin
        next(ls);
        if (check_next1(ls, '=')) then Exit(TK_LE)
        else if (check_next1(ls, '<')) then Exit(TK_SHL)
        else Exit(ord('<'));
      end;
      ord('>'): begin
        next(ls);
        if (check_next1(ls, '=')) then Exit(TK_GE)
        else if (check_next1(ls, '>')) then Exit(TK_SHR)
        else Exit(ord('>'));
      end;
      ord('/'): begin
        next(ls);
        if (check_next1(ls, '/')) then Exit(TK_IDIV)
        else Exit(ord('/'));
      end;
      ord('~'): begin
        next(ls);
        if (check_next1(ls, '=')) then Exit(TK_NE)
        else Exit(ord('~'));
      end;
      ord(':'): begin
        next(ls);
        if (check_next1(ls, ':')) then Exit(TK_DBCOLON)
        else Exit(ord(':'));
      end;
      ord('"'), ord(''''): begin  //* short literal strings */
        read_string(ls, ls^.current, seminfo);
        Exit(TK_STRING);
      end;
      ord('.'): begin  //* '.', '..', '...', or number */
        save_and_next(ls);
        if (check_next1(ls, '.')) then
        begin
          if (check_next1(ls, '.')) then
            Exit(TK_DOTS)   //* '...' */
          else Exit(TK_CONCAT);   //* '..' */
        end
        else if (not lisdigit(ls^.current)) then Exit(ord('.'))
        else Exit( read_numeral(ls, seminfo) );
      end;
      //case '0': case '1': case '2': case '3': case '4':
      //case '5': case '6': case '7': case '8': case '9':
      ord('0')..ord('9'):
        Exit( read_numeral(ls, seminfo) );

      EOZ:
        Exit(TK_EOS);

      else
      begin
        if (lislalpha(ls^.current)) then  //* identifier or reserved word? */
        begin
          repeat
            save_and_next(ls);
          until not lislalnum(ls^.current);
          ts := luaX_newstring(ls, luaZ_buffer(ls^.buff),
                                   luaZ_bufflen(ls^.buff));
          seminfo.ts := ts;
          if (isreserved(ts)) then //* reserved word? */
            Exit( ts^.extra - 1 + FIRST_RESERVED )
          else
            Exit(TK_NAME);
        end
        else  //* single-char tokens (+ - / ...) */
        begin
          c := ls^.current;
          next(ls);
          Exit(c);
        end;
      end;
    end;
  end;
end;


procedure luaX_init(const L: Plua_State);
var
  i: Integer;
  e, ts: PTString;
begin
  e := luaS_newliteral(L, LUA_ENV);  //* create env name */
  luaC_fix(L, obj2gco(e));  //* never collect this name */
  for i := 0 to NUM_RESERVED-1 do
  begin
    ts := luaS_new(L, luaX_tokens[i]);
    luaC_fix(L, obj2gco(ts));  //* reserved words are never collected */
    ts^.extra := cast_byte(i+1);  //* reserved word */
  end;
end;

procedure luaX_setinput(const L: Plua_State; const ls: PLexState; const z: PZIO;
  const source: PTString; const firstchar: Integer);
begin
  ls^.t.token := 0;
  ls^.L := L;
  ls^.current := firstchar;
  ls^.lookahead.token := TK_EOS;  //* no look-ahead token */
  ls^.z := z;
  ls^.fs := Nil;
  ls^.linenumber := 1;
  ls^.lastline := 1;
  ls^.source := source;
  ls^.envn := luaS_newliteral(L, LUA_ENV);  //* get env name */
  luaZ_resizebuffer(ls^.L, ls^.buff^, LUA_MINBUFFER);  //* initialize buffer */
end;

(*
** creates a new string and anchors it in scanner's table so that
** it will not be collected until the end of the compilation
** (by that time it should be anchored somewhere)
*)
function luaX_newstring(const ls: PLexState; const str: PChar; const len: SizeUInt): PTString;
var
  L: Plua_State;
  o: PTValue; //* entry for 'str' */
  ts: PTString;
begin
  L := ls^.L;
  ts := luaS_newlstr(L, str, len);  //* create new string */
  setsvalue2s(L, L^.top, ts);  //* temporarily anchor it in stack */
  inc(L^.top);
  o := luaH_set(L, ls^.h, L^.top - 1);
  if (ttisnil(o)) then  //* not in use yet? */
  begin
    (* boolean value does not need GC barrier;
       table has no metatable, so it does not need to invalidate cache *)
    setbvalue(o, 1);  //* t[string] = true */
    luaC_checkGC(L);
  end
  else   //* string already present */
    ts := tsvalue(keyfromval(o));  //* re-use value previously stored */
  dec(L^.top);  //* remove string from stack */
  Result := ts;
end;

procedure luaX_next(const ls: PLexState);
begin
  ls^.lastline := ls^.linenumber;
  if (ls^.lookahead.token <> TK_EOS) then  //* is there a look-ahead token? */
  begin
    ls^.t := ls^.lookahead;  //* use this one */
    ls^.lookahead.token := TK_EOS;  //* and discharge it */
  end
  else
    ls^.t.token := llex_(ls, ls^.t.seminfo);  //* read next token */
end;

function luaX_lookahead(const ls: PLexState): Integer;
begin
  lua_assert(ls^.lookahead.token = TK_EOS);
  ls^.lookahead.token := llex_(ls, ls^.lookahead.seminfo);
  Result := ls^.lookahead.token;
end;

procedure luaX_syntaxerror(const ls: PLexState; const msg: PChar);
begin
  lexerror(ls, msg, ls^.t.token);
end;

function luaX_token2str(const ls: PLexState; const token: Integer): PChar;
var
  s: PChar;
begin
  if (token < FIRST_RESERVED) then  //* single-byte symbols? */
  begin
    lua_assert(token = cast_uchar(token));
    Result := luaO_pushfstring(ls^.L, '''%s''', [chr(token)]);
  end
  else
  begin
    s := luaX_tokens[token - FIRST_RESERVED];
    if (token < TK_EOS) then //* fixed format (symbols and reserved words)? */
      Result := luaO_pushfstring(ls^.L, '''%s''', [s])
    else  //* names, strings, and numerals */
      Result := s;
  end;
end;

end.

