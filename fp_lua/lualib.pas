unit lualib;
(*
** Lua standard libraries
** See Copyright Notice in lua.h
*)
{$i defines.inc}

interface

uses
  fplua_types, fplua_common;

(* version suffix for environment variable names *)
const
  LUA_VERSUFFIX       = '_' + LUA_VERSION_MAJOR + '_' + LUA_VERSION_MINOR;


//LUAMOD_API int (luaopen_base) (lua_State *L);
function luaopen_base(const L: Plua_State): Integer;

const LUA_COLIBNAME = 'coroutine';
//LUAMOD_API int (luaopen_coroutine) (lua_State *L);
function luaopen_coroutine(const L: Plua_State): Integer;

const LUA_TABLIBNAME = 'table';
//LUAMOD_API int (luaopen_table) (lua_State *L);
function luaopen_table(const L: Plua_State): Integer;

const LUA_IOLIBNAME = 'io';
//LUAMOD_API int (luaopen_io) (lua_State *L);
function luaopen_io(const L: Plua_State): Integer;

const LUA_OSLIBNAME = 'os';
//LUAMOD_API int (luaopen_os) (lua_State *L);
function luaopen_os(const L: Plua_State): Integer;

const LUA_STRLIBNAME = 'string';
//LUAMOD_API int (luaopen_string) (lua_State *L);
function luaopen_string(const L: Plua_State): Integer;

const LUA_UTF8LIBNAME = 'utf8';
//LUAMOD_API int (luaopen_utf8) (lua_State *L);
function luaopen_utf8(const L: Plua_State): Integer;

const LUA_BITLIBNAME = 'bit32';
//LUAMOD_API int (luaopen_bit32) (lua_State *L);
function luaopen_bit32(const L: Plua_State): Integer;

const LUA_MATHLIBNAME = 'math';
//LUAMOD_API int (luaopen_math) (lua_State *L);
function luaopen_math(const L: Plua_State): Integer;

const LUA_DBLIBNAME = 'debug';
//LUAMOD_API int (luaopen_debug) (lua_State *L);
function luaopen_debug(const L: Plua_State): Integer;

const LUA_LOADLIBNAME = 'package';
//LUAMOD_API int (luaopen_package) (lua_State *L);
function luaopen_package(const L: Plua_State): Integer;


///* open all previous libraries */
//LUALIB_API void (luaL_openlibs) (lua_State *L);
procedure luaL_openlibs(const L: Plua_State);


//#if !defined(lua_assert)
//#define lua_assert(x) ((void)0)
//#endif

implementation

uses
  fp_lua,
  lauxlib;

function luaopen_base(const L: Plua_State): Integer;
begin
  Result := 0;
end;

function luaopen_coroutine(const L: Plua_State): Integer;
begin
  Result := 0;
end;

function luaopen_table(const L: Plua_State): Integer;
begin
  Result := 0;
end;

function luaopen_io(const L: Plua_State): Integer;
begin
  Result := 0;
end;

function luaopen_os(const L: Plua_State): Integer;
begin
  Result := 0;
end;

function luaopen_string(const L: Plua_State): Integer;
begin
  Result := 0;
end;

function luaopen_utf8(const L: Plua_State): Integer;
begin
  Result := 0;
end;

function luaopen_bit32(const L: Plua_State): Integer;
begin
  Result := 0;
end;

function luaopen_math(const L: Plua_State): Integer;
begin
  Result := 0;
end;

function luaopen_debug(const L: Plua_State): Integer;
begin
  Result := 0;
end;

function luaopen_package(const L: Plua_State): Integer;
begin
  Result := 0;
end;

(*
** If you embed Lua in your program and need to open the standard
** libraries, call luaL_openlibs in your program. If you need a
** different set of libraries, copy this file to your project and edit
** it to suit your needs.
**
** You can also *preload* libraries, so that a later 'require' can
** open the library, which is already linked to the application.
** For that, do the following code:
**
**  luaL_getsubtable(L, LUA_REGISTRYINDEX, LUA_PRELOAD_TABLE);
**  lua_pushcfunction(L, luaopen_modname);
**  lua_setfield(L, -2, modname);
**  lua_pop(L, 1);  // remove PRELOAD table
*)

(*
** these libs are loaded by lua.c and are readily available to any Lua
** program
*)
const
  loadedlibs_count = 11;
  // it is sad that pascal can't calculate constant array size automatically
  // array index range from 0 to count to accomodate 'null' element
  loadedlibs: array[0..loadedlibs_count] of luaL_Reg = (
    (name: '_G'; func: @luaopen_base),
    (name: LUA_LOADLIBNAME; func: @luaopen_package),
    (name: LUA_COLIBNAME; func: @luaopen_coroutine),
    (name: LUA_TABLIBNAME; func: @luaopen_table),
    (name: LUA_IOLIBNAME; func: @luaopen_io),
    (name: LUA_OSLIBNAME; func: @luaopen_os),
    (name: LUA_STRLIBNAME; func: @luaopen_string),
    (name: LUA_MATHLIBNAME; func: @luaopen_math),
    (name: LUA_UTF8LIBNAME; func: @luaopen_utf8),
    (name: LUA_DBLIBNAME; func: @luaopen_debug),
  {$ifdef LUA_COMPAT_BITLIB}
    (name: LUA_BITLIBNAME; func: @luaopen_bit32),
  {$else}
    (name: Nil; func: Nil),
  {$endif}
    (name: Nil; func: Nil)
  );

procedure luaL_openlibs(const L: Plua_State);
var
  i: Integer;
begin
  //* "require" functions from 'loadedlibs' and set results to global table */
  for i := 0 to loadedlibs_count do
    if loadedlibs[i].func <> nil then
    begin
      luaL_requiref(L, loadedlibs[i].name, loadedlibs[i].func, 1);
      lua_pop(L, 1);  //* remove lib */
    end;
end;

end.

