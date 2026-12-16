unit lbitlib;
(*
** Standard library for bitwise operations
** See Copyright Notice in fp_lua.pas
*)
{$i defines.inc}

interface

uses
  fplua_common, fplua_types;

//LUAMOD_API int (luaopen_bit32) (lua_State *L);
function luaopen_bit32(const L: Plua_State): Integer;

implementation

uses
  fp_lua,
  lauxlib;

{$if defined(LUA_COMPAT_BITLIB)}

//#define pushunsigned(L,n)       lua_pushinteger(L, (lua_Integer)(n))
procedure pushunsigned(const L: Plua_State; const n: lua_Unsigned);
begin
  lua_pushinteger(L, lua_Integer(n));
end;

//#define checkunsigned(L,i)      ((lua_Unsigned)luaL_checkinteger(L,i))
function checkunsigned(const L: Plua_State; const i: Integer): lua_Unsigned;
begin
  Result := lua_Unsigned(luaL_checkinteger(L,i));
end;

(* number of bits to consider in a number *)
{$if not declared(LUA_NBITS)}
const
  LUA_NBITS  =  32;
{$endif}


(*
** a lua_Unsigned with its first LUA_NBITS bits equal to 1. (Shift must
** be made in two parts to avoid problems when LUA_NBITS is equal to the
** number of bits in a lua_Unsigned.)
*)
const
  ALLONES =  not(( (not lua_Unsigned(0)) shl (LUA_NBITS - 1) ) shl 1);


(* macro to trim extra bits *)
//#define trim(x)         ((x) & ALLONES)
function trim(const x: lua_Unsigned): lua_Unsigned;
begin
  Result := x and ALLONES;
end;

(* builds a number with 'n' ones (1 <= n <= LUA_NBITS) *)
//#define mask(n)         (~((ALLONES << 1) << ((n) - 1)))
function mask(const n: Integer): lua_Unsigned;
begin
  Result := not( (ALLONES shl 1) shl (n - 1) );
end;

//static lua_Unsigned andaux (lua_State *L)
function andaux(const L: Plua_State): lua_Unsigned;
var
  i, n: Integer;
  r: lua_Unsigned;
begin
  n := lua_gettop(L);
  r := not lua_Unsigned(0);
  for i := 1 to n do
    r := r and checkunsigned(L, i);
  Result := r and ALLONES;
end;


//static int b_and (lua_State *L)
function b_and(const L: Plua_State): Integer;
var
  r: lua_Unsigned;
begin
  r := andaux(L);
  pushunsigned(L, r);
  Result := 1;
end;


//static int b_test (lua_State *L)
function b_test(const L: Plua_State): Integer;
var
  r: lua_Unsigned;
begin
  r := andaux(L);
  lua_pushboolean(L, r <> 0);
  Result := 1;
end;


//static int b_or (lua_State *L)
function b_or(const L: Plua_State): Integer;
var
  i, n: Integer;
  r: lua_Unsigned;
begin
  n := lua_gettop(L);
  r := 0;
  for i := 1 to n do
    r := r or checkunsigned(L, i);
  pushunsigned(L, r and ALLONES);
  Result := 1;
end;


//static int b_xor (lua_State *L)
function b_xor(const L: Plua_State): Integer;
var
  i, n: Integer;
  r: lua_Unsigned;
begin
  n := lua_gettop(L);
  r := 0;
  for i := 1 to n do
    r := r xor checkunsigned(L, i);
  pushunsigned(L, r and ALLONES);
  Result := 1;
end;


//static int b_not (lua_State *L)
function b_not(const L: Plua_State): Integer;
var
  r: lua_Unsigned;
begin
  r := not checkunsigned(L, 1);
  pushunsigned(L, r and ALLONES);
  Result := 1;
end;


//static int b_shift (lua_State *L, lua_Unsigned r, lua_Integer i)
function b_shift(const L: Plua_State; r: lua_Unsigned; i: lua_Integer): Integer;
begin
  if (i < 0) then  //* shift right? */
  begin
    i := -i;
    r := r and ALLONES;
    if (i >= LUA_NBITS) then r := 0
    else r := r shr i;
  end
  else  //* shift left */
  begin
    if (i >= LUA_NBITS) then r := 0
    else r := r shl i;
    r := r and ALLONES;
  end;
  pushunsigned(L, r);
  Result := 1;
end;


//static int b_lshift (lua_State *L)
function b_lshift(const L: Plua_State): Integer;
begin
  Result := b_shift(L, checkunsigned(L, 1), luaL_checkinteger(L, 2));
end;


//static int b_rshift (lua_State *L)
function b_rshift(const L: Plua_State): Integer;
begin
  Result := b_shift(L, checkunsigned(L, 1), -luaL_checkinteger(L, 2));
end;


//static int b_arshift (lua_State *L)
function b_arshift(const L: Plua_State): Integer;
var
  r: lua_Unsigned;
  i: lua_Integer;
begin
  r := checkunsigned(L, 1);
  i := luaL_checkinteger(L, 2);
  if (i < 0) or ( (r and ( lua_Unsigned(1) shl (LUA_NBITS - 1) )) = 0 ) then
    Result := b_shift(L, r, -i)
  else  //* arithmetic shift for 'negative' number */
  begin
    if (i >= LUA_NBITS) then r := ALLONES
    else
      r := trim((r shr i) or not (trim(not lua_Unsigned(0)) shr i));  //* add signal bit */
    pushunsigned(L, r);
    Result := 1;
  end;
end;


//static int b_rot (lua_State *L, lua_Integer d)
function b_rot(const L: Plua_State; const d: lua_Integer): Integer;
var
  r: lua_Unsigned;
  i: Integer;
begin
  r := checkunsigned(L, 1);
  i := d and (LUA_NBITS - 1);  //* i = d % NBITS */
  r := r and ALLONES;
  if (i <> 0) then //* avoid undefined shift of LUA_NBITS when i == 0 */
    r := (r shl i) or (r shr (LUA_NBITS - i));
  pushunsigned(L, trim(r));
  Result := 1;
end;


//static int b_lrot (lua_State *L)
function b_lrot(const L: Plua_State): Integer;
begin
  Result := b_rot(L, luaL_checkinteger(L, 2));
end;


//static int b_rrot (lua_State *L)
function b_rrot(const L: Plua_State): Integer;
begin
  Result := b_rot(L, -luaL_checkinteger(L, 2));
end;


(*
** get field and width arguments for field-manipulation functions,
** checking whether they are valid.
** ('luaL_error' called without 'return' to avoid later warnings about
** 'width' being used uninitialized.)
*)
//static int fieldargs (lua_State *L, int farg, int *width)
function fieldargs(const L: Plua_State; const farg: Integer; out width: Integer): Integer;
var
  f, w: lua_Integer;
begin
  f := luaL_checkinteger(L, farg);
  w := luaL_optinteger(L, farg + 1, 1);
  luaL_argcheck(L, 0 <= f, farg, 'field cannot be negative');
  luaL_argcheck(L, 0 < w, farg + 1, 'width must be positive');
  if (f + w) > LUA_NBITS then
    luaL_error(L, 'trying to access non-existent bits');
  width := w;
  Result := f;
end;


//static int b_extract (lua_State *L)
function b_extract(const L: Plua_State): Integer;
var
  w, f: Integer;
  r: lua_Unsigned;
begin
  r := checkunsigned(L, 1) and ALLONES;
  f := fieldargs(L, 2, w);
  r := (r shr f) and mask(w);
  pushunsigned(L, r);
  Result := 1;
end;


//static int b_replace (lua_State *L)
function b_replace(const L: Plua_State): Integer;
var
  w, f: Integer;
  r, v, m: lua_Unsigned;
begin
  r := checkunsigned(L, 1) and ALLONES;
  v := checkunsigned(L, 2) and ALLONES;
  f := fieldargs(L, 3, w);
  m := mask(w);
  r := (r and not (m shl f)) or ((v and m) shl f);
  pushunsigned(L, r);
  Result := 1;
end;


const
  bitlib_count = 12;
  bitlib: array[0..bitlib_count] of luaL_Reg =
  (
    (name: 'arshift'; func: @b_arshift),
    (name: 'band'; func: @b_and),
    (name: 'bnot'; func: @b_not),
    (name: 'bor'; func: @b_or),
    (name: 'bxor'; func: @b_xor),
    (name: 'btest'; func: @b_test),
    (name: 'extract'; func: @b_extract),
    (name: 'lrotate'; func: @b_lrot),
    (name: 'lshift'; func: @b_lshift),
    (name: 'replace'; func: @b_replace),
    (name: 'rrotate'; func: @b_rrot),
    (name: 'rshift'; func: @b_rshift),
    (name: Nil; func: Nil)
  );



function luaopen_bit32(const L: Plua_State): Integer;
begin
  luaL_newlib(L, bitlib);
  Result := 1;
end;


{$else}


function luaopen_bit32(const L: Plua_State): Integer;
begin
  Result := luaL_error(L, 'library "bit32" has been deprecated');
end;

{$endif}

end.

