unit liolib;
(*
** Standard I/O (and system) library
** See Copyright Notice in fp_lua.pas
*)
{$i defines.inc}

interface

uses
  fplua_common, fplua_types;

//LUAMOD_API int (luaopen_io) (lua_State *L);
function luaopen_io(const L: Plua_State): Integer;

implementation

uses
  SysUtils, fplua_sysutils, fp_lua, lauxlib, lctype;

(*
** Change this macro to accept other modes for 'fopen' besides
** the standard ones.
** If yopu do so, 'fopen' in 'fplua_sysutils.pas' need to be able to accept them too.
*)
//#if !defined(l_checkmode)

(* accepted extensions to 'mode' in 'fopen' *)
//#if !defined(L_MODEEXT)
const
  L_MODEEXT = 'b';
//#endif

(* Check whether 'mode' matches '[rwa]%+?[L_MODEEXT]*' *)
//static int l_checkmode (const char *mode)
function l_checkmode(mode: PChar): Boolean;
begin
  Result := (mode^ <> #0) and strchr('rwa', mode^);
  if Result then
  begin
    if (mode[1] <> '+') then //* skip if char is '+' */
      inc(mode)
    else inc(mode, 2);
    Result := (strspn(mode, L_MODEEXT) = strlen(mode));  //* check extensions */
  end;
end;

//#endif

(*
** =======================================================
** l_popen spawns a new process connected to the current
** one through the file streams.
** =======================================================
*)

//#if !defined(l_popen)         /* { */

//#if defined(LUA_USE_POSIX)    /* { */

//#define l_popen(L,c,m)        (fflush(NULL), popen(c,m))
//#define l_pclose(L,file)      (pclose(file))

//#elif defined(LUA_USE_WINDOWS)/* }{ */

//#define l_popen(L,c,m)        (_popen(c,m))
//#define l_pclose(L,file)      (_pclose(file))

//#else                         /* }{ */

(* ISO C definitions *)
//#define l_popen(L,c,m)  \
//        ((void)((void)c, m), \
//        luaL_error(L, "'popen' not supported"), \
//        (FILE*)0)
function l_popen(const L: Plua_State; const cmd, mode: PChar): pFile;
begin
  luaL_error(L, '"popen" not supported');
  Result := nil;
end;

//#define l_pclose(L,file)      ((void)L, (void)file, -1)
function l_pclose(const L: Plua_State; const f: pFile): Integer;
begin
  Result := -1;
end;

//#endif                        /* } */

//#endif                        /* } */

(* ======================================================= *)


//#if !defined(l_getc)          /* { */

//#if defined(LUA_USE_POSIX)
//#define l_getc(f)             getc_unlocked(f)
//#define l_lockfile(f)         flockfile(f)
//#define l_unlockfile(f)       funlockfile(f)
//#else
//#define l_getc(f)             getc(f)
function l_getc(const f: pFile): Integer;
begin
  Result := getc(f);
end;
//#define l_lockfile(f)         ((void)0)
procedure l_lockfile(const f: pFile);begin{void}end;
//#define l_unlockfile(f)       ((void)0)
procedure l_unlockfile(const f: pFile);begin{void}end;
//#endif

//#endif                        /* } */


(*
** ======================================================
** l_fseek: configuration for longer offsets
** =======================================================
*)

//#if !defined(l_fseek)         /* { */

//#if defined(LUA_USE_POSIX)    /* { */

//#include <sys/types.h>

//#define l_fseek(f,o,w)        fseeko(f,o,w)
//#define l_ftell(f)            ftello(f)
//#define l_seeknum             off_t

//#elif defined(LUA_USE_WINDOWS) && !defined(_CRTIMP_TYPEINFO) \
//   && defined(_MSC_VER) && (_MSC_VER >= 1400) /* }{ */

(* Windows (but not DDK) and Visual C++ 2005 or higher *)
//#define l_fseek(f,o,w)        _fseeki64(f,o,w)
//#define l_ftell(f)            _ftelli64(f)
//#define l_seeknum             __int64

//#else                         /* }{ */

(* ISO C definitions *)
//#define l_fseek(f,o,w)        fseek(f,o,w)
//#define l_ftell(f)            ftell(f)
//#define l_seeknum             long

//#endif                        /* } */

//#endif                        /* } */

type
  l_seeknum = Int64;

function l_fseek(const f: pFile; const offset: l_seeknum; const whence: Integer): Integer;
begin
  Result := fseek64(f, offset, whence);
end;

function l_ftell(const f: pFile): l_seeknum;
begin
  Result := ftell64(f);
end;

(* ======================================================= *)

const
  IO_PREFIX   =  '_IO_';
  IOPREF_LEN  =  length(IO_PREFIX);
  IO_INPUT    =  IO_PREFIX + 'input';
  IO_OUTPUT   =  IO_PREFIX + 'output';


type
  LStream = luaL_Stream;
  PLStream = ^LStream;


//#define tolstream(L)  ((LStream *)luaL_checkudata(L, 1, LUA_FILEHANDLE))
function tolstream(const L: Plua_State): PLStream;
begin
  Result := luaL_checkudata(L, 1, LUA_FILEHANDLE);
end;

//#define isclosed(p)   ((p)->closef == NULL)
function isclosed(const p: PLStream): Boolean;
begin
  Result := (p^.closef = nil);
end;

//static int io_type (lua_State *L)
function io_type(const L: Plua_State): Integer;
var
  p: PLStream;
begin
  luaL_checkany(L, 1);
  p := luaL_testudata(L, 1, LUA_FILEHANDLE);
  if (p = Nil) then
    lua_pushnil(L)  //* not a file */
  else if (isclosed(p)) then
    lua_pushliteral(L, 'closed file')
  else
    lua_pushliteral(L, 'file');
  Result := 1;
end;


//static int f_tostring (lua_State *L)
function f_tostring(const L: Plua_State): Integer;
var
  p: PLStream;
begin
  p := tolstream(L);
  if (isclosed(p)) then
    lua_pushliteral(L, 'file (closed)')
  else
    lua_pushfstring(L, 'file (%p)', [p^.f]);
  Result := 1;
end;


//static FILE *tofile (lua_State *L)
function tofile(const L: Plua_State): pFile;
var
  p: PLStream;
begin
  p := tolstream(L);
  if (isclosed(p)) then
    luaL_error(L, 'attempt to use a closed file');
  lua_assert(p^.f <> nil);
  Result := p^.f;
end;


(*
** When creating file handles, always creates a 'closed' file handle
** before opening the actual file; so, if there is a memory error, the
** handle is in a consistent state.
*)
//static LStream *newprefile (lua_State *L)
function newprefile(const L: Plua_State): PLStream;
begin
  Result := lua_newuserdata(L, sizeof(LStream));
  Result^.closef := Nil;  //* mark file handle as 'closed' */
  luaL_setmetatable(L, LUA_FILEHANDLE);
end;


(*
** Calls the 'close' function from a file handle. The 'volatile' avoids
** a bug in some versions of the Clang compiler (e.g., clang 3.0 for
** 32 bits).
*)
//static int aux_close (lua_State *L)
function aux_close(const L: Plua_State): Integer;
var
  p: PLStream;
  cf: lua_CFunction;
begin
  p := tolstream(L);
  cf := p^.closef;
  p^.closef := Nil;  //* mark stream as closed */
  Result := cf(L);  //* close it */
end;


//static int f_close (lua_State *L)
function f_close(const L: Plua_State): Integer;
begin
  tofile(L);  //* make sure argument is an open stream */
  Result := aux_close(L);
end;


//static int io_close (lua_State *L)
function io_close(const L: Plua_State): Integer;
begin
  if (lua_isnone(L, 1)) then //* no argument? */
    lua_getfield(L, LUA_REGISTRYINDEX, IO_OUTPUT);  //* use standard output */
  Result := f_close(L);
end;


//static int f_gc (lua_State *L)
function f_gc(const L: Plua_State): Integer;
var
  p: PLStream;
begin
  p := tolstream(L);
  if (not isclosed(p)) and (p^.f <> Nil) then
    aux_close(L);  //* ignore closed and incompletely open files */
  Result := 0;
end;


(*
** function to close regular files
*)
//static int io_fclose (lua_State *L)
function io_fclose(const L: Plua_State): Integer;
var
  p: PLStream;
  res: Integer;
begin
  p := tolstream(L);
  res := fclose(p^.f);
  Result := luaL_fileresult(L, (res = 0), Nil);
end;


//static LStream *newfile (lua_State *L)
function newfile(const L: Plua_State): PLStream;
begin
  Result := newprefile(L);
  Result^.f := Nil;
  Result^.closef := @io_fclose;
end;


//static void opencheck (lua_State *L, const char *fname, const char *mode)
procedure opencheck(const L: Plua_State; const fname, mode: PChar);
var
  p: PLStream;
begin
  p := newfile(L);
  p^.f := fopen(fname, mode);
  if (p^.f = Nil) then
    luaL_error(L, 'cannot open file "%s" (%s)', [fname, strerror(errno)]);
end;


//static int io_open (lua_State *L)
function io_open(const L: Plua_State): Integer;
var
  filename, mode: PChar;
  p: PLStream;
begin
  filename := luaL_checkstring(L, 1);
  mode := luaL_optstring(L, 2, 'r');
  p := newfile(L);
  //md := mode;  //* to traverse/check mode */
  luaL_argcheck(L, l_checkmode({md}mode), 2, 'invalid mode');
  p^.f := fopen(filename, mode);
  if (p^.f = Nil) then
    Result := luaL_fileresult(L, False, filename)
  else Result := 1;
end;


(*
** function to close 'popen' files
*)
//static int io_pclose (lua_State *L)
function io_pclose(const L: Plua_State): Integer;
var
  p: PLStream;
begin
  p := tolstream(L);
  Result := luaL_execresult(L, l_pclose(L, p^.f));
end;


//static int io_popen (lua_State *L)
function io_popen(const L: Plua_State): Integer;
var
  filename, mode: PChar;
  p: PLStream;
begin
  filename := luaL_checkstring(L, 1);
  mode := luaL_optstring(L, 2, 'r');
  p := newprefile(L);
  luaL_argcheck(L, ((mode[0] = 'r') or (mode[0] = 'w')) and (mode[1] = #0),
                   2, 'invalid mode');
  p^.f := l_popen(L, filename, mode);
  p^.closef := @io_pclose;
  if (p^.f = Nil) then
    Result := luaL_fileresult(L, False, filename)
  else Result := 1;
end;


//static int io_tmpfile (lua_State *L)
function io_tmpfile(const L: Plua_State): Integer;
var
  p: PLStream;
begin
  p := newfile(L);
  p^.f := tmpfile();
  if (p^.f = Nil) then
    Result := luaL_fileresult(L, False, Nil)
  else Result := 1;
end;


//static FILE *getiofile (lua_State *L, const char *findex)
function getiofile(const L: Plua_State; const findex: PChar): pFile;
var
  p: PLStream;
begin
  lua_getfield(L, LUA_REGISTRYINDEX, findex);
  p := lua_touserdata(L, -1);
  if (isclosed(p)) then
    luaL_error(L, 'standard %s file is closed', [findex + IOPREF_LEN]);
  Result := p^.f;
end;


//static int g_iofile (lua_State *L, const char *f, const char *mode)
function g_iofile(const L: Plua_State; const f, mode: PChar): Integer;
var
  filename: PChar;
begin
  if (not lua_isnoneornil(L, 1)) then
  begin
    filename := lua_tostring(L, 1);
    if (filename <> nil) then
      opencheck(L, filename, mode)
    else
    begin
      tofile(L);  //* check that it's a valid file handle */
      lua_pushvalue(L, 1);
    end;
    lua_setfield(L, LUA_REGISTRYINDEX, f);
  end;
  //* return current value */
  lua_getfield(L, LUA_REGISTRYINDEX, f);
  Result := 1;
end;


//static int io_input (lua_State *L)
function io_input_fn(const L: Plua_State): Integer;
begin
  Result := g_iofile(L, IO_INPUT, 'r');
end;


//static int io_output (lua_State *L)
function io_output_fn(const L: Plua_State): Integer;
begin
  Result := g_iofile(L, IO_OUTPUT, 'w');
end;


//static int io_readline (lua_State *L);
function io_readline(const L: Plua_State): Integer; forward;


(*
** maximum number of arguments to 'f:lines'/'io.lines' (it + 3 must fit
** in the limit for upvalues of a closure)
*)
const
  MAXARGLINE = 250;

//static void aux_lines (lua_State *L, int toclose)
procedure aux_lines(const L: Plua_State; const toclose: Boolean);
var
  n: Integer;
begin
  n := lua_gettop(L) - 1;  //* number of arguments to read */
  luaL_argcheck(L, n <= MAXARGLINE, MAXARGLINE + 2, 'too many arguments');
  lua_pushinteger(L, n);  //* number of arguments to read */
  lua_pushboolean(L, toclose);  //* close/not close file when finished */
  lua_rotate(L, 2, 2);  //* move 'n' and 'toclose' to their positions */
  lua_pushcclosure(L, @io_readline, 3 + n);
end;


//static int f_lines (lua_State *L)
function f_lines(const L: Plua_State): Integer;
begin
  tofile(L);  //* check that it's a valid file handle */
  aux_lines(L, False);
  Result := 1;
end;


//static int io_lines (lua_State *L)
function io_lines(const L: Plua_State): Integer;
var
  toclose: Boolean;
  filename: PChar;
begin
  if (lua_isnone(L, 1)) then lua_pushnil(L);  //* at least one argument */
  if (lua_isnil(L, 1)) then  //* no file name? */
  begin
    lua_getfield(L, LUA_REGISTRYINDEX, IO_INPUT);  //* get default input */
    lua_replace(L, 1);  //* put it at index 1 */
    tofile(L);  //* check that it's a valid file handle */
    toclose := False;  //* do not close it after iteration */
  end
  else  //* open a new file */
  begin
    filename := luaL_checkstring(L, 1);
    opencheck(L, filename, 'r');
    lua_replace(L, 1);  //* put file at index 1 */
    toclose := True;  //* close it after iteration */
  end;
  aux_lines(L, toclose);
  Result := 1;
end;


(*
** =======================================================
** READ
** =======================================================
*)


(* maximum length of a numeral *)
//#if !defined (L_MAXLENNUM)
const
  L_MAXLENNUM = 200;
//#endif


(* auxiliary structure used by 'read_number' *)
type
  RN_rec = record
    f: pFile;  //* file being read */
    c: Integer;  //* current character (look ahead) */
    n: Integer;  //* number of elements in buffer 'buff' */
    buff: array[0..L_MAXLENNUM] of char;  //* +1 for ending '\0' */
  end;



(*
** Add current char to buffer (if not out of space) and read next one
*)
//static int nextc (RN *rn)
function nextc(var rn: RN_rec): Boolean;
begin
  if (rn.n >= L_MAXLENNUM) then  //* buffer overflow? */
  begin
    rn.buff[0] := #0;  //* invalidate result */
    Result := False;  //* fail */
  end
  else
  begin
    rn.buff[rn.n] := chr(rn.c);  //* save current char */
    inc(rn.n);
    rn.c := l_getc(rn.f);  //* read next one */
    Result := True;
  end;
end;


(*
** Accept current char if it is in 'set' (of size 2)
*)
//static int test2 (RN *rn, const char *set)
function test2(var rn: RN_rec; const cset: PChar): Boolean;
begin
  if (rn.c = ord(cset[0])) or (rn.c = ord(cset[1])) then
    Result := nextc(rn)
  else Result := False;
end;


(*
** Read a sequence of (hex)digits
*)
//static int readdigits (RN *rn, int hex)
function readdigits(var rn: RN_rec; const hex: Boolean): Integer;
begin
  Result := 0;
  if hex then
  begin
    while (lisxdigit(rn.c) and nextc(rn)) do
      inc(Result);
  end
  else
  begin
    while (lisdigit(rn.c) and nextc(rn)) do
      inc(Result);
  end;
end;


(*
** Read a number: first reads a valid prefix of a numeral into a buffer.
** Then it calls 'lua_stringtonumber' to check whether the format is
** correct and to convert it to a Lua number
*)
//static int read_number (lua_State *L, FILE *f)
function read_number(const L: Plua_State; const f: pFile): Boolean;
var
  rn: RN_rec;
  count: Integer;
  hex: Boolean;
  decp_: array[0..1] of Char;
  tmp: PChar;
begin
  count := 0;
  hex := False;
  rn.f := f; rn.n := 0;
  decp_[0] := lua_getlocaledecpoint();  //* get decimal point from locale */
  decp_[1] := '.';  //* always accept a dot */
  l_lockfile(rn.f);
  repeat rn.c := l_getc(rn.f); until not (lisspace(rn.c));  //* skip spaces */
  test2(rn, '-+');  //* optional signal */
  if (test2(rn, '00')) then
  begin
    if (test2(rn, 'xX')) then hex := True  //* numeral is hexadecimal */
    else count := 1;  //* count initial '0' as a valid digit */
  end;
  count := count + readdigits(rn, hex);  //* integral part */
  tmp := @decp_[0];
  if (test2(rn, tmp)) then //* decimal point? */
    count := count + readdigits(rn, hex);  //* fractional part */
  if hex then tmp := 'pP' else tmp := 'eE';
  if (count > 0) and test2(rn, tmp) then  //* exponent mark? */
  begin
    test2(rn, '-+');  //* exponent signal */
    readdigits(rn, False);  //* exponent digits */
  end;
  ungetc(rn.c, rn.f);  //* unread look-ahead char */
  l_unlockfile(rn.f);
  rn.buff[rn.n] := #0;  //* finish string */
  if (lua_stringtonumber(L, rn.buff) <> 0) then //* is this a valid number? */
    Result := True  //* ok */
  else   //* invalid format */
  begin
    lua_pushnil(L);  //* "result" to be removed */
    Result := False;  //* read fails */
  end;
end;


//static int test_eof (lua_State *L, FILE *f)
function test_eof(const L: Plua_State; const f: pFile): Boolean;
var
  c: Integer;
begin
  c := getc(f);
  ungetc(c, f);  //* no-op when c == EOF */
  lua_pushliteral(L, '');
  Result := (c <> EOF);
end;


//static int read_line (lua_State *L, FILE *f, int chop)
function read_line(const L: Plua_State; const f: pFile; const chop: Boolean): Boolean;
var
  b: luaL_Buffer;
  c, i: Integer;
  buff: PChar;
begin
  c := 0;
  luaL_buffinit(L, b);
  while (c <> EOF) and (c <> ESC_ni) do  //* repeat until end of line */
  begin
    buff := luaL_prepbuffer(b);  //* preallocate buffer */
    i := 0;
    l_lockfile(f);  //* no memory errors can happen inside the lock */
    while (i < LUAL_BUFFERSIZE) do
    begin
      c := l_getc(f);
      if (c <> EOF) and (c <> ESC_ni) then
      begin
        buff[i] := chr(c);
        inc(i);
      end
      else Break;
    end;
    l_unlockfile(f);
    luaL_addsize(b, i);
  end;
  if (not chop) and (c = ESC_ni) then //* want a newline and have one? */
    luaL_addchar(b, chr(c));  //* add ending newline to result */
  luaL_pushresult(b);  //* close buffer */
  //* return ok if read something (either a newline or something else) */
  Result := (c = ESC_ni) or (lua_rawlen(L, -1) > 0);
end;


//static void read_all (lua_State *L, FILE *f)
procedure read_all(const L: Plua_State; const f: pFile);
var
  nr: SizeUInt;
  b: luaL_Buffer;
  p: PChar;
begin
  luaL_buffinit(L, b);
  repeat  //* read file in chunks of LUAL_BUFFERSIZE bytes */
    p := luaL_prepbuffer(b);
    //nr = fread(p, sizeof(char), LUAL_BUFFERSIZE, f);
    nr := fRead(f, p, LUAL_BUFFERSIZE * sizeof(char));
    luaL_addsize(b, nr);
  until (nr <> LUAL_BUFFERSIZE);
  luaL_pushresult(b);  //* close buffer */
end;


//static int read_chars (lua_State *L, FILE *f, size_t n)
function read_chars(const L: Plua_State; const f: pFile; const n: SizeUInt): Boolean;
var
  nr: SizeUInt; //* number of chars actually read */
  p: PChar;
  b: luaL_Buffer;
begin
  luaL_buffinit(L, b);
  p := luaL_prepbuffsize(b, n);  //* prepare buffer to read whole block */
  //nr = fread(p, sizeof(char), n, f);  //* try to read 'n' chars */
  nr := fRead(f, p, n * sizeof(char));
  luaL_addsize(b, nr);
  luaL_pushresult(b);  //* close buffer */
  Result := (nr > 0);  //* true iff read something */
end;


//static int g_read (lua_State *L, FILE *f, int first)
function g_read(const L: Plua_State; const f: pFile; const first: Integer): Integer;
var
  nargs, n: Integer;
  success: Boolean;
  len: SizeUInt;
  p: PChar;
begin
  nargs := lua_gettop(L) - 1;
  clearerr(f);
  if (nargs = 0) then  //* no arguments? */
  begin
    success := read_line(L, f, 1);
    n := first+1;  //* to return 1 result */
  end
  else  //* ensure stack space for all results and for auxlib's buffer */
  begin
    luaL_checkstack(L, nargs+LUA_MINSTACK, 'too many arguments');
    success := True;
    n := first;
    while (nargs <> 0) and success do
    begin
      dec(nargs);
      if (lua_type(L, n) = LUA_TNUMBER) then
      begin
        len := luaL_checkinteger(L, n);
        if (len = 0) then
          success := test_eof(L, f)
        else success := read_chars(L, f, len);
      end
      else
      begin
        p := luaL_checkstring(L, n);
        if (p^ = '*') then inc(p);  //* skip optional '*' (for compatibility) */
        case (p^) of
          'n':  //* number */
            success := read_number(L, f);
          'l':  //* line */
            success := read_line(L, f, True);
          'L':  //* line with end-of-line */
            success := read_line(L, f, False);
          'a':  //* file */
          begin
            read_all(L, f);  //* read entire file */
            success := True; //* always success */
          end;
          else
            Exit( luaL_argerror(L, n, 'invalid format') );
        end;
      end;
      inc(n);
    end;
  end;
  if (ferror(f) <> 0) then
    Exit( luaL_fileresult(L, False, Nil) );
  if (not success) then
  begin
    lua_pop(L, 1);  //* remove last result */
    lua_pushnil(L);  //* push nil instead */
  end;
  Result := n - first;
end;


//static int io_read (lua_State *L)
function io_read(const L: Plua_State): Integer;
begin
  Result := g_read(L, getiofile(L, IO_INPUT), 1);
end;


//static int f_read (lua_State *L)
function f_read(const L: Plua_State): Integer;
begin
  Result := g_read(L, tofile(L), 2);
end;


//static int io_readline (lua_State *L)
function io_readline(const L: Plua_State): Integer;
var
  p: PLStream;
  i, n: Integer;
begin
  p := lua_touserdata(L, lua_upvalueindex(1));
  n := lua_tointeger(L, lua_upvalueindex(2));
  if (isclosed(p)) then //* file is already closed? */
    Exit( luaL_error(L, 'file is already closed') );
  lua_settop(L , 1);
  luaL_checkstack(L, n, 'too many arguments');
  for i := 1 to n do //* push arguments to 'g_read' */
    lua_pushvalue(L, lua_upvalueindex(3 + i));
  n := g_read(L, p^.f, 2);  //* 'n' is number of results */
  lua_assert(n > 0);  //* should return at least a nil */
  if (lua_toboolean(L, -n)) then //* read at least one value? */
    Result := n  //* return them */
  else  //* first result is nil: EOF or error */
  begin
    if (n > 1) then  //* is there error information? */
    begin
      //* 2nd result is error message */
      Exit( luaL_error(L, '%s', [lua_tostring(L, -n + 1)]) );
    end;
    if (lua_toboolean(L, lua_upvalueindex(3))) then  //* generator created file? */
    begin
      lua_settop(L, 0);
      lua_pushvalue(L, lua_upvalueindex(1));
      aux_close(L);  //* close it */
    end;
    Result := 0;
  end;
end;

(* ======================================================= *)


//static int g_write (lua_State *L, FILE *f, int arg)
function g_write(const L: Plua_State; const f: pFile; arg: Integer): Integer;
var
  nargs: Integer;
  status: Boolean;
  len: SizeUInt;
  s: PChar;
begin
  nargs := lua_gettop(L) - arg;
  status := True;
  while (nargs <> 0) do
  begin
    dec(nargs);
    if (lua_type(L, arg) = LUA_TNUMBER) then
    begin
      //* optimization: could be done exactly as for strings */
      if lua_isinteger(L, arg) then
        len := fprintf(f, LUA_INTEGER_FMT, [lua_tointeger(L, arg)])
      else
        len := fprintf(f, LUA_NUMBER_FMT, [lua_tonumber(L, arg)]);
      status := status and (len > 0);
    end
    else
    begin
      s := luaL_checklstring(L, arg, @len);
      len := len * sizeof(char);
      status := status and (fWrite(f, s, len) = len);
    end;
    inc(arg);
  end;
  if (status) then Result := 1  //* file handle already on stack top */
  else Result := luaL_fileresult(L, status, Nil);
end;


//static int io_write (lua_State *L)
function io_write(const L: Plua_State): Integer;
begin
  Result := g_write(L, getiofile(L, IO_OUTPUT), 1);
end;


//static int f_write (lua_State *L)
function f_write(const L: Plua_State): Integer;
var
  f: pFile;
begin
  f := tofile(L);
  lua_pushvalue(L, 1);  //* push file at the stack top (to be returned) */
  Result := g_write(L, f, 2);
end;


//static int f_seek (lua_State *L)
function f_seek(const L: Plua_State): Integer;
const
  mode: array[0..2] of Integer = (SEEK_SET, SEEK_CUR, SEEK_END);
  modenames: array[0..3] of PChar = ('set', 'cur', 'end', Nil);
var
  f: pFile;
  op: Integer;
  p3: lua_Integer;
  offset: l_seeknum;
begin
  f := tofile(L);
  op := luaL_checkoption(L, 2, 'cur', modenames);
  p3 := luaL_optinteger(L, 3, 0);
  offset := p3;
  luaL_argcheck(L, offset = p3, 3,
                  'not an integer in proper range');
  op := l_fseek(f, offset, mode[op]);
  if (op <> 0) then
    Result := luaL_fileresult(L, False, Nil)  //* error */
  else
  begin
    lua_pushinteger(L, l_ftell(f));
    Result := 1;
  end;
end;


//static int f_setvbuf (lua_State *L)
function f_setvbuf(const L: Plua_State): Integer;
const
  mode: array[0..2] of Integer = (_IONBF, _IOFBF, _IOLBF);
  modenames: array[0..3] of pchar = ('no', 'full', 'line', Nil);
var
  f: pFile;
  op, res: Integer;
  sz: lua_Integer;
begin
  f := tofile(L);
  op := luaL_checkoption(L, 2, Nil, modenames);
  sz := luaL_optinteger(L, 3, LUAL_BUFFERSIZE);
  res := setvbuf(f, Nil, mode[op], sz);
  Result := luaL_fileresult(L, res = 0, Nil);
end;



//static int io_flush (lua_State *L)
function io_flush(const L: Plua_State): Integer;
begin
  Result := luaL_fileresult(L, fflush(getiofile(L, IO_OUTPUT)) = 0, Nil);
end;


//static int f_flush (lua_State *L)
function f_flush(const L: Plua_State): Integer;
begin
  Result := luaL_fileresult(L, fflush(tofile(L)) = 0, Nil);
end;


(*
** functions for 'io' library
*)
const
  iolib_count = 11;
  iolib: array[0..iolib_count] of luaL_Reg =
  (
    (name: 'close'; func: @io_close),
    (name: 'flush'; func: @io_flush),
    (name: 'input'; func: @io_input_fn),
    (name: 'lines'; func: @io_lines),
    (name: 'open'; func: @io_open),
    (name: 'output'; func: @io_output_fn),
    (name: 'popen'; func: @io_popen),
    (name: 'read'; func: @io_read),
    (name: 'tmpfile'; func: @io_tmpfile),
    (name: 'type'; func: @io_type),
    (name: 'write'; func: @io_write),
    (name: Nil; func: Nil)
  );


(*
** methods for file handles
*)
const
  flib_count = 9;
  flib: array[0..flib_count] of luaL_Reg =
  (
    (name: 'close'; func: @f_close),
    (name: 'flush'; func: @f_flush),
    (name: 'lines'; func: @f_lines),
    (name: 'read'; func: @f_read),
    (name: 'seek'; func: @f_seek),
    (name: 'setvbuf'; func: @f_setvbuf),
    (name: 'write'; func: @f_write),
    (name: '__gc'; func: @f_gc),
    (name: '__tostring'; func: @f_tostring),
    (name: Nil; func: Nil)
  );


//static void createmeta (lua_State *L)
procedure createmeta(const L: Plua_State);
begin
  luaL_newmetatable(L, LUA_FILEHANDLE);  //* create metatable for file handles */
  lua_pushvalue(L, -1);  //* push metatable */
  lua_setfield(L, -2, '__index');  //* metatable.__index = metatable */
  luaL_setfuncs(L, flib, 0);  //* add file methods to new metatable */
  lua_pop(L, 1);  //* pop new metatable */
end;


(*
** function to (not) close the standard files stdin, stdout, and stderr
*)
//static int io_noclose (lua_State *L)
function io_noclose(const L: Plua_State): Integer;
var
  p: PLStream;
begin
  p := tolstream(L);
  p^.closef := @liolib.io_noclose;  //* keep file opened */
  lua_pushnil(L);
  lua_pushliteral(L, 'cannot close standard file');
  Result := 2;
end;


//static void createstdfile (lua_State *L, FILE *f, const char *k,
//                           const char *fname)
procedure createstdfile(const L: Plua_State; const f: pFile; const k, fname: PChar);
var
  p: PLStream;
begin
  p := newprefile(L);
  p^.f := f;
  p^.closef := @io_noclose;
  if (k <> Nil) then
  begin
    lua_pushvalue(L, -1);
    lua_setfield(L, LUA_REGISTRYINDEX, k);  //* add file to registry */
  end;
  lua_setfield(L, -2, fname);  //* add file to module */
end;


function luaopen_io(const L: Plua_State): Integer;
begin
  luaL_newlib(L, iolib);  //* new module */
  createmeta(L);
  //* create (and set) default files */
  createstdfile(L, pStdIn(), IO_INPUT, 'stdin');
  createstdfile(L, pStdOut(), IO_OUTPUT, 'stdout');
  createstdfile(L, pStdErr(), Nil, 'stderr');
  Result := 1;
end;

end.

