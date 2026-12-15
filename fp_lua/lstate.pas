unit lstate;
(*
** Global State
** Some types are defined in fplua_types.pas
** See Copyright Notice in lua.h
*)
{$i defines.inc}

interface

uses
  lobject, fplua_types, fplua_common;

(*

** Some notes about garbage-collected objects: All objects in Lua must
** be kept somehow accessible until being freed, so all objects always
** belong to one (and only one) of these lists, using field 'next' of
** the 'CommonHeader' for the link:
**
** 'allgc': all objects not marked for finalization;
** 'finobj': all objects marked for finalization;
** 'tobefnz': all objects ready to be finalized;
** 'fixedgc': all objects that are not to be collected (currently
** only small strings, such as reserved words).
**
** Moreover, there is another set of lists that control gray objects.
** These lists are linked by fields 'gclist'. (All objects that
** can become gray have such a field. The field is not the same
** in all objects, but it always has this name.)  Any gray object
** must belong to one of these lists, and all objects in these lists
** must be gray:
**
** 'gray': regular gray objects, still waiting to be visited.
** 'grayagain': objects that must be revisited at the atomic phase.
**   That includes
**   - black objects got in a write barrier;
**   - all kinds of weak tables during propagation phase;
**   - all threads.
** 'weak': tables with weak values to be cleared;
** 'ephemeron': ephemeron tables with white->white entries;
** 'allweak': tables with weak keys and/or weak values to be cleared.
** The last three lists are used only during the atomic phase.

*)


(* extra stack space to handle TM calls and some other extras *)
const
  EXTRA_STACK = 5;

  BASIC_STACK_SIZE      = (2*LUA_MINSTACK);


(* kinds of Garbage Collection *)
const
  KGC_NORMAL    = 0;
  KGC_EMERGENCY = 1;  //* gc was forced by an allocation failure */


(*
** Bits in CallInfo status
*)
const
  CIST_OAH       = (1 shl 0);  //* original value of 'allowhook' */
  CIST_LUA       = (1 shl 1);  //* call is running a Lua function */
  CIST_HOOKED    = (1 shl 2);  //* call is running a debug hook */
  CIST_FRESH     = (1 shl 3);  //* call is running on a fresh invocation of luaV_execute */
  CIST_YPCALL    = (1 shl 4);  //* call is a yieldable protected call */
  CIST_TAIL      = (1 shl 5);  //* call was tail called */
  CIST_HOOKYIELD = (1 shl 6);  //* last hook called yielded */
  CIST_LEQ       = (1 shl 7);  //* using __lt for __le */
  CIST_FIN       = (1 shl 8);  //* call is running a finalizer */

function isLua(const ci: PCallInfo): Boolean;

(* assume that CIST_OAH has offset 0 and that 'v' is strictly 0/1 *)
procedure setoah(var st: Word; const v: Integer);
function getoah(const st: Word): Word;


//#define G(L)    (L->l_G)
function G(const L: Plua_State): Pglobal_State; inline;

(*
** Union of all collectable objects (only for conversions)
*)
type
  GCUnion = record case Byte of
    1:(gc: GCObject);  //* common header */
    2:(ts: TString);
    3:(u: Udata);
    4:(cl: Closure);
    5:(h: Table);
    6:(p: Proto);
    7:(th: lua_State);  //* thread */
  end;
  PGCUnion = ^GCUnion;

//#define cast_u(o)       cast(union GCUnion *, (o))
type
  cast_u = PGCUnion;

(* macros to convert a GCObject into a specific value *)

function gco2ts(const o: PGCObject): PTString;
function gco2u(const o: PGCObject): PUdata;
function gco2lcl(const o: PGCObject): PLClosure;
function gco2ccl(const o: PGCObject): PCClosure;
function gco2cl(const o: PGCObject): PClosure;
function gco2t(const o: PGCObject): PTable;
function gco2p(const o: PGCObject): PProto;
function gco2th(const o: PGCObject): Plua_State;


(* macro to convert a Lua object into a GCObject *)
function obj2gco(const v: Pointer): PGCObject;

(* actual number of total bytes allocated *)
//#define gettotalbytes(g)        cast(lu_mem, (g)->totalbytes + (g)->GCdebt)
function gettotalbytes(const g: Pglobal_State): lu_mem;

{
LUAI_FUNC void luaE_setdebt (global_State *g, l_mem debt);
LUAI_FUNC void luaE_freethread (lua_State *L, lua_State *L1);
LUAI_FUNC CallInfo *luaE_extendCI (lua_State *L);
LUAI_FUNC void luaE_freeCI (lua_State *L);
LUAI_FUNC void luaE_shrinkCI (lua_State *L);
}
procedure luaE_setdebt(const g: Pglobal_State; debt: l_mem);
procedure luaE_freethread(const L, L1: Plua_State);
function luaE_extendCI(const L: Plua_State): PCallInfo;
procedure luaE_freeCI(const L: Plua_State);
procedure luaE_shrinkCI(const L: Plua_State);

// functions declared in lua.h but implemented in lstate.c
function lua_newstate(const f: lua_Alloc; const ud: Pointer): Plua_State;
procedure lua_close(L: Plua_State);
function lua_newthread(const L: Plua_State): Plua_State;

implementation

uses
  SysUtils, fplua_sysutils, fp_lua,
  lapi, ldebug, ldo, lfunc, lgc, llex, lmem, lstring, ltable, ltm;


//#if !defined(LUAI_GCPAUSE)
const
  LUAI_GCPAUSE = 200;  //* 200% */
//#endif

//#if !defined(LUAI_GCMUL)
const
  LUAI_GCMUL = 200; //* GC runs 'twice the speed' of memory allocation */
//#endif


(*
** a macro to help the creation of a unique random seed when a state is
** created; the seed is used to randomize hashes.
*)
//#if !defined(luai_makeseed)
//#include <time.h>
//#define luai_makeseed()		cast(unsigned int, time(NULL))
//#endif
function luai_makeseed(): Cardinal;
const
  SecsPerDay  = 24 * 60 * 60;
begin
  Result := Trunc(Now * SecsPerDay);
end;

(*
** thread state + extra space
*)
type
  LX = record
    extra_: array[1..LUA_EXTRASPACE] of lu_byte;
    l: lua_State;
  end;
  PLX = ^LX;


(*
** Main thread combines a thread state and the global state
*)
type
  LG = record
    l: LX;
    g: global_State;
  end;
  PLG = ^LG;


//#define fromstate(L)	(cast(LX *, cast(lu_byte *, (L)) - offsetof(LX, l)))
function fromstate(const L: Plua_State): PLX;
const
  offsetof_LX_l = PtrInt(@(LX(nil^).l));
begin
  Result := PLX( Pointer(L) - offsetof_LX_l );
end;

(*
** Compute an initial seed as random as possible. Rely on Address Space
** Layout Randomization (if present) to increase randomness..
*)
//#define addbuff(b,p,e) \
//  { size_t t = cast(size_t, e); \
//    memcpy(b + p, &t, sizeof(t)); p += sizeof(t); }
procedure addbuff(const b: PChar; var p: Integer; const e: Pointer);
var
  t: PtrUInt;
begin
  t := PtrUInt(e);
  memcpy(b + p, @t, sizeof(t));
  p := p + sizeof(t);
end;

//static unsigned int makeseed (lua_State *L)
function makeseed(const L: Plua_State): Cardinal;
var
  buff_: array[1..4*sizeof(size_t)] of char;
  buff: PChar;
  h: Cardinal;
  p: Integer;
begin
  h := luai_makeseed();
  p := 0;
  buff := @buff_[1];
  addbuff(buff, p, L);  //* heap variable */
  addbuff(buff, p, @h);  //* local variable */
  addbuff(buff, p, luaO_nilobject);  //* global variable */
  addbuff(buff, p, @lua_newstate);  //* public function */
  lua_assert(p = sizeof(buff_));
  Result := luaS_hash(buff, p, h);
end;


//static void stack_init (lua_State *L1, lua_State *L)
procedure stack_init(const L1, L: Plua_State);
var
  i: Integer;
  ci: PCallInfo;
begin
  //* initialize stack array */
  L1^.stack := luaM_newvector(L, BASIC_STACK_SIZE, sizeof(TValue));
  L1^.stacksize := BASIC_STACK_SIZE;
  for i := 0 to BASIC_STACK_SIZE-1 do
    setnilvalue(L1^.stack + i);  //* erase new stack */
  L1^.top := L1^.stack;
  L1^.stack_last := L1^.stack + L1^.stacksize - EXTRA_STACK;
  //* initialize first ci */
  ci := @L1^.base_ci;
  ci^.next := Nil;
  ci^.previous := Nil;
  ci^.callstatus := 0;
  ci^.func := L1^.top;
  setnilvalue(L1^.top);  //* 'function' entry for this 'ci' */
  inc(L1^.top);
  ci^.top := L1^.top + LUA_MINSTACK;
  L1^.ci := ci;
end;


//static void freestack (lua_State *L)
procedure freestack(const L: Plua_State);
begin
  if (L^.stack = Nil) then
    Exit;  //* stack not completely built yet */
  L^.ci := @L^.base_ci;  //* free the entire 'ci' list */
  luaE_freeCI(L);
  lua_assert(L^.nci = 0);
  luaM_freearray(L, L^.stack, sizeof(TValue), L^.stacksize);  //* free stack array */
end;


(*
** Create registry table and its predefined values
*)
//static void init_registry (lua_State *L, global_State *g)
procedure init_registry(const L: Plua_State; const g: Pglobal_State);
var
  temp: TValue;
  registry: PTable;
begin
  //* create registry */
  registry := luaH_new(L);
  sethvalue(L, @g^.l_registry, registry);
  luaH_resize(L, registry, LUA_RIDX_LAST, 0);
  //* registry[LUA_RIDX_MAINTHREAD] = L */
  setthvalue(L, @temp, L);  //* temp = L */
  luaH_setint(L, registry, LUA_RIDX_MAINTHREAD, @temp);
  //* registry[LUA_RIDX_GLOBALS] = table of globals */
  sethvalue(L, @temp, luaH_new(L));  //* temp = new table (global table) */
  luaH_setint(L, registry, LUA_RIDX_GLOBALS, @temp);
end;


(*
** open parts of the state that may cause memory-allocation errors.
** ('g->version' != NULL flags that the state was completely build)
*)
//static void f_luaopen (lua_State *L, void *ud)
procedure f_luaopen(const L: Plua_State; const ud: Pointer);
var
  g: Pglobal_State;
begin
  g := L^.l_G;
  //UNUSED(ud);
  stack_init(L, L);  //* init stack */
  init_registry(L, g);
  luaS_init(L);
  luaT_init(L);
  luaX_init(L);
  g^.gcrunning := 1;  //* allow gc */
  g^.version := lua_version_n(Nil);
  luai_userstateopen(L);
end;


(*
** preinitialize a thread with consistent values without allocating
** any memory (to avoid errors)
*)
//static void preinit_thread (lua_State *L, global_State *g)
procedure preinit_thread(const L: Plua_State; const g: Pglobal_State);
begin
  L^.l_G := g;
  L^.stack := Nil;
  L^.ci := Nil;
  L^.nci := 0;
  L^.stacksize := 0;
  L^.twups := L;  ///* thread has no upvalues */
  L^.errorJmp := Nil;
  L^.nCcalls := 0;
  L^.hook := Nil;
  L^.hookmask := 0;
  L^.basehookcount := 0;
  L^.allowhook := 1;
  resethookcount(L);
  L^.openupval := Nil;
  L^.nny := 1;
  L^.status := LUA_OK;
  L^.errfunc := 0;
end;


//static void close_state (lua_State *L)
procedure close_state(const L: Plua_State);
var
  g: Pglobal_State;
begin
  g := L^.l_G;
  luaF_close(L, L^.stack);  //* close all upvalues for this thread */
  luaC_freeallobjects(L);  //* collect all objects */
  if (g^.version <> nil) then //* closing a fully built state? */
    luai_userstateclose(L);
  luaM_freearray(L, L^.l_G^.strt.hash, sizeof(PTString), L^.l_G^.strt.size);
  freestack(L);
  lua_assert(gettotalbytes(g) = sizeof(LG));
  g^.frealloc(g^.ud, fromstate(L), sizeof(LG), 0);  //* free main block */
end;


//#define isLua(ci)       ((ci)->callstatus & CIST_LUA)
function isLua(const ci: PCallInfo): Boolean;
begin
  Result := (ci^.callstatus and CIST_LUA) <> 0;
end;

//#define setoah(st,v)    ((st) = ((st) & ~CIST_OAH) | (v))
procedure setoah(var st: Word; const v: Integer);
begin
  st := (st and not CIST_OAH) or v;
end;

//#define getoah(st)      ((st) & CIST_OAH)
function getoah(const st: Word): Word;
begin
  Result := st and CIST_OAH;
end;

function G(const L: Plua_State): Pglobal_State;
begin
  Result := L^.l_G;
end;

//#define gco2ts  \
//        check_exp(novariant((o)->tt) == LUA_TSTRING, &((cast_u(o))->ts))
function gco2ts(const o: PGCObject): PTString;
begin
  lua_assert(novariant(o^.tt) = LUA_TSTRING);
  Result := PTString(o);
end;

//#define gco2u(o)  check_exp((o)->tt == LUA_TUSERDATA, &((cast_u(o))->u))
function gco2u(const o: PGCObject): PUdata;
begin
  lua_assert(o^.tt = LUA_TUSERDATA);
  Result := PUdata(o);
end;

//#define gco2lcl(o)  check_exp((o)->tt == LUA_TLCL, &((cast_u(o))->cl.l))
function gco2lcl(const o: PGCObject): PLClosure;
begin
  lua_assert(o^.tt = LUA_TLCL);
  Result := PLClosure(o);
end;

//#define gco2ccl(o)  check_exp((o)->tt == LUA_TCCL, &((cast_u(o))->cl.c))
function gco2ccl(const o: PGCObject): PCClosure;
begin
  lua_assert(o^.tt = LUA_TCCL);
  Result := PCClosure(o);
end;

//#define gco2cl(o)  \
//        check_exp(novariant((o)->tt) == LUA_TFUNCTION, &((cast_u(o))->cl))
function gco2cl(const o: PGCObject): PClosure;
begin
  lua_assert(novariant(o^.tt) = LUA_TFUNCTION);
  Result := PClosure(o);
end;

//#define gco2t(o)  check_exp((o)->tt == LUA_TTABLE, &((cast_u(o))->h))
function gco2t(const o: PGCObject): PTable;
begin
  lua_assert(o^.tt = LUA_TTABLE);
  Result := PTable(o);
end;

//#define gco2p(o)  check_exp((o)->tt == LUA_TPROTO, &((cast_u(o))->p))
function gco2p(const o: PGCObject): PProto;
begin
  lua_assert(o^.tt = LUA_TPROTO);
  Result := PProto(o);
end;

//#define gco2th(o)  check_exp((o)->tt == LUA_TTHREAD, &((cast_u(o))->th))
function gco2th(const o: PGCObject): Plua_State;
begin
  lua_assert(o^.tt = LUA_TTHREAD);
  Result := Plua_State(o);
end;

//#define obj2gco(v) \
//        check_exp(novariant((v)->tt) < LUA_TDEADKEY, (&(cast_u(v)->gc)))
function obj2gco(const v: Pointer): PGCObject;
begin
  lua_assert(novariant(PGCObject(v)^.tt) < LUA_TDEADKEY);
  Result := PGCObject(v);
end;

function gettotalbytes(const g: Pglobal_State): lu_mem;
begin
  Result := g^.totalbytes + g^.GCdebt;
end;

(*
** set GCdebt to a new value keeping the value (totalbytes + GCdebt)
** invariant (and avoiding underflows in 'totalbytes')
*)
procedure luaE_setdebt(const g: Pglobal_State; debt: l_mem);
var
  tb: l_mem;
begin
  tb := gettotalbytes(g);
  lua_assert(tb > 0);
  if debt < (tb - MAX_LMEM) then
    debt := tb - MAX_LMEM;  //* will make 'totalbytes == MAX_LMEM' */
  g^.totalbytes := tb - debt;
  g^.GCdebt := debt;
end;

procedure luaE_freethread(const L, L1: Plua_State);
var
  _lx: PLX;
begin
  _lx := fromstate(L1);
  luaF_close(L1, L1^.stack);  //* close all upvalues for this thread */
  lua_assert(L1^.openupval = Nil);
  luai_userstatefree(L, L1);
  freestack(L1);
  luaM_free(L, _lx, sizeof(LX));
end;

function luaE_extendCI(const L: Plua_State): PCallInfo;
begin
  Result := luaM_new(L, sizeof(CallInfo));
  lua_assert(L^.ci^.next = Nil);
  L^.ci^.next := Result;
  Result^.previous := L^.ci;
  Result^.next := Nil;
  inc(L^.nci);
end;

(*
** free all CallInfo structures not in use by a thread
*)
procedure luaE_freeCI(const L: Plua_State);
var
  ci, next: PCallInfo;
begin
  ci := L^.ci;
  next := ci^.next;
  ci^.next := Nil;
  while (next <> Nil) do
  begin
    ci := next;
    next := ci^.next;
    luaM_free(L, ci, sizeof(CallInfo));
    dec(L^.nci);
  end;
end;

(*
** free half of the CallInfo structures not in use by a thread
*)
procedure luaE_shrinkCI(const L: Plua_State);
var
  ci,
  next2: PCallInfo; //* next's next */
begin
  ci := L^.ci;
  //* while there are two nexts */
  while (ci^.next <> Nil) and (ci^.next^.next <> Nil) do
  begin
    next2 := ci^.next^.next;
    luaM_free(L, ci^.next, sizeof(CallInfo));  //* free next */
    dec(L^.nci);
    ci^.next := next2;  //* remove 'next' from the list */
    next2^.previous := ci;
    ci := next2;  //* keep next's next */
  end;
end;

function lua_newstate(const f: lua_Alloc; const ud: Pointer): Plua_State;
var
  i: Integer;
  _lg: PLG;
  L: Plua_State;
  g: Pglobal_State;
begin
  _lg := f(ud, Nil, LUA_TTHREAD, sizeof(LG));
  if (_lg = Nil) then Exit(Nil);
  L := @_lg^.l.l;
  g := @_lg^.g;
  L^.header.next := Nil;
  L^.header.tt := LUA_TTHREAD;
  g^.currentwhite := bitmask_WHITE0BIT;
  L^.header.marked := luaC_white(g);
  preinit_thread(L, g);
  g^.frealloc := f;
  g^.ud := ud;
  g^.mainthread := L;
  g^.seed := makeseed(L);
  g^.gcrunning := 0;  //* no GC while building state */
  g^.GCestimate := 0;
  g^.strt.size := 0; g^.strt.nuse := 0;
  g^.strt.hash := Nil;
  setnilvalue(@g^.l_registry);
  g^.panic := Nil;
  g^.version := Nil;
  g^.gcstate := GCSpause;
  g^.gckind := KGC_NORMAL;
  g^.allgc := Nil; g^.finobj := Nil; g^.tobefnz := Nil; g^.fixedgc := Nil;
  g^.sweepgc := Nil;
  g^.gray := Nil; g^.grayagain := Nil;
  g^.weak := Nil; g^.ephemeron := Nil; g^.allweak := Nil;
  g^.twups := Nil;
  g^.totalbytes := sizeof(LG);
  g^.GCdebt := 0;
  g^.gcfinnum := 0;
  g^.gcpause := LUAI_GCPAUSE;
  g^.gcstepmul := LUAI_GCMUL;
  for i:=0 to LUA_NUMTAGS-1 do g^.mt[i] := Nil;
  if (luaD_rawrunprotected(L, @f_luaopen, Nil) <> LUA_OK) then
  begin
    //* memory allocation error: free partial state */
    close_state(L);
    L := Nil;
  end;
  Result := L;
end;

procedure lua_close(L: Plua_State);
begin
  L := G(L)^.mainthread;  //* only the main thread can be closed */
  lua_lock(L);
  close_state(L);
end;

function lua_newthread(const L: Plua_State): Plua_State;
var
  g: Pglobal_State;
  L1: Plua_State;
begin
  g := L^.l_G;
  lua_lock(L);
  luaC_checkGC(L);
  //* create new thread */
  L1 := @PLX( luaM_newobject(L, LUA_TTHREAD, sizeof(LX)) )^.l;
  L1^.header.marked := luaC_white(g);
  L1^.header.tt := LUA_TTHREAD;
  //* link it on list 'allgc' */
  L1^.header.next := g^.allgc;
  g^.allgc := obj2gco(L1);
  //* anchor it on L stack */
  setthvalue(L, L^.top, L1);
  api_incr_top(L);
  preinit_thread(L1, g);
  L1^.hookmask := L^.hookmask;
  L1^.basehookcount := L^.basehookcount;
  L1^.hook := L^.hook;
  resethookcount(L1);
  //* initialize L1 extra space */
  memcpy(lua_getextraspace(L1), lua_getextraspace(g^.mainthread),
         LUA_EXTRASPACE);
  luai_userstatethread(L, L1);
  stack_init(L1, L);  //* init stack */
  lua_unlock(L);
  Result := L1;
end;

end.

