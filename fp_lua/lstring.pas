unit lstring;
(*
** String table (keep all strings handled by Lua)
** See Copyright Notice in lua.h
*)
{$i defines.inc}

interface

uses
  fplua_common, fplua_types;

function sizelstring(const l: SizeUInt): SizeUInt;

function sizeludata(const l: SizeUInt): SizeUInt;
function sizeudata(const u: PUdata): SizeUInt;

// This routine requires string literal in parameter s
// but it is not possible to ensure this in pascal
function luaS_newliteral(const L: Plua_State; const s: string): PTString;

(*
** test whether a string is a reserved word
*)
function isreserved(const s: PTString): Boolean;

(*
** equality for short strings, which are always internalized
*)
function eqshrstr(const a, b: PTString): Boolean;

//LUAI_FUNC unsigned int luaS_hash (const char *str, size_t l, unsigned int seed);
function luaS_hash(const str: PChar; l: SizeUInt; const seed: Cardinal): Cardinal;
//LUAI_FUNC unsigned int luaS_hashlongstr (TString *ts);
function luaS_hashlongstr(const ts: PTString): Cardinal;
//LUAI_FUNC int luaS_eqlngstr (TString *a, TString *b);
function luaS_eqlngstr(const a, b: PTString): Boolean;
//LUAI_FUNC void luaS_resize (lua_State *L, int newsize);
procedure luaS_resize(const L: Plua_State; const newsize: Integer);
//LUAI_FUNC void luaS_clearcache (global_State *g);
procedure luaS_clearcache(const g: Pglobal_State);
//LUAI_FUNC void luaS_init (lua_State *L);
procedure luaS_init(const L: Plua_State);
//LUAI_FUNC void luaS_remove (lua_State *L, TString *ts);
procedure luaS_remove(const L: Plua_State; const ts: PTString);
//LUAI_FUNC Udata *luaS_newudata (lua_State *L, size_t s);
function luaS_newudata(const L: Plua_State; const s: SizeUInt): PUdata;
//LUAI_FUNC TString *luaS_newlstr (lua_State *L, const char *str, size_t l);
function luaS_newlstr(const L: Plua_State; const str: PChar; const len: SizeUInt): PTString;
//LUAI_FUNC TString *luaS_new (lua_State *L, const char *str);
function luaS_new(const L: Plua_State; const str: PChar): PTString;
//LUAI_FUNC TString *luaS_createlngstrobj (lua_State *L, size_t l);
function luaS_createlngstrobj(const L: Plua_State; const len: SizeUInt): PTString;


implementation

uses
  SysUtils, fplua_sysutils,
  lgc, lmem, lobject, lstate;

const
  MEMERRMSG = 'not enough memory';


(*
** Lua will use at most ~(2^LUAI_HASHLIMIT) bytes from a string to
** compute its hash
*)
//#if !defined(LUAI_HASHLIMIT)
const
  LUAI_HASHLIMIT = 5;
//#endif

(*
** creates a new string object
*)
//static TString *createstrobj (lua_State *L, size_t l, int tag, unsigned int h)
function createstrobj(const L: Plua_State; const len: SizeUInt; const tag: Integer;
  const h: Cardinal): PTString;
var
  o: PGCObject;
  totalsize: SizeUInt; //* total size of TString object */
begin
  totalsize := sizelstring(len);
  o := luaC_newobj(L, tag, totalsize);
  Result := gco2ts(o);
  Result^.hash := h;
  Result^.extra := 0;
  getstr(Result)[len] := #0;  //* ending 0 */
end;


(*
** checks whether short string exists and reuses it or creates a new one
*)
//static TString *internshrstr (lua_State *L, const char *str, size_t l)
function internshrstr(const L: Plua_State; const str: PChar; const len: SizeUInt): PTString;
var
  g: Pglobal_State;
  h: Cardinal;
  list: PPTString;
begin
  g := L^.l_G;
  h := luaS_hash(str, len, g^.seed);
  list := @g^.strt.hash[lmod(h, g^.strt.size)];
  lua_assert(str <> Nil);  //* otherwise 'memcmp'/'memcpy' are undefined */
  Result := list^;
  while (Result <> Nil) do
  begin
    if (len = Result^.shrlen) and
        memcmp(str, getstr(Result), len * sizeof(char)) then
    begin
      //* found! */
      if isdead(g, PGCObject(Result)) then //* dead (but not collected yet)? */
        changewhite(PGCObject(Result)^);  //* resurrect it */
      Exit;
    end;
    Result := Result^.u_hnext;
  end;
  if (g^.strt.nuse >= g^.strt.size) and (g^.strt.size <= (MAX_INT div 2)) then
  begin
    luaS_resize(L, g^.strt.size * 2);
    list := @g^.strt.hash[lmod(h, g^.strt.size)];  //* recompute with new size */
  end;
  Result := createstrobj(L, len, LUA_TSHRSTR, h);
  memcpy(getstr(Result), str, len * sizeof(char));
  Result^.shrlen := cast_byte(len);
  Result^.u_hnext := list^;
  list^ := Result;
  inc(g^.strt.nuse);
end;


//#define sizelstring(l)  (sizeof(union UTString) + ((l) + 1) * sizeof(char))
function sizelstring(const l: SizeUInt): SizeUInt;
begin
  Result := SizeOf(UTString) + (l + 1) * sizeof(Char);
end;

//#define sizeludata(l) (sizeof(union UUdata) + (l))
function sizeludata(const l: SizeUInt): SizeUInt;
begin
  Result := SizeOf(UUdata) + l;
end;

//#define sizeudata(u)  sizeludata((u)->len)
function sizeudata(const u: PUdata): SizeUInt;
begin
  Result := SizeOf(UUdata) + u^.len;
end;

//#define luaS_newliteral(L, s) (luaS_newlstr(L, "" s, \
//                                 (sizeof(s)/sizeof(char))-1))
function luaS_newliteral(const L: Plua_State; const s: string): PTString;
begin
  Result := luaS_newlstr(L, @s[1], length(s));
end;

//#define isreserved(s) ((s)->tt == LUA_TSHRSTR && (s)->extra > 0)
function isreserved(const s: PTString): Boolean;
begin
  Result := (s^.header.tt = LUA_TSHRSTR) and (s^.extra > 0);
end;

//#define eqshrstr(a,b) check_exp((a)->tt == LUA_TSHRSTR, (a) == (b))
function eqshrstr(const a, b: PTString): Boolean;
begin
  lua_assert(a^.header.tt = LUA_TSHRSTR);
  Result := (a = b);
end;

function luaS_hash(const str: PChar; l: SizeUInt; const seed: Cardinal): Cardinal;
var
  step: SizeUInt;
begin
  Result := seed xor Cardinal(l);
  step := (l shr LUAI_HASHLIMIT) + 1;
  while (l >= step) do
  begin
    Result := Result xor ((Result shl 5) + (Result shr 2) + cast_byte(str[l - 1]));
    l := l - step;
  end;
end;

function luaS_hashlongstr(const ts: PTString): Cardinal;
begin
  lua_assert(ts^.header.tt = LUA_TLNGSTR);
  if (ts^.extra = 0) then //* no hash? */
  begin
    ts^.hash := luaS_hash(getstr(ts), ts^.u_lnglen, ts^.hash);
    ts^.extra := 1;  //* now it has its hash */
  end;
  Result := ts^.hash;
end;

(*
** equality for long strings
*)
function luaS_eqlngstr(const a, b: PTString): Boolean;
var
  len: SizeUInt;
begin
  len := a^.u_lnglen;
  lua_assert((a^.header.tt = LUA_TLNGSTR) and (b^.header.tt = LUA_TLNGSTR));
  Result := (a = b) or  //* same instance or... */
    ( (len = b^.u_lnglen) and  //* equal length and ... */
      memcmp(getstr(a), getstr(b), len) );  //* equal contents */
end;

(*
** resizes the string table
*)
procedure luaS_resize(const L: Plua_State; const newsize: Integer);
var
  i: Integer;
  tb: Pstringtable;
  p, hnext: PTString;
  h: Cardinal;
begin
  tb := @L^.l_G^.strt;
  if (newsize > tb^.size) then //* grow table if needed */
  begin
    luaM_reallocvector(L, tb^.hash, tb^.size, newsize, sizeof(PTString));
    for i := tb^.size to newsize-1 do
      tb^.hash[i] := Nil;
  end;
  for i := 0 to tb^.size-1 do //* rehash */
  begin
    p := tb^.hash[i];
    tb^.hash[i] := Nil;
    while (p <> nil) do  //* for each node in the list */
    begin
      hnext := p^.u_hnext;  //* save next */
      h := lmod(p^.hash, newsize);  //* new position */
      p^.u_hnext := tb^.hash[h];  //* chain it */
      tb^.hash[h] := p;
      p := hnext;
    end;
  end;
  if (newsize < tb^.size) then //* shrink table if needed */
  begin
    //* vanishing slice should be empty */
    lua_assert((tb^.hash[newsize] = Nil) and (tb^.hash[tb^.size - 1] = Nil));
    luaM_reallocvector(L, tb^.hash, tb^.size, newsize, sizeof(PTString));
  end;
  tb^.size := newsize;
end;

(*
** Clear API string cache. (Entries cannot be empty, so fill them with
** a non-collectable string.)
*)
procedure luaS_clearcache(const g: Pglobal_State);
var
  i, j: Integer;
begin
  for i := 0 to STRCACHE_N-1 do
    for j := 0 to STRCACHE_M-1 do
    begin
      if iswhite( PGCObject(g^.strcache[i][j]) ) then //* will entry be collected? */
        g^.strcache[i][j] := g^.memerrmsg;  //* replace it with something fixed */
    end;
end;

(*
** Initialize the string table and the string cache
*)
procedure luaS_init(const L: Plua_State);
var
  g: Pglobal_State;
  i, j: Integer;
begin
  g := L^.l_G;
  luaS_resize(L, MINSTRTABSIZE);  //* initial size of string table */
  //* pre-create memory-error message */
  g^.memerrmsg := luaS_newliteral(L, MEMERRMSG);
  luaC_fix(L, obj2gco(g^.memerrmsg));  //* it should never be collected */
  for i := 0 to STRCACHE_N-1 do //* fill cache with valid strings */
    for j := 0 to STRCACHE_M-1 do
      g^.strcache[i][j] := g^.memerrmsg;
end;

procedure luaS_remove(const L: Plua_State; const ts: PTString);
var
  tb: Pstringtable;
  p: PPTString;
begin
  tb := @L^.l_G^.strt;
  p := @tb^.hash[lmod(ts^.hash, tb^.size)];
  while (p^ <> ts) do //* find previous element */
    p := @(p^)^.u_hnext;
  p^ := (p^)^.u_hnext;  //* remove element from its list */
  dec(tb^.nuse);
end;

function luaS_newudata(const L: Plua_State; const s: SizeUInt): PUdata;
var
  o: PGCObject;
begin
  if s > (MAX_SIZE - sizeof(Udata)) then
    luaM_toobig(L);
  o := luaC_newobj(L, LUA_TUSERDATA, sizeludata(s));
  Result := gco2u(o);
  Result^.len := s;
  Result^.metatable := Nil;
  setuservalue(L, Result, luaO_nilobject);
end;

(*
** new string (with explicit length)
*)
function luaS_newlstr(const L: Plua_State; const str: PChar; const len: SizeUInt): PTString;
begin
  if (len <= LUAI_MAXSHORTLEN) then //* short string? */
    Result := internshrstr(L, str, len)
  else
  begin
    if len >= ( (MAX_SIZE - sizeof(TString)) div sizeof(char) ) then
      luaM_toobig(L);
    Result := luaS_createlngstrobj(L, len);
    memcpy(getstr(Result), str, len * sizeof(char));
  end;
end;

(*
** Create or reuse a zero-terminated string, first checking in the
** cache (using the string address as a key). The cache can contain
** only zero-terminated strings, so it is safe to use 'strcmp' to
** check hits.
*)
function luaS_new(const L: Plua_State; const str: PChar): PTString;
var
  i: Cardinal;
  j: Integer;
  p: PPTString;
begin
  i := point2uint(str) mod STRCACHE_N;  //* hash */
  p := @L^.l_G^.strcache[i][0];
  for j := 0 to STRCACHE_M-1 do
  begin
    if (strcomp(str, getstr(p[j])) = 0) then //* hit? */
      Exit( p[j] );  //* that is it */
  end;
  //* normal route */
  for j := STRCACHE_M - 1 downto 1 do
    p[j] := p[j - 1];  //* move out last element */
  //* new element is first in the list */
  p[0] := luaS_newlstr(L, str, strlen(str));
  Result := p[0];
end;

function luaS_createlngstrobj(const L: Plua_State; const len: SizeUInt): PTString;
begin
  Result := createstrobj(L, len, LUA_TLNGSTR, L^.l_G^.seed);
  Result^.u_lnglen := len;
end;

end.

