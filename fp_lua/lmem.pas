unit lmem;
(*
** Interface to Memory Manager
** See Copyright Notice in lua.h
*)
{$i defines.inc}

interface

uses
  fplua_types, fplua_common;

(*
** This macro reallocs a vector 'b' from 'on' to 'n' elements, where
** each element has size 'e'. In case of arithmetic overflow of the
** product 'n'*'e', it raises an error (calling 'luaM_toobig'). Because
** 'e' is always constant, it avoids the runtime division MAX_SIZET/(e).
**
** (The macro is somewhat complex to avoid warnings:  The 'sizeof'
** comparison avoids a runtime comparison when overflow cannot occur.
** The compiler should be able to optimize the real test by itself, but
** when it does it, it may give a warning about "comparison is always
** false due to limited range of data type"; the +1 tricks the compiler,
** avoiding this warning but also this optimization.)
*)
function luaM_reallocv(const L: Plua_State; const b: Pointer; const o_n, n: Integer; const e: SizeUInt): Pointer;

(*
** Arrays of chars do not need any test
*)
function luaM_reallocvchar(const L: Plua_State; const b: Pointer; const o_n, n: Integer): PChar;

procedure luaM_freemem(const L: Plua_State; const b: Pointer; const s: SizeUInt);
procedure luaM_free(const L: Plua_State; const b: Pointer; const sizeof_b: SizeUInt);
procedure luaM_freearray(const L: Plua_State; const b: Pointer; const sizeof_b: SizeUInt; const n: Integer);

// cannot pass type as parameter, since it is not a macro in pascal
// so sizeof(t) should be done at caller
function luaM_malloc(const L: Plua_State; const s: SizeUInt): Pointer;
function luaM_new(const L: Plua_State; const sizeof_t: SizeUInt): Pointer;
function luaM_newvector(const L: Plua_State; const n: Integer; const sizeof_t: SizeUInt): Pointer;


function luaM_newobject(const L: Plua_State; const tag: Integer; const s: SizeUInt): Pointer;

procedure luaM_growvector(const L: Plua_State; var v: Pointer; const nelems: Integer;
  var size: Integer; const sizeof_t: SizeUInt; const limit: Integer; const e: PChar);

procedure luaM_reallocvector(const L: Plua_State; var v: Pointer; const oldn, n: Integer;
  const sizeof_t: SizeUInt);

{ TODO
LUAI_FUNC l_noret luaM_toobig (lua_State *L);
}
procedure luaM_toobig(const L: Plua_State);

(* not to be called directly *)
{ TODO
LUAI_FUNC void *luaM_realloc_ (lua_State *L, void *block, size_t oldsize,
                                                          size_t size);
LUAI_FUNC void *luaM_growaux_ (lua_State *L, void *block, int *size,
                               size_t size_elem, int limit,
                               const char *what);

function luaM_realloc_(const L: Plua_State; const block: Pointer; const osize, nsize: SizeUInt): Pointer;
function luaM_growaux_(const L: Plua_State; const block: Pointer; var size: Integer;
  const size_elem: SizeUInt; const limit: Integer; const what: PChar): Pointer;
}
implementation

uses
  ldebug, ldo, lgc;

(*
** About the realloc function:
** void * frealloc (void *ud, void *ptr, size_t osize, size_t nsize);
** ('osize' is the old size, 'nsize' is the new size)
**
** * frealloc(ud, NULL, x, s) creates a new block of size 's' (no
** matter 'x').
**
** * frealloc(ud, p, x, 0) frees the block 'p'
** (in this specific case, frealloc must return NULL);
** particularly, frealloc(ud, NULL, 0, 0) does nothing
** (which is equivalent to free(NULL) in ISO C)
**
** frealloc returns NULL if it cannot create or reallocate the area
** (any reallocation to an equal or smaller size cannot fail!)
*)

const
  MINSIZEARRAY = 4;

(*
** generic allocation routine.
*)
function luaM_realloc_(const L: Plua_State; const block: Pointer; const osize,
  nsize: SizeUInt): Pointer;
var
  g: Pglobal_State;
  realosize: SizeUInt;
begin
  g := L^.l_G;
  if block <> nil then
    realosize := osize
  else
    realosize := 0;
  lua_assert((realosize = 0) = (block = Nil));

{$ifdef HARDMEMTESTS}
  if (nsize > realosize) and (g^.gcrunning <> 0) then
    luaC_fullgc(L, True);  //* force a GC whenever possible */
{$endif}
  Result := g^.frealloc(g^.ud, block, osize, nsize);
  if (Result = Nil) and (nsize > 0) then
  begin
    lua_assert(nsize > realosize);  //* cannot fail when shrinking a block */
    if (g^.version <> nil) then  //* is state fully built? */
    begin
      luaC_fullgc(L, True);  //* try to free some memory... */
      Result := g^.frealloc(g^.ud, block, osize, nsize);  //* try again */
    end;
    if (Result = Nil) then
      luaD_throw(L, LUA_ERRMEM);
  end;
  lua_assert((nsize = 0) = (Result = Nil));
  g^.GCdebt := (g^.GCdebt + nsize) - realosize;
end;

function luaM_growaux_(const L: Plua_State; const block: Pointer; var size: Integer;
  const size_elem: SizeUInt; const limit: Integer; const what: PChar): Pointer;
var
  newsize: Integer;
begin
  if size >= (limit div 2) then   //* cannot double it? */
  begin
    if (size >= limit) then //* cannot grow even a little? */
      luaG_runerror(L, 'too many %s (limit is %d)', [what, limit]);
    newsize := limit;  //* still have at least one free place */
  end
  else
  begin
    newsize := size*2;
    if (newsize < MINSIZEARRAY) then
      newsize := MINSIZEARRAY;  //* minimum size */
  end;
  Result := luaM_reallocv(L, block, size, newsize, size_elem);
  size := newsize;  //* update only when everything else is OK */
end;
(* not to be called directly END *)


//#define luaM_reallocv(L,b,on,n,e) \
//  (((sizeof(n) >= sizeof(size_t) && cast(size_t, (n)) + 1 > MAX_SIZET/(e)) \
//      ? luaM_toobig(L) : cast_void(0)) , \
//   luaM_realloc_(L, (b), (on)*(e), (n)*(e)))
function luaM_reallocv(const L: Plua_State; const b: Pointer; const o_n, n: Integer;
  const e: SizeUInt): Pointer;
begin
  {$if SizeOf(Integer) >= SizeOf(SizeUInt)}
  // TODO optimization for constant e, see original comment about this macro in interface section
  if ((n + 1) > (MAX_SIZET / e)) then
  begin
    luaM_toobig(L);
    Exit(nil);
  end;
  {$endif}
  Result := luaM_realloc_(L, b, o_n*e, n*e);
end;

//#define luaM_reallocvchar(L,b,on,n)  \
//    cast(char *, luaM_realloc_(L, (b), (on)*sizeof(char), (n)*sizeof(char)))
function luaM_reallocvchar(const L: Plua_State; const b: Pointer; const o_n, n: Integer): PChar;
begin
  Result := luaM_realloc_(L, b, o_n*sizeof(char), n*sizeof(char));
end;

//#define luaM_freemem(L, b, s)   luaM_realloc_(L, (b), (s), 0)
procedure luaM_freemem(const L: Plua_State; const b: Pointer; const s: SizeUInt);
begin
  luaM_realloc_(L, b, s, 0);
end;

//#define luaM_free(L, b)         luaM_realloc_(L, (b), sizeof(*(b)), 0)
procedure luaM_free(const L: Plua_State; const b: Pointer; const sizeof_b: SizeUInt);
begin
  luaM_realloc_(L, b, sizeof_b, 0);
end;

//#define luaM_freearray(L, b, n)   luaM_realloc_(L, (b), (n)*sizeof(*(b)), 0)
procedure luaM_freearray(const L: Plua_State; const b: Pointer; const sizeof_b: SizeUInt;
  const n: Integer);
begin
  luaM_realloc_(L, b, n*sizeof_b, 0);
end;

//#define luaM_malloc(L,s)        luaM_realloc_(L, NULL, 0, (s))
function luaM_malloc(const L: Plua_State; const s: SizeUInt): Pointer;
begin
  Result := luaM_realloc_(L, Nil, 0, s);
end;

//#define luaM_new(L,t)           cast(t *, luaM_malloc(L, sizeof(t)))
function luaM_new(const L: Plua_State; const sizeof_t: SizeUInt): Pointer;
begin
  Result := luaM_realloc_(L, Nil, 0, sizeof_t);
end;

//#define luaM_newvector(L,n,t) \
//                cast(t *, luaM_reallocv(L, NULL, 0, n, sizeof(t)))
function luaM_newvector(const L: Plua_State; const n: Integer; const sizeof_t: SizeUInt): Pointer;
begin
  Result := luaM_reallocv(L, nil, 0, n, sizeof_t);
end;

//#define luaM_newobject(L,tag,s) luaM_realloc_(L, NULL, tag, (s))
function luaM_newobject(const L: Plua_State; const tag: Integer; const s: SizeUInt): Pointer;
begin
  Result := luaM_realloc_(L, nil, tag, s);
end;

//#define luaM_growvector(L,v,nelems,size,t,limit,e) \
//          if ((nelems)+1 > (size)) \
//            ((v)=cast(t *, luaM_growaux_(L,v,&(size),sizeof(t),limit,e)))
procedure luaM_growvector(const L: Plua_State; var v: Pointer; const nelems: Integer;
  var size: Integer; const sizeof_t: SizeUInt; const limit: Integer; const e: PChar);
begin
  if (nelems + 1) > size then
    v := luaM_growaux_(L, v, size, sizeof_t, limit, e);
end;

//#define luaM_reallocvector(L, v,oldn,n,t) \
//   ((v)=cast(t *, luaM_reallocv(L, v, oldn, n, sizeof(t))))
procedure luaM_reallocvector(const L: Plua_State; var v: Pointer; const oldn, n: Integer;
  const sizeof_t: SizeUInt);
begin
  v := luaM_reallocv(L, v, oldn, n, sizeof_t);
end;

procedure luaM_toobig(const L: Plua_State);
begin
  luaG_runerror(L, 'memory allocation error: block too big');
end;

end.

