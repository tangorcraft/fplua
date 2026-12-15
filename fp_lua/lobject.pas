unit lobject;
(*
** Type definitions for Lua objects
** Some types are defined in fplua_types.pas
** See Copyright Notice in lua.h
*)
{$i defines.inc}

interface

uses
  fplua_types, fplua_common;

(*
** Extra tags for non-values
*)
const
  LUA_TPROTO   = LUA_NUMTAGS;             //* function prototypes */
  LUA_TDEADKEY = (LUA_NUMTAGS+1);         //* removed keys in tables */

(*
** number of all possible tags (including LUA_TNONE but excluding DEADKEY)
*)
const
  LUA_TOTALTAGS  = (LUA_TPROTO + 2);


(*
** tags for Tagged Values have the following use of bits:
** bits 0-3: actual tag (a LUA_T* value)
** bits 4-5: variant bits
** bit 6: whether value is collectable
*)


(*
** LUA_TFUNCTION variants:
** 0 - Lua function
** 1 - light C function
** 2 - regular C function (closure)
*)

(* Variant tags for functions *)
const
  LUA_TLCL       = (LUA_TFUNCTION or (0 shl 4));  //* Lua closure */
  LUA_TLCF       = (LUA_TFUNCTION or (1 shl 4));  //* light C function */
  LUA_TCCL       = (LUA_TFUNCTION or (2 shl 4));  //* C closure */


(* Variant tags for strings *)
const
  LUA_TSHRSTR    = (LUA_TSTRING or (0 shl 4));  //* short strings */
  LUA_TLNGSTR    = (LUA_TSTRING or (1 shl 4));  //* long strings */


(* Variant tags for numbers *)
const
  LUA_TNUMFLT    = (LUA_TNUMBER or (0 shl 4));  //* float numbers */
  LUA_TNUMINT    = (LUA_TNUMBER or (1 shl 4));  //* integer numbers */


(* Bit mark for collectable types *)
const
  BIT_ISCOLLECTABLE     = (1 shl 6);

(* mark a tag as collectable *)
function ctb(const t: Integer): Integer;
const
  ctb_LUA_TNIL            = LUA_TNIL or BIT_ISCOLLECTABLE;
  ctb_LUA_TBOOLEAN        = LUA_TBOOLEAN or BIT_ISCOLLECTABLE;
  ctb_LUA_TLIGHTUSERDATA  = LUA_TLIGHTUSERDATA or BIT_ISCOLLECTABLE;
  ctb_LUA_TNUMBER         = LUA_TNUMBER or BIT_ISCOLLECTABLE;
  ctb_LUA_TSTRING         = LUA_TSTRING or BIT_ISCOLLECTABLE;
  ctb_LUA_TTABLE          = LUA_TTABLE or BIT_ISCOLLECTABLE;
  ctb_LUA_TFUNCTION       = LUA_TFUNCTION or BIT_ISCOLLECTABLE;
  ctb_LUA_TUSERDATA       = LUA_TUSERDATA or BIT_ISCOLLECTABLE;
  ctb_LUA_TTHREAD         = LUA_TTHREAD or BIT_ISCOLLECTABLE;
  ctb_LUA_TPROTO   = LUA_TPROTO or BIT_ISCOLLECTABLE;
  ctb_LUA_TDEADKEY = LUA_TDEADKEY or BIT_ISCOLLECTABLE;
  ctb_LUA_TLCL       = LUA_TLCL or BIT_ISCOLLECTABLE;
  ctb_LUA_TLCF       = LUA_TLCF or BIT_ISCOLLECTABLE;
  ctb_LUA_TCCL       = LUA_TCCL or BIT_ISCOLLECTABLE;
  ctb_LUA_TSHRSTR    = LUA_TSHRSTR or BIT_ISCOLLECTABLE;
  ctb_LUA_TLNGSTR    = LUA_TLNGSTR or BIT_ISCOLLECTABLE;
  ctb_LUA_TNUMFLT    = LUA_TNUMFLT or BIT_ISCOLLECTABLE;
  ctb_LUA_TNUMINT    = LUA_TNUMINT or BIT_ISCOLLECTABLE;


(*
** Tagged Values. This is the basic representation of values in Lua,
** an actual value plus a tag with its type.
*)

(*
** Union of all Lua values
** types defined in fplua_types.pas
*)

(* macro defining a nil value *)
const
  NILCONSTANT : lua_TValue = (value_: (p: nil); tt_: LUA_TNIL);

//#define val_(o)         ((o)->value_)
function val_(const o: PTValue): Value;

(* raw type tag of a TValue *)
//#define rttype(o)       ((o)->tt_)
function rttype(const o: PTValue): integer;

(* tag with no variants (bits 0-3) *)
//#define novariant(x)    ((x) & 0x0F)
function novariant(const x: integer): integer;

(* type tag of a TValue (bits 0-3 for tags + variant bits 4-5) *)
//#define ttype(o)        (rttype(o) & 0x3F)
function ttype(const o: PTValue): integer;

(* type tag of a TValue with no variants (bits 0-3) *)
//#define ttnov(o)        (novariant(rttype(o)))
function ttnov(const o: PTValue): integer;


(* Macros to test type *)
//#define checktag(o,t)           (rttype(o) == (t))
function checktag(const o: PTValue; const t: Integer): Boolean;
//#define checktype(o,t)          (ttnov(o) == (t))
function checktype(const o: PTValue; const t: Integer): Boolean;

function ttisnumber(const o: PTValue): Boolean;
function ttisfloat(const o: PTValue): Boolean;
function ttisinteger(const o: PTValue): Boolean;
function ttisnil(const o: PTValue): Boolean;
function ttisboolean(const o: PTValue): Boolean;
function ttislightuserdata(const o: PTValue): Boolean;
function ttisstring(const o: PTValue): Boolean;
function ttisshrstring(const o: PTValue): Boolean;
function ttislngstring(const o: PTValue): Boolean;
function ttistable(const o: PTValue): Boolean;
function ttisfunction(const o: PTValue): Boolean;
function ttisclosure(const o: PTValue): Boolean;
function ttisCclosure(const o: PTValue): Boolean;
function ttisLclosure(const o: PTValue): Boolean;
function ttislcf(const o: PTValue): Boolean;
function ttisfulluserdata(const o: PTValue): Boolean;
function ttisthread(const o: PTValue): Boolean;
function ttisdeadkey(const o: PTValue): Boolean;


(* Macros to access values *)

function ivalue(const o: PTValue): lua_Integer;
function fltvalue(const o: PTValue): lua_Number;
function nvalue(const o: PTValue): lua_Number;
function gcvalue(const o: PTValue): PGCObject;
function pvalue(const o: PTValue): Pointer;
function tsvalue(const o: PTValue): PTString;
function uvalue(const o: PTValue): PUdata;
function clvalue(const o: PTValue): PClosure;
function clLvalue(const o: PTValue): PLClosure;
function clCvalue(const o: PTValue): PCClosure;
function fvalue(const o: PTValue): lua_CFunction;
function hvalue(const o: PTValue): PTable;
function bvalue(const o: PTValue): lu_int;
function thvalue(const o: PTValue): Plua_State;
//* a dead value may get the 'gc' field, but cannot access its contents */
function deadvalue(const o: PTValue): Pointer;

function l_isfalse(const o: PTValue): Boolean;

function iscollectable(const o: PTValue): Boolean;

(* Macros for internal tests *)

function righttt(const obj: PTValue): Boolean;

procedure checkliveness(const L: Plua_State; const obj: PTValue);

(* Macros to set values *)

procedure settt_(const o: PTValue; const t: Integer);

procedure setfltvalue(const o: PTValue; const x: lua_Number);

procedure chgfltvalue(const o: PTValue; const x: lua_Number);

procedure setivalue(const o: PTValue; const x: lua_Integer);

procedure chgivalue(const o: PTValue; const x: lua_Integer);

procedure setnilvalue(const obj: PTValue);

procedure setfvalue(const o: PTValue; const x: lua_CFunction);

procedure setpvalue(const o: PTValue; const x: Pointer);

procedure setbvalue(const o: PTValue; const x: lu_int);

procedure setgcovalue(const L: Plua_State; const o: PTValue; const x: PGCObject);

procedure setsvalue(const L: Plua_State; const o: PTValue; const x: PTString);

procedure setuvalue(const L: Plua_State; const o: PTValue; const x: PUdata);

procedure setthvalue(const L: Plua_State; const o: PTValue; const x: Plua_State);

procedure setclLvalue(const L: Plua_State; const o: PTValue; const x: PLClosure);

procedure setclCvalue(const L: Plua_State; const o: PTValue; const x: PCClosure);

procedure sethvalue(const L: Plua_State; const o: PTValue; const x: PTable);

procedure setdeadvalue(const obj: PTValue);


procedure setobj(const L: Plua_State; const obj1, obj2: PTValue);


(*
** different types of assignments, according to destination
*)

(* from stack to (same) stack *)
procedure setobjs2s(const L: Plua_State; const obj1, obj2: PTValue);
(* to stack (not from same stack) *)
procedure setobj2s(const L: Plua_State; const obj1, obj2: PTValue);
procedure setsvalue2s(const L: Plua_State; const o: PTValue; const x: PTString);
procedure sethvalue2s(const L: Plua_State; const o: PTValue; const x: PTable);
//#define setptvalue2s    setptvalue // no such thing, not use anywhere (╯°□°)╯︵ ┻━┻
(* from table to same table *)
procedure setobjt2t(const L: Plua_State; const obj1, obj2: PTValue);
(* to new object *)
procedure setobj2n(const L: Plua_State; const obj1, obj2: PTValue);
procedure setsvalue2n(const L: Plua_State; const o: PTValue; const x: PTString);

(* to table (define it as an expression to be used in macros) *)
procedure setobj2t(const L: Plua_State; const o1, o2: PTValue);



(*
** {======================================================
** types and prototypes
** =======================================================
*)


(*
** Get the actual string (array of bytes) from a 'TString' (defined in fplua_type.pas).
** (Access to 'extra' ensures that value is really a 'TString'.)
*)
function getstr(const ts: PTString): PChar;

(* get the actual string (array of bytes) from a Lua value *)
function svalue(const o: PTValue): PChar;

(* get string length from 'TString *s' *)
function tsslen(const s: PTString): SizeUInt;

(* get string length from 'TValue *o' *)
function vslen(const o: PTValue): SizeUInt;


(*
**  Get the address of memory block inside 'Udata' (defined in fplua_type.pas).
** (Access to 'ttuv_' ensures that value is really a 'Udata'.)
*)
function getudatamem(const u: PUdata): PByte;

procedure setuservalue(const L: Plua_State; const u: PUdata; const o: PTValue);

procedure getuservalue(const L: Plua_State; const u: PUdata; const o: PTValue);


(*
** Closures
** types defined in fplua_types.pas
*)

function isLfunction(const o: PTValue): Boolean;

function getproto(const o: PTValue): PProto;


(*
** Tables
** types defined in fplua_types.pas
*)

(* copy a value into a key without messing up field 'next' *)
procedure setnodekey(const L: Plua_State; var key: TKey_nk; const obj: PTValue);

(*
** 'module' operation for hashing (size is always a power of 2)
*)
function lmod(const s, size: Cardinal): Cardinal;

function twoto(const x: Integer): Integer;
function sizenode(const t: PTable): Integer;

(*
** (address of) a fixed nil value
*)
//#define luaO_nilobject          (&luaO_nilobject_)
const
  luaO_nilobject: PTValue = @NILCONSTANT;

  //LUAI_DDEC const TValue luaO_nilobject_;


(* size of buffer for 'luaO_utf8esc' function *)
const
  UTF8BUFFSZ    = 8;

{
LUAI_FUNC int luaO_int2fb (unsigned int x);
LUAI_FUNC int luaO_fb2int (int x);
LUAI_FUNC int luaO_utf8esc (char *buff, unsigned long x);
LUAI_FUNC int luaO_ceillog2 (unsigned int x);
LUAI_FUNC void luaO_arith (lua_State *L, int op, const TValue *p1,
                           const TValue *p2, TValue *res);
LUAI_FUNC size_t luaO_str2num (const char *s, TValue *o);
LUAI_FUNC int luaO_hexavalue (int c);
LUAI_FUNC void luaO_tostring (lua_State *L, StkId obj);
LUAI_FUNC const char *luaO_pushvfstring (lua_State *L, const char *fmt,
                                                       va_list argp);
LUAI_FUNC const char *luaO_pushfstring (lua_State *L, const char *fmt, ...);
LUAI_FUNC void luaO_chunkid (char *out, const char *source, size_t len);
}
function luaO_int2fb(x: Cardinal): Integer;
function luaO_fb2int(const x: Integer): Integer;
function luaO_utf8esc(const buff: PChar; x: Cardinal): Integer;
function luaO_ceillog2(x: Cardinal): Integer;
procedure luaO_arith(const L: Plua_State; const op: Integer; const p1, p2, res: PTValue);
function luaO_str2num(const s: PChar; const o: PTValue): SizeUInt;
function luaO_hexavalue(const c: Integer): Integer; overload;
function luaO_hexavalue(const c: Char): Integer; overload;
procedure luaO_tostring(const L: Plua_State; const obj: StkId);
function luaO_pushvfstring(const L: Plua_State; fmt: PChar; argp: array of const): PChar;
function luaO_pushfstring(const L: Plua_State; const fmt: PChar; argp: array of const): PChar;
procedure luaO_chunkid(out_: PChar; const source: PChar; bufflen: SizeUInt);

implementation

uses
  Math, SysUtils, fp_lua, fplua_sysutils,
  lctype, ldebug, ldo, lgc, lstate, lstring, ltm, lvm;

//static int isneg (const char **s)
function isneg(var s: PChar): Boolean;
begin
  if (s^ = '-') then
  begin
    inc(s);
    Result := True;
  end
  else if (s^ = '+') then inc(s);
  Result := False;
end;



(*
** {==================================================================
** Lua's implementation for 'lua_strx2number'
** ===================================================================
*)

(* maximum number of significant digits to read (to avoid overflows
   even with single floats) *)
const
  MAXSIGDIG = 30;

(*
** convert an hexadecimal numeric string to a number, following
** C99 specification for 'strtod'
*)
//static lua_Number lua_strx2number (const char *s, char **endptr)
function lua_strx2number(s: PChar; out endptr: PChar): lua_Number;
var
  dot: Char;
  sigdig, nosigdig, e, exp1: Integer;
  neg, neg1, hasdot: Boolean;
begin
  dot := lua_getlocaledecpoint();
  Result := 0.0;  //* result (accumulator) */
  sigdig := 0;  //* number of significant digits */
  nosigdig := 0;  //* number of non-significant digits */
  e := 0;  //* exponent correction */
  //int neg;  //* 1 if number is negative */
  hasdot := False;  //* true after seen a dot */
  endptr := s;  //* nothing is valid yet */
  while (lisspace(ord(s^))) do inc(s);  //* skip initial spaces */
  neg := isneg(s);  //* check signal */
  if not ((s[0] = '0') and ( (s[1] = 'x') or (s[1] = 'X') )) then //* check '0x' */
    Exit(0.0);  //* invalid format (no '0x') */
  s := s + 2; //* skip '0x' and read numeral */
  while (true) do
  begin
    if (s^ = dot) then
    begin
      if (hasdot) then break  //* second dot? stop loop */
      else hasdot := True;
    end
    else if (lisxdigit(ord(s^))) then
    begin
      if (sigdig = 0) and (s^ = '0') then //* non-significant digit (zero)? */
        inc(nosigdig)
      else
      begin
        inc(sigdig);
        if (sigdig <= MAXSIGDIG) then //* can read it without overflow? */
          Result := (Result * 16.0) + luaO_hexavalue(ord(s^))
        else inc(e); //* too many digits; ignore, but still count for exponent */
      end;
      if (hasdot) then dec(e);  //* decimal digit? correct exponent */
    end
    else break;  //* neither a dot nor a digit */
    inc(s);
  end;
  if (nosigdig + sigdig) = 0 then  //* no digits? */
    exit(0.0);  //* invalid format */
  endptr := s;  //* valid up to here */
  e := e * 4;  //* each digit multiplies/divides value by 2^4 */
  if (s^ = 'p') or (s^ = 'P') then  //* exponent part? */
  begin
    exp1 := 0;  //* exponent value */
    //int neg1;  //* exponent signal */
    inc(s);  //* skip 'p' */
    neg1 := isneg(s);  //* signal */
    if (not lisdigit(ord(s^))) then
      Exit(0.0);  //* invalid; must have at least one digit */
    while (lisdigit(ord(s^))) do //* read exponent */
    begin
      exp1 := exp1 * 10 + (ord(s^) - ord('0'));
      inc(s);
    end;
    if (neg1) then exp1 := -exp1;
    e := e + exp1;
    endptr := s;  //* valid up to here */
  end;
  if (neg) then Result := -Result;
  Result := Ldexp(Result, e);
end;

(* ======================================================= *)


(* maximum length of a numeral *)
//#if !defined (L_MAXLENNUM)
const
  L_MAXLENNUM = 200;
//#endif

//static const char *l_str2dloc (const char *s, lua_Number *result, int mode)
function l_str2dloc(const s: PChar; out res: lua_Number; const mode: Char): PChar;
var
  endptr: PChar;
begin
  if mode = 'x' then
    res := lua_strx2number(s, endptr)  //* try to convert */
  else
    res := lua_str2number(s, @endptr);
  if (endptr = s) then Exit(Nil);  //* nothing recognized? */
  while (lisspace(ord(endptr^))) do inc(endptr);  //* skip trailing spaces */
  if (endptr^ = #0) then //* OK if no trailing characters */
    Result := endptr
  else
    Result := nil;
end;


(*
** Convert string 's' to a Lua number (put in 'result'). Return NULL
** on fail or the address of the ending '\0' on success.
** 'pmode' points to (and 'mode' contains) special things in the string:
** - 'x'/'X' means an hexadecimal numeral
** - 'n'/'N' means 'inf' or 'nan' (which should be rejected)
** - '.' just optimizes the search for the common case (nothing special)
** This function accepts both the current locale or a dot as the radix
** mark. If the conversion fails, it may mean number has a dot but
** locale accepts something else. In that case, the code copies 's'
** to a buffer (because 's' is read-only), changes the dot to the
** current locale radix mark, and tries to convert again.
*)
//static const char *l_str2d (const char *s, lua_Number *result)
function l_str2d(const s: PChar; out rslt: lua_Number): PChar;
var
  endptr, pmode, pdot, buff: PChar;
  mode: Char;
  buff_: array[0..L_MAXLENNUM] of Char;
begin
  buff := @buff_[0];
  pmode := strpbrk(s, '.xXnN');
  if pmode <> nil then
    mode := ltolower(pmode^)
  else
    mode := #0;
  if (mode = 'n') then //* reject 'inf' and 'nan' */
    Exit(nil);
  endptr := l_str2dloc(s, rslt, mode);  //* try to convert */
  if (endptr = Nil) then  //* failed? may be a different locale */
  begin
    pdot := strscan(s, '.');
    if (strlen(s) > L_MAXLENNUM) or (pdot = Nil) then
      Exit(Nil);  //* string too long or no dot; fail */
    strcopy(buff, s);  //* copy string to buffer */
    buff[pdot - s] := lua_getlocaledecpoint();  //* correct decimal point */
    endptr := l_str2dloc(buff, rslt, mode);  //* try again */
    if (endptr <> Nil) then
      endptr := s + (endptr - buff);  //* make relative to 's' */
  end;
  Result := endptr;
end;


const
  MAXBY10  : lua_Unsigned = LUA_MAXINTEGER div 10;
  MAXLASTD : Integer      = LUA_MAXINTEGER mod 10;

//static const char *l_str2int (const char *s, lua_Integer *result)
function l_str2int(s: PChar; out rslt: lua_Integer): PChar;
var
  a: lua_Unsigned;
  empty, neg: Boolean;
  d: Integer;
begin
  a := 0;
  empty := True;
  while (lisspace(ord(s^))) do inc(s);  //* skip initial spaces */
  neg := isneg(s);
  if (s[0] = '0') and
      ((s[1] = 'x') or (s[1] = 'X')) then  //* hex? */
  begin
    s := s + 2;  //* skip '0x' */
    while (lisxdigit(ord(s^))) do
    begin
      a := a * 16 + luaO_hexavalue(s^);
      empty := False;
      inc(s);
    end
  end
  else   //* decimal */
  begin
    while (lisdigit(ord(s^))) do
    begin
      d := ord(s^) - ord('0');
      if (a >= MAXBY10) and ( (a > MAXBY10) or (d > (MAXLASTD + ord(neg))) ) then //* overflow? */
        Exit(Nil);  //* do not accept it (as integer) */
      a := a * 10 + d;
      empty := False;
      inc(s);
    end;
  end;
  while (lisspace(ord(s^))) do inc(s);  //* skip trailing spaces */
  if empty or (s^ <> #0) then Exit(Nil)  //* something wrong in the numeral */
  else
  begin
    if (neg) then
      rslt := 0 - a
    else rslt := a;
    Result := s;
  end;
end;


//#define ctb(t)                  ((t) | BIT_ISCOLLECTABLE)
function ctb(const t: Integer): Integer;
begin
  Result := t or BIT_ISCOLLECTABLE;
end;

//#define val_(o)         ((o)->value_)
function val_(const o: PTValue): Value;
begin
  Result := o^.value_;
end;

(* raw type tag of a TValue *)
//#define rttype(o)       ((o)->tt_)
function rttype(const o: PTValue): integer;
begin
  Result := o^.tt_;
end;

(* tag with no variants (bits 0-3) *)
//#define novariant(x)    ((x) & 0x0F)
function novariant(const x: integer): integer;
begin
  Result := x and $0F;
end;

(* type tag of a TValue (bits 0-3 for tags + variant bits 4-5) *)
//#define ttype(o)        (rttype(o) & 0x3F)
function ttype(const o: PTValue): integer;
begin
  Result := o^.tt_ and $3F;
end;

(* type tag of a TValue with no variants (bits 0-3) *)
//#define ttnov(o)        (novariant(rttype(o)))
function ttnov(const o: PTValue): integer;
begin
  Result := o^.tt_ and $0F
end;

//#define checktag(o,t)           (rttype(o) == (t))
function checktag(const o: PTValue; const t: Integer): Boolean;
begin
  Result := (o^.tt_ = t);
end;

//#define checktype(o,t)          (ttnov(o) == (t))
function checktype(const o: PTValue; const t: Integer): Boolean;
begin
  Result := ((o^.tt_ and $0F) = t);
end;

//#define ttisnumber(o)           checktype((o), LUA_TNUMBER)
function ttisnumber(const o: PTValue): Boolean;
begin
  Result := checktype(o, LUA_TNUMBER);
end;

//#define ttisfloat(o)            checktag((o), LUA_TNUMFLT)
function ttisfloat(const o: PTValue): Boolean;
begin
  Result := checktag(o, LUA_TNUMFLT);
end;

//#define ttisinteger(o)          checktag((o), LUA_TNUMINT)
function ttisinteger(const o: PTValue): Boolean;
begin
  Result := checktag(o, LUA_TNUMINT);
end;

//#define ttisnil(o)              checktag((o), LUA_TNIL)
function ttisnil(const o: PTValue): Boolean;
begin
  Result := checktag(o, LUA_TNIL);
end;

//#define ttisboolean(o)          checktag((o), LUA_TBOOLEAN)
function ttisboolean(const o: PTValue): Boolean;
begin
  Result := checktag(o, LUA_TBOOLEAN);
end;

//#define ttislightuserdata(o)    checktag((o), LUA_TLIGHTUSERDATA)
function ttislightuserdata(const o: PTValue): Boolean;
begin
  Result := checktag(o, LUA_TLIGHTUSERDATA);
end;

//#define ttisstring(o)           checktype((o), LUA_TSTRING)
function ttisstring(const o: PTValue): Boolean;
begin
  Result := checktype(o, LUA_TSTRING);
end;

//#define ttisshrstring(o)        checktag((o), ctb(LUA_TSHRSTR))
function ttisshrstring(const o: PTValue): Boolean;
begin
  Result := checktag(o, ctb_LUA_TSHRSTR);
end;

//#define ttislngstring(o)        checktag((o), ctb(LUA_TLNGSTR))
function ttislngstring(const o: PTValue): Boolean;
begin
  Result := checktag(o, ctb_LUA_TLNGSTR);
end;

//#define ttistable(o)            checktag((o), ctb(LUA_TTABLE))
function ttistable(const o: PTValue): Boolean;
begin
  Result := checktag(o, ctb_LUA_TTABLE);
end;

//#define ttisfunction(o)         checktype(o, LUA_TFUNCTION)
function ttisfunction(const o: PTValue): Boolean;
begin
  Result := checktype(o, LUA_TFUNCTION);
end;

//#define ttisclosure(o)          ((rttype(o) & 0x1F) == LUA_TFUNCTION)
function ttisclosure(const o: PTValue): Boolean;
begin
  Result := ((rttype(o) and $1F) = LUA_TFUNCTION);
end;

//#define ttisCclosure(o)         checktag((o), ctb(LUA_TCCL))
function ttisCclosure(const o: PTValue): Boolean;
begin
  Result := checktag(o, ctb_LUA_TCCL);
end;

//#define ttisLclosure(o)         checktag((o), ctb(LUA_TLCL))
function ttisLclosure(const o: PTValue): Boolean;
begin
  Result := checktag(o, ctb_LUA_TLCL);
end;

//#define ttislcf(o)              checktag((o), LUA_TLCF)
function ttislcf(const o: PTValue): Boolean;
begin
  Result := checktag(o, LUA_TLCF);
end;

//#define ttisfulluserdata(o)     checktag((o), ctb(LUA_TUSERDATA))
function ttisfulluserdata(const o: PTValue): Boolean;
begin
  Result := checktag(o, ctb_LUA_TUSERDATA);
end;

//#define ttisthread(o)           checktag((o), ctb(LUA_TTHREAD))
function ttisthread(const o: PTValue): Boolean;
begin
  Result := checktag(o, ctb_LUA_TTHREAD);
end;

//#define ttisdeadkey(o)          checktag((o), LUA_TDEADKEY)
function ttisdeadkey(const o: PTValue): Boolean;
begin
  Result := checktag(o, LUA_TDEADKEY);
end;

//#define ivalue(o)       check_exp(ttisinteger(o), val_(o).i)
function ivalue(const o: PTValue): lua_Integer;
begin
  lua_assert(ttisinteger(o));
  Result := o^.value_.i;
end;

//#define fltvalue(o)     check_exp(ttisfloat(o), val_(o).n)
function fltvalue(const o: PTValue): lua_Number;
begin
  lua_assert(ttisfloat(o));
  Result := o^.value_.n;
end;

//#define nvalue(o)       check_exp(ttisnumber(o), \
//        (ttisinteger(o) ? cast_num(ivalue(o)) : fltvalue(o)))
function nvalue(const o: PTValue): lua_Number;
begin
  lua_assert(ttisnumber(o));
  if ttisinteger(o) then
    Result := ivalue(o)
  else
    Result := fltvalue(o);
end;

//#define gcvalue(o)      check_exp(iscollectable(o), val_(o).gc)
function gcvalue(const o: PTValue): PGCObject;
begin
  lua_assert(iscollectable(o));
  Result := o^.value_.gc;
end;

//#define pvalue(o)       check_exp(ttislightuserdata(o), val_(o).p)
function pvalue(const o: PTValue): Pointer;
begin
  lua_assert(ttislightuserdata(o));
  Result := o^.value_.p;
end;

//#define tsvalue(o)      check_exp(ttisstring(o), gco2ts(val_(o).gc))
function tsvalue(const o: PTValue): PTString;
begin
  lua_assert(ttisstring(o));
  Result := gco2ts(o^.value_.gc);
end;

//#define uvalue(o)       check_exp(ttisfulluserdata(o), gco2u(val_(o).gc))
function uvalue(const o: PTValue): PUdata;
begin
  lua_assert(ttisfulluserdata(o));
  Result := gco2u(o^.value_.gc);
end;

//#define clvalue(o)      check_exp(ttisclosure(o), gco2cl(val_(o).gc))
function clvalue(const o: PTValue): PClosure;
begin
  ttisclosure(o);
  Result := gco2cl(o^.value_.gc);
end;

//#define clLvalue(o)     check_exp(ttisLclosure(o), gco2lcl(val_(o).gc))
function clLvalue(const o: PTValue): PLClosure;
begin
  lua_assert(ttisLclosure(o));
  Result := gco2lcl(o^.value_.gc);
end;

//#define clCvalue(o)     check_exp(ttisCclosure(o), gco2ccl(val_(o).gc))
function clCvalue(const o: PTValue): PCClosure;
begin
  lua_assert(ttisCclosure(o));
  Result := gco2ccl(o^.value_.gc);
end;

//#define fvalue(o)       check_exp(ttislcf(o), val_(o).f)
function fvalue(const o: PTValue): lua_CFunction;
begin
  lua_assert(ttislcf(o));
  Result := o^.value_.f;
end;

//#define hvalue(o)       check_exp(ttistable(o), gco2t(val_(o).gc))
function hvalue(const o: PTValue): PTable;
begin
  lua_assert(ttistable(o));
  Result := gco2t(o^.value_.gc);
end;

//#define bvalue(o)       check_exp(ttisboolean(o), val_(o).b)
function bvalue(const o: PTValue): lu_int;
begin
  lua_assert(ttisboolean(o));
  Result := o^.value_.b;
end;

//#define thvalue(o)      check_exp(ttisthread(o), gco2th(val_(o).gc))
function thvalue(const o: PTValue): Plua_State;
begin
  lua_assert(ttisthread(o));
  Result := gco2th(o^.value_.gc);
end;

//#define deadvalue(o)    check_exp(ttisdeadkey(o), cast(void *, val_(o).gc))
function deadvalue(const o: PTValue): Pointer;
begin
  lua_assert(ttisdeadkey(o));
  Result := o^.value_.gc;
end;

//#define l_isfalse(o)    (ttisnil(o) || (ttisboolean(o) && bvalue(o) == 0))
function l_isfalse(const o: PTValue): Boolean;
begin
  Result := ttisnil(o) or (ttisboolean(o) and (bvalue(o) = 0));
end;

//#define iscollectable(o)        (rttype(o) & BIT_ISCOLLECTABLE)
function iscollectable(const o: PTValue): Boolean;
begin
  Result := (o^.tt_ and BIT_ISCOLLECTABLE) <> 0;
end;

//#define righttt(obj)            (ttype(obj) == gcvalue(obj)->tt)
function righttt(const obj: PTValue): Boolean;
begin
  Result := ttype(obj) = gcvalue(obj)^.tt;
end;

//#define checkliveness(L,obj) \
//        lua_longassert(!iscollectable(obj) || \
//                (righttt(obj) && (L == NULL || !isdead(G(L),gcvalue(obj)))))
procedure checkliveness(const L: Plua_State; const obj: PTValue);
begin
  lua_longassert(
    not iscollectable(obj) or
    (
      righttt(obj) and
      (
        (L = Nil) or
        not isdead(L^.l_G, gcvalue(obj))
      )
    )
  );
end;

//#define settt_(o,t)     ((o)->tt_=(t))
procedure settt_(const o: PTValue; const t: Integer);
begin
  o^.tt_ := t;
end;

//#define setfltvalue(obj,x) \
//  { TValue *io=(obj); val_(io).n=(x); settt_(io, LUA_TNUMFLT); }
procedure setfltvalue(const o: PTValue; const x: lua_Number);
begin
  o^.value_.n := x;
  settt_(o, LUA_TNUMFLT);
end;

//#define chgfltvalue(obj,x) \
//  { TValue *io=(obj); lua_assert(ttisfloat(io)); val_(io).n=(x); }
procedure chgfltvalue(const o: PTValue; const x: lua_Number);
begin
  lua_assert(ttisfloat(o));
  o^.value_.n := x;
end;

//#define setivalue(obj,x) \
//  { TValue *io=(obj); val_(io).i=(x); settt_(io, LUA_TNUMINT); }
procedure setivalue(const o: PTValue; const x: lua_Integer);
begin
  o^.value_.i := x;
  settt_(o, LUA_TNUMINT);
end;

//#define chgivalue(obj,x) \
//  { TValue *io=(obj); lua_assert(ttisinteger(io)); val_(io).i=(x); }
procedure chgivalue(const o: PTValue; const x: lua_Integer);
begin
  lua_assert(ttisinteger(o));
  o^.value_.i := x;
end;

//#define setnilvalue(obj) settt_(obj, LUA_TNIL)
procedure setnilvalue(const obj: PTValue);
begin
  settt_(obj, LUA_TNIL);
end;

//#define setfvalue(obj,x) \
//  { TValue *io=(obj); val_(io).f=(x); settt_(io, LUA_TLCF); }
procedure setfvalue(const o: PTValue; const x: lua_CFunction);
begin
  o^.value_.f := x;
  settt_(o, LUA_TLCF);
end;

//#define setpvalue(obj,x) \
//  { TValue *io=(obj); val_(io).p=(x); settt_(io, LUA_TLIGHTUSERDATA); }
procedure setpvalue(const o: PTValue; const x: Pointer);
begin
  o^.value_.p := x;
  settt_(o, LUA_TLIGHTUSERDATA);
end;

//#define setbvalue(obj,x) \
//  { TValue *io=(obj); val_(io).b=(x); settt_(io, LUA_TBOOLEAN); }
procedure setbvalue(const o: PTValue; const x: lu_int);
begin
  o^.value_.b := x;
  settt_(o, LUA_TBOOLEAN);
end;

//#define setgcovalue(L,obj,x) \
//  { TValue *io = (obj); GCObject *i_g=(x); \
//    val_(io).gc = i_g; settt_(io, ctb(i_g->tt)); }
procedure setgcovalue(const L: Plua_State; const o: PTValue; const x: PGCObject);
begin
  o^.value_.gc := x;
  settt_(o, x^.tt or BIT_ISCOLLECTABLE);
end;

//#define setsvalue(L,obj,x) \
//  { TValue *io = (obj); TString *x_ = (x); \
//    val_(io).gc = obj2gco(x_); settt_(io, ctb(x_->tt)); \
//    checkliveness(L,io); }
procedure setsvalue(const L: Plua_State; const o: PTValue; const x: PTString);
begin
  o^.value_.gc := obj2gco(x);
  settt_(o, x^.header.tt or BIT_ISCOLLECTABLE);
  checkliveness(L, o);
end;

//#define setuvalue(L,obj,x) \
//  { TValue *io = (obj); Udata *x_ = (x); \
//    val_(io).gc = obj2gco(x_); settt_(io, ctb(LUA_TUSERDATA)); \
//    checkliveness(L,io); }
procedure setuvalue(const L: Plua_State; const o: PTValue; const x: PUdata);
begin
  o^.value_.gc := obj2gco(x);
  settt_(o, ctb_LUA_TUSERDATA);
  checkliveness(L, o);
end;

//#define setthvalue(L,obj,x) \
//  { TValue *io = (obj); lua_State *x_ = (x); \
//    val_(io).gc = obj2gco(x_); settt_(io, ctb(LUA_TTHREAD)); \
//    checkliveness(L,io); }
procedure setthvalue(const L: Plua_State; const o: PTValue; const x: Plua_State);
begin
  o^.value_.gc := obj2gco(x);
  settt_(o, ctb_LUA_TTHREAD);
  checkliveness(L, o);
end;

//#define setclLvalue(L,obj,x) \
//  { TValue *io = (obj); LClosure *x_ = (x); \
//    val_(io).gc = obj2gco(x_); settt_(io, ctb(LUA_TLCL)); \
//    checkliveness(L,io); }
procedure setclLvalue(const L: Plua_State; const o: PTValue; const x: PLClosure);
begin
  o^.value_.gc := obj2gco(x);
  settt_(o, ctb_LUA_TLCL);
  checkliveness(L, o);
end;

//#define setclCvalue(L,obj,x) \
//  { TValue *io = (obj); CClosure *x_ = (x); \
//    val_(io).gc = obj2gco(x_); settt_(io, ctb(LUA_TCCL)); \
//    checkliveness(L,io); }
procedure setclCvalue(const L: Plua_State; const o: PTValue; const x: PCClosure);
begin
  o^.value_.gc := obj2gco(x);
  settt_(o, ctb_LUA_TCCL);
  checkliveness(L, o);
end;

//#define sethvalue(L,obj,x) \
//  { TValue *io = (obj); Table *x_ = (x); \
//    val_(io).gc = obj2gco(x_); settt_(io, ctb(LUA_TTABLE)); \
//    checkliveness(L,io); }
procedure sethvalue(const L: Plua_State; const o: PTValue; const x: PTable);
begin
  o^.value_.gc := obj2gco(x);
  settt_(o, ctb_LUA_TTABLE);
  checkliveness(L, o);
end;

//#define setdeadvalue(obj)       settt_(obj, LUA_TDEADKEY)
procedure setdeadvalue(const obj: PTValue);
begin
  settt_(obj, LUA_TDEADKEY);
end;

//#define setobj(L,obj1,obj2) \
//        { TValue *io1=(obj1); *io1 = *(obj2); \
//          (void)L; checkliveness(L,io1); }
procedure setobj(const L: Plua_State; const obj1, obj2: PTValue);
begin
  obj1^ := obj2^;
  checkliveness(L, obj1);
end;

//#define setobjs2s       setobj
procedure setobjs2s(const L: Plua_State; const obj1, obj2: PTValue);
begin
  setobj(L, obj1, obj2);
end;

//#define setobj2s        setobj
procedure setobj2s(const L: Plua_State; const obj1, obj2: PTValue);
begin
  setobj(L, obj1, obj2);
end;

//#define setsvalue2s     setsvalue
procedure setsvalue2s(const L: Plua_State; const o: PTValue; const x: PTString);
begin
  setsvalue(L, o, x);
end;

//#define sethvalue2s     sethvalue
procedure sethvalue2s(const L: Plua_State; const o: PTValue; const x: PTable);
begin
  sethvalue(L, o, x);
end;

//#define setobjt2t       setobj
procedure setobjt2t(const L: Plua_State; const obj1, obj2: PTValue);
begin
  setobj(L, obj1, obj2);
end;

//#define setobj2n        setobj
procedure setobj2n(const L: Plua_State; const obj1, obj2: PTValue);
begin
  setobj(L, obj1, obj2);
end;

//#define setsvalue2n     setsvalue
procedure setsvalue2n(const L: Plua_State; const o: PTValue; const x: PTString);
begin
  setsvalue(L, o, x);
end;

//#define setobj2t(L,o1,o2)  ((void)L, *(o1)=*(o2), checkliveness(L,(o1)))
procedure setobj2t(const L: Plua_State; const o1, o2: PTValue);
begin
  o1^ := o2^;
  checkliveness(L,o1);
end;

//#define getstr(ts)  \
//  check_exp(sizeof((ts)->extra), cast(char *, (ts)) + sizeof(UTString))
function getstr(const ts: PTString): PChar;
begin
  lua_assert(sizeof(ts^.extra) <> 0);
  Result := Pointer(ts) + sizeof(UTString);
end;

//#define svalue(o)       getstr(tsvalue(o))
function svalue(const o: PTValue): PChar;
begin
  Result := getstr(tsvalue(o));
end;

//#define tsslen(s)       ((s)->tt == LUA_TSHRSTR ? (s)->shrlen : (s)->u.lnglen)
function tsslen(const s: PTString): SizeUInt;
begin
  if s^.header.tt = LUA_TSHRSTR then
    Result := s^.shrlen
  else
    Result := s^.u_lnglen;
end;

//#define vslen(o)        tsslen(tsvalue(o))
function vslen(const o: PTValue): SizeUInt;
begin
  Result := tsslen(tsvalue(o));
end;

//#define getudatamem(u)  \
//  check_exp(sizeof((u)->ttuv_), (cast(char*, (u)) + sizeof(UUdata)))
function getudatamem(const u: PUdata): PByte;
begin
  lua_assert(sizeof(u^.ttuv_)<>0);
  Result := Pointer(u) + sizeof(UUdata);
end;

//#define setuservalue(L,u,o) \
//        { const TValue *io=(o); Udata *iu = (u); \
//          iu->user_ = io->value_; iu->ttuv_ = rttype(io); \
//          checkliveness(L,io); }
procedure setuservalue(const L: Plua_State; const u: PUdata; const o: PTValue);
begin
  u^.user_ := o^.value_;
  u^.ttuv_ := rttype(o);
  checkliveness(L, o);
end;

//#define getuservalue(L,u,o) \
//        { TValue *io=(o); const Udata *iu = (u); \
//          io->value_ = iu->user_; settt_(io, iu->ttuv_); \
//          checkliveness(L,io); }
procedure getuservalue(const L: Plua_State; const u: PUdata; const o: PTValue);
begin
  o^.value_ := u^.user_;
  settt_(o, u^.ttuv_);
  checkliveness(L, o);
end;

//#define isLfunction(o)  ttisLclosure(o)
function isLfunction(const o: PTValue): Boolean;
begin
  Result := ttisLclosure(o);
end;

//#define getproto(o)     (clLvalue(o)->p)
function getproto(const o: PTValue): PProto;
begin
  Result := clLvalue(o)^.p;
end;

//#define setnodekey(L,key,obj) \
//        { TKey *k_=(key); const TValue *io_=(obj); \
//          k_->nk.value_ = io_->value_; k_->nk.tt_ = io_->tt_; \
//          (void)L; checkliveness(L,io_); }
procedure setnodekey(const L: Plua_State; var key: TKey_nk; const obj: PTValue);
begin
  key.v.value_ := obj^.value_;
  key.v.tt_ := obj^.tt_;
  checkliveness(L, obj);
end;

//#define lmod(s,size) \
//        (check_exp((size&(size-1))==0, (cast(int, (s) & ((size)-1)))))
function lmod(const s, size: Cardinal): Cardinal;
begin
  lua_assert((size and (size-1)) = 0);
  Result := s and (size-1);
end;

//#define twoto(x)        (1<<(x))
function twoto(const x: Integer): Integer;
begin
  Result := 1 shl x;
end;

//#define sizenode(t)     (twoto((t)->lsizenode))
function sizenode(const t: PTable): Integer;
begin
  Result := 1 shl t^.lsizenode;
end;

(*
** converts an integer to a "floating point byte", represented as
** (eeeeexxx), where the real value is (1xxx) * 2^(eeeee - 1) if
** eeeee != 0 and (xxx) otherwise.
*)
function luaO_int2fb(x: Cardinal): Integer;
var
  e: Integer;
begin
  e := 0;  //* exponent */
  if (x < 8) then Exit(x);
  while (x >= (8 shl 4)) do  //* coarse steps */
  begin
    x := (x + $0f) shr 4;  //* x = ceil(x / 16) */
    e := e + 4;
  end;
  while (x >= (8 shl 1)) do  //* fine steps */
  begin
    x := (x + 1) shr 1;  //* x = ceil(x / 2) */
    inc(e);
  end;
  Result := ((e+1) shl 3) or (cast_int(x) - 8);
end;

(* converts back *)
function luaO_fb2int(const x: Integer): Integer;
begin
  if (x < 8) then
    Result := x
  else
    Result := ((x and 7) + 8) shl ((x shr 3) - 1);
end;

function luaO_utf8esc(const buff: PChar; x: Cardinal): Integer;
var
  n: Integer;
  mfb: Cardinal;
begin
   n := 1;  //* number of bytes put in buffer (backwards) */
   lua_assert(x <= $10FFFF);
   if (x < $80) then //* ascii? */
     buff[UTF8BUFFSZ - 1] := chr(x)
   else   //* need continuation bytes */
   begin
     mfb := $3f;  //* maximum that fits in first byte */
     repeat  //* add continuation bytes */
       buff[UTF8BUFFSZ - n] := chr($80 or (x and $3f));
       inc(n);
       x := x shr 6;  //* remove added bits */
       mfb := mfb shr 1;  //* now there is one less bit available in first byte */
     until (x <= mfb);  //* still needs continuation byte? */
     buff[UTF8BUFFSZ - n] := chr((not mfb shl 1) or x);  //* add first byte */
   end;
   Result := n;
end;

(*
** Computes ceil(log2(x))
*)
function luaO_ceillog2(x: Cardinal): Integer;
const
  log_2: array [Byte] of lu_byte = (  //* log_2[i] = ceil(log2(i - 1)) */
  0,1,2,2,3,3,3,3,4,4,4,4,4,4,4,4,5,5,5,5,5,5,5,5,5,5,5,5,5,5,5,5,
  6,6,6,6,6,6,6,6,6,6,6,6,6,6,6,6,6,6,6,6,6,6,6,6,6,6,6,6,6,6,6,6,
  7,7,7,7,7,7,7,7,7,7,7,7,7,7,7,7,7,7,7,7,7,7,7,7,7,7,7,7,7,7,7,7,
  7,7,7,7,7,7,7,7,7,7,7,7,7,7,7,7,7,7,7,7,7,7,7,7,7,7,7,7,7,7,7,7,
  8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,
  8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,
  8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,
  8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8,8
  );
var
  l: Integer;
begin
  l := 0;
  dec(x);
  while (x >= 256) do
  begin
    l := l + 8;
    x := x shr 8;
  end;
  Result := l + log_2[x];
end;

//static lua_Integer intarith (lua_State *L, int op, lua_Integer v1,
//                                                   lua_Integer v2)
function intarith(const L: Plua_State; const op: Integer;
  const v1, v2: lua_Integer): lua_Integer;
begin
  case (op) of
    LUA_OPADD: Result := intop_add(v1, v2);
    LUA_OPSUB: Result := intop_sub(v1, v2);
    LUA_OPMUL: Result := intop_mul(v1, v2);
    LUA_OPMOD: Result := luaV_mod(L, v1, v2);
    LUA_OPIDIV: Result := luaV_div(L, v1, v2);
    LUA_OPBAND: Result := intop_and(v1, v2);
    LUA_OPBOR: Result := intop_or(v1, v2);
    LUA_OPBXOR: Result := intop_xor(v1, v2);
    LUA_OPSHL: Result := luaV_shiftl(v1, v2);
    LUA_OPSHR: Result := luaV_shiftl(v1, -v2);
    LUA_OPUNM: Result := intop_sub(0, v1);
    LUA_OPBNOT: Result := intop_xor(not l_castS2U(0), v1);
    else begin
      lua_assert(0);
      Result := 0;
    end;
  end;
end;


//static lua_Number numarith (lua_State *L, int op, lua_Number v1,
//                                                  lua_Number v2)
function numarith(const L: Plua_State; const op: Integer;
  const v1, v2: lua_Number): lua_Number;
begin
  case (op) of
    LUA_OPADD: Result := luai_numadd(L, v1, v2);
    LUA_OPSUB: Result := luai_numsub(L, v1, v2);
    LUA_OPMUL: Result := luai_nummul(L, v1, v2);
    LUA_OPDIV: Result := luai_numdiv(L, v1, v2);
    LUA_OPPOW: Result := luai_numpow(L, v1, v2);
    LUA_OPIDIV: Result := luai_numidiv(L, v1, v2);
    LUA_OPUNM: Result := luai_numunm(L, v1);
    LUA_OPMOD: begin
      luai_nummod(L, v1, v2, Result);
    end;
    else begin
      lua_assert(0);
      Result := 0;
    end;
  end;
end;


procedure luaO_arith(const L: Plua_State; const op: Integer; const p1, p2, res: PTValue);
var
  i1, i2: lua_Integer;
  n1, n2: lua_Number;
begin
  case (op) of
    LUA_OPBAND, LUA_OPBOR, LUA_OPBXOR,
    LUA_OPSHL, LUA_OPSHR,
    LUA_OPBNOT: begin  //* operate only on integers */
      if (tointeger(p1, i1) and tointeger(p2, i2)) then
      begin
        setivalue(res, intarith(L, op, i1, i2));
        Exit;
      end;
    end;
    LUA_OPDIV, LUA_OPPOW: begin  //* operate only on floats */
      if (tonumber(p1, n1) and tonumber(p2, n2)) then
      begin
        setfltvalue(res, numarith(L, op, n1, n2));
        Exit;
      end;
    end;
    else begin  //* other operations */
      if (ttisinteger(p1) and ttisinteger(p2)) then
      begin
        setivalue(res, intarith(L, op, ivalue(p1), ivalue(p2)));
        Exit;
      end
      else if (tonumber(p1, n1) and tonumber(p2, n2)) then
      begin
        setfltvalue(res, numarith(L, op, n1, n2));
        Exit;
      end;
    end;
  end;
  //* could not perform raw operation; try metamethod */
  lua_assert(L <> Nil);  //* should not fail when folding (compile time) */
  luaT_trybinTM(L, p1, p2, res, TMS((op - LUA_OPADD) + ord(TM_ADD)));
end;

function luaO_str2num(const s: PChar; const o: PTValue): SizeUInt;
var
  i: lua_Integer;
  n: lua_Number;
  e: PChar;
begin
  e := l_str2int(s, i);
  if (e <> Nil) then  //* try as an integer */
    setivalue(o, i)
  else
  begin
    e := l_str2d(s, n);
    if (e <> Nil) then  //* else try as a float */
      setfltvalue(o, n)
    else
      Exit(0);  //* conversion failed */
  end;
  Result := (e - s) + 1;  //* success; return string size */
end;

function luaO_hexavalue(const c: Integer): Integer;
begin
  if (lisdigit(c)) then Result := c - ord('0')
  else Result := (ltolower(c) - ord('a')) + 10;
end;

(* maximum length of the conversion of a number to a string *)
const
  MAXNUMBER2STR = 50;

function luaO_hexavalue(const c: Char): Integer;
begin
  Result := luaO_hexavalue(ord(c));
end;

(*
** Convert a number object to a string
*)
procedure luaO_tostring(const L: Plua_State; const obj: StkId);
var
  buff: array [0..MAXNUMBER2STR-1] of char;
  len: SizeUInt;
begin
  lua_assert(ttisnumber(obj));
  if (ttisinteger(obj)) then
    len := lua_integer2str(@buff[0], sizeof(buff), ivalue(obj))
  else
  begin
    len := lua_number2str(buff, sizeof(buff), fltvalue(obj));
{$ifndef LUA_COMPAT_FLOATSTRING}
    if (buff[strspn(buff, '-0123456789')] = #0) then  //* looks like an int? */
    begin
      buff[len] := lua_getlocaledecpoint();
      inc(len);
      buff[len] := '0';  //* adds '.0' to result */
      inc(len);
    end;
{$endif}
  end;
  setsvalue2s(L, obj, luaS_newlstr(L, buff, len));
end;

//static void pushstr (lua_State *L, const char *str, size_t l)
procedure pushstr(const L: Plua_State; const str: PChar; const len: SizeUInt);
begin
  setsvalue2s(L, L^.top, luaS_newlstr(L, str, len));
  luaD_inctop(L);
end;


(*
** this function handles only '%d', '%c', '%f', '%p', and '%s'
   conventional formats, plus Lua-specific '%I' and '%U'
*)
function luaO_pushvfstring(const L: Plua_State; fmt: PChar; argp: array of const): PChar;
label top2str;
var
  n, arg_i: Integer;
  e, s: PChar;

  procedure arg_advance();
  begin
    inc(arg_i);
    if arg_i > high(argp) then // already past last argument?
      // raise error directly here, since this should never happen (behavior undefined in C)
      // luaG_runerror and the like use this function to format error message
      // so using it can potentially create infinite recursion
      raise ELuaError.CreateFmt(lerr_FormatArgMissing,[fmt]);
  end;

  procedure int_as_char();
  var
    buff: Byte;
  begin
    arg_advance();
    case argp[arg_i].VType of
      vtInteger: buff := argp[arg_i].VInteger;
      vtInt64: buff := argp[arg_i].VInt64^;
      vtQWord: buff := argp[arg_i].VQWord^;
      vtChar: buff := ord(argp[arg_i].VChar);
      else raise ELuaError.CreateFmt(lerr_FromatArgType,[fmt, arg_i]);
    end;
    if (lisprint(buff)) then
      pushstr(L, @buff, 1)
    else  //* non-printable character; print its code */
      luaO_pushfstring(L, '<\%d>', [cast_uchar(buff)]);
  end;

  procedure to_pointer();
  const
    ptr_buff_size__ = 4*sizeof(Pointer) + 8; //* should be enough space for a '%p' */
  var
    buff: array[0..ptr_buff_size__-1] of char;
    p: Pointer;
    len: Integer;
  begin
    arg_advance();
    case argp[arg_i].VType of
      vtPChar: p := argp[arg_i].VPChar;
      vtPointer: p := argp[arg_i].VPointer;
      vtPWideChar: p := argp[arg_i].VPWideChar;
      else raise ELuaError.CreateFmt(lerr_FromatArgType,[fmt, arg_i]);
    end;
    len := lua_pointer2str(@buff[0], sizeof(buff), p);
    pushstr(L, buff, len);
  end;

  procedure int_as_utf8();
  var
    v: Cardinal;
    buff: array[0..UTF8BUFFSZ-1] of char;
    len: Integer;
  begin
    arg_advance();
    case argp[arg_i].VType of
      vtInteger: v := Cardinal(argp[arg_i].VInteger);
      vtInt64: v := Cardinal(argp[arg_i].VInt64^);
      vtQWord: v := argp[arg_i].VQWord^;
      vtChar: v := ord(argp[arg_i].VChar);
      else raise ELuaError.CreateFmt(lerr_FromatArgType,[fmt, arg_i]);
    end;
    len := luaO_utf8esc(buff, v);
    pushstr(L, @buff[UTF8BUFFSZ - len], len);
  end;

begin
  n := 0;
  arg_i := -1; // next call to arg_advance() will set it to 0 (first argument)
  while true do
  begin
    e := strscan(fmt, '%');
    if (e = Nil) then Break;
    pushstr(L, fmt, e - fmt);
    case e[1] of
      's': begin  //* zero-terminated string */
        arg_advance();
        s := argp[arg_i].VPChar;
        if (s = Nil) then s := '(null)';
        pushstr(L, s, strlen(s));
      end;
      'c': begin  //* an 'int' as a character */
        int_as_char();
      end;
      'd',
      'I': begin  //* an 'int' */
        arg_advance();
        case argp[arg_i].VType of
          vtInteger: setivalue(L^.top, argp[arg_i].VInteger);
          vtInt64: setivalue(L^.top, argp[arg_i].VInt64^);
          vtQWord: setivalue(L^.top, argp[arg_i].VQWord^);
          vtChar: setivalue(L^.top, ord(argp[arg_i].VChar));
          else raise ELuaError.CreateFmt(lerr_FromatArgType,[fmt, arg_i]);
        end;
        goto top2str;
      end;
      (* // same as 'd'
      'I': begin  //* a 'lua_Integer' */
        setivalue(L^.top, cast(lua_Integer, va_arg(argp, l_uacInt)));
        goto top2str;
      end;
      *)
      'f': begin  //* a 'lua_Number' */
        arg_advance();
        case argp[arg_i].VType of
          vtInteger: setfltvalue(L^.top, argp[arg_i].VInteger);
          vtInt64: setfltvalue(L^.top, argp[arg_i].VInt64^);
          vtQWord: setfltvalue(L^.top, argp[arg_i].VQWord^);
          vtChar: setfltvalue(L^.top, ord(argp[arg_i].VChar));
          vtExtended: setfltvalue(L^.top, argp[arg_i].VExtended^);
          vtCurrency: setfltvalue(L^.top, argp[arg_i].VCurrency^);
          else raise ELuaError.CreateFmt(lerr_FromatArgType,[fmt, arg_i]);
        end;
      top2str:  //* convert the top element to a string */
        luaD_inctop(L);
        luaO_tostring(L, L^.top - 1);
      end;
      'p': begin  //* a pointer */
        to_pointer();
      end;
      'U': begin  //* an 'int' as a UTF-8 sequence */
        int_as_utf8();
      end;
      '%': begin
        pushstr(L, '%', 1);
      end;
      else begin
        luaG_runerror(L, 'invalid option "%%%c" to "lua_pushfstring"', [e[1]]);
      end;
    end;
    n := n + 2;
    fmt := e + 2;
  end;
  luaD_checkstack(L, 1);
  pushstr(L, fmt, strlen(fmt));
  if (n > 0) then luaV_concat(L, n + 1);
  Result := svalue(L^.top - 1);
end;

function luaO_pushfstring(const L: Plua_State; const fmt: PChar; argp: array of const): PChar;
begin
  Result := luaO_pushvfstring(L, fmt, argp);
end;

(* number of chars of a literal string without the ending \0 *)
//#define LL(x) (sizeof(x)/sizeof(char) - 1)

const
  RETS = '...';
  PRE  = '[string "';
  POS  = '"]';

//#define addstr(a,b,l) ( memcpy(a,b,(l) * sizeof(char)), a += (l) )
procedure addstr(var a: pchar; const b: PChar; const l: SizeUInt);
begin
  memcpy(a,b,l * sizeof(char));
  a := a + l;
end;

procedure luaO_chunkid(out_: PChar; const source: PChar; bufflen: SizeUInt);
var
  len: SizeUInt;
  nl: PChar;
begin
  len := strlen(source);
  if (source^ = '=') then  //* 'literal' source */
  begin
    if (len <= bufflen) then //* small enough? */
      memcpy(out_, source + 1, len * sizeof(char))
    else   //* truncate it */
    begin
      addstr(out_, source + 1, bufflen - 1);
      out_^ := #0;
    end;
  end
  else if (source^ = '@') then  //* file name */
  begin
    if (len <= bufflen) then //* small enough? */
      memcpy(out_, source + 1, len * sizeof(char))
    else   //* add '...' before rest of name */
    begin
      addstr(out_, RETS, Length(RETS));
      bufflen := bufflen - Length(RETS);
      memcpy(out_, source + 1 + len - bufflen, bufflen * sizeof(char));
    end;
  end
  else   //* string; format as [string "source"] */
  begin
    nl := strscan(source, ESC_n);  //* find first new line (if any) */
    addstr(out_, PRE, Length(PRE));  //* add prefix */
    bufflen := bufflen - (Length(PRE + RETS + POS) + 1);  //* save space for prefix+suffix+'\0' */
    if (len < bufflen) and (nl = Nil) then  //* small one-line source? */
      addstr(out_, source, len)  //* keep it */
    else
    begin
      if (nl <> Nil) then len := nl - source;  //* stop at first newline */
      if (len > bufflen) then len := bufflen;
      addstr(out_, source, len);
      addstr(out_, RETS, Length(RETS));
    end;
    memcpy(out_, PChar(POS), (Length(POS) + 1) * sizeof(char));
  end;
end;

end.

