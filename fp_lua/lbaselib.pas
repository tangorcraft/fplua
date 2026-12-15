unit lbaselib;
(*
** Basic library
** See Copyright Notice in fp_lua.pas
*)
{$i defines.inc}

interface

uses
  fplua_common, fplua_types;

//LUAMOD_API int (luaopen_base) (lua_State *L);
function luaopen_base(const L: Plua_State): Integer;

implementation

uses
  SysUtils,
  fp_lua, fplua_sysutils,
  lctype, lauxlib;

{TODO:
  consider non-ascii case
  for now this unit uses lctype functions to imitate ctype
}
function isalnum(const c: Char): Boolean;
begin
  Result := (c <> '_') and lislalnum(ord(c));
end;

function isdigit(const c: Char): Boolean;
begin
  Result := lisdigit(ord(c));
end;

//static int luaB_print (lua_State *L)
function luaB_print(const L: Plua_State): Integer;
var
  n, i: Integer;
  s: PChar;
  len: SizeUInt;
begin
  n := lua_gettop(L);  //* number of arguments */
  lua_getglobal(L, 'tostring');
  for i := 1 to n do
  begin
    lua_pushvalue(L, -1);  //* function to be called */
    lua_pushvalue(L, i);   //* value to print */
    lua_call(L, 1, 1);
    s := lua_tolstring(L, -1, @len);  //* get result */
    if (s = Nil) then
      exit( luaL_error(L, '"tostring" must return a string to "print"') );
    if (i>1) then lua_writestring(ESC_t, 1);
    lua_writestring(s, len);
    lua_pop(L, 1);  //* pop result */
  end;
  lua_writeline();
  Result := 0;
end;


const
//#define SPACECHARS    " \f\n\r\t\v"
  //SPACECHARS = ' ' + ESC_f + ESC_n + ESC_r + ESC_t + ESC_v;
  SPACECHARS_set = [' ', ESC_f, ESC_n, ESC_r, ESC_t, ESC_v];

//static const char *b_str2int (const char *s, int base, lua_Integer *pn)
function b_str2int(s: PChar; const base: Integer; var pn: lua_Integer): PChar;
var
  n: lua_Unsigned;
  neg: Boolean;
  digit: Integer;
begin
  n := 0;
  neg := False;
  //s := s + strspn(s, SPACECHARS);  //* skip initial spaces */
  s := s + strspn(s, SPACECHARS_set);
  if (s^ = '-') then //* handle signal */
  begin
    inc(s);
    neg := True;
  end
  else if (s^ = '+') then inc(s);
  if (not isalnum(s^)) then //* no digit? */
    Exit(Nil);
  repeat
    if isdigit(s^) then
      digit := ord(s^) - ord('0')
    //else digit := (toupper(s^) - 'A') + 10;
    else digit := (ltolower(ord(s^)) - ord('a')) + 10;
    if (digit >= base) then Exit(Nil);  //* invalid numeral */
    n := n * base + digit;
    inc(s);
  until (not isalnum(s^));
  s := s + strspn(s, SPACECHARS_set);  //* skip trailing spaces */
  if neg then
    pn := 0 - n
  else pn := n;
  Result := s;
end;


//static int luaB_tonumber (lua_State *L)
function luaB_tonumber(const L: Plua_State): Integer;
var
  len: SizeUInt;
  s: PChar;
  n, base: lua_Integer;
begin
  if (lua_isnoneornil(L, 2)) then  //* standard conversion? */
  begin
    luaL_checkany(L, 1);
    if (lua_type(L, 1) = LUA_TNUMBER) then  //* already a number? */
    begin
      lua_settop(L, 1);  //* yes; return it */
      Exit(1);
    end
    else
    begin
      s := lua_tolstring(L, 1, @len);
      if (s <> Nil) and (lua_stringtonumber(L, s) = (len + 1)) then
        Exit(1);  //* successful conversion to number */
      //* else not a number */
    end;
  end
  else
  begin
    n := 0;  //* to avoid warnings */
    base := luaL_checkinteger(L, 2);
    luaL_checktype(L, 1, LUA_TSTRING);  //* no numbers as strings */
    s := lua_tolstring(L, 1, @len);
    luaL_argcheck(L, (2 <= base) and (base <= 36), 2, 'base out of range');
    if b_str2int(s, base, n) = (s + len) then
    begin
      lua_pushinteger(L, n);
      Exit(1);
    end;  //* else not a number */
  end;  //* else not a number */
  lua_pushnil(L); //* not a number */
  Result := 1;
end;


//static int luaB_error (lua_State *L)
function luaB_error(const L: Plua_State): Integer;
var
  level: Integer;
begin
  level := luaL_optinteger(L, 2, 1);
  lua_settop(L, 1);
  if (lua_type(L, 1) = LUA_TSTRING) and (level > 0) then
  begin
    luaL_where(L, level);   //* add extra information */
    lua_pushvalue(L, 1);
    lua_concat(L, 2);
  end;
  Result := lua_error(L);
end;


//static int luaB_getmetatable (lua_State *L)
function luaB_getmetatable(const L: Plua_State): Integer;
begin
  luaL_checkany(L, 1);
  if (not lua_getmetatable(L, 1)) then
  begin
    lua_pushnil(L);
    Exit(1);  //* no metatable */
  end;
  luaL_getmetafield(L, 1, '__metatable');
  Result := 1;  //* returns either __metatable field (if present) or metatable */
end;


//static int luaB_setmetatable (lua_State *L)
function luaB_setmetatable(const L: Plua_State): Integer;
var
  t: Integer;
begin
  t := lua_type(L, 2);
  luaL_checktype(L, 1, LUA_TTABLE);
  luaL_argcheck(L, (t = LUA_TNIL) or (t = LUA_TTABLE), 2,
                    'nil or table expected');
  if (luaL_getmetafield(L, 1, '__metatable') <> LUA_TNIL) then
    Exit( luaL_error(L, 'cannot change a protected metatable') );
  lua_settop(L, 2);
  lua_setmetatable(L, 1);
  Result := 1;
end;


//static int luaB_rawequal (lua_State *L)
function luaB_rawequal(const L: Plua_State): Integer;
begin
  luaL_checkany(L, 1);
  luaL_checkany(L, 2);
  lua_pushboolean(L, lua_rawequal(L, 1, 2));
  Result := 1;
end;


//static int luaB_rawlen (lua_State *L)
function luaB_rawlen(const L: Plua_State): Integer;
var
  t: Integer;
begin
  t := lua_type(L, 1);
  luaL_argcheck(L, (t = LUA_TTABLE) or (t = LUA_TSTRING), 1,
                   'table or string expected');
  lua_pushinteger(L, lua_rawlen(L, 1));
  Result := 1;
end;


//static int luaB_rawget (lua_State *L)
function luaB_rawget(const L: Plua_State): Integer;
begin
  luaL_checktype(L, 1, LUA_TTABLE);
  luaL_checkany(L, 2);
  lua_settop(L, 2);
  lua_rawget(L, 1);
  Result := 1;
end;

//static int luaB_rawset (lua_State *L)
function luaB_rawset(const L: Plua_State): Integer;
begin
  luaL_checktype(L, 1, LUA_TTABLE);
  luaL_checkany(L, 2);
  luaL_checkany(L, 3);
  lua_settop(L, 3);
  lua_rawset(L, 1);
  Result := 1;
end;


//static int luaB_collectgarbage (lua_State *L)
function luaB_collectgarbage(const L: Plua_State): Integer;
const
  __count = 8;
  opts: array[0..__count] of PChar = ('stop', 'restart', 'collect',
    'count', 'step', 'setpause', 'setstepmul',
    'isrunning', Nil);
  optsnum: array[0..__count-1] of Integer = (LUA_GCSTOP, LUA_GCRESTART, LUA_GCCOLLECT,
    LUA_GCCOUNT, LUA_GCSTEP, LUA_GCSETPAUSE, LUA_GCSETSTEPMUL,
    LUA_GCISRUNNING);
var
  o, ex, res, b: Integer;
begin
  o := optsnum[luaL_checkoption(L, 1, 'collect', opts)];
  ex := luaL_optinteger(L, 2, 0);
  res := lua_gc(L, o, ex);
  case (o) of
    LUA_GCCOUNT: begin
      b := lua_gc(L, LUA_GCCOUNTB, 0);
      lua_pushnumber(L, res + (b/1024));
      Result := 1;
    end;
    LUA_GCSTEP, LUA_GCISRUNNING: begin
      lua_pushboolean(L, res);
      Result := 1;
    end;
    else begin
      lua_pushinteger(L, res);
      Result := 1;
    end;
  end;
end;


//static int luaB_type (lua_State *L)
function luaB_type(const L: Plua_State): Integer;
var
  t: Integer;
begin
  t := lua_type(L, 1);
  luaL_argcheck(L, t <> LUA_TNONE, 1, 'value expected');
  lua_pushstring(L, lua_typename(L, t));
  Result := 1;
end;


//static int pairsmeta (lua_State *L, const char *method, int iszero,
//                      lua_CFunction iter)
function pairsmeta(const L: Plua_State; const method: PChar; const iszero: Boolean;
  const iter: lua_CFunction): Integer;
begin
  luaL_checkany(L, 1);
  if (luaL_getmetafield(L, 1, method) = LUA_TNIL) then  //* no metamethod? */
  begin
    lua_pushcfunction(L, iter);  //* will return generator, */
    lua_pushvalue(L, 1);  //* state, */
    if (iszero) then lua_pushinteger(L, 0)  //* and initial value */
    else lua_pushnil(L);
  end
  else
  begin
    lua_pushvalue(L, 1);  //* argument 'self' to metamethod */
    lua_call(L, 1, 3);  //* get 3 values from metamethod */
  end;
  Result := 3;
end;


//static int luaB_next (lua_State *L)
function luaB_next(const L: Plua_State): Integer;
begin
  luaL_checktype(L, 1, LUA_TTABLE);
  lua_settop(L, 2);  //* create a 2nd argument if there isn't one */
  if (lua_next(L, 1)) then
    Result := 2
  else
  begin
    lua_pushnil(L);
    Result := 1;
  end;
end;


//static int luaB_pairs (lua_State *L)
function luaB_pairs(const L: Plua_State): Integer;
begin
  Result := pairsmeta(L, '__pairs', 0, @luaB_next);
end;


(*
** Traversal function for 'ipairs'
*)
//static int ipairsaux (lua_State *L)
function ipairsaux(const L: Plua_State): Integer;
var
  i: lua_Integer;
begin
  i := luaL_checkinteger(L, 2) + 1;
  lua_pushinteger(L, i);
  if lua_geti(L, 1, i) = LUA_TNIL then
    Result := 1
  else
    Result := 2;
end;


(*
** 'ipairs' function. Returns 'ipairsaux', given "table", 0.
** (The given "table" may not be a table.)
*)
//static int luaB_ipairs (lua_State *L)
function luaB_ipairs(const L: Plua_State): Integer;
begin
{$if defined(LUA_COMPAT_IPAIRS)}
  Result := pairsmeta(L, '__ipairs', 1, ipairsaux);
{$else}
  luaL_checkany(L, 1);
  lua_pushcfunction(L, @ipairsaux);  //* iteration function */
  lua_pushvalue(L, 1);  //* state */
  lua_pushinteger(L, 0);  //* initial value */
  Result := 3;
{$endif}
end;


//static int load_aux (lua_State *L, int status, int envidx)
function load_aux(const L: Plua_State; const status, envidx: Integer): Integer;
begin
  if (status = LUA_OK) then
  begin
    if (envidx <> 0) then  //* 'env' parameter? */
    begin
      lua_pushvalue(L, envidx);  //* environment for loaded function */
      if (lua_setupvalue(L, -2, 1) = nil) then //* set it as 1st upvalue */
        lua_pop(L, 1);  //* remove 'env' if not used by previous call */
    end;
    Result := 1;
  end
  else   //* error (message is on top of the stack) */
  begin
    lua_pushnil(L);
    lua_insert(L, -2);  //* put before error message */
    Result := 2;  //* return nil plus error message */
  end;
end;


//static int luaB_loadfile (lua_State *L)
function luaB_loadfile(const L: Plua_State): Integer;
var
  fname, mode: PChar;
  env, status: Integer;
begin
  fname := luaL_optstring(L, 1, Nil);
  mode := luaL_optstring(L, 2, Nil);
  if not lua_isnone(L, 3) then //* 'env' index or 0 if no 'env' */
    env := 3
  else env := 0;
  status := luaL_loadfilex(L, fname, mode);
  Result := load_aux(L, status, env);
end;


(*
** =======================================================
** Generic Read function
** =======================================================
*)


(*
** reserved slot, above all arguments, to hold a copy of the returned
** string to avoid it being collected while parsed. 'load' has four
** optional arguments (chunk, source name, mode, and environment).
*)
const
  RESERVEDSLOT = 5;


(*
** Reader for generic 'load' function: 'lua_load' uses the
** stack for internal stuff, so the reader cannot change the
** stack top. Instead, it keeps its resulting string in a
** reserved slot inside the stack.
*)
//static const char *generic_reader (lua_State *L, void *ud, size_t *size)
function generic_reader(const L: Plua_State; const ud: Pointer; out size: SizeUInt): PChar;
begin
  //(void)(ud);  /* not used */
  luaL_checkstack(L, 2, 'too many nested functions');
  lua_pushvalue(L, 1);  //* get function */
  lua_call(L, 0, 1);  //* call it */
  if (lua_isnil(L, -1)) then
  begin
    lua_pop(L, 1);  //* pop result */
    size := 0;
    Exit(Nil);
  end
  else if (not lua_isstring(L, -1)) then
    luaL_error(L, 'reader function must return a string');
  lua_replace(L, RESERVEDSLOT);  //* save string in reserved slot */
  Result := lua_tolstring(L, RESERVEDSLOT, @size);
end;


//static int luaB_load (lua_State *L)
function luaB_load(const L: Plua_State): Integer;
var
  status: Integer;
  len: SizeUInt;
  s, mode: PChar;
  env: Integer;
  chunkname: PChar;
begin
  s := lua_tolstring(L, 1, @len);
  mode := luaL_optstring(L, 3, 'bt');
  if not lua_isnone(L, 4) then //* 'env' index or 0 if no 'env' */
    env := 4
  else env := 0;
  if (s <> Nil) then  //* loading a string? */
  begin
    chunkname := luaL_optstring(L, 2, s);
    status := luaL_loadbufferx(L, s, len, chunkname, mode);
  end
  else   //* loading from a reader function */
  begin
    chunkname := luaL_optstring(L, 2, '=(load)');
    luaL_checktype(L, 1, LUA_TFUNCTION);
    lua_settop(L, RESERVEDSLOT);  //* create reserved slot */
    status := lua_load(L, @generic_reader, Nil, chunkname, mode);
  end;
  Result := load_aux(L, status, env);
end;

(* ======================================================= *)


//static int dofilecont (lua_State *L, int d1, lua_KContext d2)
function dofilecont(const L: Plua_State; const d1: Integer; const d2: lua_KContext): Integer;
begin
  //(void)d1;  (void)d2;  //* only to match 'lua_Kfunction' prototype */
  Result := lua_gettop(L) - 1;
end;


//static int luaB_dofile (lua_State *L)
function luaB_dofile(const L: Plua_State): Integer;
var
  fname: PChar;
begin
  fname := luaL_optstring(L, 1, Nil);
  lua_settop(L, 1);
  if (luaL_loadfile(L, fname) <> LUA_OK) then
    Exit( lua_error(L) );
  lua_callk(L, 0, LUA_MULTRET, 0, @dofilecont);
  Result := dofilecont(L, 0, 0);
end;


//static int luaB_assert (lua_State *L)
function luaB_assert(const L: Plua_State): Integer;
begin
  if (lua_toboolean(L, 1)) then //* condition is true? */
    Result := lua_gettop(L)  //* return all arguments */
  else   //* error */
  begin
    luaL_checkany(L, 1);  //* there must be a condition */
    lua_remove(L, 1);  //* remove it */
    lua_pushliteral(L, 'assertion failed!');  //* default message */
    lua_settop(L, 1);  //* leave only message (default if no other one) */
    Result := luaB_error(L);  //* call 'error' */
  end;
end;


//static int luaB_select (lua_State *L)
function luaB_select(const L: Plua_State): Integer;
var
  n: Integer;
  i: lua_Integer;
begin
  n := lua_gettop(L);
  if (lua_type(L, 1) = LUA_TSTRING) and (lua_tostring(L, 1)^ = '#') then
  begin
    lua_pushinteger(L, n-1);
    Result := 1;
  end
  else
  begin
    i := luaL_checkinteger(L, 1);
    if (i < 0) then
      i := n + i
    else if (i > n) then
      i := n;
    luaL_argcheck(L, (1 <= i), 1, 'index out of range');
    Result := n - i;
  end;
end;


(*
** Continuation function for 'pcall' and 'xpcall'. Both functions
** already pushed a 'true' before doing the call, so in case of success
** 'finishpcall' only has to return everything in the stack minus
** 'extra' values (where 'extra' is exactly the number of items to be
** ignored).
*)
//static int finishpcall (lua_State *L, int status, lua_KContext extra)
function finishpcall(const L: Plua_State; const status: Integer; const extra: lua_KContext): Integer;
begin
  if (status <> LUA_OK) and (status <> LUA_YIELD) then  //* error? */
  begin
    lua_pushboolean(L, 0);  //* first result (false) */
    lua_pushvalue(L, -2);  //* error message */
    Result := 2;  //* return false, msg */
  end
  else
    Result := lua_gettop(L) - extra;  //* return all results */
end;


//static int luaB_pcall (lua_State *L)
function luaB_pcall(const L: Plua_State): Integer;
var
  status: Integer;
begin
  luaL_checkany(L, 1);
  lua_pushboolean(L, True);  //* first result if no errors */
  lua_insert(L, 1);  //* put it in place */
  status := lua_pcallk(L, lua_gettop(L) - 2, LUA_MULTRET, 0, 0, @finishpcall);
  Result := finishpcall(L, status, 0);
end;


(*
** Do a protected call with error handling. After 'lua_rotate', the
** stack will have <f, err, true, f, [args...]>; so, the function passes
** 2 to 'finishpcall' to skip the 2 first values when returning results.
*)
//static int luaB_xpcall (lua_State *L)
function luaB_xpcall(const L: Plua_State): Integer;
var
  status, n: Integer;
begin
  n := lua_gettop(L);
  luaL_checktype(L, 2, LUA_TFUNCTION);  //* check error function */
  lua_pushboolean(L, 1);  //* first result */
  lua_pushvalue(L, 1);  //* function */
  lua_rotate(L, 3, 2);  //* move them below function's arguments */
  status := lua_pcallk(L, n - 2, LUA_MULTRET, 2, 2, @finishpcall);
  Result := finishpcall(L, status, 2);
end;


//static int luaB_tostring (lua_State *L)
function luaB_tostring(const L: Plua_State): Integer;
begin
  luaL_checkany(L, 1);
  luaL_tolstring(L, 1, Nil);
  Result := 1;
end;


const
  {$if defined(LUA_COMPAT_LOADSTRING)}
  basefunc_last = 23;
  {$else}
  basefunc_last = 24;
  {$endif}
  base_funcs: array[0..basefunc_last] of luaL_Reg =
  (
    (name: 'assert'; func: @luaB_assert),
    (name: 'collectgarbage'; func: @luaB_collectgarbage),
    (name: 'dofile'; func: @luaB_dofile),
    (name: 'error'; func: @luaB_error),
    (name: 'getmetatable'; func: @luaB_getmetatable),
    (name: 'ipairs'; func: @luaB_ipairs),
    (name: 'loadfile'; func: @luaB_loadfile),
    (name: 'load'; func: @luaB_load),
  {$if defined(LUA_COMPAT_LOADSTRING)}
    (name: 'loadstring'; func: @luaB_load),
  {$endif}
    (name: 'next'; func: @luaB_next),
    (name: 'pairs'; func: @luaB_pairs),
    (name: 'pcall'; func: @luaB_pcall),
    (name: 'print'; func: @luaB_print),
    (name: 'rawequal'; func: @luaB_rawequal),
    (name: 'rawlen'; func: @luaB_rawlen),
    (name: 'rawget'; func: @luaB_rawget),
    (name: 'rawset'; func: @luaB_rawset),
    (name: 'select'; func: @luaB_select),
    (name: 'setmetatable'; func: @luaB_setmetatable),
    (name: 'tonumber'; func: @luaB_tonumber),
    (name: 'tostring'; func: @luaB_tostring),
    (name: 'type'; func: @luaB_type),
    (name: 'xpcall'; func: @luaB_xpcall),
    //* placeholders */
    (name: '_G'; func: Nil),
    (name: '_VERSION'; func: Nil),
    (name: Nil; func: Nil)
  );


function luaopen_base(const L: Plua_State): Integer;
begin
  //* open lib into global table */
  lua_pushglobaltable(L);
  luaL_setfuncs(L, @base_funcs[0], 0);
  //* set global _G */
  lua_pushvalue(L, -1);
  lua_setfield(L, -2, '_G');
  //* set global _VERSION */
  lua_pushliteral(L, LUA_VERSION);
  lua_setfield(L, -2, '_VERSION');
  Result := 1;
end;

end.

