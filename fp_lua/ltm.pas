unit ltm;
(*
** Tag methods
** See Copyright Notice in lua.h
*)
{$i defines.inc}

interface

uses
  fplua_types, fplua_common;

{ TMS enum defined in fplua_common }

function gfasttm(const g: Pglobal_State; const et: PTable; const e: TMS): PTValue;

function fasttm(const L: Plua_State; const et: PTable; const e: TMS): PTValue;

function ttypename(const x: Integer): PChar;

{
LUAI_FUNC const char *luaT_objtypename (lua_State *L, const TValue *o);

LUAI_FUNC const TValue *luaT_gettm (Table *events, TMS event, TString *ename);
LUAI_FUNC const TValue *luaT_gettmbyobj (lua_State *L, const TValue *o,
                                                       TMS event);
LUAI_FUNC void luaT_init (lua_State *L);

LUAI_FUNC void luaT_callTM (lua_State *L, const TValue *f, const TValue *p1,
                            const TValue *p2, TValue *p3, int hasres);
LUAI_FUNC int luaT_callbinTM (lua_State *L, const TValue *p1, const TValue *p2,
                              StkId res, TMS event);
LUAI_FUNC void luaT_trybinTM (lua_State *L, const TValue *p1, const TValue *p2,
                              StkId res, TMS event);
LUAI_FUNC int luaT_callorderTM (lua_State *L, const TValue *p1,
                                const TValue *p2, TMS event);
}
function luaT_objtypename(const L: Plua_State; const o: PTValue): PChar;

function luaT_gettm(const events: PTable; const event: TMS; const ename: PTString): PTValue;
function luaT_gettmbyobj(const L: Plua_State; const o: PTValue; const event: TMS): PTValue;

procedure luaT_init(const L: Plua_State);

procedure luaT_callTM(const L: Plua_State; f, p1, p2, p3: PTValue; const hasres: lu_int);
function luaT_callbinTM(const L: Plua_State; const p1, p2: PTValue; const res: StkId; const event: TMS): Boolean;
procedure luaT_trybinTM(const L: Plua_State; const p1, p2: PTValue; const res: StkId; const event: TMS);
function luaT_callorderTM(const L: Plua_State; const p1, p2: PTValue; const event: TMS): Integer;

implementation

uses
  fp_lua,
  ldebug, ldo, lgc, lobject, lstate, lstring, ltable, lvm;

//LUAI_DDEC const char *const luaT_typenames_[LUA_TOTALTAGS];
const
  udatatypename = 'userdata';
  luaT_typenames_: array[0..LUA_TOTALTAGS-1] of PChar = (
    'no value',
    'nil', 'boolean', udatatypename, 'number',
    'string', 'table', 'function', udatatypename, 'thread',
    'proto' //* this last case is used for tests only */
  );

//#define gfasttm(g,et,e) ((et) == NULL ? NULL : \
//  ((et)->flags & (1u<<(e))) ? NULL : luaT_gettm(et, e, (g)->tmname[e]))
function gfasttm(const g: Pglobal_State; const et: PTable; const e: TMS): PTValue;
begin
  if et = nil then Exit(nil);
  if (et^.flags and (1 shl ord(e))) <> 0 then Exit(nil);
  Result := luaT_gettm(et, e, g^.tmname[e]);
end;

//#define fasttm(l,et,e)  gfasttm(G(l), et, e)
function fasttm(const L: Plua_State; const et: PTable; const e: TMS): PTValue;
begin
  Result := gfasttm(L^.l_G, et, e);
end;

//#define ttypename(x)    luaT_typenames_[(x) + 1]
function ttypename(const x: Integer): PChar;
begin
  Result := luaT_typenames_[x + 1];
end;

(*
** Return the name of the type of an object. For tables and userdata
** with metatable, use their '__name' metafield, if present.
*)
function luaT_objtypename(const L: Plua_State; const o: PTValue): PChar;
var
  mt: PTable;
  name: PTValue;
begin
  if ttistable(o) then
    mt := hvalue(o)^.metatable
  else if ttisfulluserdata(o) then
    mt := uvalue(o)^.metatable
  else mt := Nil;
  if (mt <> Nil) then
  begin
    name := luaH_getshortstr(mt, luaS_new(L, '__name'));
    if (ttisstring(name)) then //* is '__name' a string? */
      Exit( getstr(tsvalue(name)) );  //* use it as type name */
  end;
  Result := ttypename(ttnov(o));  //* else use standard type name */
end;

(*
** function to be used with macro "fasttm": optimized for absence of
** tag methods
*)
function luaT_gettm(const events: PTable; const event: TMS; const ename: PTString): PTValue;
var
  tm: PTValue;
begin
  tm := luaH_getshortstr(events, ename);
  lua_assert(event <= TM_EQ);
  if (ttisnil(tm)) then //* no tag method? */
  begin
    events^.flags := events^.flags or cast_byte(1 shl ord(event));  //* cache this fact */
    Result := Nil;
  end
  else Result := tm;
end;

function luaT_gettmbyobj(const L: Plua_State; const o: PTValue; const event: TMS): PTValue;
var
  mt: PTable;
begin
  case (ttnov(o)) of
    LUA_TTABLE:
      mt := hvalue(o)^.metatable;
    LUA_TUSERDATA:
      mt := uvalue(o)^.metatable;
    else
      mt := L^.l_G^.mt[ttnov(o)];
  end;
  if mt <> nil then
    Result := luaH_getshortstr(mt, L^.l_G^.tmname[event])
  else
    Result := luaO_nilobject;
end;

procedure luaT_init(const L: Plua_State);
const
  luaT_eventname: array[TMS] of PChar = (  //* ORDER TM */
    '__index', '__newindex',
    '__gc', '__mode', '__len', '__eq',
    '__add', '__sub', '__mul', '__mod', '__pow',
    '__div', '__idiv',
    '__band', '__bor', '__bxor', '__shl', '__shr',
    '__unm', '__bnot', '__lt', '__le',
    '__concat', '__call'
  );
var
  i: TMS;
begin
  for i := low(TMS) to high(TMS) do
  begin
    L^.l_G^.tmname[i] := luaS_new(L, luaT_eventname[i]);
    luaC_fix(L, obj2gco(L^.l_G^.tmname[i]));  //* never collect these names */
  end;
end;

procedure luaT_callTM(const L: Plua_State; f, p1, p2, p3: PTValue; const hasres: lu_int);
var
  result: PtrInt;
  func: StkId;
begin
  result := savestack(L, p3);
  func := L^.top;
  setobj2s(L, func, f);  //* push function (assume EXTRA_STACK) */
  setobj2s(L, func + 1, p1);  //* 1st argument */
  setobj2s(L, func + 2, p2);  //* 2nd argument */
  L^.top := L^.top + 3;
  if (hasres = 0) then //* no result? 'p3' is third argument */
  begin
    setobj2s(L, L^.top, p3);  //* 3rd argument */
    inc(L^.top);
  end;
  //* metamethod may yield only when called from Lua code */
  if (isLua(L^.ci)) then
    luaD_call(L, func, hasres)
  else
    luaD_callnoyield(L, func, hasres);
  if (hasres <> 0) then  //* if has result, move it to its place */
  begin
    p3 := restorestack(L, result);
    dec(L^.top);
    setobjs2s(L, p3, L^.top);
  end;
end;

function luaT_callbinTM(const L: Plua_State; const p1, p2: PTValue; const res: StkId;
  const event: TMS): Boolean;
var
  tm: PTValue;
begin
  tm := luaT_gettmbyobj(L, p1, event);  //* try first operand */
  if (ttisnil(tm)) then
    tm := luaT_gettmbyobj(L, p2, event);  //* try second operand */
  if (ttisnil(tm)) then Exit(False);
  luaT_callTM(L, tm, p1, p2, res, 1);
  Result := True;
end;

procedure luaT_trybinTM(const L: Plua_State; const p1, p2: PTValue; const res: StkId;
  const event: TMS);
var
  dummy: lua_Number;
begin
  if (not luaT_callbinTM(L, p1, p2, res, event)) then
  begin
    case (event) of
      TM_CONCAT:
        luaG_concaterror(L, p1, p2);
      //* call never returns, but to avoid warnings: *//* FALLTHROUGH */
      TM_BAND, TM_BOR, TM_BXOR,
      TM_SHL, TM_SHR, TM_BNOT: begin
        if (tonumber(p1, @dummy) and tonumber(p2, @dummy)) then
          luaG_tointerror(L, p1, p2)
        else
          luaG_opinterror(L, p1, p2, 'perform bitwise operation on');
      end;
      //* calls never return, but to avoid warnings: *//* FALLTHROUGH */
      else
        luaG_opinterror(L, p1, p2, 'perform arithmetic on');
    end;
  end;
end;

function luaT_callorderTM(const L: Plua_State; const p1, p2: PTValue; const event: TMS): Integer;
begin
  if (not luaT_callbinTM(L, p1, p2, L^.top, event)) then
    Result := -1  //* no metamethod */
  else
    Result := ord(not l_isfalse(L^.top));
end;

end.

