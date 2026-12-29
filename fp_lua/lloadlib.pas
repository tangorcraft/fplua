unit lloadlib;
(*
** Dynamic library loader for Lua
** See Copyright Notice in lua.h
**
** This module contains an implementation of loadlib for Unix systems
** that have dlfcn, an implementation for Windows, and a stub for other
** systems.
** See Copyright Notice in lua.h
*)
{$i defines.inc}
{$warn 4055 off}  //Conversion between ordinals and pointers is not portable

interface

uses
  fplua_types, fplua_common;

//LUAMOD_API int (luaopen_package) (lua_State *L);
function luaopen_package(const L: Plua_State): Integer;

implementation

uses
  {$IF DEFINED(FPC) and DEFINED(FPLUA_DYNLIBS)}
  dynlibs, // cross-platform LoadLibrary etc for FPC
  {$ifdef UNIX}dl,{$endif} // need this to call dlopen with specific flags
  {$ENDIF FPC and FPLUA_DYNLIBS}
  SysUtils, // Delphi has these functions in SysUtils
  fplua_sysutils,
  fp_lua, lauxlib, lctype, lualib;

{$if not declared(TLibHandle)}
type
  TLibHandle = THandle;
{$endif}
{$if not declared(NilHandle)}
const
  NilHandle = 0;
{$endif}

(*
** LUA_IGMARK is a mark to ignore all before it when building the
** luaopen_ function name.
*)
//#if !defined (LUA_IGMARK)
const
  LUA_IGMARK =  '-';
//#endif


(*
** LUA_CSUBSEP is the character that replaces dots in submodule names
** when searching for a C loader.
** LUA_LSUBSEP is the character that replaces dots in submodule names
** when searching for a Lua loader.
*)
//#if !defined(LUA_CSUBSEP)
const
  LUA_CSUBSEP =  LUA_DIRSEP;
//#endif

//#if !defined(LUA_LSUBSEP)
const
  LUA_LSUBSEP =  LUA_DIRSEP;
//#endif


(* prefix for open functions in C libraries *)
const
  LUA_POF =  'luaopen_';

(* separator for open functions in C libraries *)
const
  LUA_OFSEP =  '_';


(*
** unique key for table in the registry that keeps handles
** for all loaded C libraries
*)
var
  CLIBS: Integer = 0;


(*
** system-dependent functions
*)

{$ifdef FPLUA_DYNLIBS}
const
  LIB_FAIL = 'open';

(*
** Replace in the path (on the top of the stack) any occurrence
** of LUA_EXEC_DIR with the executable's path.
*)
//static void setprogdir (lua_State *L)
procedure setprogdir(const L: Plua_State);
{$ifndef MSWINDOWS}begin{noop}end;{$else}
var
  led, path: AnsiString;
begin
  path := ParamStr(0); //* get exec. name */
  if Pos('\', path) = 0 then
    luaL_error(L, 'unable to get ModuleFileName')
  else
  begin
    path := ExtractFileDir(path);  //* cut name on the last '\\' to get the path */
    led := LUA_EXEC_DIR;
    luaL_gsub(L, lua_tostring(L, -1), PChar(led), PChar(path));
    lua_remove(L, -2);  //* remove original string */
  end;
end;
{$endif}



//static void pusherror (lua_State *L)
procedure pusherror(const L: Plua_State);
var
  msg: AnsiString;
  error: Cardinal;
begin
  {$IFDEF FPC}
  msg := GetLoadErrorStr();
  error := GetLastOSError();
  {$ELSE}
  error := GetLastError();
  msg := SysErrorMessage(error);
  {$ENDIF FPC}
  if msg <> '' then
    lua_pushstring(L, PChar(msg))
  else
    lua_pushfstring(L, 'system error %d'+ESC_n, [error]);
end;


(*
** unload library 'lib'
*)
//static void lsys_unloadlib (void *lib)
procedure lsys_unloadlib(const lib: Pointer);
begin
  FreeLibrary(TLibHandle(lib));
end;


(*
** load C library in file 'path'. If 'seeglb', load with all names in
** the library global.
** Returns the library; in case of error, returns NULL plus an
** error string in the stack.
*)
//static void *lsys_load (lua_State *L, const char *path, int seeglb)
function lsys_load(const L: Plua_State; const path: PChar; const seeglb: Boolean): Pointer;
var
  lib: TLibHandle;
begin
  {$ifdef UNIX}
  if seeglb then
    lib := TLibHandle(dlopen(path, RTLD_NOW or RTLD_GLOBAL))
  else
    lib := TLibHandle(dlopen(path, RTLD_NOW or RTLD_LOCAL));
  {$else}
  lib := LoadLibrary(path);
  //(void)(seeglb);  /* not used: symbols are 'global' by default */
  {$endif}
  if (lib = NilHandle) then
    pusherror(L);
  Result := Pointer(lib);
end;


(*
** Try to find a function named 'sym' in library 'lib'.
** Returns the function; in case of error, returns NULL plus an
** error string in the stack.
*)
//static lua_CFunction lsys_sym (lua_State *L, void *lib, const char *sym)
function lsys_sym(const L: Plua_State; const lib: Pointer; const sym: PChar): lua_CFunction;
begin
  Result := lua_CFunction( GetProcAddress(TLibHandle(lib), sym) );
  if (Result = Nil) then pusherror(L);
end;

(* ======================================================= *)


{$else fplua_dynlibs}
(*
** =======================================================
** Fallback for other systems
** =======================================================
*)

const
  LIB_FAIL =  'absent';

  DLMSG = 'dynamic libraries not enabled; check your Lua installation';


//static void lsys_unloadlib (void *lib)
procedure lsys_unloadlib(const lib: Pointer);
begin
  //(void)(lib);  /* not used */
end;


//static void *lsys_load (lua_State *L, const char *path, int seeglb)
function lsys_load(const L: Plua_State; const path: PChar; const seeglb: Boolean): Pointer;
begin
  //(void)(path); (void)(seeglb);  /* not used */
  lua_pushliteral(L, DLMSG);
  Result := Nil;
end;


//static lua_CFunction lsys_sym (lua_State *L, void *lib, const char *sym)
function lsys_sym(const L: Plua_State; const lib: Pointer; const sym: PChar): lua_CFunction;
begin
  //(void)(lib); (void)(sym);  /* not used */
  lua_pushliteral(L, DLMSG);
  Result := Nil;
end;

(* ======================================================= *)
{$endif fplua_dynlibs}


(*
** ===================================================================
** Set Paths
** ===================================================================
*)

(*
** LUA_PATH_VAR and LUA_CPATH_VAR are the names of the environment
** variables that Lua check to set its paths.
*)
//#if !defined(LUA_PATH_VAR)
const
  LUA_PATH_VAR = 'LUA_PATH';
//#endif

//#if !defined(LUA_CPATH_VAR)
const
  LUA_CPATH_VAR = 'LUA_CPATH';
//#endif


const
  AUXMARK = #1;  //* auxiliary mark */


(*
** return registry.LUA_NOENV as a boolean
*)
//static int noenv (lua_State *L)
function noenv(const L: Plua_State): Boolean;
begin
  lua_getfield(L, LUA_REGISTRYINDEX, 'LUA_NOENV');
  Result := lua_toboolean(L, -1);
  lua_pop(L, 1);  //* remove value */
end;


(*
** Set a path
*)
//static void setpath (lua_State *L, const char *fieldname,
//                                   const char *envname,
//                                   const char *dft)
procedure setpath(const L: Plua_State; const fieldname, envname, dft: PChar);
var
  pathEnv: AnsiString;
  nver, path: PChar;
begin
  nver := lua_pushfstring(L, '%s%s', [envname, LUA_VERSUFFIX]);
  pathEnv := GetEnvironmentVariable(nver); //* use versioned name */
  if (pathEnv = '') then //* no environment variable? */
    pathEnv := GetEnvironmentVariable(envname);  //* try unversioned name */
  if (pathEnv = '') or noenv(L) then //* no environment variable? */
    lua_pushstring(L, dft)  //* use default */
  else
  begin
    //* replace ";;" by ";AUXMARK;" and then AUXMARK by default path */
    path := luaL_gsub(L, PChar(pathEnv), LUA_PATH_SEP + LUA_PATH_SEP,
                              LUA_PATH_SEP + AUXMARK + LUA_PATH_SEP);
    luaL_gsub(L, path, AUXMARK, dft);
    lua_remove(L, -2); //* remove result from 1st 'gsub' */
  end;
  setprogdir(L);
  lua_setfield(L, -3, fieldname);  //* package[fieldname] = path value */
  lua_pop(L, 1);  //* pop versioned variable name */
end;

(* =================================================================== *)


(*
** return registry.CLIBS[path]
*)
//static void *checkclib (lua_State *L, const char *path)
function checkclib(const L: Plua_State; const path: PChar): Pointer;
begin
  lua_rawgetp(L, LUA_REGISTRYINDEX, @CLIBS);
  lua_getfield(L, -1, path);
  Result := lua_touserdata(L, -1);  //* Result = CLIBS[path] */
  lua_pop(L, 2);  //* pop CLIBS table and 'Result' */
end;


(*
** registry.CLIBS[path] = plib        -- for queries
** registry.CLIBS[#CLIBS + 1] = plib  -- also keep a list of all libraries
*)
//static void addtoclib (lua_State *L, const char *path, void *plib)
procedure addtoclib(const L: Plua_State; const path: PChar; const plib: Pointer);
begin
  lua_rawgetp(L, LUA_REGISTRYINDEX, @CLIBS);
  lua_pushlightuserdata(L, plib);
  lua_pushvalue(L, -1);
  lua_setfield(L, -3, path);  //* CLIBS[path] = plib */
  lua_rawseti(L, -2, luaL_len(L, -2) + 1);  //* CLIBS[#CLIBS + 1] = plib */
  lua_pop(L, 1);  //* pop CLIBS table */
end;


(*
** __gc tag method for CLIBS table: calls 'lsys_unloadlib' for all lib
** handles in list CLIBS
*)
//static int gctm (lua_State *L)
function gctm(const L: Plua_State): Integer;
var
  n: lua_Integer;
begin
  n := luaL_len(L, 1);
  while (n >= 1) do  //* for each handle, in reverse order */
  begin
    lua_rawgeti(L, 1, n);  //* get handle CLIBS[n] */
    lsys_unloadlib(lua_touserdata(L, -1));
    lua_pop(L, 1);  //* pop handle */
    dec(n);
  end;
  Result := 0;
end;



(* error codes for 'lookforfunc' *)
const
  ERRLIB  = 1;
  ERRFUNC = 2;

(*
** Look for a C function named 'sym' in a dynamically loaded library
** 'path'.
** First, check whether the library is already loaded; if not, try
** to load it.
** Then, if 'sym' is '*', return true (as library has been loaded).
** Otherwise, look for symbol 'sym' in the library and push a
** C function with that symbol.
** Return 0 and 'true' or a function in the stack; in case of
** errors, return an error code and an error message in the stack.
*)
//static int lookforfunc (lua_State *L, const char *path, const char *sym)
function lookforfunc(const L: Plua_State; const path, sym: PChar): Integer;
var
  reg: Pointer;
  f: lua_CFunction;
begin
  reg := checkclib(L, path);  //* check loaded C libraries */
  if (reg = Nil) then  //* must load library? */
  begin
    reg := lsys_load(L, path, sym^ = '*');  //* global symbols if 'sym'=='*' */
    if (reg = Nil) then Exit(ERRLIB);  //* unable to load library */
    addtoclib(L, path, reg);
  end;
  if (sym^ = '*') then  //* loading only library (no function)? */
  begin
    lua_pushboolean(L, 1);  //* return 'true' */
    Result := 0;  //* no errors */
  end
  else
  begin
    f := lsys_sym(L, reg, sym);
    if (f = Nil) then
      Exit(ERRFUNC);  //* unable to find function */
    lua_pushcfunction(L, f);  //* else create new function */
    Result := 0;  //* no errors */
  end;
end;


//static int ll_loadlib (lua_State *L)
function ll_loadlib(const L: Plua_State): Integer;
var
  path, init: PChar;
  stat: Integer;
begin
  path := luaL_checkstring(L, 1);
  init := luaL_checkstring(L, 2);
  stat := lookforfunc(L, path, init);
  if (stat = 0) then //* no errors? */
    Result := 1  //* return the loaded function */
  else  //* error; error message is on stack top */
  begin
    lua_pushnil(L);
    lua_insert(L, -2);
    if (stat = ERRLIB) then
      init := LIB_FAIL else init := 'init';
    lua_pushstring(L, init);
    Result := 3;  //* return nil, error message, and where */
  end;
end;



(*
** =======================================================
** 'require' function
** =======================================================
*)


//static int readable (const char *filename)
function readable(const filename: PChar): Boolean;
var
  f: pfile;
begin
  f := fopen(filename, 'r');  //* try to open file */
  if (f = Nil) then Exit(0);  //* open failed */
  fclose(f);
  Result := 1;
end;


//static const char *pushnexttemplate (lua_State *L, const char *path)
function pushnexttemplate(const L: Plua_State; path: PChar): PChar;
var
  last: PChar;
begin
  while (path^ = LUA_PATH_SEP) do
    inc(path);  //* skip separators */
  if (path^ = #0) then Exit(Nil);  //* no more templates */
  last := strscan(path, LUA_PATH_SEP);  //* find next separator */
  if (last = Nil) then last := path + strlen(path);
  lua_pushlstring(L, path, last - path);  //* template */
  Result := last;
end;


//static const char *searchpath (lua_State *L, const char *name,
//                                             const char *path,
//                                             const char *sep,
//                                             const char *dirsep)
function searchpath(const L: Plua_State; name, path, sep, dirsep: PChar): PChar;
var
  msg: luaL_Buffer; //* to build error message */
  filename: PChar;
begin
  luaL_buffinit(L, msg);
  if (sep^ <> #0) then //* non-empty separator? */
    name := luaL_gsub(L, name, sep, dirsep);  //* replace it by 'dirsep' */
  while True do
  begin
    path := pushnexttemplate(L, path);
    if path = nil then Break;
    filename := luaL_gsub(L, lua_tostring(L, -1), LUA_PATH_MARK, name);
    lua_remove(L, -2);  //* remove path template */
    if (readable(filename)) then //* does file exist and is readable? */
      Exit(filename);  //* return that file name */
    lua_pushfstring(L, ESC_n+ESC_t+'no file "%s"', [filename]);
    lua_remove(L, -2);  //* remove file name */
    luaL_addvalue(msg);  //* concatenate error msg. entry */
  end;
  luaL_pushresult(msg);  //* create error message */
  Result := Nil;  //* not found */
end;


//static int ll_searchpath (lua_State *L)
function ll_searchpath(const L: Plua_State): Integer;
var
  f: PChar;
begin
  f := searchpath(L, luaL_checkstring(L, 1),
                     luaL_checkstring(L, 2),
                     luaL_optstring(L, 3, '.'),
                     luaL_optstring(L, 4, LUA_DIRSEP));
  if (f <> Nil) then
    Result := 1
  else  //* error message is on top of the stack */
  begin
    lua_pushnil(L);
    lua_insert(L, -2);
    Result := 2;  //* return nil + error message */
  end;
end;


//static const char *findfile (lua_State *L, const char *name,
//                                           const char *pname,
//                                           const char *dirsep)
function findfile(const L: Plua_State; const name, pname, dirsep: PChar): PChar;
var
  path: PChar;
begin
  lua_getfield(L, lua_upvalueindex(1), pname);
  path := lua_tostring(L, -1);
  if (path = Nil) then
    luaL_error(L, '"package.%s" must be a string', [pname]);
  Result := searchpath(L, name, path, '.', dirsep);
end;


//static int checkload (lua_State *L, int stat, const char *filename)
function checkload(const L: Plua_State; const stat: Boolean; const filename: PChar): Integer;
begin
  if (stat) then  //* module loaded successfully? */
  begin
    lua_pushstring(L, filename);  //* will be 2nd argument to module */
    Result := 2;  //* return open function and file name */
  end
  else
    Result := luaL_error(L, 'error loading module "%s" from file "%s":'+ESC_n+ESC_t+'%s',
                            [lua_tostring(L, 1), filename, lua_tostring(L, -1)]);
end;


//static int searcher_Lua (lua_State *L)
function searcher_Lua(const L: Plua_State): Integer;
var
  filename, name: PChar;
begin
  name := luaL_checkstring(L, 1);
  filename := findfile(L, name, 'path', LUA_LSUBSEP);
  if (filename = Nil) then Exit(1);  //* module not found in this path */
  Result := checkload(L, (luaL_loadfile(L, filename) = LUA_OK), filename);
end;


(*
** Try to find a load function for module 'modname' at file 'filename'.
** First, change '.' to '_' in 'modname'; then, if 'modname' has
** the form X-Y (that is, it has an "ignore mark"), build a function
** name "luaopen_X" and look for it. (For compatibility, if that
** fails, it also tries "luaopen_Y".) If there is no ignore mark,
** look for a function named "luaopen_modname".
*)
//static int loadfunc (lua_State *L, const char *filename, const char *modname)
function loadfunc(const L: Plua_State; filename, modname: PChar): Integer;
var
  openfunc, mark: PChar;
  stat: Integer;
begin
  modname := luaL_gsub(L, modname, '.', LUA_OFSEP);
  mark := StrScan(modname, LUA_IGMARK);
  if (mark <> nil) then
  begin
    openfunc := lua_pushlstring(L, modname, mark - modname);
    openfunc := lua_pushfstring(L, LUA_POF+'%s', [openfunc]);
    stat := lookforfunc(L, filename, openfunc);
    if (stat <> ERRFUNC) then Exit(stat);
    modname := mark + 1;  //* else go ahead and try old-style name */
  end;
  openfunc := lua_pushfstring(L, LUA_POF+'%s', [modname]);
  Result := lookforfunc(L, filename, openfunc);
end;


//static int searcher_C (lua_State *L)
function searcher_C(const L: Plua_State): Integer;
var
  name, filename: PChar;
begin
  name := luaL_checkstring(L, 1);
  filename := findfile(L, name, 'cpath', LUA_CSUBSEP);
  if (filename = Nil) then Exit(1);  //* module not found in this path */
  Result := checkload(L, (loadfunc(L, filename, name) = 0), filename);
end;


//static int searcher_Croot (lua_State *L)
function searcher_Croot(const L: Plua_State): Integer;
var
  filename, name, p: PChar;
  stat: Integer;
begin
  name := luaL_checkstring(L, 1);
  p := strscan(name, '.');
  if (p = Nil) then Exit(0);  //* is root */
  lua_pushlstring(L, name, p - name);
  filename := findfile(L, lua_tostring(L, -1), 'cpath', LUA_CSUBSEP);
  if (filename = Nil) then Exit(1);  //* root not found */
  stat := loadfunc(L, filename, name);
  if (stat <> 0) then
  begin
    if (stat <> ERRFUNC) then
      Exit( checkload(L, False, filename) )  //* real error */
    else   //* open function not found */
    begin
      lua_pushfstring(L, ESC_n+ESC_t+'no module "%s" in file "%s"', [name, filename]);
      Exit(1);
    end;
  end;
  lua_pushstring(L, filename);  //* will be 2nd argument to module */
  Result := 2;
end;


//static int searcher_preload (lua_State *L)
function searcher_preload(const L: Plua_State): Integer;
var
  name: PChar;
begin
  name := luaL_checkstring(L, 1);
  lua_getfield(L, LUA_REGISTRYINDEX, LUA_PRELOAD_TABLE);
  if (lua_getfield(L, -1, name) = LUA_TNIL) then //* not found? */
    lua_pushfstring(L, ESC_n+ESC_t+'no field package.preload["%s"]', [name]);
  Result := 1;
end;


//static void findloader (lua_State *L, const char *name)
procedure findloader(const L: Plua_State; const name: PChar);
var
  i: Integer;
  msg: luaL_Buffer; //* to build error message */
begin
  luaL_buffinit(L, msg);
  //* push 'package.searchers' to index 3 in the stack */
  if (lua_getfield(L, lua_upvalueindex(1), 'searchers') <> LUA_TTABLE) then
    luaL_error(L, '"package.searchers" must be a table');
  //*  iterate over available searchers to find a loader */
  i := 1;
  while True do
  begin
    if (lua_rawgeti(L, 3, i) = LUA_TNIL) then  //* no more searchers? */
    begin
      lua_pop(L, 1);  //* remove nil */
      luaL_pushresult(msg);  //* create error message */
      luaL_error(L, 'module "%s" not found:%s', [name, lua_tostring(L, -1)]);
    end;
    lua_pushstring(L, name);
    lua_call(L, 1, 2);  //* call it */
    if (lua_isfunction(L, -2)) then //* did it find a loader? */
      Exit  //* module loader found */
    else if (lua_isstring(L, -2)) then //* searcher returned error message? */
    begin
      lua_pop(L, 1);  //* remove extra return */
      luaL_addvalue(msg);  //* concatenate error message */
    end
    else
      lua_pop(L, 2);  //* remove both returns */
    inc(i);
  end;
end;


//static int ll_require (lua_State *L)
function ll_require(const L: Plua_State): Integer;
var
  name: PChar;
begin
  name := luaL_checkstring(L, 1);
  lua_settop(L, 1);  //* LOADED table will be at index 2 */
  lua_getfield(L, LUA_REGISTRYINDEX, LUA_LOADED_TABLE);
  lua_getfield(L, 2, name);  //* LOADED[name] */
  if (lua_toboolean(L, -1)) then //* is it there? */
    Exit(1);  //* package is already loaded */
  //* else must load package */
  lua_pop(L, 1);  //* remove 'getfield' result */
  findloader(L, name);
  lua_pushstring(L, name);  //* pass name as argument to module loader */
  lua_insert(L, -2);  //* name is 1st argument (before search data) */
  lua_call(L, 2, 1);  //* run loader to load module */
  if (not lua_isnil(L, -1)) then //* non-nil return? */
    lua_setfield(L, 2, name);  //* LOADED[name] = returned value */
  if (lua_getfield(L, 2, name) = LUA_TNIL) then   //* module set no value? */
  begin
    lua_pushboolean(L, True);  //* use true as result */
    lua_pushvalue(L, -1);  //* extra copy to be returned */
    lua_setfield(L, 2, name);  //* LOADED[name] = true */
  end;
  Result := 1;
end;

(* ======================================================= *)



(*
** =======================================================
** 'module' function
** =======================================================
*)
{$if defined(LUA_COMPAT_MODULE)}

(*
** changes the environment variable of calling function
*)
//static void set_env (lua_State *L)
procedure set_env(const L: Plua_State);
var
  ar: lua_Debug;
begin
  if (not lua_getstack(L, 1, @ar)) or
     (not lua_getinfo(L, 'f', @ar)) or  //* get calling function */
     (lua_iscfunction(L, -1)) then
    luaL_error(L, '"module" not called from a Lua function');
  lua_pushvalue(L, -2);  //* copy new environment table to top */
  lua_setupvalue(L, -2, 1);
  lua_pop(L, 1);  //* remove function */
end;


//static void dooptions (lua_State *L, int n)
procedure dooptions(const L: Plua_State; const n: Integer);
var
  i: Integer;
begin
  for i := 2 to n do
  begin
    if (lua_isfunction(L, i)) then  //* avoid 'calling' extra info. */
    begin
      lua_pushvalue(L, i);  //* get option (a function) */
      lua_pushvalue(L, -2);  //* module */
      lua_call(L, 1, 0);
    end;
  end;
end;


//static void modinit (lua_State *L, const char *modname)
procedure modinit(const L: Plua_State; const modname: PChar);
var
  dot: PChar;
begin
  lua_pushvalue(L, -1);
  lua_setfield(L, -2, '_M');  //* module._M = module */
  lua_pushstring(L, modname);
  lua_setfield(L, -2, '_NAME');
  dot := strrscan(modname, '.');  //* look for last dot in module name */
  if (dot = Nil) then dot := modname
  else inc(dot);
  //* set _PACKAGE as package name (full module name minus last part) */
  lua_pushlstring(L, modname, dot - modname);
  lua_setfield(L, -2, '_PACKAGE');
end;


//static int ll_module (lua_State *L)
function ll_module(const L: Plua_State): Integer;
var
  modname: PChar;
  lastarg: Integer;
begin
  modname := luaL_checkstring(L, 1);
  lastarg := lua_gettop(L);  //* last parameter */
  luaL_pushmodule(L, modname, 1);  //* get/create module table */
  //* check whether table already has a _NAME field */
  if (lua_getfield(L, -1, '_NAME') <> LUA_TNIL) then
    lua_pop(L, 1)  //* table is an initialized module */
  else   //* no; initialize it */
  begin
    lua_pop(L, 1);
    modinit(L, modname);
  end;
  lua_pushvalue(L, -1);
  set_env(L);
  dooptions(L, lastarg);
  Result := 1;
end;


//static int ll_seeall (lua_State *L)
function ll_seeall(const L: Plua_State): Integer;
begin
  luaL_checktype(L, 1, LUA_TTABLE);
  if (not lua_getmetatable(L, 1)) then
  begin
    lua_createtable(L, 0, 1); //* create new metatable */
    lua_pushvalue(L, -1);
    lua_setmetatable(L, 1);
  end;
  lua_pushglobaltable(L);
  lua_setfield(L, -2, '__index');  //* mt.__index = _G */
  Result := 0;
end;

{$endif}
(* ======================================================= *)



const
  {$if defined(LUA_COMPAT_MODULE)}
  pk_funcs_count = 8;
  {$else}
  pk_funcs_count = 7;
  {$endif}
  pk_funcs: array[0..pk_funcs_count] of luaL_Reg =
  (
    (name: 'loadlib'; func: @ll_loadlib),
    (name: 'searchpath'; func: @ll_searchpath),
  {$if defined(LUA_COMPAT_MODULE)}
    (name: 'seeall'; func: @ll_seeall),
  {$endif}
    //* placeholders */
    (name: 'preload'; func: nil),
    (name: 'cpath'; func: nil),
    (name: 'path'; func: nil),
    (name: 'searchers'; func: nil),
    (name: 'loaded'; func: nil),
    (name: nil; func: nil)
  );


const
  {$if defined(LUA_COMPAT_MODULE)}
  ll_funcs_count = 2;
  {$else}
  ll_funcs_count = 1;
  {$endif}
  ll_funcs: array[0..ll_funcs_count] of luaL_Reg =
  (
  {$if defined(LUA_COMPAT_MODULE)}
    (name: 'module'; func: @ll_module),
  {$endif}
    (name: 'require'; func: @ll_require),
    (name: nil; func: nil)
  );


//static void createsearcherstable (lua_State *L)
procedure createsearcherstable(const L: Plua_State);
const
  searchers_count = 4;
  searchers: array[0..searchers_count] of lua_CFunction =
            (@searcher_preload, @searcher_Lua, @searcher_C, @searcher_Croot, nil);
var
  i: Integer;
begin
  //* create 'searchers' table */
  lua_createtable(L, searchers_count, 0);
  //* fill it with predefined searchers */
  i := 0;
  while (searchers[i] <> Nil) do
  begin
    lua_pushvalue(L, -2);  //* set 'package' as upvalue for all searchers */
    lua_pushcclosure(L, searchers[i], 1);
    lua_rawseti(L, -2, i+1);
    inc(i);
  end;
{$if defined(LUA_COMPAT_LOADERS)}
  lua_pushvalue(L, -1);  //* make a copy of 'searchers' table */
  lua_setfield(L, -3, 'loaders'); //* put it in field 'loaders' */
{$endif}
  lua_setfield(L, -2, 'searchers');  //* put it in field 'searchers' */
end;


(*
** create table CLIBS to keep track of loaded C libraries,
** setting a finalizer to close all libraries when closing state.
*)
//static void createclibstable (lua_State *L)
procedure createclibstable(const L: Plua_State);
begin
  lua_newtable(L);  //* create CLIBS table */
  lua_createtable(L, 0, 1);  //* create metatable for CLIBS */
  lua_pushcfunction(L, @gctm);
  lua_setfield(L, -2, '__gc');  //* set finalizer for CLIBS table */
  lua_setmetatable(L, -2);
  lua_rawsetp(L, LUA_REGISTRYINDEX, @CLIBS);  //* set CLIBS table in registry */
end;


function luaopen_package(const L: Plua_State): Integer;
begin
  createclibstable(L);
  luaL_newlib(L, pk_funcs);  //* create 'package' table */
  createsearcherstable(L);
  //* set paths */
  setpath(L, 'path', LUA_PATH_VAR, LUA_PATH_DEFAULT);
  setpath(L, 'cpath', LUA_CPATH_VAR, LUA_CPATH_DEFAULT);
  //* store config information */
  lua_pushliteral(L, LUA_DIRSEP +ESC_n+ LUA_PATH_SEP +ESC_n+ LUA_PATH_MARK +ESC_n+
                     LUA_EXEC_DIR +ESC_n+ LUA_IGMARK +ESC_n);
  lua_setfield(L, -2, 'config');
  //* set field 'loaded' */
  luaL_getsubtable(L, LUA_REGISTRYINDEX, LUA_LOADED_TABLE);
  lua_setfield(L, -2, 'loaded');
  //* set field 'preload' */
  luaL_getsubtable(L, LUA_REGISTRYINDEX, LUA_PRELOAD_TABLE);
  lua_setfield(L, -2, 'preload');
  lua_pushglobaltable(L);
  lua_pushvalue(L, -2);  //* set 'package' as upvalue for next lib */
  luaL_setfuncs(L, ll_funcs, 1);  //* open lib into global table */
  lua_pop(L, 1);  //* pop global table */
  Result := 1;  //* return 'package' table */
end;

end.

