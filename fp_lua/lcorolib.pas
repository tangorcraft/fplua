unit lcorolib;
(*
** Coroutine Library
** See Copyright Notice in fp_lua.pas
*)
{$i defines.inc}

interface

uses
  fplua_common, fplua_types;

//LUAMOD_API int (luaopen_coroutine) (lua_State *L);
function luaopen_coroutine(const L: Plua_State): Integer;

implementation

uses
  fp_lua, lauxlib;

//static lua_State *getco (lua_State *L)
function getco(const L: Plua_State): Plua_State;
begin
  Result := lua_tothread(L, 1);
  luaL_argcheck(L, Result <> nil, 1, 'thread expected');
end;


//static int auxresume (lua_State *L, lua_State *co, int narg)
function auxresume(const L, co: Plua_State; const narg: Integer): Integer;
var
  status, nres: Integer;
begin
  if (not lua_checkstack(co, narg)) then
  begin
    lua_pushliteral(L, 'too many arguments to resume');
    Exit(-1);  //* error flag */
  end;
  if (lua_status(co) = LUA_OK) and (lua_gettop(co) = 0) then
  begin
    lua_pushliteral(L, 'cannot resume dead coroutine');
    Exit(-1);  //* error flag */
  end;
  lua_xmove(L, co, narg);
  status := lua_resume(co, L, narg);
  if (status = LUA_OK) or (status = LUA_YIELD) then
  begin
    nres := lua_gettop(co);
    if (not lua_checkstack(L, nres + 1)) then
    begin
      lua_pop(co, nres);  //* remove results anyway */
      lua_pushliteral(L, 'too many results to resume');
      Exit(-1);  //* error flag */
    end;
    lua_xmove(co, L, nres);  //* move yielded values */
    Result := nres;
  end
  else
  begin
    lua_xmove(co, L, 1);  //* move error message */
    Result := -1;  //* error flag */
  end;
end;


//static int luaB_coresume (lua_State *L)
function luaB_coresume(const L: Plua_State): Integer;
var
  co: Plua_State;
  r: Integer;
begin
  co := getco(L);
  r := auxresume(L, co, lua_gettop(L) - 1);
  if (r < 0) then
  begin
    lua_pushboolean(L, False);
    lua_insert(L, -2);
    Result := 2;  //* return false + error message */
  end
  else
  begin
    lua_pushboolean(L, True);
    lua_insert(L, -(r + 1));
    Result := r + 1;  //* return true + 'resume' returns */
  end;
end;


//static int luaB_auxwrap (lua_State *L)
function luaB_auxwrap(const L: Plua_State): Integer;
var
  co: Plua_State;
  r: Integer;
begin
  co := lua_tothread(L, lua_upvalueindex(1));
  r := auxresume(L, co, lua_gettop(L));
  if (r < 0) then
  begin
    if (lua_type(L, -1) = LUA_TSTRING) then  //* error object is a string? */
    begin
      luaL_where(L, 1);  //* add extra info */
      lua_insert(L, -2);
      lua_concat(L, 2);
    end;
    Exit( lua_error(L) );  //* propagate error */
  end;
  Result := r;
end;


//static int luaB_cocreate (lua_State *L)
function luaB_cocreate(const L: Plua_State): Integer;
var
  NL: Plua_State;
begin
  luaL_checktype(L, 1, LUA_TFUNCTION);
  NL := lua_newthread(L);
  lua_pushvalue(L, 1);  //* move function to top */
  lua_xmove(L, NL, 1);  //* move function from L to NL */
  Result := 1;
end;


//static int luaB_cowrap (lua_State *L)
function luaB_cowrap(const L: Plua_State): Integer;
begin
  luaB_cocreate(L);
  lua_pushcclosure(L, @luaB_auxwrap, 1);
  Result := 1;
end;


//static int luaB_yield (lua_State *L)
function luaB_yield(const L: Plua_State): Integer;
begin
  Result := lua_yield0(L, lua_gettop(L));
end;


//static int luaB_costatus (lua_State *L)
function luaB_costatus(const L: Plua_State): Integer;
var
  co: Plua_State;
  ar: lua_Debug;
begin
  co := getco(L);
  if (L = co) then
    lua_pushliteral(L, 'running')
  else
  begin
    case (lua_status(co)) of
      LUA_YIELD:
        lua_pushliteral(L, 'suspended');
      LUA_OK: begin
        if (lua_getstack(co, 0, @ar) > 0) then //* does it have frames? */
          lua_pushliteral(L, 'normal')  //* it is running */
        else if (lua_gettop(co) = 0) then
          lua_pushliteral(L, 'dead')
        else
          lua_pushliteral(L, 'suspended');  //* initial state */
      end;
      else  //* some error occurred */
        lua_pushliteral(L, 'dead');
    end;
  end;
  Result := 1;
end;


//static int luaB_yieldable (lua_State *L)
function luaB_yieldable(const L: Plua_State): Integer;
begin
  lua_pushboolean(L, lua_isyieldable(L));
  Result := 1;
end;


//static int luaB_corunning (lua_State *L)
function luaB_corunning(const L: Plua_State): Integer;
var
  ismain: Boolean;
begin
  ismain := lua_pushthread(L);
  lua_pushboolean(L, ismain);
  Result := 2;
end;


const
  co_func_count = 7;
  co_funcs: array[0..co_func_count] of luaL_Reg =
  (
    (name: 'create'; func: @luaB_cocreate),
    (name: 'resume'; func: @luaB_coresume),
    (name: 'running'; func: @luaB_corunning),
    (name: 'status'; func: @luaB_costatus),
    (name: 'wrap'; func: @luaB_cowrap),
    (name: 'yield'; func: @luaB_yield),
    (name: 'isyieldable'; func: @luaB_yieldable),
    (name: Nil; func: Nil)
  );


function luaopen_coroutine(const L: Plua_State): Integer;
begin
  luaL_newlib(L, co_funcs);
  Result := 1;
end;

end.

