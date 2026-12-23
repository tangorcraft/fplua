unit ldblib;
(*
** Interface from Lua to its debug API
** See Copyright Notice in fp_lua.pas
*)
{$i defines.inc}

interface

uses
  fplua_common, fplua_types;

//LUAMOD_API int (luaopen_debug) (lua_State *L);
function luaopen_debug(const L: Plua_State): Integer;

implementation

uses
  SysUtils, fplua_sysutils, lctype, fp_lua, lauxlib;

(*
** The hook table at registry[&HOOKKEY] maps threads to their current
** hook function. (We only need the unique address of 'HOOKKEY'.)
*)
var
  HOOKKEY: Integer = 0;


(*
** If L1 != L, L1 can be in any state, and therefore there are no
** guarantees about its stack space; any push in L1 must be
** checked.
*)
//static void checkstack (lua_State *L, lua_State *L1, int n)
procedure checkstack(const L, L1: Plua_State; const n: Integer);
begin
  if (L <> L1) and (not lua_checkstack(L1, n)) then
    luaL_error(L, 'stack overflow');
end;


//static int db_getregistry (lua_State *L)
function db_getregistry(const L: Plua_State): Integer;
begin
  lua_pushvalue(L, LUA_REGISTRYINDEX);
  Result := 1;
end;


//static int db_getmetatable (lua_State *L)
function db_getmetatable(const L: Plua_State): Integer;
begin
  luaL_checkany(L, 1);
  if (not lua_getmetatable(L, 1)) then
  begin
    lua_pushnil(L);  //* no metatable */
  end;
  Result := 1;
end;


//static int db_setmetatable (lua_State *L)
function db_setmetatable(const L: Plua_State): Integer;
var
  t: Integer;
begin
  t := lua_type(L, 2);
  luaL_argcheck(L, (t = LUA_TNIL) or (t = LUA_TTABLE), 2,
                    'nil or table expected');
  lua_settop(L, 2);
  lua_setmetatable(L, 1);
  Result := 1;  //* return 1st argument */
end;


//static int db_getuservalue (lua_State *L)
function db_getuservalue(const L: Plua_State): Integer;
begin
  if (lua_type(L, 1) <> LUA_TUSERDATA) then
    lua_pushnil(L)
  else
    lua_getuservalue(L, 1);
  Result := 1;
end;


//static int db_setuservalue (lua_State *L)
function db_setuservalue(const L: Plua_State): Integer;
begin
  luaL_checktype(L, 1, LUA_TUSERDATA);
  luaL_checkany(L, 2);
  lua_settop(L, 2);
  lua_setuservalue(L, 1);
  Result := 1;
end;


(*
** Auxiliary function used by several library functions: check for
** an optional thread as function's first argument and set 'arg' with
** 1 if this argument is present (so that functions can skip it to
** access their other arguments)
*)
//static lua_State *getthread (lua_State *L, int *arg)
function getthread(const L: Plua_State; out arg: Integer): Plua_State;
begin
  if (lua_isthread(L, 1)) then
  begin
    arg := 1;
    Result := lua_tothread(L, 1);
  end
  else
  begin
    arg := 0;
    Result := L;  //* function will operate over current thread */
  end;
end;


(*
** Variations of 'lua_settable', used by 'db_getinfo' to put results
** from 'lua_getinfo' into result table. Key is always a string;
** value can be a string, an int, or a boolean.
*)
//static void settabss (lua_State *L, const char *k, const char *v)
procedure settabss(const L: Plua_State; const k, v: PChar);
begin
  lua_pushstring(L, v);
  lua_setfield(L, -2, k);
end;

//static void settabsi (lua_State *L, const char *k, int v)
procedure settabsi(const L: Plua_State; const k: PChar; const v: Integer);
begin
  lua_pushinteger(L, v);
  lua_setfield(L, -2, k);
end;

//static void settabsb (lua_State *L, const char *k, int v)
procedure settabsb(const L: Plua_State; const k: PChar; const v: Boolean);
begin
  lua_pushboolean(L, v);
  lua_setfield(L, -2, k);
end;


(*
** In function 'db_getinfo', the call to 'lua_getinfo' may push
** results on the stack; later it creates the result table to put
** these objects. Function 'treatstackoption' puts the result from
** 'lua_getinfo' on top of the result table so that it can call
** 'lua_setfield'.
*)
//static void treatstackoption (lua_State *L, lua_State *L1, const char *fname)
procedure treatstackoption(const L, L1: Plua_State; const fname: PChar);
begin
  if (L = L1) then
    lua_rotate(L, -2, 1)  //* exchange object and table */
  else
    lua_xmove(L1, L, 1);  //* move object to the "main" stack */
  lua_setfield(L, -2, fname);  //* put object into table */
end;


(*
** Calls 'lua_getinfo' and collects all results in a new table.
** L1 needs stack space for an optional input (function) plus
** two optional outputs (function and line table) from function
** 'lua_getinfo'.
*)
//static int db_getinfo (lua_State *L)
function db_getinfo(const L: Plua_State): Integer;
var
  ar: lua_Debug;
  arg: Integer;
  L1: Plua_State;
  options: PChar;
begin
  L1 := getthread(L, arg);
  options := luaL_optstring(L, arg+2, 'flnStu');
  checkstack(L, L1, 3);
  if (lua_isfunction(L, arg + 1)) then //* info about a function? */
  begin
    options := lua_pushfstring(L, '>%s', [options]);  //* add '>' to 'options' */
    lua_pushvalue(L, arg + 1);  //* move function to 'L1' stack */
    lua_xmove(L, L1, 1);
  end
  else  //* stack level */
  begin
    if (not lua_getstack(L1, luaL_checkinteger(L, arg + 1), @ar)) then
    begin
      lua_pushnil(L);  //* level out of range */
      Exit(1);
    end;
  end;
  if (not lua_getinfo(L1, options, @ar)) then
    Exit( luaL_argerror(L, arg+2, 'invalid option') );
  lua_newtable(L);  //* table to collect results */
  if (strchr(options, 'S')) then
  begin
    settabss(L, 'source', ar.source);
    settabss(L, 'short_src', ar.short_src);
    settabsi(L, 'linedefined', ar.linedefined);
    settabsi(L, 'lastlinedefined', ar.lastlinedefined);
    settabss(L, 'what', ar.what);
  end;
  if (strchr(options, 'l')) then
    settabsi(L, 'currentline', ar.currentline);
  if (strchr(options, 'u')) then
  begin
    settabsi(L, 'nups', ar.nups);
    settabsi(L, 'nparams', ar.nparams);
    settabsb(L, 'isvararg', ar.isvararg);
  end;
  if (strchr(options, 'n')) then
  begin
    settabss(L, 'name', ar.name);
    settabss(L, 'namewhat', ar.namewhat);
  end;
  if (strchr(options, 't')) then
    settabsb(L, 'istailcall', ar.istailcall);
  if (strchr(options, 'L')) then
    treatstackoption(L, L1, 'activelines');
  if (strchr(options, 'f')) then
    treatstackoption(L, L1, 'func');
  Result := 1;  //* return table */
end;


//static int db_getlocal (lua_State *L)
function db_getlocal(const L: Plua_State): Integer;
var
  arg: Integer;
  L1: Plua_State;
  ar: lua_Debug;
  name: PChar;
  nvar, level: Integer;
begin
  L1 := getthread(L, arg);
  nvar := luaL_checkinteger(L, arg + 2);  //* local-variable index */
  if (lua_isfunction(L, arg + 1)) then  //* function argument? */
  begin
    lua_pushvalue(L, arg + 1);  //* push function */
    lua_pushstring(L, lua_getlocal(L, Nil, nvar));  //* push local name */
    Result := 1;  //* return only name (there is no value) */
  end
  else   //* stack-level argument */
  begin
    level := luaL_checkinteger(L, arg + 1);
    if (not lua_getstack(L1, level, @ar)) then //* out of range? */
      Exit( luaL_argerror(L, arg+1, 'level out of range') );
    checkstack(L, L1, 1);
    name := lua_getlocal(L1, @ar, nvar);
    if (name <> nil) then
    begin
      lua_xmove(L1, L, 1);  //* move local value */
      lua_pushstring(L, name);  //* push name */
      lua_rotate(L, -2, 1);  //* re-order */
      Result := 2;
    end
    else
    begin
      lua_pushnil(L);  //* no name (nor value) */
      Result := 1;
    end;
  end;
end;


//static int db_setlocal (lua_State *L)
function db_setlocal(const L: Plua_State): Integer;
var
  arg: Integer;
  name: PChar;
  L1: Plua_State;
  ar: lua_Debug;
  nvar, level: Integer;
begin
  L1 := getthread(L, arg);
  level := luaL_checkinteger(L, arg + 1);
  nvar := luaL_checkinteger(L, arg + 2);
  if (not lua_getstack(L1, level, @ar)) then //* out of range? */
    Exit( luaL_argerror(L, arg+1, 'level out of range') );
  luaL_checkany(L, arg+3);
  lua_settop(L, arg+3);
  checkstack(L, L1, 1);
  lua_xmove(L, L1, 1);
  name := lua_setlocal(L1, @ar, nvar);
  if (name = Nil) then
    lua_pop(L1, 1);  //* pop value (if not popped by 'lua_setlocal') */
  lua_pushstring(L, name);
  Result := 1;
end;


(*
** get (if 'get' is true) or set an upvalue from a closure
*)
//static int auxupvalue (lua_State *L, int get)
function auxupvalue(const L: Plua_State; const get: Boolean): Integer;
var
  name: PChar;
  n: Integer;
begin
  n := luaL_checkinteger(L, 2);  //* upvalue index */
  luaL_checktype(L, 1, LUA_TFUNCTION);  //* closure */
  if get then
    name := lua_getupvalue(L, 1, n)
  else name := lua_setupvalue(L, 1, n);
  if (name = Nil) then Exit(0);
  lua_pushstring(L, name);
  lua_insert(L, -(ord(get)+1));  //* no-op if get is false */
  Result := ord(get) + 1;
end;


//static int db_getupvalue (lua_State *L)
function db_getupvalue(const L: Plua_State): Integer;
begin
  Result := auxupvalue(L, True);
end;


//static int db_setupvalue (lua_State *L)
function db_setupvalue(const L: Plua_State): Integer;
begin
  luaL_checkany(L, 3);
  Result := auxupvalue(L, False);
end;


(*
** Check whether a given upvalue from a given closure exists and
** returns its index
*)
//static int checkupval (lua_State *L, int argf, int argnup)
function checkupval(const L: Plua_State; const argf, argnup: Integer): Integer;
begin
  Result := luaL_checkinteger(L, argnup);  //* upvalue index */
  luaL_checktype(L, argf, LUA_TFUNCTION);  //* closure */
  luaL_argcheck(L, (lua_getupvalue(L, argf, Result) <> Nil), argnup,
                   'invalid upvalue index');
end;


//static int db_upvalueid (lua_State *L)
function db_upvalueid(const L: Plua_State): Integer;
var
  n: Integer;
begin
  n := checkupval(L, 1, 2);
  lua_pushlightuserdata(L, lua_upvalueid(L, 1, n));
  Result := 1;
end;


//static int db_upvaluejoin (lua_State *L)
function db_upvaluejoin(const L: Plua_State): Integer;
var
  n1, n2: Integer;
begin
  n1 := checkupval(L, 1, 2);
  n2 := checkupval(L, 3, 4);
  luaL_argcheck(L, not lua_iscfunction(L, 1), 1, 'Lua function expected');
  luaL_argcheck(L, not lua_iscfunction(L, 3), 3, 'Lua function expected');
  lua_upvaluejoin(L, 1, n1, 3, n2);
  Result := 0;
end;


(*
** Call hook function registered at hook table for the current
** thread (if there is one)
*)
//static void hookf (lua_State *L, lua_Debug *ar)
procedure hookf(const L: Plua_State; const ar: Plua_Debug);
const
  hooknames: array[0..4] of PChar = (
    'call', 'return', 'line', 'count', 'tail call'
  );
begin
  lua_rawgetp(L, LUA_REGISTRYINDEX, @HOOKKEY);
  lua_pushthread(L);
  if (lua_rawget(L, -2) = LUA_TFUNCTION) then  //* is there a hook function? */
  begin
    lua_pushstring(L, hooknames[ar^.event]);  //* push event name */
    if (ar^.currentline >= 0) then
      lua_pushinteger(L, ar^.currentline)  //* push current line */
    else lua_pushnil(L);
    lua_assert(lua_getinfo(L, 'lS', ar));
    lua_call(L, 2, 0);  //* call hook function */
  end;
end;


(*
** Convert a string mask (for 'sethook') into a bit mask
*)
//static int makemask (const char *smask, int count)
function makemask(const smask: PChar; const count: Integer): Integer;
begin
  Result := 0;
  if (strchr(smask, 'c')) then
    Result := Result or LUA_MASKCALL;
  if (strchr(smask, 'r')) then
    Result := Result or LUA_MASKRET;
  if (strchr(smask, 'l')) then
    Result := Result or LUA_MASKLINE;
  if (count > 0) then
    Result := Result or LUA_MASKCOUNT;
end;


(*
** Convert a bit mask (for 'gethook') into a string mask
*)
//static char *unmakemask (int mask, char *smask)
function unmakemask(const mask: Integer; const smask: PChar): PChar;
var
  i: Integer;
begin
  i := 0;
  if (mask and LUA_MASKCALL) <> 0 then
  begin
    smask[i] := 'c';
    inc(i);
  end;
  if (mask and LUA_MASKRET) <> 0 then
  begin
    smask[i] := 'r';
    inc(i);
  end;
  if (mask and LUA_MASKLINE) <> 0 then
  begin
    smask[i] := 'l';
    inc(i);
  end;
  smask[i] := #0;
  Result := smask;
end;


//static int db_sethook (lua_State *L)
function db_sethook(const L: Plua_State): Integer;
var
  arg, mask, count: Integer;
  func: lua_Hook;
  L1: Plua_State;
  smask: PChar;
begin
  L1 := getthread(L, arg);
  if (lua_isnoneornil(L, arg+1)) then  //* no hook? */
  begin
    lua_settop(L, arg+1);
    func := Nil; mask := 0; count := 0;  //* turn off hooks */
  end
  else
  begin
    smask := luaL_checkstring(L, arg+2);
    luaL_checktype(L, arg+1, LUA_TFUNCTION);
    count := luaL_optinteger(L, arg + 3, 0);
    func := @hookf; mask := makemask(smask, count);
  end;
  if (lua_rawgetp(L, LUA_REGISTRYINDEX, @HOOKKEY) = LUA_TNIL) then
  begin
    lua_createtable(L, 0, 2);  //* create a hook table */
    lua_pushvalue(L, -1);
    lua_rawsetp(L, LUA_REGISTRYINDEX, @HOOKKEY);  //* set it in position */
    lua_pushstring(L, 'k');
    lua_setfield(L, -2, '__mode');  //** hooktable.__mode = "k" */
    lua_pushvalue(L, -1);
    lua_setmetatable(L, -2);  //* setmetatable(hooktable) = hooktable */
  end;
  checkstack(L, L1, 1);
  lua_pushthread(L1); lua_xmove(L1, L, 1);  //* key (thread) */
  lua_pushvalue(L, arg + 1);  //* value (hook function) */
  lua_rawset(L, -3);  //* hooktable[L1] = new Lua hook */
  lua_sethook(L1, func, mask, count);
  Result := 0;
end;


//static int db_gethook (lua_State *L)
function db_gethook(const L: Plua_State): Integer;
var
  arg, mask: Integer;
  L1: Plua_State;
  hook: lua_Hook;
  buff_: array[0..4] of Char;
  buff: PChar;
begin
  L1 := getthread(L, &arg);
  buff := @buff_[0];
  mask := lua_gethookmask(L1);
  hook := lua_gethook(L1);
  if (hook = Nil) then //* no hook? */
    lua_pushnil(L)
  else if (hook <> @hookf) then //* external hook? */
    lua_pushliteral(L, 'external hook')
  else   //* hook table must exist */
  begin
    lua_rawgetp(L, LUA_REGISTRYINDEX, @HOOKKEY);
    checkstack(L, L1, 1);
    lua_pushthread(L1); lua_xmove(L1, L, 1);
    lua_rawget(L, -2);   //* 1st result = hooktable[L1] */
    lua_remove(L, -2);  //* remove hook table */
  end;
  lua_pushstring(L, unmakemask(mask, buff));  //* 2nd result = mask */
  lua_pushinteger(L, lua_gethookcount(L1));  //* 3rd result = count */
  Result := 3;
end;


//static int db_debug (lua_State *L)
function db_debug(const L: Plua_State): Integer;
var
  buff_: array[0..249] of Char;
  buffer: PChar;
begin
  buffer := @buff_[0];
  while true do
  begin
    lua_writestringerror('%s', ['lua_debug> ']);
    if (fgets(buffer, sizeof(buffer), pStdIn()) = Nil) or
       (strcomp(buffer, 'cont'+ESC_n) = 0) then
      Exit(0);
    if (luaL_loadbuffer(L, buffer, strlen(buffer), '=(debug command)') <> 0) or
       (lua_pcall(L, 0, 0, 0) <> 0) then
      lua_writestringerror('%s'+ESC_n, [lua_tostring(L, -1)]);
    lua_settop(L, 0);  //* remove eventual returns */
  end;
end;


//static int db_traceback (lua_State *L)
function db_traceback(const L: Plua_State): Integer;
var
  arg, level: Integer;
  L1: Plua_State;
  msg: PChar;
begin
  L1 := getthread(L, &arg);
  msg := lua_tostring(L, arg + 1);
  if (msg = Nil) and (not lua_isnoneornil(L, arg + 1)) then //* non-string 'msg'? */
    lua_pushvalue(L, arg + 1)  //* return it untouched */
  else
  begin
    //int level = (int)luaL_optinteger(L, arg + 2, (L == L1) ? 1 : 0);
    level := luaL_optinteger(L, arg + 2, ord(L = L1));
    luaL_traceback(L, L1, msg, level);
  end;
  Result := 1;
end;


const
  dblib_count = 16;
  dblib: array[0..dblib_count] of luaL_Reg =
  (
    (name: 'debug'; func: @db_debug),
    (name: 'getuservalue'; func: @db_getuservalue),
    (name: 'gethook'; func: @db_gethook),
    (name: 'getinfo'; func: @db_getinfo),
    (name: 'getlocal'; func: @db_getlocal),
    (name: 'getregistry'; func: @db_getregistry),
    (name: 'getmetatable'; func: @db_getmetatable),
    (name: 'getupvalue'; func: @db_getupvalue),
    (name: 'upvaluejoin'; func: @db_upvaluejoin),
    (name: 'upvalueid'; func: @db_upvalueid),
    (name: 'setuservalue'; func: @db_setuservalue),
    (name: 'sethook'; func: @db_sethook),
    (name: 'setlocal'; func: @db_setlocal),
    (name: 'setmetatable'; func: @db_setmetatable),
    (name: 'setupvalue'; func: @db_setupvalue),
    (name: 'traceback'; func: @db_traceback),
    (name: Nil; func: Nil)
  );


function luaopen_debug(const L: Plua_State): Integer;
begin
  luaL_newlib(L, dblib);
  Result := 1;
end;

end.

