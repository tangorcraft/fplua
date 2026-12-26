unit lmathlib;
(*
** Standard mathematical library
** See Copyright Notice in lua.h
*)
{$i defines.inc}

interface

uses
  fplua_types, fplua_common;

//LUAMOD_API int (luaopen_math) (lua_State *L);
function luaopen_math(const L: Plua_State): Integer;

implementation

uses
  Math, fp_lua, lauxlib, lctype;

const
  PI = 3.141592653589793238462643383279502884;


{#if !defined(l_rand)}            //* { */
{#if defined(LUA_USE_POSIX)}
//#define l_rand()        random()
//#define l_srand(x)      srandom(x)
//#define L_RANDMAX       2147483647      //* (2^31 - 1), following POSIX */
{#else}
//#define l_rand()        rand()
//#define l_srand(x)      srand(x)
//#define L_RANDMAX       RAND_MAX
{#endif}
{#endif}                          //* } */\
(** using Random and RandSeed
const
  L_RANDMAX = MaxInt;
function l_rand(): Integer;
begin
  // pascal random is 0 <= X < max, rand() is 0 <= X <= max
  Result := Random(L_RANDMAX+1);
end;
procedure l_srand(const x: Cardinal);
begin
  RandSeed := x;
end;
*)

//static int math_abs (lua_State *L)
function math_abs(const L: Plua_State): Integer;
var
  n: lua_Integer;
begin
  if (lua_isinteger(L, 1)) then
  begin
    n := lua_tointeger(L, 1);
    if (n < 0) then n := lua_Integer(0 - lua_Unsigned(n));
    lua_pushinteger(L, n);
  end
  else
    lua_pushnumber(L, Abs(luaL_checknumber(L, 1)));
  Result := 1;
end;

//static int math_sin (lua_State *L)
function math_sin(const L: Plua_State): Integer;
begin
  lua_pushnumber(L, sin(luaL_checknumber(L, 1)));
  Result := 1;
end;

//static int math_cos (lua_State *L)
function math_cos(const L: Plua_State): Integer;
begin
  lua_pushnumber(L, cos(luaL_checknumber(L, 1)));
  Result := 1;
end;

//static int math_tan (lua_State *L)
function math_tan(const L: Plua_State): Integer;
begin
  lua_pushnumber(L, tan(luaL_checknumber(L, 1)));
  Result := 1;
end;

//static int math_asin (lua_State *L)
function math_asin(const L: Plua_State): Integer;
begin
  lua_pushnumber(L, ArcSin(luaL_checknumber(L, 1)));
  Result := 1;
end;

//static int math_acos (lua_State *L)
function math_acos(const L: Plua_State): Integer;
begin
  lua_pushnumber(L, ArcCos(luaL_checknumber(L, 1)));
  Result := 1;
end;

//static int math_atan (lua_State *L)
function math_atan(const L: Plua_State): Integer;
var
  y, x: lua_Number;
begin
  y := luaL_checknumber(L, 1);
  x := luaL_optnumber(L, 2, 1);
  lua_pushnumber(L, ArcTan2(y, x));
  Result := 1;
end;


//static int math_toint (lua_State *L)
function math_toint(const L: Plua_State): Integer;
var
  valid: Boolean;
  n: lua_Integer;
begin
  n := lua_tointegerx(L, 1, @valid);
  if (valid) then
    lua_pushinteger(L, n)
  else
  begin
    luaL_checkany(L, 1);
    lua_pushnil(L);  //* value is not convertible to integer */
  end;
  Result := 1;
end;


//static void pushnumint (lua_State *L, lua_Number d)
procedure pushnumint(const L: Plua_State; const d: lua_Number);
var
  n: lua_Integer;
begin
  if (lua_numbertointeger(d, n)) then //* does 'd' fit in an integer? */
    lua_pushinteger(L, n)  //* result is integer */
  else
    lua_pushnumber(L, d);  //* result is float */
end;


//static int math_floor (lua_State *L)
function math_floor(const L: Plua_State): Integer;
var
  d: lua_Number;
begin
  if (lua_isinteger(L, 1)) then
    lua_settop(L, 1)  //* integer is its own floor */
  else
  begin
    d := l_floor(luaL_checknumber(L, 1));
    pushnumint(L, d);
  end;
  Result := 1;
end;


//static int math_ceil (lua_State *L)
function math_ceil(const L: Plua_State): Integer;
var
  d: lua_Number;

  procedure l_ceil(const x: lua_Number);
  begin
    d := Int(x) + ord(Frac(x) > 0);
  end;

begin
  if (lua_isinteger(L, 1)) then
    lua_settop(L, 1)  //* integer is its own ceil */
  else
  begin
    //d = l_mathop(ceil)(luaL_checknumber(L, 1));
    l_ceil(luaL_checknumber(L, 1));
    pushnumint(L, d);
  end;
  Result := 1;
end;


//static int math_fmod (lua_State *L)
function math_fmod(const L: Plua_State): Integer;
var
  d: lua_Integer;
begin
  if (lua_isinteger(L, 1) and lua_isinteger(L, 2)) then
  begin
    d := lua_tointeger(L, 2);
    if (lua_Unsigned(d) + 1) <= 1 then  //* special cases: -1 or 0 */
    begin
      luaL_argcheck(L, d <> 0, 2, 'zero');
      lua_pushinteger(L, 0);  //* avoid overflow with 0x80000... / -1 */
    end
    else
      lua_pushinteger(L, lua_tointeger(L, 1) mod d);
  end
  else
    lua_pushnumber(L, FMod(luaL_checknumber(L, 1), luaL_checknumber(L, 2)));
  Result := 1;
end;


(*
** next function does not use 'modf', avoiding problems with 'double*'
** (which is not compatible with 'float*') when lua_Number is not
** 'double'.
*)
//static int math_modf (lua_State *L)
function math_modf(const L: Plua_State): Integer;
var
  n, ip: lua_Number;
begin
  if (lua_isinteger(L ,1)) then
  begin
    lua_settop(L, 1);  //* number is its own integer part */
    lua_pushnumber(L, 0);  //* no fractional part */
  end
  else
  begin
    n := luaL_checknumber(L, 1);
    ///* integer part (rounds toward zero) */
    //lua_Number ip = (n < 0) ? l_mathop(ceil)(n) : l_mathop(floor)(n);
    ip := Int(n);
    pushnumint(L, ip);
    ///* fractional part (test needed for inf/-inf) */
    if (n = ip) then
      lua_pushnumber(L, 0.0)
    //else lua_pushnumber(L, (n - ip)); // TODO which one?
    else lua_pushnumber(L, Frac(n));
  end;
  Result := 2;
end;


//static int math_sqrt (lua_State *L)
function math_sqrt(const L: Plua_State): Integer;
begin
  lua_pushnumber(L, sqrt(luaL_checknumber(L, 1)));
  Result := 1;
end;


//static int math_ult (lua_State *L)
function math_ult(const L: Plua_State): Integer;
var
  a, b: lua_Integer;
begin
  a := luaL_checkinteger(L, 1);
  b := luaL_checkinteger(L, 2);
  lua_pushboolean(L, lua_Unsigned(a) < lua_Unsigned(b));
  Result := 1;
end;

//static int math_log (lua_State *L)
function math_log(const L: Plua_State): Integer;
var
  x, res, base: lua_Number;
begin
  x := luaL_checknumber(L, 1);
  if (lua_isnoneornil(L, 2)) then
    res := Ln(x)
  else
  begin
    base := luaL_checknumber(L, 2);
//#if !defined(LUA_USE_C89)
    if (base = 2.0) then
      res := Log2(x)
    else
//#endif
    if (base = 10.0) then
      res := Log10(x)
    else
      res := LogN(base, x);
  end;
  lua_pushnumber(L, res);
  Result := 1;
end;

//static int math_exp (lua_State *L)
function math_exp(const L: Plua_State): Integer;
begin
  lua_pushnumber(L, Exp(luaL_checknumber(L, 1)));
  Result := 1;
end;

//static int math_deg (lua_State *L)
function math_deg(const L: Plua_State): Integer;
begin
  lua_pushnumber(L, luaL_checknumber(L, 1) * (180.0 / PI));
  Result := 1;
end;

//static int math_rad (lua_State *L)
function math_rad(const L: Plua_State): Integer;
begin
  lua_pushnumber(L, luaL_checknumber(L, 1) * (PI / 180.0));
  Result := 1;
end;


//static int math_min (lua_State *L)
function math_min(const L: Plua_State): Integer;
var
  n, imin, i: Integer;
begin
  n := lua_gettop(L);  //* number of arguments */
  imin := 1;  //* index of current minimum value */
  luaL_argcheck(L, n >= 1, 1, 'value expected');
  for i := 2 to n do
  begin
    if (lua_compare(L, i, imin, LUA_OPLT)) then
      imin := i;
  end;
  lua_pushvalue(L, imin);
  Result := 1;
end;


//static int math_max (lua_State *L)
function math_max(const L: Plua_State): Integer;
var
  n, imax, i: Integer;
begin
  n := lua_gettop(L);  //* number of arguments */
  imax := 1;  //* index of current maximum value */
  luaL_argcheck(L, n >= 1, 1, 'value expected');
  for i := 2 to n do
  begin
    if (lua_compare(L, imax, i, LUA_OPLT)) then
      imax := i;
  end;
  lua_pushvalue(L, imax);
  Result := 1;
end;

(*
** This function uses 'double' (instead of 'lua_Number') to ensure that
** all bits from 'l_rand' can be represented, and that 'RANDMAX + 1.0'
** will keep full precision (ensuring that 'r' is always less than 1.0.)
*)
//static int math_random (lua_State *L)
(*{
  lua_Integer low, up;
  double r = (double)l_rand() * (1.0 / ((double)L_RANDMAX + 1.0));
  switch (lua_gettop(L)) {  /* check number of arguments */
    case 0: {  /* no arguments */
      lua_pushnumber(L, (lua_Number)r);  /* Number between 0 and 1 */
      return 1;
    }
    case 1: {  /* only upper limit */
      low = 1;
      up = luaL_checkinteger(L, 1);
      break;
    }
    case 2: {  /* lower and upper limits */
      low = luaL_checkinteger(L, 1);
      up = luaL_checkinteger(L, 2);
      break;
    }
    default: return luaL_error(L, "wrong number of arguments");
  }
  /* random integer in the interval [low, up] */
  luaL_argcheck(L, low <= up, 1, "interval is empty");
  luaL_argcheck(L, low >= 0 || up <= LUA_MAXINTEGER + low, 1,
                   "interval too large");
  r *= (double)(up - low) + 1.0;
  lua_pushinteger(L, (lua_Integer)r + low);
  return 1;
}*)

{*
** Lua
** math.random() random number in [0.0, 1.0)
** math.random(N) random number in [1, N]
** math.random(M, N) random number in [M, N]
** Pascal
** Random() random number in [0.0, 1.0)
** Random(N) random number in [0, N)
*}
function math_random(const L: Plua_State): Integer;
var
  low, up, r: lua_Integer;
begin
  case (lua_gettop(L)) of  //* check number of arguments */
    0: begin //* no arguments */
      lua_pushnumber(L, Random());  //* Number between 0 and 1 */
      Exit(1);
    end;
    1: begin //* only upper limit */
      low := 1;
      up := luaL_checkinteger(L, 1);
    end;
    2: begin //* lower and upper limits */
      low := luaL_checkinteger(L, 1);
      up := luaL_checkinteger(L, 2);
    end;
    else Exit( luaL_error(L, 'wrong number of arguments') );
  end;
  //* random integer in the interval [low, up] */
  luaL_argcheck(L, low <= up, 1, 'interval is empty');
  luaL_argcheck(L, (low >= 0) or (up <= (LUA_MAXINTEGER + low)), 1,
                   'interval too large');
  r := Random(up - low + 1) + low;
  lua_pushinteger(L, r);
  Result := 1;
end;

//static int math_randomseed (lua_State *L)
function math_randomseed(const L: Plua_State): Integer;
begin
  //l_srand((unsigned int)(lua_Integer)luaL_checknumber(L, 1));
  RandSeed := lua_Integer(luaL_checknumber(L, 1));
  //(void)l_rand(); /* discard first value to avoid undesirable correlations */
  Random();
  Result := 0;
end;


//static int math_type (lua_State *L)
function math_type(const L: Plua_State): Integer;
begin
  if (lua_type(L, 1) = LUA_TNUMBER) then
  begin
    if (lua_isinteger(L, 1)) then
      lua_pushliteral(L, 'integer')
    else
      lua_pushliteral(L, 'float');
  end
  else
  begin
    luaL_checkany(L, 1);
    lua_pushnil(L);
  end;
  Result := 1;
end;


(*
** ===================================================================
** Deprecated functions (for compatibility only)
** ===================================================================
*)
{$if defined(LUA_COMPAT_MATHLIB)}

//static int math_cosh (lua_State *L)
function math_cosh(const L: Plua_State): Integer;
begin
  lua_pushnumber(L, CosH(luaL_checknumber(L, 1)));
  Result := 1;
end;

//static int math_sinh (lua_State *L)
function math_sinh(const L: Plua_State): Integer;
begin
  lua_pushnumber(L, SinH(luaL_checknumber(L, 1)));
  Result := 1;
end;

//static int math_tanh (lua_State *L)
function math_tanh(const L: Plua_State): Integer;
begin
  lua_pushnumber(L, TanH(luaL_checknumber(L, 1)));
  Result := 1;
end;

//static int math_pow (lua_State *L)
function math_pow(const L: Plua_State): Integer;
var
  x, y: lua_Number;
begin
  x := luaL_checknumber(L, 1);
  y := luaL_checknumber(L, 2);
  lua_pushnumber(L, Power(x, y));
  Result := 1;
end;

//static int math_frexp (lua_State *L)
function math_frexp(const L: Plua_State): Integer;
var
  m: lua_Number;
  e: Integer;
begin
  Frexp(luaL_checknumber(L, 1), m, e);
  lua_pushnumber(L, m);
  lua_pushinteger(L, e);
  Result := 2;
end;

//static int math_ldexp (lua_State *L)
function math_ldexp(const L: Plua_State): Integer;
var
  x: lua_Number;
  ep: Integer;
begin
  x := luaL_checknumber(L, 1);
  ep := luaL_checkinteger(L, 2);
  lua_pushnumber(L, Ldexp(x, ep));
  Result := 1;
end;

//static int math_log10 (lua_State *L)
function math_log10(const L: Plua_State): Integer;
begin
  lua_pushnumber(L, Log10(luaL_checknumber(L, 1)));
  Result := 1;
end;

{$endif}
(* =================================================================== *)



const
  {$if defined(LUA_COMPAT_MATHLIB)}
  mathlib_count = 35;
  {$else}
  mathlib_count = 27;
  {$endif}
  mathlib: array[0..mathlib_count] of luaL_Reg =
  (
    (name: 'abs'; func: @math_abs),
    (name: 'acos'; func: @math_acos),
    (name: 'asin'; func: @math_asin),
    (name: 'atan'; func: @math_atan),
    (name: 'ceil'; func: @math_ceil),
    (name: 'cos'; func: @math_cos),
    (name: 'deg'; func: @math_deg),
    (name: 'exp'; func: @math_exp),
    (name: 'tointeger'; func: @math_toint),
    (name: 'floor'; func: @math_floor),
    (name: 'fmod'; func: @math_fmod),
    (name: 'ult'; func: @math_ult),
    (name: 'log'; func: @math_log),
    (name: 'max'; func: @math_max),
    (name: 'min'; func: @math_min),
    (name: 'modf'; func: @math_modf),
    (name: 'rad'; func: @math_rad),
    (name: 'random'; func: @math_random),
    (name: 'randomseed'; func: @math_randomseed),
    (name: 'sin'; func: @math_sin),
    (name: 'sqrt'; func: @math_sqrt),
    (name: 'tan'; func: @math_tan),
    (name: 'type'; func: @math_type),
  {$if defined(LUA_COMPAT_MATHLIB)}
    (name: 'atan2'; func: @math_atan),
    (name: 'cosh'; func: @math_cosh),
    (name: 'sinh'; func: @math_sinh),
    (name: 'tanh'; func: @math_tanh),
    (name: 'pow'; func: @math_pow),
    (name: 'frexp'; func: @math_frexp),
    (name: 'ldexp'; func: @math_ldexp),
    (name: 'log10'; func: @math_log10),
  {$endif}
    //* placeholders */
    (name: 'pi'; func: Nil),
    (name: 'huge'; func: Nil),
    (name: 'maxinteger'; func: Nil),
    (name: 'mininteger'; func: Nil),
    (name: Nil; func: Nil)
  );


(*
** Open math library
*)
function luaopen_math(const L: Plua_State): Integer;
begin
  luaL_newlib(L, mathlib);
  lua_pushnumber(L, PI);
  lua_setfield(L, -2, 'pi');
  lua_pushnumber(L, HUGE_VAL);
  lua_setfield(L, -2, 'huge');
  lua_pushinteger(L, LUA_MAXINTEGER);
  lua_setfield(L, -2, 'maxinteger');
  lua_pushinteger(L, LUA_MININTEGER);
  lua_setfield(L, -2, 'mininteger');
  Result := 1;
end;

end.

