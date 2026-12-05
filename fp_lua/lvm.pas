unit lvm;
(*
** Lua virtual machine
** See Copyright Notice in lua.h
*)
{$i defines.inc}

interface

uses
  fplua_types, fplua_common;

//#if !defined(LUA_NOCVTN2S)
//#define cvt2str(o)    ttisnumber(o)
//#else
//#define cvt2str(o)    0       /* no conversion from numbers to strings */
//#endif
function cvt2str(const o: PTValue): Boolean;


//#if !defined(LUA_NOCVTS2N)
//#define cvt2num(o)    ttisstring(o)
//#else
//#define cvt2num(o)    0       /* no conversion from strings to numbers */
//#endif
function cvt2num(const o: PTValue): Boolean;


(*
** You can define LUA_FLOORN2I if you want to convert floats to integers
** by flooring them (instead of raising an error if they are not
** integral values)
*)
//#if !defined(LUA_FLOORN2I)
const
  LUA_FLOORN2I = 0;
//#endif


function tonumber(const o: PTValue; out n: lua_Number): Boolean;

function tointeger(const o: PTValue; out i: lua_Integer): Boolean;

//#define intop(op,v1,v2) l_castU2S(l_castS2U(v1) op l_castS2U(v2))
function intop_add(const v1, v2: lua_Integer): lua_Integer;
function intop_sub(const v1, v2: lua_Integer): lua_Integer;
function intop_mul(const v1, v2: lua_Integer): lua_Integer;
function intop_and(const v1, v2: lua_Integer): lua_Integer;
function intop_or(const v1, v2: lua_Integer): lua_Integer;
function intop_xor(const v1, v2: lua_Integer): lua_Integer;
function intop_shr(const v1, v2: lua_Integer): lua_Integer;
function intop_shl(const v1, v2: lua_Integer): lua_Integer;


function luaV_rawequalobj(const t1, t2: PTValue): Boolean;


(*
** fast track for 'gettable': if 't' is a table and 't[k]' is not nil,
** return 1 with 'slot' pointing to 't[k]' (final result).  Otherwise,
** return 0 (meaning it will have to check metamethod) with 'slot'
** pointing to a nil 't[k]' (if 't' is a table) or NULL (otherwise).
** 'f' is the raw get function to use.
*)
//#define luaV_fastget(L,t,k,slot,f) \
//  (!ttistable(t)  \
//   ? (slot = NULL, 0)  /* not a table; 'slot' is NULL and result is 0 */  \
//   : (slot = f(hvalue(t), k),  /* else, do raw access */  \
//      !ttisnil(slot)))  /* result not nil? */
function luaV_fastget_val(const L: Plua_State; const t: PTValue; const k: PTValue;
  out slot: PTValue): Boolean;
function luaV_fastget_int(const L: Plua_State; const t: PTValue; const k: lua_Integer;
  out slot: PTValue): Boolean;
function luaV_fastget_str(const L: Plua_State; const t: PTValue; const k: PTString;
  out slot: PTValue): Boolean;

(*
** standard implementation for 'gettable'
*)
procedure luaV_gettable(const L: Plua_State; const t: PTValue; const k, v: PTValue);

(*
** Fast track for set table. If 't' is a table and 't[k]' is not nil,
** call GC barrier, do a raw 't[k]=v', and return true; otherwise,
** return false with 'slot' equal to NULL (if 't' is not a table) or
** 'nil'. (This is needed by 'luaV_finishget'.) Note that, if the macro
** returns true, there is no need to 'invalidateTMcache', because the
** call is not creating a new entry.
*)
//#define luaV_fastset(L,t,k,slot,f,v) \
//  (!ttistable(t) \
//   ? (slot = NULL, 0) \
//   : (slot = f(hvalue(t), k), \
//     ttisnil(slot) ? 0 \
//     : (luaC_barrierback(L, hvalue(t), v), \
//        setobj2t(L, cast(TValue *,slot), v), \
//        1)))
function luaV_fastset_val(const L: Plua_State; const t: PTValue; const k: PTValue;
  out slot: PTValue; const v: StkId): Boolean;
function luaV_fastset_int(const L: Plua_State; const t: PTValue; const k: lua_Integer;
  out slot: PTValue; const v: StkId): Boolean;
function luaV_fastset_str(const L: Plua_State; const t: PTValue; const k: PTString;
  out slot: PTValue; const v: StkId): Boolean;


function luaV_settable(const L: Plua_State; const t: PTValue; const k: PTValue;
  const v: StkId): Boolean;



//LUAI_FUNC int luaV_equalobj (lua_State *L, const TValue *t1, const TValue *t2);
function luaV_equalobj(const L: Plua_State; const t1, t2: PTValue): Boolean;
//LUAI_FUNC int luaV_lessthan (lua_State *L, const TValue *l, const TValue *r);
function luaV_lessthan(const L: Plua_State; const lv, rv: PTValue): Boolean;
//LUAI_FUNC int luaV_lessequal (lua_State *L, const TValue *l, const TValue *r);
function luaV_lessequal(const L: Plua_State; const lv, rv: PTValue): Boolean;
//LUAI_FUNC int luaV_tonumber_ (const TValue *obj, lua_Number *n);
function luaV_tonumber_(const obj: PTValue; out n: lua_Number): Boolean;
//LUAI_FUNC int luaV_tointeger (const TValue *obj, lua_Integer *p, int mode);
function luaV_tointeger(obj: PTValue; out p: lua_Integer; const mode: Integer): Boolean;
//LUAI_FUNC void luaV_finishget (lua_State *L, const TValue *t, TValue *key,
//                               StkId val, const TValue *slot);
procedure luaV_finishget(const L: Plua_State; t: PTValue; const key: PTValue;
  const val: StkId; slot: PTValue);
//LUAI_FUNC void luaV_finishset (lua_State *L, const TValue *t, TValue *key,
//                               StkId val, const TValue *slot);
procedure luaV_finishset(const L: Plua_State; t: PTValue; const key: PTValue;
  const val: StkId; slot: PTValue);
//LUAI_FUNC void luaV_finishOp (lua_State *L);
procedure luaV_finishOp(const L: Plua_State);
//LUAI_FUNC void luaV_execute (lua_State *L);
procedure luaV_execute(const L: Plua_State);
//LUAI_FUNC void luaV_concat (lua_State *L, int total);
procedure luaV_concat(const L: Plua_State; total: Integer);
//LUAI_FUNC lua_Integer luaV_div (lua_State *L, lua_Integer x, lua_Integer y);
function luaV_div(const L: Plua_State; const m, n: lua_Integer): lua_Integer;
//LUAI_FUNC lua_Integer luaV_mod (lua_State *L, lua_Integer x, lua_Integer y);
function luaV_mod(const L: Plua_State; const m, n: lua_Integer): lua_Integer;
//LUAI_FUNC lua_Integer luaV_shiftl (lua_Integer x, lua_Integer y);
function luaV_shiftl(const x, y: lua_Integer): lua_Integer;
//LUAI_FUNC void luaV_objlen (lua_State *L, StkId ra, const TValue *rb);
procedure luaV_objlen(const L: Plua_State; const ra: StkId; const rb: PTValue);

implementation

uses
  Math, SysUtils, fp_lua, fplua_sysutils, lctype,
  ldebug, ldo, lfunc, lgc, lobject, lopcodes, lstate, lstring, ltable, ltm;


(* limit for table tag-method chains (to avoid loops) *)
const
  MAXTAGLOOP = 2000;


(*
** 'l_intfitsf' checks whether a given integer can be converted to a
** float without rounding. Used in comparisons. Left undefined if
** all integers fit in a float precisely.
*)

(* number of bits in the mantissa of a float *)
const
  {$if defined(FPLUA_FLOAT_SINGLE)}
  NBM = Single_MANT_DIG;
  {$elseif defined(FPLUA_FLOAT_DOUBLE)}
  NBM = Double_MANT_DIG;
  {$elseif defined(FPLUA_FLOAT_EXTENDED)}
  NBM = Extended_MANT_DIG;
  {$endif}

(*
** Check whether some integers may not fit in a float, that is, whether
** (maxinteger >> NBM) > 0 (that implies (1 << NBM) <= maxinteger).
** (The shifts are done in parts to avoid shifting by more than the size
** of an integer. In a worst case, NBM == 113 for long double and
** sizeof(integer) == 32.)
*)
//#if ((((LUA_MAXINTEGER >> (NBM / 4)) >> (NBM / 4)) >> (NBM / 4)) \
//      >> (NBM - (3 * (NBM / 4))))  >  0
{$if ((((LUA_MAXINTEGER shr (NBM div 4)) shr (NBM div 4)) shr (NBM div 4)) shr (NBM - (3 * (NBM div 4))))  >  0}

//#define l_intfitsf(i)  \
//  (-((lua_Integer)1 << NBM) <= (i) && (i) <= ((lua_Integer)1 << NBM))
function l_intfitsf(const i: lua_Integer): Boolean;
begin
  Result := (-(lua_Integer(1) shl NBM) <= i) and (i <= (lua_Integer(1) shl NBM));
end;

{$endif}



(*
** Try to convert a 'for' limit to an integer, preserving the
** semantics of the loop.
** (The following explanation assumes a non-negative step; it is valid
** for negative steps mutatis mutandis.)
** If the limit can be converted to an integer, rounding down, that is
** it.
** Otherwise, check whether the limit can be converted to a number.  If
** the number is too large, it is OK to set the limit as LUA_MAXINTEGER,
** which means no limit.  If the number is too negative, the loop
** should not run, because any initial integer value is larger than the
** limit. So, it sets the limit to LUA_MININTEGER. 'stopnow' corrects
** the extreme case when the initial value is LUA_MININTEGER, in which
** case the LUA_MININTEGER limit would still run the loop once.
*)
//static int forlimit (const TValue *obj, lua_Integer *p, lua_Integer step,
//                     int *stopnow)
function forlimit(const obj: PTValue; out p: lua_Integer; const step: lua_Integer; out stopnow: Boolean): Boolean;
var
  n: lua_Number;
  mode: Integer;
begin
  stopnow := False;  //* usually, let loops run */
  if step < 0 then
    mode := 2
  else mode := 1;
  if (not luaV_tointeger(obj, p, mode)) then  //* not fit in integer? */
  begin
    //* try to convert to float */
    if (not tonumber(obj, n)) then //* cannot convert to float? */
      Exit(False);  //* not a number */
    if (luai_numlt(0, n)) then //* if true, float is larger than max integer */
    begin
      p := LUA_MAXINTEGER;
      if (step < 0) then stopnow := True;
    end
    else   //* float is smaller than min integer */
    begin
      p := LUA_MININTEGER;
      if (step >= 0) then stopnow := True;
    end;
  end;
  Result := True;
end;


(*
** Compare two strings 'ls' x 'rs', returning an integer smaller-equal-
** -larger than zero if 'ls' is smaller-equal-larger than 'rs'.
** The code is a little tricky because it allows '\0' in the strings
** and it uses 'strcoll' (to respect locales) for each segments
** of the strings.
*)
//static int l_strcmp (const TString *ls, const TString *rs)
function l_strcmp(const ls, rs: PTString): Integer;
var
  l, r: PChar;
  ll, lr, len: SizeUInt;
  temp: Integer;
begin
  l := getstr(ls);
  ll := tsslen(ls);
  r := getstr(rs);
  lr := tsslen(rs);
  while true do  //* for each segment */\
  begin
    temp := AnsiStrComp(l, r);
    if (temp <> 0) then //* not equal? */
      Exit(temp)  //* done */
    else  //* strings are equal up to a '\0' */
    begin
      len := strlen(l);  //* index of first '\0' in both strings */
      if (len = lr) then //* 'rs' is finished? */
      begin
        if len = ll then //* check 'ls' */
          Exit(0)
        else Exit(1);
      end
      else if (len = ll) then //* 'ls' is finished? */
        Exit(-1);  //* 'ls' is smaller than 'rs' ('rs' is not finished) */
      //* both strings longer than 'len'; go on comparing after the '\0' */
      inc(len);
      l := l + len;
      ll := ll - len;
      r := r + len;
      lr := lr - len;
    end;
  end;
end;


(*
** Check whether integer 'i' is less than float 'f'. If 'i' has an
** exact representation as a float ('l_intfitsf'), compare numbers as
** floats. Otherwise, if 'f' is outside the range for integers, result
** is trivial. Otherwise, compare them as integers. (When 'i' has no
** float representation, either 'f' is "far away" from 'i' or 'f' has
** no precision left for a fractional part; either way, how 'f' is
** truncated is irrelevant.) When 'f' is NaN, comparisons must result
** in false.
*)
//static int LTintfloat (lua_Integer i, lua_Number f)
function LTintfloat(const i: lua_Integer; const f: lua_Number): Boolean;
begin
{$if declared(l_intfitsf)}
  if (not l_intfitsf(i)) then
  begin
    if (f >= -cast_num(LUA_MININTEGER)) then //* -minint == maxint + 1 */
      Exit(True)  //* f >= maxint + 1 > i */
    else if (f > cast_num(LUA_MININTEGER)) then //* minint < f <= maxint ? */
      Exit(i < lua_Integer(f))  //* compare them as integers */
    else  //* f <= minint <= i (or 'f' is NaN)  -->  not(i < f) */
      Exit(False);
  end;
{$endif}
  Result := luai_numlt(cast_num(i), f);  //* compare them as floats */
end;


(*
** Check whether integer 'i' is less than or equal to float 'f'.
** See comments on previous function.
*)
//static int LEintfloat (lua_Integer i, lua_Number f)
function LEintfloat(const i: lua_Integer; const f: lua_Number): Boolean;
begin
{$if declared(l_intfitsf)}
  if (not l_intfitsf(i)) then
  begin
    if (f >= -cast_num(LUA_MININTEGER)) then //* -minint == maxint + 1 */
      Exit(True)  //* f >= maxint + 1 > i */
    else if (f >= cast_num(LUA_MININTEGER)) then //* minint <= f <= maxint ? */
      Exit(i <= lua_Integer(f))  //* compare them as integers */
    else  //* f < minint <= i (or 'f' is NaN)  -->  not(i <= f) */
      Exit(False);
  end;
{$endif}
  Result := luai_numle(cast_num(i), f);  //* compare them as floats */
end;


(*
** Return 'l < r', for numbers.
*)
//static int LTnum (const TValue *l, const TValue *r)
function LTnum(const l, r: PTValue): Boolean;
var
  li: lua_Integer;
  lf: lua_Number;
begin
  if (ttisinteger(l)) then
  begin
    li := ivalue(l);
    if (ttisinteger(r)) then
      Result := li < ivalue(r)  //* both are integers */
    else  //* 'l' is int and 'r' is float */
      Result := LTintfloat(li, fltvalue(r));  //* l < r ? */
  end
  else
  begin
    lf := fltvalue(l);  //* 'l' must be float */
    if (ttisfloat(r)) then
      Result := luai_numlt(lf, fltvalue(r))  //* both are float */
    else if (luai_numisnan(lf)) then //* 'r' is int and 'l' is float */
      Result := False  //* NaN < i is always false */
    else  //* without NaN, (l < r)  <-->  not(r <= l) */
      Result := not LEintfloat(ivalue(r), lf);  //* not (r <= l) ? */
  end;
end;


(*
** Return 'l <= r', for numbers.
*)
//static int LEnum (const TValue *l, const TValue *r)
function LEnum(const l, r: PTValue): Boolean;
var
  li: lua_Integer;
  lf: lua_Number;
begin
  if (ttisinteger(l)) then
  begin
    li := ivalue(l);
    if (ttisinteger(r)) then
      Result := (li <= ivalue(r))  //* both are integers */
    else  //* 'l' is int and 'r' is float */
      Result := LEintfloat(li, fltvalue(r));  //* l <= r ? */
  end
  else
  begin
    lf := fltvalue(l);  //* 'l' must be float */
    if (ttisfloat(r)) then
      Result := luai_numle(lf, fltvalue(r))  //* both are float */
    else if (luai_numisnan(lf)) then //* 'r' is int and 'l' is float */
      Result := False  //*  NaN <= i is always false */
    else  //* without NaN, (l <= r)  <-->  not(r < l) */
      Result := not LTintfloat(ivalue(r), lf);  //* not (r < l) ? */
  end;
end;


(* macro used by 'luaV_concat' to ensure that element at 'o' is a string *)
//#define tostring(L,o)  \
//      (ttisstring(o) || (cvt2str(o) && (luaO_tostring(L, o), 1)))
function tostring(const L: Plua_State; const o: PTValue): Boolean;
begin
  if ttisstring(o) then
    Result := True
  else if cvt2str(o) then
  begin
   luaO_tostring(L, o);
   Result := True;
  end
  else Result := False;
end;

//#define isemptystr(o) (ttisshrstring(o) && tsvalue(o)->shrlen == 0)
function isemptystr(const o: PTValue): Boolean;
begin
  Result := ttisshrstring(o) and (tsvalue(o)^.shrlen = 0)
end;

(* copy strings in stack from top - n up to top - 1 to buffer *)
//static void copy2buff (StkId top, int n, char *buff)
procedure copy2buff(const top: StkId; n: Integer; const buff: PChar);
var
  tl, l: SizeUInt;
begin
  tl := 0;  //* size already copied */
  repeat
    l := vslen(top - n);  //* length of string being copied */
    memcpy(buff + tl, svalue(top - n), l * sizeof(char));
    tl := tl + l;
    dec(n);
  until (n <= 0);
end;


(*
** check whether cached closure in prototype 'p' may be reused, that is,
** whether there is a cached closure with the same upvalues needed by
** new closure to be created.
*)
//static LClosure *getcached (Proto *p, UpVal **encup, StkId base)
function getcached(const p: PProto; const encup: PPUpVal; const base: StkId): PLClosure;
var
  c: PLClosure;
  nup, i: Integer;
  uv: PUpvaldesc;
  v: PTValue;
begin
  c := p^.cache;
  if (c <> Nil) then  //* is there a cached closure? */
  begin
    nup := p^.sizeupvalues;
    uv := p^.upvalues;
    for i := 0 to nup-1 do  ///* check whether it has right upvalues */
    begin
      if uv[i].instack then
        v := base + uv[i].idx
      else
        v := encup[uv[i].idx]^.v;
      if (LClosure_upvalsN(c, i)^.v <> v) then
        Exit(Nil);  //* wrong upvalue; cannot reuse closure */
    end;
  end;
  Result := c;  //* return cached closure (or NULL if no cached closure) */
end;


(*
** create a new Lua closure, push it in the stack, and initialize
** its upvalues. Note that the closure is not cached if prototype is
** already black (which means that 'cache' was already cleared by the
** GC).
*)
//static void pushclosure (lua_State *L, Proto *p, UpVal **encup, StkId base,
//                         StkId ra)
procedure pushclosure(const L: Plua_State; const p: PProto; const encup: PPUpVal;
  const base, ra: StkId);
var
  nup, i: Integer;
  uv: PUpvaldesc;
  ncl: PLClosure;
begin
  nup := p^.sizeupvalues;
  uv := p^.upvalues;
  ncl := luaF_newLclosure(L, nup);
  ncl^.p := p;
  setclLvalue(L, ra, ncl);  //* anchor new closure in stack */
  for i := 0 to nup-1 do //* fill in its upvalues */
  begin
    if (uv[i].instack) then //* upvalue refers to local variable? */
      LClosure_upvals(ncl)[i] := luaF_findupval(L, base + uv[i].idx)
    else  //* get upvalue from enclosing function */
     LClosure_upvals(ncl)[i] := encup[uv[i].idx];
    inc(LClosure_upvalsN(ncl,i)^.refcount);
    //* new closure is white, so we do not need a barrier here */
  end;
  if not isblack(PGCObject(p)) then //* cache will not break GC invariant? */
    p^.cache := ncl;  //* save it on cache for reuse */
end;


function cvt2str(const o: PTValue): Boolean;
begin
  {$ifndef LUA_NOCVTN2S}
  Result := ttisnumber(o);
  {$else}
  Result := False;
  {$endif}
end;

function cvt2num(const o: PTValue): Boolean;
begin
  {$ifndef LUA_NOCVTS2N}
  Result := ttisstring(o);
  {$else}
  Result := False;
  {$endif}
end;

//#define tonumber(o,n) \
//      (ttisfloat(o) ? (*(n) = fltvalue(o), 1) : luaV_tonumber_(o,n))
function tonumber(const o: PTValue; out n: lua_Number): Boolean;
begin
  if ttisfloat(o) then
  begin
    n := fltvalue(o);
    Result := True;
  end
  else
    Result := luaV_tonumber_(o,n);
end;

//#define tointeger(o,i) \
//    (ttisinteger(o) ? (*(i) = ivalue(o), 1) : luaV_tointeger(o,i,LUA_FLOORN2I))
function tointeger(const o: PTValue; out i: lua_Integer): Boolean;
begin
  if ttisinteger(o) then
  begin
    i := ivalue(o);
    Result := True;
  end
  else
    Result := luaV_tointeger(o,i,LUA_FLOORN2I);
end;

function intop_add(const v1, v2: lua_Integer): lua_Integer;
begin
  Result := lua_Integer(lua_Unsigned(v1) + lua_Unsigned(v2))
end;

function intop_sub(const v1, v2: lua_Integer): lua_Integer;
begin
  Result := lua_Integer(lua_Unsigned(v1) - lua_Unsigned(v2))
end;

function intop_mul(const v1, v2: lua_Integer): lua_Integer;
begin
  Result := lua_Integer(lua_Unsigned(v1) * lua_Unsigned(v2))
end;

function intop_and(const v1, v2: lua_Integer): lua_Integer;
begin
  Result := lua_Integer(lua_Unsigned(v1) and lua_Unsigned(v2))
end;

function intop_or(const v1, v2: lua_Integer): lua_Integer;
begin
  Result := lua_Integer(lua_Unsigned(v1) or lua_Unsigned(v2))
end;

function intop_xor(const v1, v2: lua_Integer): lua_Integer;
begin
  Result := lua_Integer(lua_Unsigned(v1) xor lua_Unsigned(v2))
end;

function intop_shr(const v1, v2: lua_Integer): lua_Integer;
begin
  Result := lua_Integer(lua_Unsigned(v1) shr lua_Unsigned(v2))
end;

function intop_shl(const v1, v2: lua_Integer): lua_Integer;
begin
  Result := lua_Integer(lua_Unsigned(v1) shl lua_Unsigned(v2))
end;

//#define luaV_rawequalobj(t1,t2)               luaV_equalobj(NULL,t1,t2)
function luaV_rawequalobj(const t1, t2: PTValue): Boolean;
begin
  Result := luaV_equalobj(nil,t1,t2);
end;

// f = luaH_get //
function luaV_fastget_val(const L: Plua_State; const t: PTValue; const k: PTValue;
  out slot: PTValue): Boolean;
begin
  if not ttistable(t) then
  begin //* not a table; 'slot' is NULL and result is 0 */
    slot := nil;
    Result := False;
  end
  else
  begin //* else, do raw access */
    slot := luaH_get(hvalue(t), k);
    Result := not ttisnil(slot); //* result not nil? */
  end;
end;

// f = luaH_getint //
function luaV_fastget_int(const L: Plua_State; const t: PTValue; const k: lua_Integer;
  out slot: PTValue): Boolean;
begin
  if not ttistable(t) then
  begin //* not a table; 'slot' is NULL and result is 0 */
    slot := nil;
    Result := False;
  end
  else
  begin //* else, do raw access */
    slot := luaH_getint(hvalue(t), k);
    Result := not ttisnil(slot); //* result not nil? */
  end;
end;

// f = luaH_getstr //
function luaV_fastget_str(const L: Plua_State; const t: PTValue; const k: PTString;
  out slot: PTValue): Boolean;
begin
  if not ttistable(t) then
  begin //* not a table; 'slot' is NULL and result is 0 */
    slot := nil;
    Result := False;
  end
  else
  begin //* else, do raw access */
    slot := luaH_getstr(hvalue(t), k);
    Result := not ttisnil(slot); //* result not nil? */
  end;
end;

//#define luaV_gettable(L,t,k,v) { const TValue *slot; \
//  if (luaV_fastget(L,t,k,slot,luaH_get)) { setobj2s(L, v, slot); } \
//  else luaV_finishget(L,t,k,v,slot); }
procedure luaV_gettable(const L: Plua_State; const t: PTValue; const k, v: PTValue);
var
  slot: PTValue;
begin
  if luaV_fastget_val(L,t,k,slot) then
    setobj2s(L, v, slot)
  else
    luaV_finishget(L,t,k,v,slot);
end;

// f = luaH_get //
function luaV_fastset_val(const L: Plua_State; const t: PTValue; const k: PTValue; out
  slot: PTValue; const v: StkId): Boolean;
begin
  if not ttistable(t) then
  begin
    slot := nil;
    Result := False;
  end
  else
  begin
    slot := luaH_get(hvalue(t), k);
    if ttisnil(slot) then
      Result := False
    else
    begin
      luaC_barrierback(L, hvalue(t), v);
      setobj2t(L, slot, v);
      Result := True;
    end;
  end;
end;

function luaV_fastset_int(const L: Plua_State; const t: PTValue; const k: lua_Integer; out
  slot: PTValue; const v: StkId): Boolean;
begin
  if not ttistable(t) then
  begin
    slot := nil;
    Result := False;
  end
  else
  begin
    slot := luaH_getint(hvalue(t), k);
    if ttisnil(slot) then
      Result := False
    else
    begin
      luaC_barrierback(L, hvalue(t), v);
      setobj2t(L, slot, v);
      Result := True;
    end;
  end;
end;

function luaV_fastset_str(const L: Plua_State; const t: PTValue; const k: PTString; out
  slot: PTValue; const v: StkId): Boolean;
begin
  if not ttistable(t) then
  begin
    slot := nil;
    Result := False;
  end
  else
  begin
    slot := luaH_getstr(hvalue(t), k);
    if ttisnil(slot) then
      Result := False
    else
    begin
      luaC_barrierback(L, hvalue(t), v);
      setobj2t(L, slot, v);
      Result := True;
    end;
  end;
end;

//#define luaV_settable(L,t,k,v) { const TValue *slot; \
//  if (!luaV_fastset(L,t,k,slot,luaH_get,v)) \
//    luaV_finishset(L,t,k,v,slot); }
function luaV_settable(const L: Plua_State; const t: PTValue; const k: PTValue;
  const v: StkId): Boolean;
var
  slot: PTValue;
begin
  if not luaV_fastset_val(L,t,k,slot,v) then
    luaV_finishset(L,t,k,v,slot);
end;

(*
** Main operation for equality of Lua values; return 't1 == t2'.
** L == NULL means raw equality (no metamethods)
*)
function luaV_equalobj(const L: Plua_State; const t1, t2: PTValue): Boolean;
var
  tm: PTValue;
  i1, i2: lua_Integer;
begin
  if (ttype(t1) <> ttype(t2)) then //* not the same variant? */
  begin
    if (ttnov(t1) <> ttnov(t2)) or (ttnov(t1) <> LUA_TNUMBER) then
      Exit(False)  //* only numbers can be equal with different variants */
    else   //* two numbers with different variants */
    begin
      //* compare them as integers */
      Exit(tointeger(t1, i1) and tointeger(t2, i2) and (i1 = i2));
    end;
  end;
  //* values have same type and same variant */
  case (ttype(t1)) of
    LUA_TNIL: Exit(True);
    LUA_TNUMINT: Exit( (ivalue(t1) = ivalue(t2)) );
    LUA_TNUMFLT: Exit( luai_numeq(fltvalue(t1), fltvalue(t2)) );
    LUA_TBOOLEAN: Exit( bvalue(t1) = bvalue(t2) );  //* true must be 1 !! */
    LUA_TLIGHTUSERDATA: Exit( pvalue(t1) = pvalue(t2) );
    LUA_TLCF: Exit( fvalue(t1) = fvalue(t2) );
    LUA_TSHRSTR: Exit( eqshrstr(tsvalue(t1), tsvalue(t2)) );
    LUA_TLNGSTR: Exit( luaS_eqlngstr(tsvalue(t1), tsvalue(t2)) );
    LUA_TUSERDATA: begin
      if (uvalue(t1) = uvalue(t2)) then
        Exit(True)
      else if (L = Nil) then Exit(False);
      tm := fasttm(L, uvalue(t1)^.metatable, TM_EQ);
      if (tm = Nil) then
        tm := fasttm(L, uvalue(t2)^.metatable, TM_EQ);
      //* will try TM */
    end;
    LUA_TTABLE: begin
      if (hvalue(t1) = hvalue(t2)) then
        Exit(True)
      else if (L = Nil) then Exit(False);
      tm := fasttm(L, hvalue(t1)^.metatable, TM_EQ);
      if (tm = Nil) then
        tm := fasttm(L, hvalue(t2)^.metatable, TM_EQ);
      //* will try TM */
    end;
    else
      Exit( gcvalue(t1) = gcvalue(t2) );
  end;
  if (tm = Nil) then //* no TM? */
    Exit(False);  //* objects are different */
  luaT_callTM(L, tm, t1, t2, L^.top, 1);  //* call TM */
  Result := not l_isfalse(L^.top);
end;

(*
** Main operation less than; return 'l < r'.
*)
function luaV_lessthan(const L: Plua_State; const lv, rv: PTValue): Boolean;
var
  res: Integer;
begin
  if (ttisnumber(lv) and ttisnumber(rv)) then //* both operands are numbers? */
    Result := LTnum(lv, rv)
  else if (ttisstring(lv) and ttisstring(rv)) then //* both are strings? */
    Result := l_strcmp(tsvalue(lv), tsvalue(rv)) < 0
  else
  begin
    res := luaT_callorderTM(L, lv, rv, TM_LT);
    if (res < 0) then //* no metamethod? */
      luaG_ordererror(L, lv, rv);  //* error */
    Result := res <> 0;
  end;
end;

(*
** Main operation less than or equal to; return 'l <= r'. If it needs
** a metamethod and there is no '__le', try '__lt', based on
** l <= r iff !(r < l) (assuming a total order). If the metamethod
** yields during this substitution, the continuation has to know
** about it (to negate the result of r<l); bit CIST_LEQ in the call
** status keeps that information.
*)
function luaV_lessequal(const L: Plua_State; const lv, rv: PTValue): Boolean;
var
  res: Integer;
begin
  if (ttisnumber(lv) and ttisnumber(rv)) then //* both operands are numbers? */
    Result := LEnum(lv, rv)
  else if (ttisstring(lv) and ttisstring(rv)) then //* both are strings? */
    Result := l_strcmp(tsvalue(lv), tsvalue(rv)) <= 0
  else
  begin
    res := luaT_callorderTM(L, lv, rv, TM_LE);
    if (res >= 0) then //* try 'le' */
      Result := (res <> 0)
    else   //* try 'lt': */
    begin
      L^.ci^.callstatus := L^.ci^.callstatus or CIST_LEQ;  //* mark it is doing 'lt' for 'le' */
      res := luaT_callorderTM(L, rv, lv, TM_LT);
      L^.ci^.callstatus := L^.ci^.callstatus xor CIST_LEQ;  //* clear mark */
      if (res < 0) then
        luaG_ordererror(L, lv, rv);
      Result := (res = 0);  //* result is negated */
    end;
  end;
end;

(*
** Try to convert a value to a float. The float case is already handled
** by the macro 'tonumber'.
*)
function luaV_tonumber_(const obj: PTValue; out n: lua_Number): Boolean;
var
  v: TValue;
begin
  if (ttisinteger(obj)) then
  begin
    n := cast_num(ivalue(obj));
    Result := True;
  end
  else if cvt2num(obj) and  //* string convertible to number? */
          (luaO_str2num(svalue(obj), @v) = (vslen(obj) + 1)) then
  begin
    n := nvalue(@v);  //* convert result of 'luaO_str2num' to a float */
    Result := True;
  end
  else
    Result := False;  //* conversion failed */
end;

(*
** try to convert a value to an integer, rounding according to 'mode':
** mode == 0: accepts only integral values
** mode == 1: takes the floor of the number
** mode == 2: takes the ceil of the number
*)
function luaV_tointeger(obj: PTValue; out p: lua_Integer;
  const mode: Integer): Boolean;
label again;
var
  n, f: lua_Number;
  v: TValue;
begin
again:
  if (ttisfloat(obj)) then
  begin
    n := fltvalue(obj);
    f := l_floor(n);
    if (n <> f) then //* not an integral value? */
    begin
      if (mode = 0) then Exit(False)  //* fails if mode demands integral value */
      else if (mode > 1) then //* needs ceil? */
        f := f + 1;  //* convert floor to ceil (remember: n != f) */
    end;
    Exit( lua_numbertointeger(f, p) );
  end
  else if (ttisinteger(obj)) then
  begin
    p := ivalue(obj);
    Exit(True);
  end
  else if cvt2num(obj) and
          (luaO_str2num(svalue(obj), @v) = (vslen(obj) + 1)) then
  begin
    obj := @v;
    goto again;  //* convert result from 'luaO_str2num' to an integer */
  end;
  Result := False;  //* conversion failed */
end;

(*
** Finish the table access 'val = t[key]'.
** if 'slot' is NULL, 't' is not a table; otherwise, 'slot' points to
** t[k] entry (which must be nil).
*)
procedure luaV_finishget(const L: Plua_State; t: PTValue; const key: PTValue;
  const val: StkId; slot: PTValue);
var
  loop: Integer; //* counter to avoid infinite loops */
  tm: PTValue; //* metamethod */
begin
  for loop := 0 to MAXTAGLOOP-1 do
  begin
    if (slot = Nil) then  //* 't' is not a table? */
    begin
      lua_assert(not ttistable(t));
      tm := luaT_gettmbyobj(L, t, TM_INDEX);
      if (ttisnil(tm)) then
        luaG_typeerror(L, t, 'index');  //* no metamethod */
      //* else will try the metamethod */
    end
    else   //* 't' is a table */
    begin
      lua_assert(ttisnil(slot));
      tm := fasttm(L, hvalue(t)^.metatable, TM_INDEX);  //* table's metamethod */
      if (tm = Nil) then  //* no metamethod? */
      begin
        setnilvalue(val);  //* result is nil */
        Exit;
      end;
      //* else will try the metamethod */
    end;
    if (ttisfunction(tm)) then  //* is metamethod a function? */
    begin
      luaT_callTM(L, tm, t, key, val, 1);  //* call it */
      Exit;
    end;
    t := tm;  //* else try to access 'tm[key]' */
    if (luaV_fastget_val(L,t,key,slot)) then  //* fast track? */
    begin
      setobj2s(L, val, slot);  //* done */
      Exit;
    end;
    //* else repeat (tail call 'luaV_finishget') */
  end;
  luaG_runerror(L, '"__index" chain too long; possible loop');
end;

(*
** Finish a table assignment 't[key] = val'.
** If 'slot' is NULL, 't' is not a table.  Otherwise, 'slot' points
** to the entry 't[key]', or to 'luaO_nilobject' if there is no such
** entry.  (The value at 'slot' must be nil, otherwise 'luaV_fastset'
** would have done the job.)
*)
procedure luaV_finishset(const L: Plua_State; t: PTValue; const key: PTValue;
  const val: StkId; slot: PTValue);
var
  loop: Integer;  //* counter to avoid infinite loops */
  tm: PTValue; //* '__newindex' metamethod */
  h: PTable;
begin
  for loop := 0 to MAXTAGLOOP-1 do
  begin
    if (slot <> Nil) then  //* is 't' a table? */
    begin
      h := hvalue(t);  //* save 't' table */
      lua_assert(ttisnil(slot));  //* old value must be nil */
      tm := fasttm(L, h^.metatable, TM_NEWINDEX);  //* get metamethod */
      if (tm = Nil) then  //* no metamethod? */
      begin
        if (slot = luaO_nilobject) then //* no previous entry? */
          slot := luaH_newkey(L, h, key);  //* create one */
        //* no metamethod and (now) there is an entry with given key */
        setobj2t(L, slot, val);  //* set its new value */
        invalidateTMcache(h);
        luaC_barrierback(L, h, val);
        Exit;
      end;
      //* else will try the metamethod */
    end
    else  //* not a table; check metamethod */
    begin
      tm := luaT_gettmbyobj(L, t, TM_NEWINDEX);
      if (ttisnil(tm)) then
        luaG_typeerror(L, t, 'index');
    end;
    //* try the metamethod */
    if (ttisfunction(tm)) then
    begin
      luaT_callTM(L, tm, t, key, val, 0);
      Exit;
    end;
    t := tm;  //* else repeat assignment over 'tm' */
    if (luaV_fastset_val(L, t, key, slot, val)) then
      Exit;  //* done */
    //* else loop */
  end;
  luaG_runerror(L, '"__newindex" chain too long; possible loop');
end;

(*
** finish execution of an opcode interrupted by an yield
*)
procedure luaV_finishOp(const L: Plua_State);
var
  ci: PCallInfo;
  base: StkId;
  inst: Instruction;
  op: OpCode;
  res: Boolean;
  top: StkId;
  b, total: Integer;
begin
  ci := L^.ci;
  base := ci^.u.l_base;
  inst := (ci^.u.l_savedpc - 1)^;  //* interrupted instruction */
  op := GET_OPCODE(inst);
  case (op) of  //* finish its execution */
    OP_ADD, OP_SUB, OP_MUL, OP_DIV, OP_IDIV,
    OP_BAND, OP_BOR, OP_BXOR, OP_SHL, OP_SHR,
    OP_MOD, OP_POW,
    OP_UNM, OP_BNOT, OP_LEN,
    OP_GETTABUP, OP_GETTABLE, OP_SELF: begin
      dec(L^.top);
      setobjs2s(L, base + GETARG_A(inst), L^.top);
    end;
    OP_LE, OP_LT, OP_EQ: begin
      res := not l_isfalse(L^.top - 1);
      dec(L^.top);
      if (ci^.callstatus and CIST_LEQ) <> 0 then  //* "<=" using "<" instead? */
      begin
        lua_assert(op = OP_LE);
        ci^.callstatus := ci^.callstatus xor CIST_LEQ;  //* clear mark */
        res := not res;  //* negate result */
      end;
      lua_assert(GET_OPCODE(ci^.u.l_savedpc^) = OP_JMP);
      if (ord(res) <> GETARG_A(inst)) then //* condition failed? */
        Inc(ci^.u.l_savedpc);  //* skip jump instruction */
    end;
    OP_CONCAT: begin
      top := L^.top - 1;  //* top when 'luaT_trybinTM' was called */
      b := GETARG_B(inst);      //* first element to concatenate */
      total := cast_int(top - 1 - (base + b));  //* yet to concatenate */
      setobj2s(L, top - 2, top);  //* put TM result in proper position */
      if (total > 1) then  //* are there elements to concat? */
      begin
        L^.top := top - 1;  //* top is one after last element (at top-2) */
        luaV_concat(L, total);  //* concat them (may yield again) */
      end;
      //* move final result to final position */
      setobj2s(L, ci^.u.l_base + GETARG_A(inst), L^.top - 1);
      L^.top := ci^.top;  //* restore top */
    end;
    OP_TFORCALL: begin
      lua_assert(GET_OPCODE(ci^.u.l_savedpc^) = OP_TFORLOOP);
      L^.top := ci^.top;  //* correct top */
    end;
    OP_CALL: begin
      if (GETARG_C(inst) - 1) >= 0 then //* nresults >= 0? */
        L^.top := ci^.top;  //* adjust results */
    end;
    OP_TAILCALL, OP_SETTABUP, OP_SETTABLE:
      begin {} end;
    else lua_assert(0);
  end;
end;

(*
** Main operation for concatenation: concat 'total' values in the stack,
** from 'L->top - total' up to 'L->top - 1'.
*)
procedure luaV_concat(const L: Plua_State; total: Integer);
var
  top: StkId;
  n: Integer;
  tl, len: SizeUInt;
  ts: PTString;
  buff_: array[0..LUAI_MAXSHORTLEN-1] of char;
  buff: PChar;
begin
  lua_assert(total >= 2);
  repeat
    top := L^.top;
    n := 2;  //* number of elements handled in this pass (at least 2) */
    if (not (ttisstring(top-2) or cvt2str(top-2)) or not tostring(L, top-1)) then
      luaT_trybinTM(L, top-2, top-1, top-2, TM_CONCAT)
    else if (isemptystr(top - 1)) then //* second operand is empty? */
      tostring(L, top - 2)  //* result is first operand */
    else if (isemptystr(top - 2)) then  //* first operand is an empty string? */
      setobjs2s(L, top - 2, top - 1)  //* result is second op. */
    else
    begin
      //* at least two non-empty string values; get as many as possible */
      tl := vslen(top - 1);
      //* collect total length and number of strings */
      n := 1;
      while (n < total) and (tostring(L, top - n - 1)) do
      begin
        len := vslen(top - n - 1);
        if len >= ((MAX_SIZE div sizeof(char)) - tl) then
          luaG_runerror(L, 'string length overflow');
        tl := tl + len;
        inc(n);
      end;
      if (tl <= LUAI_MAXSHORTLEN) then  //* is result a short string? */
      begin
        buff := @buff_[0];
        copy2buff(top, n, buff);  //* copy strings to buffer */
        ts := luaS_newlstr(L, buff, tl);
      end
      else   //* long string; copy strings directly to final result */
      begin
        ts := luaS_createlngstrobj(L, tl);
        copy2buff(top, n, getstr(ts));
      end;
      setsvalue2s(L, top - n, ts);  //* create result */
    end;
    total := total - (n-1);  //* got 'n' strings to create 1 new */
    L^.top := L^.top - (n-1);  //* popped 'n' strings and pushed one */
  until (total <= 1);  //* repeat until only 1 result left */
end;

(*
** Integer division; return 'm // n', that is, floor(m/n).
** C division truncates its result (rounds towards zero).
** 'floor(q) == trunc(q)' when 'q >= 0' or when 'q' is integer,
** otherwise 'floor(q) == trunc(q) - 1'.
*)
function luaV_div(const L: Plua_State; const m, n: lua_Integer): lua_Integer;
begin
  if (l_castS2U(n) + 1) <= 1 then  //* special cases: -1 or 0 */
  begin
    if (n = 0) then
      luaG_runerror(L, 'attempt to divide by zero');
    Result := intop_sub(0, m);   //* n==-1; avoid overflow with 0x80000...//-1 */
  end
  else
  begin
    Result := m div n;  //* perform C division */
    if ((m xor n) < 0) and ((m mod n) <> 0) then //* 'm/n' would be negative non-integer? */
      Result := Result - 1;  //* correct result for different rounding */
  end;
end;

(*
** Integer modulus; return 'm % n'. (Assume that C '%' with
** negative operands follows C99 behavior. See previous comment
** about luaV_div.)
*)
function luaV_mod(const L: Plua_State; const m, n: lua_Integer): lua_Integer;
var
  r: lua_Integer;
begin
  if (l_castS2U(n) + 1) <= 1 then //* special cases: -1 or 0 */
  begin
    if (n = 0) then
      luaG_runerror(L, 'attempt to perform "n%%0"');
    Result := 0;   //* m % -1 == 0; avoid overflow with 0x80000...%-1 */
  end
  else
  begin
    Result := m mod n;
    if (Result <> 0) and ((m xor n) < 0) then //* 'm/n' would be non-integer negative? */
      Result := Result + n;  //* correct result for different rounding */
  end;
end;

(* number of bits in an integer *)
const
  NBITS = sizeof(lua_Integer) * CHAR_BIT;

(*
** Shift left operation. (Shift right just negates 'y'.)
*)
function luaV_shiftl(const x, y: lua_Integer): lua_Integer;
begin
  if (y < 0) then  //* shift right? */
  begin
    if (y <= -NBITS) then Result := 0
    else Result := intop_shr(x, -y);
  end
  else   //* shift left */
  begin
    if (y >= NBITS) then Result := 0
    else Result := intop_shl(x, y);
  end;
end;

(*
** Main operation 'ra' = #rb'.
*)
procedure luaV_objlen(const L: Plua_State; const ra: StkId; const rb: PTValue);
var
  tm: PTValue;
  h: PTable;
begin
  case (ttype(rb)) of
    LUA_TTABLE: begin
      h := hvalue(rb);
      tm := fasttm(L, h^.metatable, TM_LEN);
      //if (tm) break;  //* metamethod? break switch to call it */
      if tm = nil then
      begin
        setivalue(ra, luaH_getn(h));  //* else primitive len */
        Exit;
      end;
    end;
    LUA_TSHRSTR: begin
      setivalue(ra, tsvalue(rb)^.shrlen);
      Exit;
    end;
    LUA_TLNGSTR: begin
      setivalue(ra, tsvalue(rb)^.u_lnglen);
      Exit;
    end;
    else begin  //* try metamethod */
      tm := luaT_gettmbyobj(L, rb, TM_LEN);
      if (ttisnil(tm)) then //* no metamethod? */
        luaG_typeerror(L, rb, 'get length of');
    end;
  end;
  luaT_callTM(L, tm, rb, rb, ra, 1);
end;

(*
** ===================================================================
** Function 'luaV_execute': main interpreter loop
** ===================================================================
*)

procedure luaV_execute(const L: Plua_State);
label
  newframe, l_tforloop;
type
  { union for temp values of simple types or pointers }
  temp_simple_u_ = record case Byte of
    1:(uv: PUpVal);
    2:(t: PTable);
    3:(key: PTString);
    4:(m: lua_Number);
    5:(res: Boolean);
    6:(nresults: Integer);
    7:(aux: Integer);
    8:(stopnow: Boolean);
    9:(cb: StkId);
   10:(last: Cardinal);
   11:(h: PTable);
   12:(p: PProto);
   13:(ncl: PLClosure);
   14:(n: Integer);
   15:(j: Integer);
  end;
var
  ci: PCallInfo;
  cl: PLClosure;
  k: PTValue;
  base: StkId;
  i: Instruction;
  ra, rb, rc, upval, slot: StkId;
  a, b, c: Integer;

  tmp, tmp2: temp_simple_u_;

  nb, nc: lua_Number;
  ib, ic: lua_Integer;

  (*
  ** some macros for common tasks in 'luaV_execute'
  *)

  //#define RA_(i) (base+GETARG_A(i))
  function RA_(): StkId; inline;
  begin
    Result := base + GETARG_A(i);
  end;
  //#define RB_(i) check_exp(getBMode(GET_OPCODE(i)) == OpArgR, base+GETARG_B(i))
  function RB_(): StkId; inline;
  begin
    lua_assert(getBMode(GET_OPCODE(i)) = OpArgR);
    Result := base + GETARG_B(i);
  end;
  //#define RC_(i) check_exp(getCMode(GET_OPCODE(i)) == OpArgR, base+GETARG_C(i))
  function RC_(): StkId; inline;
  begin
    lua_assert(getCMode(GET_OPCODE(i)) = OpArgR);
    Result := base + GETARG_C(i);
  end;
  //#define RKB(i)        check_exp(getBMode(GET_OPCODE(i)) == OpArgK, \
  //      ISK(GETARG_B(i)) ? k+INDEXK(GETARG_B(i)) : base+GETARG_B(i))
  function RKB(): StkId; inline;
  begin
    lua_assert(getBMode(GET_OPCODE(i)) = OpArgK);
    if ISK(GETARG_B(i)) then
      Result := k + INDEXK(GETARG_B(i))
    else
      Result := base + GETARG_B(i);
  end;
  //#define RKC(i)        check_exp(getCMode(GET_OPCODE(i)) == OpArgK, \
  //      ISK(GETARG_C(i)) ? k+INDEXK(GETARG_C(i)) : base+GETARG_C(i))
  function RKC(): StkId; inline;
  begin
    lua_assert(getCMode(GET_OPCODE(i)) = OpArgR);
    if ISK(GETARG_C(i)) then
      Result := k + INDEXK(GETARG_C(i))
    else
      Result := base + GETARG_C(i);
  end;


  (* execute a jump instruction *)
  //#define dojump(ci,i,e) \
  //  { int a = GETARG_A(i); \
  //    if (a != 0) luaF_close(L, ci^.u.l.base + a - 1); \
  //    ci^.u.l.savedpc += GETARG_sBx(i) + e; }
  procedure dojump({dummy}); begin end;

  (* for test instructions, execute the jump instruction that follows it *)
  //#define donextjump(ci)        { i = *ci^.u.l.savedpc; dojump(ci, i, 1); }
  procedure donextjump();
  var
    a: Integer;
  begin
    i := ci^.u.l_savedpc^;
    a := GETARG_A(i);
    if (a <> 0) then luaF_close(L, ci^.u.l_base + a - 1);
    ci^.u.l_savedpc := ci^.u.l_savedpc + (GETARG_sBx(i) + 1);
  end;

  //#define Protect(x)    { {x;}; base = ci^.u.l.base; }
  procedure Protect(); inline;
  begin
    base := ci^.u.l_base;
  end;

  //#define checkGC(L,c)  \
  //      { luaC_condGC(L, L^.top = (c),  /* limit of live values */ \
  //                         Protect(L^.top = ci^.top));  /* restore top */ \
  //           luai_threadyield(L); }
  procedure checkGC(const c: StkId); inline;
  begin
    if (L^.l_G^.GCdebt > 0) then
    begin
      L^.top := c; //* limit of live values */
      luaC_step(L);
      L^.top := ci^.top; //* restore top */
      base := ci^.u.l_base; //Protect();
    end;
    {$if defined(HARDMEMTESTS)}
    if (L^.l_G^.gcrunning <> 0) then
    begin
      L^.top := c; //* limit of live values */
      luaC_fullgc(L, False);
      L^.top := ci^.top; //* restore top */
      base := ci^.u.l_base; //Protect();
    end;
    {$endif}
    luai_threadyield(L);
  end;

  (* fetch an instruction and prepare its execution *)
  //#define vmfetch()     { \
  //  i = *(ci^.u.l.savedpc++); \
  //  if (L^.hookmask & (LUA_MASKLINE | LUA_MASKCOUNT)) \
  //    Protect(luaG_traceexec(L)); \
  //  ra = RA_(i); /* WARNING: any stack reallocation invalidates 'ra' */ \
  //  lua_assert(base == ci^.u.l.base); \
  //  lua_assert(base <= L^.top && L^.top < L^.stack + L^.stacksize); \
  //}
  procedure vmfetch(); inline;
  begin
    i := (ci^.u.l_savedpc)^;
    inc(ci^.u.l_savedpc);
    if (L^.hookmask and (LUA_MASKLINE or LUA_MASKCOUNT)) then
    begin
      luaG_traceexec(L);
      base := ci^.u.l_base; //Protect();
    end;
    ra := RA_(); //* WARNING: any stack reallocation invalidates 'ra' */
    lua_assert(base = ci^.u.l_base);
    lua_assert((base <= L^.top) and (L^.top < (L^.stack + L^.stacksize)));
  end;


  (*
  ** copy of 'luaV_gettable', but protecting the call to potential
  ** metamethod (which can reallocate the stack)
  *)
  //#define gettableProtected(L,t,k,v)  { const TValue *slot; \
  //  if (luaV_fastget(L,t,k,slot,luaH_get)) { setobj2s(L, v, slot); } \
  //  else Protect(luaV_finishget(L,t,k,v,slot)); }
  procedure gettableProtected({dummy});begin end;

  (* same for 'luaV_settable' *)
  //#define settableProtected(L,t,k,v) { const TValue *slot; \
  //  if (!luaV_fastset(L,t,k,slot,luaH_get,v)) \
  //    Protect(luaV_finishset(L,t,k,v,slot)); }
  procedure settableProtected({dummy}); begin end;

  procedure tail_call_prep();
  var
    nci, oci: PCallInfo;
    nfunc, ofunc, lim: StkId;
  begin
    //* tail call: put called frame (n) in place of caller one (o) */
    nci := L^.ci;  //* called frame */
    oci := nci^.previous;  //* caller frame */
    nfunc := nci^.func;  //* called function */
    ofunc := oci^.func;  //* caller function */
    //* last stack slot filled by 'precall' */
    lim := nci^.u.l_base + getproto(nfunc)^.numparams;
    //* close all upvalues from previous call */
    if (cl^.p^.sizep > 0) then luaF_close(L, oci^.u.l_base);
    //* move new frame into old one */
    tmp.aux := 0;
    while (nfunc + tmp.aux) < lim do
    begin
      setobjs2s(L, ofunc + tmp.aux, nfunc + tmp.aux);
      inc(tmp.aux);
    end;
    oci^.u.l_base := ofunc + (nci^.u.l_base - nfunc);  //* correct base */
    L^.top := ofunc + (L^.top - nfunc);  //* correct top */
    oci^.top := L^.top;
    oci^.u.l_savedpc := nci^.u.l_savedpc;
    oci^.callstatus := oci^.callstatus or CIST_TAIL;  //* function was tail called */
    L^.ci := oci;  //* remove new frame */
    ci := L^.ci;
    lua_assert(L^.top = (oci^.u.l_base + getproto(ofunc)^.maxstacksize));
  end;

  procedure for_loop_int();
  var
    step, idx, limit: lua_Integer;
  begin
    step := ivalue(ra + 2);
    idx := intop_add(ivalue(ra), step); //* increment index */
    limit := ivalue(ra + 1);
    if (0 < step) then
      tmp.res := (idx <= limit)
    else tmp.res := (limit <= idx);
    if tmp.res then
    begin
      ci^.u.l_savedpc := ci^.u.l_savedpc + GETARG_sBx(i);  //* jump back */
      chgivalue(ra, idx);  //* update internal index... */
      setivalue(ra + 3, idx);  //* ...and external index */
    end;
  end;

  procedure for_loop_num();
  var
    step, idx, limit: lua_Number;
  begin
    step := fltvalue(ra + 2);
    idx := luai_numadd(L, fltvalue(ra), step); //* inc. index */
    limit := fltvalue(ra + 1);
    if luai_numlt(0, step) then
      tmp.res := luai_numle(idx, limit)
    else tmp.res := luai_numle(limit, idx);
    if (tmp.res) then
    begin
      ci^.u.l_savedpc := ci^.u.l_savedpc + GETARG_sBx(i);  //* jump back */
      chgfltvalue(ra, idx);  //* update internal index... */
      setfltvalue(ra + 3, idx);  //* ...and external index */
    end;
  end;

  procedure for_prep_();
  var
    init, plimit, pstep: PTValue;
    ilimit, initv: lua_Integer;
    ninit, nlimit, nstep: lua_Number;
  begin
    init := ra;
    plimit := ra + 1;
    pstep := ra + 2;
    if (ttisinteger(init) and ttisinteger(pstep) and
        forlimit(plimit, ilimit, ivalue(pstep), tmp.stopnow)) then
    begin
      //* all values are integer */
      if tmp.stopnow then
        initv := 0
      else initv := ivalue(init);
      setivalue(plimit, ilimit);
      setivalue(init, intop_sub(initv, ivalue(pstep)));
    end
    else   //* try making all values floats */
    begin
      if (not tonumber(plimit, nlimit)) then
        luaG_runerror(L, '"for" limit must be a number');
      setfltvalue(plimit, nlimit);
      if (not tonumber(pstep, nstep)) then
        luaG_runerror(L, '"for" step must be a number');
      setfltvalue(pstep, nstep);
      if (not tonumber(init, ninit)) then
        luaG_runerror(L, '"for" initial value must be a number');
      setfltvalue(init, luai_numsub(L, ninit, nstep));
    end;
    ci^.u.l_savedpc := ci^.u.l_savedpc + GETARG_sBx(i);
  end;

begin
  ci := L^.ci;
  ci^.callstatus := ci^.callstatus or CIST_FRESH;  //* fresh invocation of 'luaV_execute" */
newframe:  //* reentry point when frame changes (call/return) */
  lua_assert(ci = L^.ci);
  cl := clLvalue(ci^.func);  //* local reference to function's closure */
  k := cl^.p^.k;  //* local reference to function's constant table */
  base := ci^.u.l_base;  //* local copy of function's base */
  //* main loop of interpreter */
  while true do
  begin
    vmfetch();
    case (GET_OPCODE(i)) of
      OP_MOVE:
        setobjs2s(L, ra, RB_());
      OP_LOADK: begin
        rb := k + GETARG_Bx(i);
        setobj2s(L, ra, rb);
      end;
      OP_LOADKX: begin
        lua_assert(GET_OPCODE(ci^.u.l_savedpc^) = OP_EXTRAARG);
        rb := k + GETARG_Ax(ci^.u.l_savedpc^);
        inc(ci^.u.l_savedpc);
        setobj2s(L, ra, rb);
      end;
      OP_LOADBOOL: begin
        setbvalue(ra, GETARG_B(i));
        if (GETARG_C(i) <> 0) then inc(ci^.u.l_savedpc);  //* skip next instruction (if C) */
      end;
      OP_LOADNIL: begin
        b := GETARG_B(i);
        repeat
          setnilvalue(ra);
          inc(ra);
          if b = 0 then Break;
          dec(b);
        until false;
      end;
      OP_GETUPVAL: begin
        b := GETARG_B(i);
        setobj2s(L, ra, LClosure_upvalsN(cl, b)^.v);
      end;
      OP_GETTABUP: begin
        upval := LClosure_upvalsN(cl, GETARG_B(i))^.v;
        rc := RKC();
        if (luaV_fastget_val(L,upval,rc,slot)) then
          setobj2s(L, ra, slot)
        else begin
          luaV_finishget(L,upval,rc,ra,slot);
          Protect();
        end;
      end;
      OP_GETTABLE: begin
        rb := RB_();
        rc := RKC();
        if (luaV_fastget_val(L,rb,rc,slot)) then
          setobj2s(L, ra, slot)
        else begin
          luaV_finishget(L,rb,rc,ra,slot);
          Protect();
        end;
      end;
      OP_SETTABUP: begin
        upval := LClosure_upvalsN(cl,GETARG_A(i))^.v;
        rb := RKB();
        rc := RKC();
        if (not luaV_fastset_val(L,upval,rb,slot,rc)) then
        begin
          luaV_finishset(L,upval,rb,rc,slot);
          Protect();
        end;
      end;
      OP_SETUPVAL: begin
        tmp.uv := LClosure_upvalsN(cl, GETARG_B(i));
        setobj(L, tmp.uv^.v, ra);
        luaC_upvalbarrier(L, tmp.uv);
      end;
      OP_SETTABLE: begin
        rb := RKB();
        rc := RKC();
        if (not luaV_fastset_val(L,ra,rb,slot,rc)) then
        begin
          luaV_finishset(L,ra,rb,rc,slot);
          Protect();
        end;
      end;
      OP_NEWTABLE: begin
        b := GETARG_B(i);
        c := GETARG_C(i);
        tmp.t := luaH_new(L);
        sethvalue(L, ra, tmp.t);
        if (b <> 0) or (c <> 0) then
          luaH_resize(L, tmp.t, luaO_fb2int(b), luaO_fb2int(c));
        checkGC(ra + 1);
      end;
      OP_SELF: begin
        //const TValue *aux; // reusing 'slot' var
        rb := RB_();
        rc := RKC();
        tmp.key := tsvalue(rc);  //* key must be a string */
        setobjs2s(L, ra + 1, rb);
        if (luaV_fastget_str(L, rb, tmp.key, slot)) then
          setobj2s(L, ra, slot)
        else
        begin
          luaV_finishget(L, rb, rc, ra, slot);
          Protect();
        end;
      end;
      OP_ADD: begin
        rb := RKB();
        rc := RKC();
        if (ttisinteger(rb) and ttisinteger(rc)) then
        begin
          ib := ivalue(rb); ic := ivalue(rc);
          setivalue(ra, intop_add(ib, ic));
        end
        else if (tonumber(rb, nb) and tonumber(rc, nc)) then
          setfltvalue(ra, luai_numadd(L, nb, nc))
        else
        begin
          luaT_trybinTM(L, rb, rc, ra, TM_ADD);
          Protect();
        end;
      end;
      OP_SUB: begin
        rb := RKB();
        rc := RKC();
        if (ttisinteger(rb) and ttisinteger(rc)) then
        begin
          ib := ivalue(rb); ic := ivalue(rc);
          setivalue(ra, intop_sub(ib, ic));
        end
        else if (tonumber(rb, nb) and tonumber(rc, nc)) then
          setfltvalue(ra, luai_numsub(L, nb, nc))
        else
        begin
          luaT_trybinTM(L, rb, rc, ra, TM_SUB);
          Protect();
        end;
      end;
      OP_MUL: begin
        rb := RKB();
        rc := RKC();
        if (ttisinteger(rb) and ttisinteger(rc)) then
        begin
          ib := ivalue(rb); ic := ivalue(rc);
          setivalue(ra, intop_mul(ib, ic));
        end
        else if (tonumber(rb, nb) and tonumber(rc, nc)) then
          setfltvalue(ra, luai_nummul(L, nb, nc))
        else
        begin
          luaT_trybinTM(L, rb, rc, ra, TM_MUL);
          Protect();
        end;
      end;
      OP_DIV: begin  //* float division (always with floats) */
        rb := RKB();
        rc := RKC();
        if (tonumber(rb, nb) and tonumber(rc, nc)) then
          setfltvalue(ra, luai_numdiv(L, nb, nc))
        else
        begin
          luaT_trybinTM(L, rb, rc, ra, TM_DIV);
          Protect();
        end;
      end;
      OP_BAND: begin
        rb := RKB();
        rc := RKC();
        if (tointeger(rb, ib) and tointeger(rc, ic)) then
          setivalue(ra, intop_and(ib, ic))
        else
        begin
          luaT_trybinTM(L, rb, rc, ra, TM_BAND);
          Protect();
        end;
      end;
      OP_BOR: begin
        rb := RKB();
        rc := RKC();
        if (tointeger(rb, ib) and tointeger(rc, ic)) then
          setivalue(ra, intop_or(ib, ic))
        else
        begin
          luaT_trybinTM(L, rb, rc, ra, TM_BOR);
          Protect();
        end;
      end;
      OP_BXOR: begin
        rb := RKB();
        rc := RKC();
        if (tointeger(rb, ib) and tointeger(rc, ic)) then
          setivalue(ra, intop_xor(ib, ic))
        else
        begin
          luaT_trybinTM(L, rb, rc, ra, TM_BXOR);
          Protect();
        end;
      end;
      OP_SHL: begin
        rb := RKB();
        rc := RKC();
        if (tointeger(rb, ib) and tointeger(rc, ic)) then
          setivalue(ra, luaV_shiftl(ib, ic))
        else
        begin
          luaT_trybinTM(L, rb, rc, ra, TM_SHL);
          Protect();
        end;
      end;
      OP_SHR: begin
        rb := RKB();
        rc := RKC();
        if (tointeger(rb, ib) and tointeger(rc, ic)) then
          setivalue(ra, luaV_shiftl(ib, -ic))
        else
        begin
          luaT_trybinTM(L, rb, rc, ra, TM_SHR);
          Protect();
        end;
      end;
      OP_MOD: begin
        rb := RKB();
        rc := RKC();
        if (ttisinteger(rb) and ttisinteger(rc)) then
        begin
          ib := ivalue(rb); ic := ivalue(rc);
          setivalue(ra, luaV_mod(L, ib, ic));
        end
        else if (tonumber(rb, nb) and tonumber(rc, nc)) then
        begin
          luai_nummod(L, nb, nc, tmp.m);
          setfltvalue(ra, tmp.m);
        end
        else
        begin
          luaT_trybinTM(L, rb, rc, ra, TM_MOD);
          Protect();
        end;
      end;
      OP_IDIV: begin  //* floor division */
        rb := RKB();
        rc := RKC();
        if (ttisinteger(rb) and ttisinteger(rc)) then
        begin
          ib := ivalue(rb); ic := ivalue(rc);
          setivalue(ra, luaV_div(L, ib, ic));
        end
        else if (tonumber(rb, nb) and tonumber(rc, nc)) then
          setfltvalue(ra, luai_numidiv(L, nb, nc))
        else
        begin
          luaT_trybinTM(L, rb, rc, ra, TM_IDIV);
          Protect();
        end;
      end;
      OP_POW: begin
        rb := RKB();
        rc := RKC();
        if (tonumber(rb, nb) and tonumber(rc, nc)) then
          setfltvalue(ra, luai_numpow(L, nb, nc))
        else
        begin
          luaT_trybinTM(L, rb, rc, ra, TM_POW);
          Protect();
        end;
      end;
      OP_UNM: begin
        rb := RB_();
        if (ttisinteger(rb)) then
        begin
          ib := ivalue(rb);
          setivalue(ra, intop_sub(0, ib));
        end
        else if (tonumber(rb, nb)) then
          setfltvalue(ra, luai_numunm(L, nb))
        else
        begin
          luaT_trybinTM(L, rb, rb, ra, TM_UNM);
          Protect();
        end;
      end;
      OP_BNOT: begin
        rb := RB_();
        if (tointeger(rb, ib)) then
          setivalue(ra, intop_xor(not l_castS2U(0), ib))
        else
        begin
          luaT_trybinTM(L, rb, rb, ra, TM_BNOT);
          Protect();
        end;
      end;
      OP_NOT: begin
        rb := RB_();
        tmp.res := l_isfalse(rb);  //* next assignment may change this value */
        setbvalue(ra, ord(tmp.res));
      end;
      OP_LEN: begin
        luaV_objlen(L, ra, RB_());
        Protect();
      end;
      OP_CONCAT: begin
        b := GETARG_B(i);
        c := GETARG_C(i);
        L^.top := base + c + 1;  //* mark the end of concat operands */
        luaV_concat(L, c - b + 1);
        Protect();
        ra := RA_();  //* 'luaV_concat' may invoke TMs and move the stack */
        rb := base + b;
        setobjs2s(L, ra, rb);
        if ra >= rb then
          checkGC(ra + 1)
        else checkGC(rb);
        L^.top := ci^.top;  //* restore top */
      end;
      OP_JMP: begin
        //dojump(ci, i, 0);
        a := GETARG_A(i);
        if (a <> 0) then luaF_close(L, ci^.u.l_base + a - 1);
        ci^.u.l_savedpc := ci^.u.l_savedpc + GETARG_sBx(i);
      end;
      OP_EQ: begin
        rb := RKB();
        rc := RKC();
        if (ord(luaV_equalobj(L, rb, rc)) <> GETARG_A(i)) then
          inc(ci^.u.l_savedpc)
        else
          donextjump();
        Protect();
      end;
      OP_LT: begin
        if (ord(luaV_lessthan(L, RKB(), RKC())) <> GETARG_A(i)) then
          inc(ci^.u.l_savedpc)
        else
          donextjump();
        Protect();
      end;
      OP_LE: begin
        if (ord(luaV_lessequal(L, RKB(), RKC())) <> GETARG_A(i)) then
          inc(ci^.u.l_savedpc)
        else
          donextjump();
        Protect();
      end;
      OP_TEST: begin
        if GETARG_C(i) <> 0 then
          tmp.res := l_isfalse(ra)
        else tmp.res := not l_isfalse(ra);
        if tmp.res then
          inc(ci^.u.l_savedpc)
        else
          donextjump();
      end;
      OP_TESTSET: begin
        rb := RB_();
        if GETARG_C(i) <> 0 then
          tmp.res := l_isfalse(ra)
        else tmp.res := not l_isfalse(ra);
        if tmp.res then
          inc(ci^.u.l_savedpc)
        else
        begin
          setobjs2s(L, ra, rb);
          donextjump();
        end;
      end;
      OP_CALL: begin
        b := GETARG_B(i);
        tmp.nresults := GETARG_C(i) - 1;
        if (b <> 0) then L^.top := ra+b;  //* else previous instruction set top */
        if (luaD_precall(L, ra, tmp.nresults)) then  //* C function? */
        begin
          if (tmp.nresults >= 0) then
            L^.top := ci^.top;  //* adjust results */
          Protect();  //* update 'base' */
        end
        else   //* Lua function */
        begin
          ci := L^.ci;
          goto newframe;  //* restart luaV_execute over new Lua function */
        end;
      end;
      OP_TAILCALL: begin
        b := GETARG_B(i);
        if (b <> 0) then L^.top := ra+b;  //* else previous instruction set top */
        lua_assert((GETARG_C(i) - 1) = LUA_MULTRET);
        if (luaD_precall(L, ra, LUA_MULTRET)) then  //* C function? */
          Protect()  //* update 'base' */
        else
        begin
          tail_call_prep();
          goto newframe;  //* restart luaV_execute over new Lua function */
        end;
      end;
      OP_RETURN: begin
        b := GETARG_B(i);
        if (cl^.p^.sizep > 0) then luaF_close(L, base);
        if b <> 0 then
          tmp.nresults := b - 1
        else tmp.nresults := cast_int(L^.top - ra);
        b := ord(luaD_poscall(L, ci, ra, tmp.nresults));
        if (ci^.callstatus and CIST_FRESH) <> 0 then //* local 'ci' still from callee */
          Exit  //* external invocation: return */
        else   //* invocation via reentry: continue execution */
        begin
          ci := L^.ci;
          if (b <> 0) then L^.top := ci^.top;
          lua_assert(isLua(ci));
          lua_assert(GET_OPCODE((ci^.u.l_savedpc - 1)^) = OP_CALL);
          goto newframe;  //* restart luaV_execute over new Lua function */
        end;
      end;
      OP_FORLOOP: begin
        if (ttisinteger(ra)) then  //* integer loop? */
          for_loop_int()
        else   //* floating loop */
          for_loop_num();
      end;
      OP_FORPREP: begin
        for_prep_();
      end;
      OP_TFORCALL: begin
        tmp.cb := ra + 3;  //* call base */
        setobjs2s(L, tmp.cb+2, ra+2);
        setobjs2s(L, tmp.cb+1, ra+1);
        setobjs2s(L, tmp.cb, ra);
        L^.top := tmp.cb + 3;  //* func. + 2 args (state and index) */
        luaD_call(L, tmp.cb, GETARG_C(i));
        Protect();
        L^.top := ci^.top;
        i := (ci^.u.l_savedpc)^;  //* go to next instruction */
        inc(ci^.u.l_savedpc);
        ra := RA_();
        lua_assert(GET_OPCODE(i) = OP_TFORLOOP);
        goto l_tforloop;
      end;
      OP_TFORLOOP: begin
        l_tforloop:
        if (not ttisnil(ra + 1)) then  //* continue loop? */
        begin
          setobjs2s(L, ra, ra + 1);  //* save control variable */
          ci^.u.l_savedpc := ci^.u.l_savedpc + GETARG_sBx(i);  //* jump back */
        end;
      end;
      OP_SETLIST: begin
        b := GETARG_B(i); // renamed 'n' -> 'b' to reuse b
        c := GETARG_C(i);
        // to not mix which tmp to use
        //tmp.last;
        //tmp2.h;
        if (b = 0) then b := cast_int(L^.top - ra) - 1;
        if (c = 0) then
        begin
          lua_assert(GET_OPCODE(ci^.u.l_savedpc^) = OP_EXTRAARG);
          c := GETARG_Ax(ci^.u.l_savedpc^);
          inc(ci^.u.l_savedpc);
        end;
        tmp2.h := hvalue(ra);
        tmp.last := ((c-1)*LFIELDS_PER_FLUSH) + b;
        if (tmp.last > tmp2.h^.sizearray) then //* needs more space? */
          luaH_resizearray(L, tmp2.h, tmp.last);  //* preallocate it at once */
        while (b > 0) do
        begin
          slot := ra+b; // renamed 'val' -> 'slot' to reuse slot
          luaH_setint(L, tmp2.h, tmp.last, slot);
          dec(tmp.last);
          luaC_barrierback(L, tmp2.h, slot);
          dec(b);
        end;
        L^.top := ci^.top;  //* correct top (in case of previous open call) */
      end;
      OP_CLOSURE: begin
        tmp.p := cl^.p^.p[GETARG_Bx(i)];
        tmp2.ncl := getcached(tmp.p, @cl^.upvals_0, base);  //* cached closure */
        if (tmp2.ncl = Nil) then //* no match? */
          pushclosure(L, tmp.p, @cl^.upvals_0, base, ra)  //* create a new one */
        else
          setclLvalue(L, ra, tmp2.ncl);  //* push cashed closure */
        checkGC(ra + 1);
      end;
      OP_VARARG: begin
        b := GETARG_B(i) - 1;  //* required results */
        //tmp.j; // to not mix which tmp to use
        tmp2.n := cast_int(base - ci^.func) - cl^.p^.numparams - 1;
        if (tmp2.n < 0) then //* less arguments than parameters? */
          tmp2.n := 0;  //* no vararg arguments */
        if (b < 0) then  //* B == 0? */
        begin
          b := tmp2.n;  //* get all var. arguments */
          luaD_checkstack(L, tmp2.n);
          Protect();
          ra := RA_();  //* previous call may change the stack */
          L^.top := ra + tmp2.n;
        end;
        tmp.j := 0;
        while (tmp.j < b) and (tmp.j < tmp2.n) do
        begin
          setobjs2s(L, ra + tmp.j, base - tmp2.n + tmp.j);
          inc(tmp.j);
        end;
        while (tmp.j < b) do //* complete required results with nil */
        begin
          setnilvalue(ra + tmp.j);
          inc(tmp.j);
        end;
      end;
      OP_EXTRAARG: begin
        lua_assert(0);
      end;
    end;
  end;
end;

(* =================================================================== *)

end.

