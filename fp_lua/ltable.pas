unit ltable;
(*
** Lua tables (hash)
** See Copyright Notice in lua.h
*)
{$i defines.inc}

interface

uses
  fplua_common, fplua_types;


function gnode(const t: PTable; const i: Integer): PNode;
function gval(const n: PNode): PTValue;
//function gnext(const n: PNode): Integer;
//function gnextp(const n: PNode): PInteger;


(* 'const' to avoid wrong writings that can mess up field 'next' *)
function gkey(const n: PNode): PTValue;

(*
** writable version of 'gkey'; allows updates to individual fields,
** but not to the whole (which has incompatible type)
*)
function wgkey(const n: PNode): PTValue;

procedure invalidateTMcache(const t: PTable);

(* true when 't' is using 'dummynode' as its hash part *)
function isdummy(const t: PTable): Boolean;

(* allocated size for hash nodes *)
function allocsizenode(const t: PTable): Integer;

(* returns the key, given the value of a table entry *)
function keyfromval(const v: PTValue): PTValue;

//LUAI_FUNC const TValue *luaH_getint (Table *t, lua_Integer key);
function luaH_getint(const t: PTable; const key: lua_Integer): PTValue;
//LUAI_FUNC void luaH_setint (lua_State *L, Table *t, lua_Integer key,
//                                                    TValue *value);
procedure luaH_setint(const L: Plua_State; const t: PTable;
  const key: lua_Integer; const value: PTValue);
//LUAI_FUNC const TValue *luaH_getshortstr (Table *t, TString *key);
function luaH_getshortstr(const t: PTable; const key: PTString): PTValue;
//LUAI_FUNC const TValue *luaH_getstr (Table *t, TString *key);
function luaH_getstr(const t: PTable; const key: PTString): PTValue;
//LUAI_FUNC const TValue *luaH_get (Table *t, const TValue *key);
function luaH_get(const t: PTable; const key: PTValue): PTValue;
//LUAI_FUNC TValue *luaH_newkey (lua_State *L, Table *t, const TValue *key);
function luaH_newkey(const L: Plua_State; const t: PTable; key: PTValue): PTValue;
//LUAI_FUNC TValue *luaH_set (lua_State *L, Table *t, const TValue *key);
function luaH_set(const L: Plua_State; const t: PTable; const key: PTValue): PTValue;
//LUAI_FUNC Table *luaH_new (lua_State *L);
function luaH_new(const L: Plua_State): PTable;
//LUAI_FUNC void luaH_resize (lua_State *L, Table *t, unsigned int nasize,
//                                                    unsigned int nhsize);
procedure luaH_resize(const L: Plua_State; const t: PTable; const nasize, nhsize: Cardinal);
//LUAI_FUNC void luaH_resizearray (lua_State *L, Table *t, unsigned int nasize);
procedure luaH_resizearray(const L: Plua_State; const t: PTable; const nasize: Cardinal);
//LUAI_FUNC void luaH_free (lua_State *L, Table *t);
procedure luaH_free(const L: Plua_State; const t: PTable);
//LUAI_FUNC int luaH_next (lua_State *L, Table *t, StkId key);
function luaH_next(const L: Plua_State; const t: PTable; const key: StkId): Boolean;
//LUAI_FUNC lua_Unsigned luaH_getn (Table *t);
function luaH_getn(const t: PTable): lua_Unsigned;

{$ifdef LUA_DEBUG}
//LUAI_FUNC Node *luaH_mainposition (const Table *t, const TValue *key);
function luaH_mainposition(const t: PTable; const key: PTValue): PNode;
//LUAI_FUNC int luaH_isdummy (const Table *t);
function luaH_isdummy(const t: PTable): Boolean;
{$endif}

implementation

(*
** Implementation of tables (aka arrays, objects, or hash tables).
** Tables keep its elements in two parts: an array part and a hash part.
** Non-negative integer keys are all candidates to be kept in the array
** part. The actual size of the array is the largest 'n' such that
** more than half the slots between 1 and n are in use.
** Hash uses a mix of chained scatter table with Brent's variation.
** A main invariant of these tables is that, if an element is not
** in its main position (i.e. the 'original' position that its hash gives
** to it), then the colliding element is in its own main position.
** Hence even when the load factor reaches 100%, performance remains good.
*)

uses
  Math, fp_lua,
  lctype, ldebug, ldo, lgc, lmem, lobject, lstate, lstring, lvm;


(*
** Maximum size of array part (MAXASIZE) is 2^MAXABITS. MAXABITS is
** the largest integer such that MAXASIZE fits in an unsigned int.
*)
const
  MAXABITS = sizeof(Integer) * CHAR_BIT - 1;
  MAXASIZE = (1 shl MAXABITS);

(*
** Maximum size of hash part is 2^MAXHBITS. MAXHBITS is the largest
** integer such that 2^MAXHBITS fits in a signed int. (Note that the
** maximum number of elements in a table, 2^MAXABITS + 2^MAXHBITS, still
** fits comfortably in an unsigned int.)
*)
const
  MAXHBITS = (MAXABITS - 1);


//#define hashpow2(t,n)		(gnode(t, lmod((n), sizenode(t))))
function hashpow2(const t: PTable; const n: Cardinal): PNode;
begin
  Result := gnode(t, lmod(n, sizenode(t)));
end;

//#define hashstr(t,str)		hashpow2(t, (str)->hash)
function hashstr(const t: PTable; const str: PTString): PNode;
begin
  Result := gnode(t, lmod(str^.hash, sizenode(t)));
end;
//#define hashboolean(t,p)	hashpow2(t, p)
function hashboolean(const t: PTable; const p: lu_int): PNode;
begin
  Result := gnode(t, lmod(p, sizenode(t)));
end;
//#define hashint(t,i)		hashpow2(t, i)
function hashint(const t: PTable; const i: lua_Integer): PNode;
begin
  Result := gnode(t, lmod(i, sizenode(t)));
end;


(*
** for some types, it is better to avoid modulus by power of 2, as
** they tend to have many 2 factors.
*)
//#define hashmod(t,n)	(gnode(t, ((n) % ((sizenode(t)-1)|1))))
function hashmod(const t: PTable; const n: Cardinal): PNode;
begin
  Result := gnode(t, (n mod ((sizenode(t) - 1) or 1)) );
end;



//#define hashpointer(t,p)	hashmod(t, point2uint(p))
function hashpointer(const t: PTable; const p: Pointer): PNode;
begin
  Result := gnode(t, (point2uint(p) mod ((sizenode(t) - 1) or 1)) );
end;

const
  dummynode_: Node = (
    i_val: (value_: (p: nil); tt_: LUA_TNIL);
    i_key: (v: (value_: (p: nil); tt_: LUA_TNIL); next: 0)
  );
  //#define dummynode		(&dummynode_)
  dummynode: PNode = @dummynode_;


(*
** Hash for floating-point numbers.
** The main computation should be just
**     n = frexp(n, &i); return (n * INT_MAX) + i
** but there are some numerical subtleties.
** In a two-complement representation, INT_MAX does not has an exact
** representation as a float, but INT_MIN does; because the absolute
** value of 'frexp' is smaller than 1 (unless 'n' is inf/NaN), the
** absolute value of the product 'frexp * -INT_MIN' is smaller or equal
** to INT_MAX. Next, the use of 'unsigned int' avoids overflows when
** adding 'i'; the use of '~u' (instead of '-u') avoids problems with
** INT_MIN.
*)
//#if !defined(l_hashfloat)
//static int l_hashfloat (lua_Number n)
function l_hashfloat(n: lua_Number): Cardinal;
var
  m: lua_Number;
  i: Integer;
  ni: lua_Integer;
  u: Cardinal;
begin
  // in C frexp returns the mantissa
  Frexp(n, m, i);
  n := m * -cast_num(INT_MIN);
  if (not lua_numbertointeger(n, ni)) then  //* is 'n' inf/-inf/NaN? */
  begin
    lua_assert(luai_numisnan(n) or IsInfinite(Abs(n)));
    Result := 0;
  end
  else   //* normal case */
  begin
    u := Cardinal(i) + Cardinal(ni);
    if u <= Cardinal(INT_MAX) then
      Result := u
    else
      Result := not u;
  end;
end;
//#endif


(*
** returns the 'main' position of an element in a table (that is, the index
** of its hash value)
*)
//static Node *mainposition (const Table *t, const TValue *key)
function mainposition(const t: PTable; const key: PTValue): PNode;
begin
  case (ttype(key)) of
    LUA_TNUMINT:
      Result := hashint(t, ivalue(key));
    LUA_TNUMFLT:
      Result := hashmod(t, l_hashfloat(fltvalue(key)));
    LUA_TSHRSTR:
      Result := hashstr(t, tsvalue(key));
    LUA_TLNGSTR:
      Result := hashpow2(t, luaS_hashlongstr(tsvalue(key)));
    LUA_TBOOLEAN:
      Result := hashboolean(t, bvalue(key));
    LUA_TLIGHTUSERDATA:
      Result := hashpointer(t, pvalue(key));
    LUA_TLCF:
      Result := hashpointer(t, fvalue(key));
    else begin
      lua_assert(not ttisdeadkey(key));
      Result := hashpointer(t, gcvalue(key));
    end;
  end;
end;


(*
** returns the index for 'key' if 'key' is an appropriate key to live in
** the array part of the table, 0 otherwise.
*)
//static unsigned int arrayindex (const TValue *key)
function arrayindex(const key: PTValue): Cardinal;
var
  k: lua_Integer;
begin
  if (ttisinteger(key)) then
  begin
    k := ivalue(key);
    if (0 < k) and (lua_Unsigned(k) <= MAXASIZE) then
      Exit( Cardinal(k) );  //* 'key' is an appropriate array index */
  end;
  Result := 0;  //* 'key' did not match some condition */
end;


(*
** returns the index of a 'key' for table traversals. First goes all
** elements in the array part, then elements in the hash part. The
** beginning of a traversal is signaled by 0.
*)
//static unsigned int findindex (lua_State *L, Table *t, StkId key)
function findindex(const L: Plua_State; const t: PTable; const key: StkId): Cardinal;
var
  i: Cardinal;
  nx: Integer;
  n: PNode;
begin
  if (ttisnil(key)) then Exit(0);  //* first iteration */
  i := arrayindex(key);
  if (i <> 0) and (i <= t^.sizearray) then //* is 'key' inside array part? */
    Result := i  //* yes; that's the index */
  else
  begin
    n := mainposition(t, key);
    while true do  //* check whether 'key' is somewhere in the chain */
    begin
      //* key may be dead already, but it is ok to use it in 'next' */
      if luaV_rawequalobj(gkey(n), key)  or
         ( ttisdeadkey(gkey(n)) and iscollectable(key) and
          (deadvalue(gkey(n)) = gcvalue(key)) ) then
      begin
        i := cast_int(n - gnode(t, 0));  //* key index in hash table */
        //* hash elements are numbered after array ones */
        Exit( (i + 1) + t^.sizearray );
      end;
      nx := n^.i_key.next;
      if (nx = 0) then
        luaG_runerror(L, 'invalid key to "next"')  //* key not found */
      else n := n + nx;
    end;
  end;
end;


(*
** ==============================================================
** Rehash
** ==============================================================
*)

(*
** Compute the optimal size for the array part of table 't'. 'nums' is a
** "count array" where 'nums[i]' is the number of integers in the table
** between 2^(i - 1) + 1 and 2^i. 'pna' enters with the total number of
** integer keys in the table and leaves with the number of keys that
** will go to the array part; return the optimal size.
*)
//static unsigned int computesizes (unsigned int nums[], unsigned int *pna)
function computesizes(const nums: PCardinal; var pna: Cardinal): Cardinal;
var
  i: Integer;
  twotoi, a, na, optimal: Cardinal;
begin
  //unsigned int twotoi;  /* 2^i (candidate for optimal size) */
  a := 0;  //* number of elements smaller than 2^i */
  na := 0;  //* number of elements to go to array part */
  optimal := 0;  //* optimal size for array part */
  //* loop while keys can fill more than half of total size */
  i := 0; twotoi := 1;
  while (twotoi > 0) and (pna > (twotoi div 2)) do
  begin
    if (nums[i] > 0) then
    begin
      a := a + nums[i];
      if a > (twotoi div 2) then  //* more than half elements present? */
      begin
        optimal := twotoi;  //* optimal size (till now) */
        na := a;  //* all elements up to 'optimal' will go to array part */
      end;
    end;
    inc(i); twotoi := twotoi * 2;
  end;
  lua_assert((optimal = 0) or ((optimal div 2) < na) and (na <= optimal));
  pna := na;
  Result := optimal;
end;


//static int countint (const TValue *key, unsigned int *nums)
function countint(const key: PTValue; const nums: PCardinal): Integer;
var
  k: Cardinal;
begin
  k := arrayindex(key);
  if (k <> 0) then  //* is 'key' an appropriate array index? */
  begin
    inc(nums[luaO_ceillog2(k)]);  //* count as such */
    Result := 1;
  end
  else
    Result := 0;
end;


(*
** Count keys in array part of table 't': Fill 'nums[i]' with
** number of keys that will go into corresponding slice and return
** total number of non-nil keys.
*)
//static unsigned int numusearray (const Table *t, unsigned int *nums)
function numusearray(const t: PTable; const nums: PCardinal): Cardinal;
var
  lg: Integer;
  ttlg, //* 2^lg */
  ause, i,
  lc, lim: Cardinal;
begin
  ause := 0;  //* summation of 'nums' */
  i := 1;  //* count to traverse all array keys */
  //* traverse each slice */
  lg := 0; ttlg := 1;
  while (lg <= MAXABITS) do
  begin
    lc := 0;  //* counter */
    lim := ttlg;
    if (lim > t^.sizearray) then
    begin
      lim := t^.sizearray;  //* adjust upper limit */
      if (i > lim) then
        Break; //* no more elements to count */
    end;
    //* count elements in range (2^(lg - 1), 2^lg] */
    while (i <= lim) do
    begin
      if (not ttisnil(@t^.array_[i-1])) then
        inc(lc);
      inc(i);
    end;
    nums[lg] := nums[lg] + lc;
    ause := ause + lc;
    inc(lg); ttlg := ttlg * 2;
  end;
  Result := ause;
end;


//static int numusehash (const Table *t, unsigned int *nums, unsigned int *pna)
function numusehash(const t: PTable; const nums: PCardinal; var pna: Cardinal): Integer;
var
  ause, i: Integer;
  n: PNode;
begin
  Result := 0;  //* total number of elements */
  ause := 0;  //* elements added to 'nums' (can go to array part) */
  i := sizenode(t);
  while (i <> 0) do
  begin
    dec(i);
    n := @t^.node_[i];
    if (not ttisnil(gval(n))) then
    begin
      ause := ause + countint(gkey(n), nums);
      inc(Result);
    end;
  end;
  pna := pna + ause;
end;


//static void setarrayvector (lua_State *L, Table *t, unsigned int size)
procedure setarrayvector(const L: Plua_State; const t: PTable; const size: Cardinal);
var
  i: Cardinal;
begin
  luaM_reallocvector(L, t^.array_, t^.sizearray, size, sizeof(TValue));
  i := t^.sizearray;
  while i < size do
  begin
    setnilvalue(@t^.array_[i]);
    inc(i);
  end;
  t^.sizearray := size;
end;


//static void setnodevector (lua_State *L, Table *t, unsigned int size)
procedure setnodevector(const L: Plua_State; const t: PTable; size: Cardinal);
var
  i, lsize: integer;
  n: PNode;
begin
  if (size = 0) then //* no elements to hash part? */
  begin
    t^.node_ := dummynode;  //* use common 'dummynode' */
    t^.lsizenode := 0;
    t^.lastfree := Nil;  //* signal that it is using dummy node */
  end
  else
  begin
    lsize := luaO_ceillog2(size);
    if (lsize > MAXHBITS) then
      luaG_runerror(L, 'table overflow');
    size := 1 shl lsize;//twoto(lsize);
    t^.node_ := luaM_newvector(L, size, sizeof(Node));
    i := 0;
    while i < size do
    begin
      n := gnode(t, i);
      n^.i_key.next := 0;
      setnilvalue(wgkey(n));
      setnilvalue(gval(n));
      inc(i);
    end;
    t^.lsizenode := cast_byte(lsize);
    t^.lastfree := gnode(t, size);  //* all positions are free */
  end;
end;


type
  AuxsetnodeT = record
    t: PTable;
    nhsize: Cardinal;
  end;
  PAuxsetnodeT = ^AuxsetnodeT;


//static void auxsetnode (lua_State *L, void *ud)
procedure auxsetnode(const L: Plua_State; const ud: Pointer);
var
  asn: PAuxsetnodeT;
begin
  asn := PAuxsetnodeT(ud);
  setnodevector(L, asn^.t, asn^.nhsize);
end;


(*
** nums[i] = number of keys 'k' where 2^(i - 1) < k <= 2^i
*)
//static void rehash (lua_State *L, Table *t, const TValue *ek)
procedure rehash(const L: Plua_State; const t: PTable; const ek: PTValue);
var
  asize, //* optimal size for array part */
  na: Cardinal; //* number of keys in the array part */
  nums_: array[0..MAXABITS] of Cardinal;
  nums: PCardinal;
  i, totaluse: Integer;
begin
  for i := 0 to MAXABITS do nums_[i] := 0;  //* reset counts */
  nums := @nums_[0];
  na := numusearray(t, nums);  //* count keys in array part */
  totaluse := na;  //* all those keys are integer keys */
  totaluse := totaluse + numusehash(t, nums, na);  //* count keys in hash part */
  //* count extra key */
  na := na + countint(ek, nums);
  inc(totaluse);
  //* compute new size for array part */
  asize := computesizes(nums, na);
  //* resize the table to new computed sizes */
  luaH_resize(L, t, asize, totaluse - na);
end;



(*
** ==============================================================
*)


//static Node *getfreepos (Table *t)
function getfreepos(const t: PTable): PNode;
begin
  if (not isdummy(t)) then
  begin
    while (t^.lastfree > t^.node_) do
    begin
      dec(t^.lastfree);
      if (ttisnil(gkey(t^.lastfree))) then
        Exit( t^.lastfree );
    end;
  end;
  Result := Nil;  //* could not find a free place */
end;


(*
** "Generic" get version. (Not that generic: not valid for integers,
** which may be in array part, nor for floats with integral values.)
*)
//static const TValue *getgeneric (Table *t, const TValue *key)
function getgeneric(const t: PTable; const key: PTValue): PTValue;
var
  n: PNode;
  nx: Integer;
begin
  n := mainposition(t, key);
  while true do   //* check whether 'key' is somewhere in the chain */
  begin
    if (luaV_rawequalobj(gkey(n), key)) then
      Exit( gval(n) )  //* that's it */
    else
    begin
      nx := n^.i_key.next;
      if (nx = 0) then
        Exit( luaO_nilobject );  //* not found */
      n := n + nx;
    end;
  end;
end;


//static lua_Unsigned unbound_search (Table *t, lua_Unsigned j)
function unbound_search(const t: PTable; j: lua_Unsigned): lua_Unsigned;
var
  i, m: lua_Unsigned;
begin
  i := j;  //* i is zero or a present index */
  inc(j);
  //* find 'i' and 'j' such that i is present and j is not */
  while (not ttisnil(luaH_getint(t, j))) do
  begin
    i := j;
    if j > (l_castS2U(LUA_MAXINTEGER) div 2) then  //* overflow? */
    begin
      //* table was built with bad purposes: resort to linear search */
      i := 1;
      while not ttisnil(luaH_getint(t, i)) do inc(i);
      Exit( i - 1 );
    end;
    j := j * 2;
  end;
  //* now do a binary search between them */
  while (j - i) > 1 do
  begin
    m := (i+j) div 2;
    if ttisnil(luaH_getint(t, m)) then j := m
    else i := m;
  end;
  Result := i;
end;


//#define gnode(t,i)    (&(t)->node[i])
function gnode(const t: PTable; const i: Integer): PNode;
begin
  Result := t^.node_ + i;
end;

//#define gval(n)               (&(n)->i_val)
function gval(const n: PNode): PTValue;
begin
  Result := @(n^.i_val);
end;

//#define gnext(n)      ((n)->i_key.nk.next)
//function gnext(const n: PNode): Integer;
//begin
//  Result := n^.i_key.next;
//end;

//function gnextp(const n: PNode): PInteger;
//begin
//  Result := @n^.i_key.next;
//end;

//#define gkey(n)               cast(const TValue*, (&(n)->i_key.tvk))
function gkey(const n: PNode): PTValue;
begin
  Result := @(n^.i_key.v);
end;

//#define wgkey(n)              (&(n)->i_key.nk)
function wgkey(const n: PNode): PTValue;
begin
  Result := @(n^.i_key.v);
end;

//#define invalidateTMcache(t)  ((t)->flags = 0)
procedure invalidateTMcache(const t: PTable);
begin
  t^.flags := 0;
end;

//#define isdummy(t)            ((t)->lastfree == NULL)
function isdummy(const t: PTable): Boolean;
begin
  Result := (t^.lastfree = nil);
end;

//#define allocsizenode(t)      (isdummy(t) ? 0 : sizenode(t))
function allocsizenode(const t: PTable): Integer;
begin
  if (t^.lastfree = nil) then
    Result := 0
  else
    //Result := sizenode(t^);
    Result := 1 shl t^.lsizenode;
end;

//#define keyfromval(v) \
//  (gkey(cast(Node *, cast(char *, (v)) - offsetof(Node, i_val))))
function keyfromval(const v: PTValue): PTValue;
const
  offsetof_Node_i_val = PtrInt(@(Node(nil^).i_val));
begin
  Result := @(PNode( Pointer(v) - offsetof_Node_i_val )^.i_key.v);
end;

(*
** search function for integers
*)
function luaH_getint(const t: PTable; const key: lua_Integer): PTValue;
var
  n: PNode;
  nx: Integer;
begin
  //* (1 <= key && key <= t->sizearray) */
  if (l_castS2U(key) - 1) < t^.sizearray then
    Result := @t^.array_[key - 1]
  else
  begin
    n := hashint(t, key);
    while true do  //* check whether 'key' is somewhere in the chain */
    begin
      if ttisinteger(gkey(n)) and (ivalue(gkey(n)) = key) then
        Exit( gval(n) ) //* that's it */
      else
      begin
        nx := n^.i_key.next;
        if (nx = 0) then Break;
        n := n + nx;
      end;
    end;
    Result := luaO_nilobject;
  end;
end;

procedure luaH_setint(const L: Plua_State; const t: PTable; const key: lua_Integer;
  const value: PTValue);
var
  p, cell: PTValue;
  k: TValue;
begin
  p := luaH_getint(t, key);
  if (p <> luaO_nilobject) then
    cell := p
  else
  begin
    setivalue(@k, key);
    cell := luaH_newkey(L, t, @k);
  end;
  setobj2t(L, cell, value);
end;

(*
** search function for short strings
*)
function luaH_getshortstr(const t: PTable; const key: PTString): PTValue;
var
  n: PNode;
  k: PTValue;
  nx: Integer;
begin
  n := hashstr(t, key);
  lua_assert(key^.header.tt = LUA_TSHRSTR);
  while true do  //* check whether 'key' is somewhere in the chain */
  begin
    k := gkey(n);
    if (ttisshrstring(k) and eqshrstr(tsvalue(k), key)) then
      Exit( gval(n) )  //* that's it */
    else
    begin
      nx := n^.i_key.next;
      if (nx = 0) then
        Exit(luaO_nilobject);  //* not found */
      n := n + nx;
    end;
  end;
end;

function luaH_getstr(const t: PTable; const key: PTString): PTValue;
var
  ko: TValue;
begin
  if (key^.header.tt = LUA_TSHRSTR) then
    Result := luaH_getshortstr(t, key)
  else   //* for long strings, use generic case */
  begin
    setsvalue(Nil, @ko, key);
    Result := getgeneric(t, @ko);
  end;
end;

(*
** main search function
*)
function luaH_get(const t: PTable; const key: PTValue): PTValue;
var
  k: lua_Integer;
begin
  case (ttype(key)) of
    LUA_TSHRSTR: Exit( luaH_getshortstr(t, tsvalue(key)) );
    LUA_TNUMINT: Exit( luaH_getint(t, ivalue(key)) );
    LUA_TNIL: Exit( luaO_nilobject );
    LUA_TNUMFLT: begin
      if (luaV_tointeger(key, k, 0)) then //* index is int? */
        Exit( luaH_getint(t, k) );  //* use specialized version */
      //* else... */
    end;  //* FALLTHROUGH */
  end;
  Result := getgeneric(t, key);
end;

(*
** inserts a new key into a hash table; first, check whether key's main
** position is free. If not, check whether colliding node is in its main
** position or not: if it is not, move colliding node to an empty place and
** put new key in its main position; otherwise (colliding node is in its main
** position), new key goes to an empty position.
*)
function luaH_newkey(const L: Plua_State; const t: PTable; key: PTValue): PTValue;
var
  mp, othern, f: PNode;
  aux: TValue;
  k: lua_Integer;
begin
  if (ttisnil(key)) then luaG_runerror(L, 'table index is nil')
  else if (ttisfloat(key)) then
  begin
    if (luaV_tointeger(key, k, 0)) then //* does index fit in an integer? */
    begin
      setivalue(@aux, k);
      key := @aux;  //* insert it as an integer */
    end
    else if (luai_numisnan(fltvalue(key))) then
      luaG_runerror(L, 'table index is NaN');
  end;
  mp := mainposition(t, key);
  if (not ttisnil(gval(mp)) or isdummy(t)) then //* main position is taken? */
  begin
    f := getfreepos(t);  //* get a free place */
    if (f = Nil) then  //* cannot find a free place? */
    begin
      rehash(L, t, key);  //* grow table */
      //* whatever called 'newkey' takes care of TM cache */
      Exit( luaH_set(L, t, key) );  //* insert key into grown table */
    end;
    lua_assert(not isdummy(t));
    othern := mainposition(t, gkey(mp));
    if (othern <> mp) then  //* is colliding node out of its main position? */
    begin
      //* yes; move colliding node into free position */
      while (othern + othern^.i_key.next) <> mp do //* find previous */
        othern := othern + othern^.i_key.next;
      othern^.i_key.next := f - othern;  //* rechain to point to 'f' */
      f^ := mp^;  //* copy colliding node into free pos. (mp^.next also goes) */
      if (mp^.i_key.next <> 0) then
      begin
        f^.i_key.next := f^.i_key.next + (mp - f);  //* correct 'next' */
        mp^.i_key.next := 0;  //* now 'mp' is free */
      end;
      setnilvalue(gval(mp));
    end
    else   //* colliding node is in its own main position */
    begin
      //* new node will go into free position */
      if (mp^.i_key.next <> 0) then
        f^.i_key.next := (mp + mp^.i_key.next) - f  //* chain new position */
      else lua_assert(f^.i_key.next = 0);
      mp^.i_key.next := f - mp;
      mp := f;
    end;
  end;
  setnodekey(L, mp^.i_key, key);
  luaC_barrierback(L, t, key);
  lua_assert(ttisnil(gval(mp)));
  Result := gval(mp);
end;

(*
** beware: when using this function you probably need to check a GC
** barrier and invalidate the TM cache.
*)
function luaH_set(const L: Plua_State; const t: PTable; const key: PTValue): PTValue;
var
  p: PTValue;
begin
  p := luaH_get(t, key);
  if (p <> luaO_nilobject) then
    Result := p
  else Result := luaH_newkey(L, t, key);
end;

function luaH_new(const L: Plua_State): PTable;
var
  o: PGCObject;
begin
  o := luaC_newobj(L, LUA_TTABLE, sizeof(Table));
  Result := gco2t(o);
  Result^.metatable := Nil;
  Result^.flags := cast_byte(not 0);
  Result^.array_ := Nil;
  Result^.sizearray := 0;
  setnodevector(L, Result, 0);
end;

procedure luaH_resize(const L: Plua_State; const t: PTable; const nasize, nhsize: Cardinal);
var
  i: Cardinal;
  j: Integer;
  asn: AuxsetnodeT;
  oldasize: Cardinal;
  oldhsize: Integer;
  nold, old: PNode;
begin
  oldasize := t^.sizearray;
  oldhsize := allocsizenode(t);
  nold := t^.node_;  //* save old hash ... */
  if (nasize > oldasize) then //* array part must grow? */
    setarrayvector(L, t, nasize);
  //* create new hash part with appropriate size */
  asn.t := t; asn.nhsize := nhsize;
  if (luaD_rawrunprotected(L, @auxsetnode, @asn) <> LUA_OK) then  //* mem. error? */
  begin
    setarrayvector(L, t, oldasize);  //* array back to its original size */
    luaD_throw(L, LUA_ERRMEM);  //* rethrow memory error */
  end;
  if (nasize < oldasize) then  //* array part must shrink? */
  begin
    t^.sizearray := nasize;
    //* re-insert elements from vanishing slice */
    i := nasize;
    while i < oldasize do
    begin
      if (not ttisnil(@t^.array_[i])) then
        luaH_setint(L, t, i + 1, @t^.array_[i]);
      inc(i);
    end;
    //* shrink array_ */
    luaM_reallocvector(L, t^.array_, oldasize, nasize, sizeof(TValue));
  end;
  //* re-insert elements from hash part */
  for j := oldhsize - 1 downto 0 do
  begin
    old := nold + j;
    if (not ttisnil(gval(old))) then
    begin
      (* doesn't need barrier/invalidate cache, as entry was
         already present in the table *)
      setobjt2t(L, luaH_set(L, t, gkey(old)), gval(old));
    end;
  end;
  if (oldhsize > 0) then //* not the dummy node? */
    luaM_freearray(L, nold, sizeof(Node), oldhsize); //* free old hash */
end;

procedure luaH_resizearray(const L: Plua_State; const t: PTable; const nasize: Cardinal);
var
  nsize: Integer;
begin
  nsize := allocsizenode(t);
  luaH_resize(L, t, nasize, nsize);
end;

procedure luaH_free(const L: Plua_State; const t: PTable);
begin
  if (not isdummy(t)) then
    luaM_freearray(L, t^.node_, sizeof(Node), sizenode(t));
  luaM_freearray(L, t^.array_, sizeof(TValue), t^.sizearray);
  luaM_free(L, t, sizeof(Table));
end;

function luaH_next(const L: Plua_State; const t: PTable; const key: StkId): Boolean;
var
  i: Cardinal;
begin
  i := findindex(L, t, key);  //* find original element */
  while (i < t^.sizearray) do  //* try first array part */
  begin
    if (not ttisnil(@t^.array_[i])) then  //* a non-nil value? */
    begin
      setivalue(key, i + 1);
      setobj2s(L, key+1, @t^.array_[i]);
      Exit(True);
    end;
    inc(i);
  end;
  i := i - t^.sizearray;
  while (cast_int(i) < sizenode(t)) do  //* hash part */
  begin
    if (not ttisnil(gval(gnode(t, i)))) then  //* a non-nil value? */
    begin
      setobj2s(L, key, gkey(gnode(t, i)));
      setobj2s(L, key+1, gval(gnode(t, i)));
      Exit(True);
    end;
    inc(i)
  end;
  Result := False;  //* no more elements */
end;

(*
** Try to find a boundary in table 't'. A 'boundary' is an integer index
** such that t[i] is non-nil and t[i+1] is nil (and 0 if t[1] is nil).
*)
function luaH_getn(const t: PTable): lua_Unsigned;
var
  j, i, m: Cardinal;
begin
  j := t^.sizearray;
  if (j > 0) and ttisnil(@t^.array_[j - 1]) then
  begin
    //* there is a boundary in the array part: (binary) search for it */
    i := 0;
    while (j - i) > 1 do
    begin
      m := (i+j) div 2;
      if ttisnil(@t^.array_[m - 1]) then j := m
      else i := m;
    end;
    Result := i;
  end
  //* else must find a boundary in hash part */
  else if (isdummy(t)) then //* hash part is empty? */
    Result := j  //* that is easy... */
  else Result := unbound_search(t, j);
end;

{$ifdef LUA_DEBUG}
function luaH_mainposition(const t: PTable; const key: PTValue): PNode;
begin
  Result := mainposition(t, key);
end;

function luaH_isdummy(const t: PTable): Boolean;
begin
  Result := isdummy(t);
end;
{$endif}

end.

