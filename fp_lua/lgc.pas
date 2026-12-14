unit lgc;
(*
** Garbage Collector
** See Copyright Notice in lua.h
*)
{$i defines.inc}

interface

uses
  fplua_types, fplua_common;

(*
** Collectable objects may have one of three colors: white, which
** means the object is not marked; gray, which means the
** object is marked, but its references may be not marked; and
** black, which means that the object and all its references are marked.
** The main invariant of the garbage collector, while marking objects,
** is that a black object can never point to a white one. Moreover,
** any gray object must be in a "gray list" (gray, grayagain, weak,
** allweak, ephemeron) so that it can be visited again before finishing
** the collection cycle. These lists have no meaning when the invariant
** is not being enforced (e.g., sweep phase).
*)



(* how much to allocate before next GC step *)
//#if !defined(GCSTEPSIZE)
(* ~100 small strings *)
const
  GCSTEPSIZE   = (100 * sizeof(TString));
//#endif


(*
** Possible states of the Garbage Collector
*)
const
  GCSpropagate   = 0;
  GCSatomic      = 1;
  GCSswpallgc    = 2;
  GCSswpfinobj   = 3;
  GCSswptobefnz  = 4;
  GCSswpend      = 5;
  GCScallfin     = 6;
  GCSpause       = 7;

function issweepphase(const g: Pglobal_State): Boolean;

(*
** macro to tell when main invariant (white objects cannot point to black
** ones) must be kept. During a collection, the sweep
** phase may break the invariant, as objects turned white may point to
** still-black objects. The invariant is restored when sweep ends and
** all objects are white again.
*)
function keepinvariant(const g: Pglobal_State): Boolean;


(*
** some useful bit tricks
*)
// unwrapped these macros
//#define resetbits(x,m)          ((x) &= cast(lu_byte, ~(m)))
//#define setbits(x,m)            ((x) |= (m))
//#define testbits(x,m)           ((x) & (m))
//#define bitmask(b)              (1<<(b))
//#define bit2mask(b1,b2)         (bitmask(b1) | bitmask(b2))
//#define l_setbit(x,b)           setbits(x, bitmask(b))
//#define resetbit(x,b)           resetbits(x, bitmask(b))
//#define testbit(x,b)            testbits(x, bitmask(b))


(* Layout for bit use in 'marked' field: *)
const
  WHITE0BIT      = 0;  //* object is white (type 0) */
  WHITE1BIT      = 1;  //* object is white (type 1) */
  BLACKBIT       = 2;  //* object is black */
  FINALIZEDBIT   = 3;  //* object has been marked for finalization */
  (* bit 7 is currently used by tests (luaL_checkmemory) *)
  bitmask_WHITE0BIT    = (1 shl WHITE0BIT);
  bitmask_WHITE1BIT    = (1 shl WHITE1BIT);
  bitmask_BLACKBIT     = (1 shl BLACKBIT);
  bitmask_FINALIZEDBIT = (1 shl FINALIZEDBIT);

  //#define WHITEBITS       bit2mask(WHITE0BIT, WHITE1BIT)
  WHITEBITS            = bitmask_WHITE0BIT or bitmask_WHITE1BIT;

function iswhite(const x: PGCObject): Boolean;
function isblack(const x: PGCObject): Boolean;
//* neither white nor black */
function isgray(const x: PGCObject): Boolean;

function tofinalize(const x: PGCObject): Boolean;

function otherwhite(const g: Pglobal_State): lu_byte;
function isdeadm(const ow, m: lu_byte): Boolean;
function isdead(const g: Pglobal_State; const v: PGCObject): Boolean;

procedure changewhite(var x: GCObject);
procedure gray2black(var x: GCObject);

function luaC_white(const g: Pglobal_State): lu_byte;


(*
** Does one step of collection when debt becomes positive. 'pre'/'pos'
** allows some adjustments to be done only when needed. macro
** 'condchangemem' is used only for heavy tests (forcing a full
** GC cycle on every opportunity)
*)
//#define luaC_condGC(L,pre,pos) \
//        { if (G(L)->GCdebt > 0) { pre; luaC_step(L); pos;}; \
//          condchangemem(L,pre,pos); }
procedure luaC_condGC(); // stub declaration, this macro need to be uwrapped

(* more often than not, 'pre'/'pos' are empty *)
procedure luaC_checkGC(const L: Plua_State);

procedure luaC_barrier(const L: Plua_State; const p: PGCObject; const v: PTValue);

procedure luaC_barrierback(const L: Plua_State; const p: PTable; const v: PTValue);

procedure luaC_objbarrier(const L: Plua_State; const p, o: PGCObject);

procedure luaC_upvalbarrier(const L: Plua_State; const uv: PUpVal);

procedure luaC_fix(const L: Plua_State; const o: PGCObject);
procedure luaC_freeallobjects(const L: Plua_State);
procedure luaC_step(const L: Plua_State);
procedure luaC_runtilstate(const L: Plua_State; const statesmask: Integer);
procedure luaC_fullgc(const L: Plua_State; const isemergency: Boolean);
function luaC_newobj(const L: Plua_State; const tt: Integer; const sz: SizeUInt): PGCObject;
// these 3 don't need to be exposed in interface
//procedure luaC_barrier_(const L: Plua_State; const o, v: PGCObject);
//procedure luaC_barrierback_(const L: Plua_State; const o: PTable);
//procedure luaC_upvalbarrier_(const L: Plua_State; const uv: PUpVal);

procedure luaC_checkfinalizer(const L: Plua_State; const o: PGCObject; const mt: PTable);
procedure luaC_upvdeccount(const L: Plua_State; const uv: PUpVal);

implementation

uses
  {$ifdef LUA_DEBUG}fplua_debug,{$endif}
  SysUtils,
  ldo, lfunc, lmem, lobject, lstate, lstring, ltable, ltm;

//#define issweepphase(g)  \
//        (GCSswpallgc <= (g)->gcstate && (g)->gcstate <= GCSswpend)
function issweepphase(const g: Pglobal_State): Boolean;
begin
  Result := (GCSswpallgc <= g^.gcstate) and (g^.gcstate <= GCSswpend);
end;

//#define keepinvariant(g)        ((g)->gcstate <= GCSatomic)
function keepinvariant(const g: Pglobal_State): Boolean;
begin
  Result := (g^.gcstate <= GCSatomic);
end;

//#define iswhite(x)      testbits((x)->marked, WHITEBITS)
function iswhite(const x: PGCObject): Boolean;
begin
  Result := (x^.marked and WHITEBITS) <> 0;
end;

//#define isblack(x)      testbit((x)->marked, BLACKBIT)
function isblack(const x: PGCObject): Boolean;
begin
  Result := (x^.marked and bitmask_BLACKBIT) <> 0;
end;

//#define isgray(x)  /* neither white nor black */  \
//        (!testbits((x)->marked, WHITEBITS | bitmask(BLACKBIT)))
function isgray(const x: PGCObject): Boolean;
begin
  Result := (x^.marked and (WHITEBITS or bitmask_BLACKBIT)) = 0;
end;


//#define tofinalize(x)   testbit((x)->marked, FINALIZEDBIT)
function tofinalize(const x: PGCObject): Boolean;
begin
  Result := (x^.marked and bitmask_FINALIZEDBIT) <> 0;
end;

//#define otherwhite(g)   ((g)->currentwhite ^ WHITEBITS)
function otherwhite(const g: Pglobal_State): lu_byte;
begin
  Result := g^.currentwhite xor WHITEBITS;
end;

//#define isdeadm(ow,m)   (!(((m) ^ WHITEBITS) & (ow)))
function isdeadm(const ow, m: lu_byte): Boolean;
begin
  Result := ( ( m xor WHITEBITS) and ow ) = 0;
end;

//#define isdead(g,v)     isdeadm(otherwhite(g), (v)->marked)
function isdead(const g: Pglobal_State; const v: PGCObject): Boolean;
begin
  Result := ( ( v^.marked xor WHITEBITS) and otherwhite(g) ) = 0;
end;

//#define changewhite(x)  ((x)->marked ^= WHITEBITS)
procedure changewhite(var x: GCObject);
begin
  x.marked := x.marked xor WHITEBITS;
end;

//#define gray2black(x)   l_setbit((x)->marked, BLACKBIT)
procedure gray2black(var x: GCObject);
begin
  x.marked := x.marked or bitmask_BLACKBIT;
end;

//#define luaC_white(g)   cast(lu_byte, (g)->currentwhite & WHITEBITS)
function luaC_white(const g: Pglobal_State): lu_byte;
begin
  Result := g^.currentwhite and WHITEBITS;
end;


(*
** internal state for collector while inside the atomic phase. The
** collector should never be in this state while running regular code.
*)
const
  GCSinsideatomic = (GCSpause + 1);

(*
** cost of sweeping one element (the size of a small object divided
** by some adjust for the sweep speed)
*)
const
  GCSWEEPCOST   = ((sizeof(TString) + 4) div 4);

(* maximum number of elements to sweep in each single step *)
const
  GCSWEEPMAX    = (cast_int((GCSTEPSIZE div GCSWEEPCOST) div 4));

(* cost of calling one finalizer *)
const
  GCFINALIZECOST = GCSWEEPCOST;


(*
** macro to adjust 'stepmul': 'stepmul' is actually used like
** 'stepmul / STEPMULADJ' (value chosen by tests)
*)
const
  STEPMULADJ = 200;


(*
** macro to adjust 'pause': 'pause' is actually used like
** 'pause / PAUSEADJ' (value chosen by tests)
*)
const
  PAUSEADJ = 100;


(*
** 'makewhite' erases all color bits then sets only the current white
** bit
*)
//#define maskcolors      (~(bitmask(BLACKBIT) | WHITEBITS))
const
  maskcolors: lu_byte = lu_byte(not (bitmask_BLACKBIT or WHITEBITS));
//#define makewhite(g,x)  \
// (x->marked = cast_byte((x->marked & maskcolors) | luaC_white(g)))
procedure makewhite(const g: Pglobal_State; const x: PGCObject);
begin
  x^.marked := (x^.marked and maskcolors) or luaC_white(g);
end;

//#define white2gray(x)   resetbits(x->marked, WHITEBITS)
procedure white2gray(const x: PGCObject);
begin
  x^.marked := x^.marked and not WHITEBITS;
end;

//#define black2gray(x)   resetbit(x->marked, BLACKBIT)
procedure black2gray(const x: PGCObject);
begin
  x^.marked := x^.marked and not bitmask_BLACKBIT;
end;

//#define valiswhite(x)   (iscollectable(x) && iswhite(gcvalue(x)))
function valiswhite(const x: PTValue): Boolean;
begin
  Result := (iscollectable(x) and iswhite(gcvalue(x)));
end;

//#define checkdeadkey(n) lua_assert(!ttisdeadkey(gkey(n)) || ttisnil(gval(n)))
procedure checkdeadkey(const n: PNode);
begin
  lua_assert(not ttisdeadkey(gkey(n)) or ttisnil(gval(n)));
end;

//#define checkconsistency(obj)  \
//  lua_longassert(!iscollectable(obj) || righttt(obj))
procedure checkconsistency(const obj: PTValue);
begin
  lua_longassert(not iscollectable(obj) or righttt(obj));
end;

//static void reallymarkobject (global_State *g, GCObject *o);
procedure reallymarkobject(const g: Pglobal_State; o: PGCObject); forward;

//#define markvalue(g,o) { checkconsistency(o); \
//  if (valiswhite(o)) reallymarkobject(g,gcvalue(o)); }
procedure markvalue(const g: Pglobal_State; const o: PTValue);
begin
  checkconsistency(o);
  if (valiswhite(o)) then reallymarkobject(g, gcvalue(o));
end;

//#define markobject(g,t) { if (iswhite(t)) reallymarkobject(g, obj2gco(t)); }
procedure markobject(const g: Pglobal_State; const t: Pointer);
begin
  if iswhite(obj2gco(t)) then reallymarkobject(g, t);
end;

(*
** mark an object that can be NULL (either because it is really optional,
** or it was stripped as debug info, or inside an uncompleted structure)
*)
//#define markobjectN(g,t)        { if (t) markobject(g,t); }
procedure markobjectN(const g: Pglobal_State; const t: Pointer);
begin
  if t <> nil then markobject(g,t);
end;


procedure luaC_condGC;
begin

end;

//#define luaC_checkGC(L)         luaC_condGC(L,(void)0,(void)0)
procedure luaC_checkGC(const L: Plua_State);
begin
  if (L^.l_G^.GCdebt > 0) then
    luaC_step(L);
  {$ifdef HARDMEMTESTS}
  //condchangemem(L);
  if (L^.l_G^.gcrunning) then
    luaC_fullgc(L, 0);
  {$endif}
end;

(*
** =======================================================
** Generic functions
** =======================================================
*)


(*
** one after last element in a hash array
*)
//#define gnodelast(h)	gnode(h, cast(size_t, sizenode(h)))
function gnodelast(const h: PTable): PNode;
begin
  Result := gnode(h, sizenode(h));
end;

(*
** link collectable object 'o' into list pointed by 'p'
*)
//#define linkgclist(o,p)  ((o)->gclist = (p), (p) = obj2gco(o))
procedure linkgclist(const o: PTable; var p: PGCObject); overload;
begin
  o^.gclist := p;
  p := obj2gco(o);
end;
procedure linkgclist(const o: PProto; var p: PGCObject); overload;
begin
  o^.gclist := p;
  p := obj2gco(o);
end;
procedure linkgclist(const o: PClosure; var p: PGCObject); overload;
begin
  o^.header.gclist := p;
  p := obj2gco(o);
end;
procedure linkgclist(const o: PCClosure; var p: PGCObject); overload;
begin
  o^.header.gclist := p;
  p := obj2gco(o);
end;
procedure linkgclist(const o: PLClosure; var p: PGCObject); overload;
begin
  o^.header.gclist := p;
  p := obj2gco(o);
end;
procedure linkgclist(const o: Plua_State; var p: PGCObject); overload;
begin
  o^.gclist := p;
  p := obj2gco(o);
end;

(*
** If key is not marked, mark its entry as dead. This allows key to be
** collected, but keeps its entry in the table.  A dead node is needed
** when Lua looks up for a key (it may be part of a chain) and when
** traversing a weak table (key might be removed from the table during
** traversal). Other places never manipulate dead keys, because its
** associated nil value is enough to signal that the entry is logically
** empty.
*)
//static void removeentry (Node *n)
procedure removeentry(const n: PNode);
begin
  lua_assert(ttisnil(gval(n)));
  if (valiswhite(gkey(n))) then
    setdeadvalue(wgkey(n));  //* unused and unmarked key; remove it */
end;


(*
** tells whether a key or value can be cleared from a weak
** table. Non-collectable objects are never removed from weak
** tables. Strings behave as 'values', so are never removed too. for
** other objects: if really collected, cannot keep them; for objects
** being finalized, keep them in keys, but not in values
*)
//static int iscleared (global_State *g, const TValue *o)
function iscleared(const g: Pglobal_State; const o: PTValue): Boolean;
begin
  if (not iscollectable(o)) then
    Result := False
  else if (ttisstring(o)) then
  begin
    markobject(g, tsvalue(o));  //* strings are 'values', so are never weak */
    Result := False;
  end
  else Result := iswhite(gcvalue(o));
end;

(*
** barrier that moves collector forward, that is, mark the white object
** being pointed by a black object. (If in sweep phase, clear the black
** object to white [sweep it] to avoid other barrier calls for this
** same object.)
*)
procedure luaC_barrier_(const L: Plua_State; const o, v: PGCObject);
var
  gs: Pglobal_State;
begin
  gs := L^.l_G;
  lua_assert(isblack(o) and iswhite(v) and not isdead(gs, v) and not isdead(gs, o));
  if (keepinvariant(gs)) then //* must keep invariant? */
    reallymarkobject(gs, v)  //* restore invariant */
  else  //* sweep phase */
  begin
    lua_assert(issweepphase(gs));
    makewhite(gs, o);  //* mark main obj. as white to avoid other barriers */
  end;
end;

(*
** barrier that moves collector backward, that is, mark the black object
** pointing to a white object as gray again.
*)
procedure luaC_barrierback_(const L: Plua_State; const t: PTable);
var
  gs: Pglobal_State;
  o: PGCObject absolute t;
begin
  gs := L^.l_G;
  lua_assert(isblack(o) and not isdead(gs, o));
  black2gray(o);  //* make table gray (again) */
  linkgclist(t, gs^.grayagain);
end;

(*
** barrier for assignments to closed upvalues. Because upvalues are
** shared among closures, it is impossible to know the color of all
** closures pointing to it. So, we assume that the object being assigned
** must be marked.
*)
procedure luaC_upvalbarrier_(const L: Plua_State; const uv: PUpVal);
var
  gs: Pglobal_State;
  o: PGCObject;
begin
  gs := L^.l_G;
  o := gcvalue(uv^.v);
  lua_assert(not upisopen(uv));  //* ensured by macro luaC_upvalbarrier */
  if (keepinvariant(gs)) then
    markobject(gs, o);
end;

//#define luaC_barrier(L,p,v) (  \
//        (iscollectable(v) && isblack(p) && iswhite(gcvalue(v))) ?  \
//        luaC_barrier_(L,obj2gco(p),gcvalue(v)) : cast_void(0))
procedure luaC_barrier(const L: Plua_State; const p: PGCObject; const v: PTValue);
begin
  if iscollectable(v) and isblack(p) and iswhite(gcvalue(v)) then
    luaC_barrier_(L, p, gcvalue(v));
end;

//#define luaC_barrierback(L,p,v) (  \
//        (iscollectable(v) && isblack(p) && iswhite(gcvalue(v))) ? \
//        luaC_barrierback_(L,p) : cast_void(0))
procedure luaC_barrierback(const L: Plua_State; const p: PTable; const v: PTValue);
begin
  if iscollectable(v) and isblack(PGCObject(p)) and iswhite(gcvalue(v)) then
    luaC_barrierback_(L, p);
end;

//#define luaC_objbarrier(L,p,o) (  \
//        (isblack(p) && iswhite(o)) ? \
//        luaC_barrier_(L,obj2gco(p),obj2gco(o)) : cast_void(0))
procedure luaC_objbarrier(const L: Plua_State; const p, o: PGCObject);
begin
  if isblack(p) and iswhite(o) then
    luaC_barrier_(L, p, o);
end;

//#define luaC_upvalbarrier(L,uv) ( \
//        (iscollectable((uv)->v) && !upisopen(uv)) ? \
//         luaC_upvalbarrier_(L,uv) : cast_void(0))
procedure luaC_upvalbarrier(const L: Plua_State; const uv: PUpVal);
begin
  if iscollectable(uv^.v) and not upisopen(uv) then
    luaC_upvalbarrier_(L,uv);
end;

(*
** =======================================================
** Mark functions
** =======================================================
*)


(*
** mark an object. Userdata, strings, and closed upvalues are visited
** and turned black here. Other objects are marked gray and added
** to appropriate list to be visited (and turned black) later. (Open
** upvalues are already linked in 'headuv' list.)
*)
//static void reallymarkobject (global_State *g, GCObject *o)
procedure reallymarkobject(const g: Pglobal_State; o: PGCObject);
label reentry;
var
  uvalue: TValue;
begin
reentry:

  white2gray(o);
  case (o^.tt) of
    LUA_TSHRSTR: begin
      gray2black(o^);
      g^.GCmemtrav := g^.GCmemtrav + sizelstring(gco2ts(o)^.shrlen);
    end;
    LUA_TLNGSTR: begin
      gray2black(o^);
      g^.GCmemtrav += sizelstring(gco2ts(o)^.u_lnglen);
    end;
    LUA_TUSERDATA: begin
      markobjectN(g, gco2u(o)^.metatable);  //* mark its metatable */
      gray2black(o^);
      g^.GCmemtrav := g^.GCmemtrav + sizeudata(gco2u(o));
      getuservalue(g^.mainthread, gco2u(o), @uvalue);
      if (valiswhite(@uvalue)) then //* markvalue(g, &uvalue); */
      begin
        o := gcvalue(@uvalue);
        goto reentry;
      end;
    end;
    LUA_TLCL:
      linkgclist(gco2lcl(o), g^.gray);

    LUA_TCCL:
      linkgclist(gco2ccl(o), g^.gray);

    LUA_TTABLE:
      linkgclist(gco2t(o), g^.gray);

    LUA_TTHREAD:
      linkgclist(gco2th(o), g^.gray);

    LUA_TPROTO:
      linkgclist(gco2p(o), g^.gray);

    else lua_assert(0);
  end;

end;


(*
** mark metamethods for basic types
*)
//static void markmt (global_State *g)
procedure markmt(const g: Pglobal_State);
var
  i: Integer;
begin
  for i:=0 to LUA_NUMTAGS-1 do
    markobjectN(g, g^.mt[i]);
end;


(*
** mark all objects in list of being-finalized
*)
//static void markbeingfnz (global_State *g)
procedure markbeingfnz(const g: Pglobal_State);
var
  o: PGCObject;
begin
  o := g^.tobefnz;
  while (o <> Nil) do
  begin
    markobject(g, o);
    o := o^.next;
  end;
end;


(*
** Mark all values stored in marked open upvalues from non-marked threads.
** (Values from marked threads were already marked when traversing the
** thread.) Remove from the list threads that no longer have upvalues and
** not-marked threads.
*)
//static void remarkupvals (global_State *g)
procedure remarkupvals(const g: Pglobal_State);
var
  thread: Plua_State;
  p: PPlua_State;
  uv: PUpVal;
begin
  p := @g^.twups;
  while (p^ <> Nil) do
  begin
    thread := p^;
    lua_assert(not isblack(PGCObject(thread)));  //* threads are never black */
    if isgray(PGCObject(thread)) and (thread^.openupval <> Nil) then
      p := @thread^.twups  //* keep marked thread with upvalues in the list */
    else   //* thread is not marked or without upvalues */
    begin
      p^ := thread^.twups;  //* remove thread from the list */
      thread^.twups := thread;  //* mark that it is out of list */
      uv := thread^.openupval;
      while (uv <> Nil) do
      begin
        if (uv^.u_open_touched <> 0) then
        begin
          markvalue(g, uv^.v);  //* remark upvalue's value */
          uv^.u_open_touched := 0;
        end;
        uv := uv^.u_open_next;
      end;
    end;
  end;
end;


(*
** mark root set and reset all gray lists, to start a new collection
*)
//static void restartcollection (global_State *g)
procedure restartcollection(const g: Pglobal_State);
begin
  g^.gray := Nil;
  g^.grayagain := Nil;
  g^.weak := Nil;
  g^.allweak := Nil;
  g^.ephemeron := Nil;
  markobject(g, g^.mainthread);
  markvalue(g, @g^.l_registry);
  markmt(g);
  markbeingfnz(g);  //* mark any finalizing object left from previous cycle */
end;

(* ======================================================= *)


(*
** =======================================================
** Traverse functions
** =======================================================
*)

(*
** Traverse a table with weak values and link it to proper list. During
** propagate phase, keep it in 'grayagain' list, to be revisited in the
** atomic phase. In the atomic phase, if table has any white value,
** put it in 'weak' list, to be cleared.
*)
//static void traverseweakvalue (global_State *g, Table *h)
procedure traverseweakvalue(const g: Pglobal_State; const h: PTable);
var
  n, limit: PNode;
  hasclears: Boolean;
begin
  limit := gnodelast(h);
  (* if there is array part, assume it may have white values (it is not
     worth traversing it now just to check) *)
  hasclears := (h^.sizearray > 0);
  n := gnode(h, 0);
  while (n < limit) do  //* traverse hash part */
  begin
    checkdeadkey(n);
    if (ttisnil(gval(n))) then //* entry is empty? */
      removeentry(n)  //* remove it */
    else
    begin
      lua_assert(not ttisnil(gkey(n)));
      markvalue(g, gkey(n));  //* mark key */
      if (not hasclears and iscleared(g, gval(n))) then //* is there a white value? */
        hasclears := True;  //* table will have to be cleared */
    end;
    Inc(n);
  end;
  if (g^.gcstate = GCSpropagate) then
    linkgclist(h, g^.grayagain)  //* must retraverse it in atomic phase */
  else if (hasclears) then
    linkgclist(h, g^.weak);  //* has to be cleared later */
end;


(*
** Traverse an ephemeron table and link it to proper list. Returns true
** iff any object was marked during this traversal (which implies that
** convergence has to continue). During propagation phase, keep table
** in 'grayagain' list, to be visited again in the atomic phase. In
** the atomic phase, if table has any white->white entry, it has to
** be revisited during ephemeron convergence (as that key may turn
** black). Otherwise, if it has any white key, table has to be cleared
** (in the atomic phase).
*)
//static int traverseephemeron (global_State *g, Table *h)
function traverseephemeron(const g: Pglobal_State; const h: PTable): Boolean;
var
  marked, hasclears, hasww: Boolean;
  limit, n: PNode;
  i: Cardinal;
begin
  marked := False;  //* true if an object is marked in this traversal */
  hasclears := False;  //* true if table has white keys */
  hasww := False;  //* true if table has entry "white-key ^. white-value" */
  limit := gnodelast(h);
  //* traverse array part */
  i := 0;
  while i < h^.sizearray do
  begin
    if (valiswhite(@h^.array_[i])) then
    begin
      marked := True;
      reallymarkobject(g, gcvalue(@h^.array_[i]));
    end;
    inc(i);
  end;
  //* traverse hash part */
  n := gnode(h, 0);
  while (n < limit) do
  begin
    checkdeadkey(n);
    if (ttisnil(gval(n))) then //* entry is empty? */
      removeentry(n)  //* remove it */
    else if (iscleared(g, gkey(n))) then  //* key is not marked (yet)? */
    begin
      hasclears := True;  //* table must be cleared */
      if (valiswhite(gval(n))) then //* value not marked yet? */
        hasww := True;  //* white-white entry */
    end
    else if (valiswhite(gval(n))) then  //* value not marked yet? */
    begin
      marked := True;
      reallymarkobject(g, gcvalue(gval(n)));  //* mark it now */
    end;
    Inc(n);
  end;
  //* link table into proper list */
  if (g^.gcstate = GCSpropagate) then
    linkgclist(h, g^.grayagain)  //* must retraverse it in atomic phase */
  else if (hasww) then //* table has white^.white entries? */
    linkgclist(h, g^.ephemeron)  //* have to propagate again */
  else if (hasclears) then //* table has white keys? */
    linkgclist(h, g^.allweak);  //* may have to clean white keys */
  Result := marked;
end;


//static void traversestrongtable (global_State *g, Table *h)
procedure traversestrongtable(const g: Pglobal_State; const h: PTable);
var
  limit, n: PNode;
  i: Cardinal;
begin
  limit := gnodelast(h);
  i := 0;
  while i < h^.sizearray do  //* traverse array part */
  begin
    markvalue(g, @h^.array_[i]);
    inc(i);
  end;
  n := gnode(h, 0);
  while (n < limit) do  //* traverse hash part */
  begin
    checkdeadkey(n);
    if (ttisnil(gval(n))) then //* entry is empty? */
      removeentry(n)  //* remove it */
    else
    begin
      lua_assert(not ttisnil(gkey(n)));
      markvalue(g, gkey(n));  //* mark key */
      markvalue(g, gval(n));  //* mark value */
    end;
    inc(n);
  end;
end;


//static lu_mem traversetable (global_State *g, Table *h)
function traversetable(const g: Pglobal_State; const h: PTable): lu_mem;
var
  weakkey, weakvalue: PChar;
  mode: PTValue;
begin
  mode := gfasttm(g, h^.metatable, TM_MODE);
  markobjectN(g, h^.metatable);
  if (mode <> nil) and ttisstring(mode) then  //* is there a weak mode? */
  begin
    weakkey := strscan(svalue(mode), 'k');
    weakvalue := strscan(svalue(mode), 'v');
  end
  else
  begin
    weakkey := nil;
    weakvalue := nil;
  end;
  if (weakkey<>nil) or (weakvalue<>nil) then  //* is really weak? */
  begin
    black2gray(PGCObject(h));  //* keep table gray */
    if (weakkey = nil) then //* strong keys? */
      traverseweakvalue(g, h)
    else if (weakvalue = nil) then //* strong values? */
      traverseephemeron(g, h)
    else  //* all weak */
      linkgclist(h, g^.allweak);  //* nothing to traverse now */
  end
  else  //* not weak */
    traversestrongtable(g, h);
  Result := sizeof(Table) + sizeof(TValue) * h^.sizearray +
            sizeof(Node) * allocsizenode(h);
end;


(*
** Traverse a prototype. (While a prototype is being build, its
** arrays can be larger than needed; the extra slots are filled with
** NULL, so the use of 'markobjectN')
*)
//static int traverseproto (global_State *g, Proto *f)
function traverseproto(const g: Pglobal_State; const f: PProto): lu_mem;
var
  i: Integer;
begin
  if (f^.cache <> nil) and iswhite(PGCObject(f^.cache)) then
    f^.cache := Nil;  //* allow cache to be collected */
  markobjectN(g, f^.source);
  for i := 0 to f^.sizek-1 do  //* mark literals */
    markvalue(g, @f^.k[i]);
  for i := 0 to f^.sizeupvalues-1 do  //* mark upvalue names */
    markobjectN(g, f^.upvalues[i].name);
  for i := 0 to f^.sizep-1 do  //* mark nested protos */
    markobjectN(g, f^.p[i]);
  for i := 0 to f^.sizelocvars-1 do  //* mark local-variable names */
    markobjectN(g, f^.locvars[i].varname);
  Result := sizeof(Proto) + sizeof(Instruction) * f^.sizecode +
            sizeof(PProto) * f^.sizep +
            sizeof(TValue) * f^.sizek +
            sizeof(Integer) * f^.sizelineinfo +
            sizeof(LocVar) * f^.sizelocvars +
            sizeof(Upvaldesc) * f^.sizeupvalues;
end;


//static lu_mem traverseCclosure (global_State *g, CClosure *cl)
function traverseCclosure(const g: Pglobal_State; const cl: PCClosure): lu_mem;
var
  i: Integer;
begin
  i := 0;
  while i < cl^.header.nupvalues do //* mark its upvalues */
  begin
    markvalue(g, CClosure_upvalueN(cl, i));
    inc(i);
  end;
  Result := sizeCclosure(cl^.header.nupvalues);
end;

(*
** open upvalues point to values in a thread, so those values should
** be marked when the thread is traversed except in the atomic phase
** (because then the value cannot be changed by the thread and the
** thread may not be traversed again)
*)
//static lu_mem traverseLclosure (global_State *g, LClosure *cl)
function traverseLclosure(const g: Pglobal_State; const cl: PLClosure): lu_mem;
var
  i: Integer;
  uv: PUpVal;
begin
  markobjectN(g, cl^.p);  //* mark its prototype */
  i := 0;
  while i < cl^.header.nupvalues do  //* mark its upvalues */
  begin
    uv := LClosure_upvalsN(cl, i);
    if (uv <> Nil) then
    begin
      if upisopen(uv) and (g^.gcstate <> GCSinsideatomic) then
        uv^.u_open_touched := 1  //* can be marked in 'remarkupvals' */
      else
        markvalue(g, uv^.v);
    end;
    inc(i);
  end;
  Result := sizeLclosure(cl^.header.nupvalues);
end;


//static lu_mem traversethread (global_State *g, lua_State *th)
function traversethread(const g: Pglobal_State; const th: Plua_State): lu_mem;
var
  o, lim: StkId;
begin
  o := th^.stack;
  if (o = Nil) then
    Exit(1);  //* stack not completely built yet */
  lua_assert((g^.gcstate = GCSinsideatomic) or
             (th^.openupval = Nil) or isintwups(th));
  while (o < th^.top) do //* mark live elements in the stack */
  begin
    markvalue(g, o);
    inc(o);
  end;
  if (g^.gcstate = GCSinsideatomic) then  //* final traversal? */
  begin
    lim := th^.stack + th^.stacksize;  //* real end of stack */
    while (o < lim) do //* clear not-marked stack slice */
    begin
      setnilvalue(o);
      inc(o);
    end;
    //* 'remarkupvals' may have removed thread from 'twups' list */
    if not isintwups(th) and (th^.openupval <> Nil) then
    begin
      th^.twups := g^.twups;  //* link it back to the list */
      g^.twups := th;
    end;
  end
  else if (g^.gckind <> KGC_EMERGENCY) then
    luaD_shrinkstack(th); //* do not change stack in emergency cycle */
  Result := (sizeof(lua_State) + sizeof(TValue) * th^.stacksize +
             sizeof(CallInfo) * th^.nci);
end;


(*
** traverse one gray object, turning it to black (except for threads,
** which are always gray).
*)
//static void propagatemark (global_State *g)
procedure propagatemark(const g: Pglobal_State);
var
  size: lu_mem;
  o: PGCObject;
  h: PTable;
  Lcl: PLClosure;
  Ccl: PCClosure;
  th: Plua_State;
  p: PProto;
begin
  o := g^.gray;
  lua_assert(isgray(o));
  gray2black(o^);
  case (o^.tt) of
    LUA_TTABLE: begin
      h := gco2t(o);
      g^.gray := h^.gclist;  //* remove from 'gray' list */
      size := traversetable(g, h);
    end;
    LUA_TLCL: begin
      Lcl := gco2lcl(o);
      g^.gray := Lcl^.header.gclist;  //* remove from 'gray' list */
      size := traverseLclosure(g, Lcl);
    end;
    LUA_TCCL: begin
      Ccl := gco2ccl(o);
      g^.gray := Ccl^.header.gclist;  //* remove from 'gray' list */
      size := traverseCclosure(g, Ccl);
    end;
    LUA_TTHREAD: begin
      th := gco2th(o);
      g^.gray := th^.gclist;  //* remove from 'gray' list */
      linkgclist(th, g^.grayagain);  //* insert into 'grayagain' list */
      black2gray(o);
      size := traversethread(g, th);
    end;
    LUA_TPROTO: begin
      p := gco2p(o);
      g^.gray := p^.gclist;  //* remove from 'gray' list */
      size := traverseproto(g, p);
    end;
    else begin
      lua_assert(0);
      Exit;
    end;
  end;
  g^.GCmemtrav := g^.GCmemtrav + size;
end;


//static void propagateall (global_State *g)
procedure propagateall(const g: Pglobal_State);
begin
  while (g^.gray <> nil) do propagatemark(g);
end;


//static void convergeephemerons (global_State *g)
procedure convergeephemerons(const g: Pglobal_State);
var
  changed: Integer;
  w, next: PGCObject;
begin
  repeat
    next := g^.ephemeron;  //* get ephemeron list */
    g^.ephemeron := Nil;  //* tables may return to this list when traversed */
    changed := 0;
    while (next <> Nil) do
    begin
      w := next;
      next := gco2t(w)^.gclist;
      if (traverseephemeron(g, gco2t(w))) then  //* traverse marked some value? */
      begin
        propagateall(g);  //* propagate changes */
        changed := 1;  //* will have to revisit all ephemeron tables */
      end;
    end;
  until changed = 0;
end;

(* ======================================================= *)


(*
** =======================================================
** Sweep Functions
** =======================================================
*)


(*
** clear entries with unmarked keys from all weaktables in list 'l' up
** to element 'f'
*)
//static void clearkeys (global_State *g, GCObject *l, GCObject *f)
procedure clearkeys(const g: Pglobal_State; l, f: PGCObject);
var
  h: PTable;
  n, limit: PNode;
begin
  while (l <> f) do
  begin
    h := gco2t(l);
    limit := gnodelast(h);
    n := gnode(h, 0);
    while (n < limit) do
    begin
      if (not ttisnil(gval(n)) and iscleared(g, gkey(n))) then
        setnilvalue(gval(n));  //* remove value ... */
      if (ttisnil(gval(n))) then //* is entry empty? */
        removeentry(n);  //* remove entry from table */
      inc(n);
    end;
    l := gco2t(l)^.gclist;
  end;
end;


(*
** clear entries with unmarked values from all weaktables in list 'l' up
** to element 'f'
*)
//static void clearvalues (global_State *g, GCObject *l, GCObject *f)
procedure clearvalues(const g: Pglobal_State; l, f: PGCObject);
var
  h: PTable;
  n, limit: PNode;
  i: Cardinal;
  o: PTValue;
begin
  while (l <> f) do
  begin
    h := gco2t(l);
    limit := gnodelast(h);
    i := 0;
    while i < h^.sizearray do
    begin
      o := @h^.array_[i];
      if (iscleared(g, o)) then //* value was collected? */
        setnilvalue(o);  //* remove value */
      inc(i);
    end;
    n := gnode(h, 0);
    while (n < limit) do
    begin
      if (not ttisnil(gval(n)) and iscleared(g, gval(n))) then
      begin
        setnilvalue(gval(n));  //* remove value ... */
        removeentry(n);  //* and remove entry from table */
      end;
      Inc(n);
    end;
    l := gco2t(l)^.gclist;
  end;
end;

//static void freeLclosure (lua_State *L, LClosure *cl)
procedure freeLclosure(const L: Plua_State; const cl: PLClosure);
var
  i: Integer;
  uv: PUpVal;
begin
  i := 0;
  while i < cl^.header.nupvalues do
  begin
    uv := LClosure_upvalsN(cl, i);
    if (uv <> nil) then
      luaC_upvdeccount(L, uv);
    inc(i);
  end;
  luaM_freemem(L, cl, sizeLclosure(cl^.header.nupvalues));
end;


//static void freeobj (lua_State *L, GCObject *o)
procedure freeobj(const L: Plua_State; const o: PGCObject);
begin
  case (o^.tt) of
    LUA_TPROTO:
      luaF_freeproto(L, gco2p(o));
    LUA_TLCL:
      freeLclosure(L, gco2lcl(o));
    LUA_TCCL:
      luaM_freemem(L, o, sizeCclosure(gco2ccl(o)^.header.nupvalues));
    LUA_TTABLE:
      luaH_free(L, gco2t(o));
    LUA_TTHREAD:
      luaE_freethread(L, gco2th(o));
    LUA_TUSERDATA:
      luaM_freemem(L, o, sizeudata(gco2u(o)));
    LUA_TSHRSTR: begin
      luaS_remove(L, gco2ts(o));  //* remove it from hash table */
      luaM_freemem(L, o, sizelstring(gco2ts(o)^.shrlen));
    end;
    LUA_TLNGSTR:
      luaM_freemem(L, o, sizelstring(gco2ts(o)^.u_lnglen));
    else lua_assert(0);
  end;
end;


//#define sweepwholelist(L,p)	sweeplist(L,p,MAX_LUMEM)
//static GCObject **sweeplist (lua_State *L, GCObject **p, lu_mem count);
function sweeplist(const L: Plua_State; p: PPGCObject; count: lu_mem): PPGCObject; forward;
procedure sweepwholelist(const L: Plua_State; p: PPGCObject);
begin
  sweeplist(L,p,MAX_LUMEM);
end;

(*
** sweep at most 'count' elements from a list of GCObjects erasing dead
** objects, where a dead object is one marked with the old (non current)
** white; change all non-dead objects back to white, preparing for next
** collection cycle. Return where to continue the traversal or NULL if
** list is finished.
*)
//static GCObject **sweeplist (lua_State *L, GCObject **p, lu_mem count)
function sweeplist(const L: Plua_State; p: PPGCObject; count: lu_mem): PPGCObject;
var
  g: Pglobal_State;
  ow, white, marked: lu_byte;
  curr: PGCObject;
begin
  g := L^.l_G;
  ow := otherwhite(g);
  white := luaC_white(g);  //* current white */
  while (p^ <> Nil) and (count > 0) do
  begin
    dec(count);
    curr := p^;
    marked := curr^.marked;
    if (isdeadm(ow, marked)) then  //* is 'curr' dead? */
    begin
      p^ := curr^.next;  //* remove 'curr' from list */
      freeobj(L, curr);  //* erase 'curr' */
    end
    else   //* change mark to 'white' */
    begin
      curr^.marked := cast_byte((marked and maskcolors) or white);
      p := @curr^.next;  //* go to next element */
    end;
  end;
  if (p^ = Nil) then
    Result := Nil
  else
    Result := p;
end;


(*
** sweep a list until a live object (or end of list)
*)
//static GCObject **sweeptolive (lua_State *L, GCObject **p)
function sweeptolive(const L: Plua_State; p: PPGCObject): PPGCObject;
var
  old: PPGCObject;
begin
  old := p;
  repeat
    p := sweeplist(L, p, 1);
  until (p <> old);
  Result := p;
end;

(* ======================================================= *)


(*
** =======================================================
** Finalization
** =======================================================
*)

(*
** If possible, shrink string table
*)
//static void checkSizes (lua_State *L, global_State *g)
procedure checkSizes(const L: Plua_State; const g: Pglobal_State);
var
  olddebt: l_mem;
begin
  if (g^.gckind <> KGC_EMERGENCY) then
  begin
    olddebt := g^.GCdebt;
    if g^.strt.nuse < (g^.strt.size div 4) then //* string table too big? */
      luaS_resize(L, g^.strt.size div 2);  //* shrink it a little */
    g^.GCestimate := g^.GCestimate + (g^.GCdebt - olddebt);  //* update estimate */
  end;
end;


//static GCObject *udata2finalize (global_State *g)
function udata2finalize(const g: Pglobal_State): PGCObject;
begin
  Result := g^.tobefnz;  //* get first element */
  lua_assert(tofinalize(Result));
  g^.tobefnz := Result^.next;  //* remove it from 'tobefnz' list */
  Result^.next := g^.allgc;  //* return it to 'allgc' list */
  g^.allgc := Result;
  //resetbit(Result^.marked, FINALIZEDBIT);  //* object is "normal" again */
  Result^.marked := Result^.marked and not bitmask_FINALIZEDBIT;
  if (issweepphase(g)) then
    makewhite(g, Result);  //* "sweep" object */
  //return o;
end;


//static void dothecall (lua_State *L, void *ud)
procedure dothecall(const L: Plua_State; const ud: Pointer);
begin
  //UNUSED(ud);
  luaD_callnoyield(L, L^.top - 2, 0);
end;


//static void GCTM (lua_State *L, int propagateerrors)
procedure GCTM(const L: Plua_State; const propagateerrors: Boolean);
var
  g: Pglobal_State;
  tm: PTValue;
  v: TValue;
  status: Integer;
  oldah, running: lu_byte;
  msg: PChar;
begin
  g := L^.l_G;
  setgcovalue(L, @v, udata2finalize(g));
  tm := luaT_gettmbyobj(L, @v, TM_GC);
  if (tm <> Nil) and ttisfunction(tm) then  //* is there a finalizer? */
  begin
    oldah := L^.allowhook;
    running := g^.gcrunning;
    L^.allowhook := 0;  //* stop debug hooks during GC metamethod */
    g^.gcrunning := 0;  //* avoid GC steps */
    setobj2s(L, L^.top, tm);  //* push finalizer... */
    setobj2s(L, L^.top + 1, @v);  //* ... and its argument */
    L^.top := L^.top + 2;  //* and (next line) call the finalizer */
    L^.ci^.callstatus := L^.ci^.callstatus or CIST_FIN;  //* will run a finalizer */
    status := luaD_pcall(L, @dothecall, Nil, savestack(L, L^.top - 2), 0);
    L^.ci^.callstatus := L^.ci^.callstatus and not CIST_FIN;  //* not running a finalizer anymore */
    L^.allowhook := oldah;  //* restore hooks */
    g^.gcrunning := running;  //* restore state */
    if (status <> LUA_OK) and propagateerrors then  //* error while running __gc? */
    begin
      if (status = LUA_ERRRUN) then  //* is there an error object? */
      begin
        if (ttisstring(L^.top - 1)) then
          msg := svalue(L^.top - 1)
        else
          msg := 'no message';
        luaO_pushfstring(L, 'error in __gc metamethod (%s)', [msg]);
        status := LUA_ERRGCMM;  //* error in __gc metamethod */
      end;
      luaD_throw(L, status);  //* re-throw error */
    end;
  end;
end;


(*
** call a few (up to 'g->gcfinnum') finalizers
*)
//static int runafewfinalizers (lua_State *L)
function runafewfinalizers(const L: Plua_State): Integer;
var
  g: Pglobal_State;
  i: Cardinal;
begin
  g := L^.l_G;
  lua_assert((g^.tobefnz = nil) or (g^.gcfinnum > 0));
  i := 0;
  while (g^.tobefnz <> nil) and (i < g^.gcfinnum) do
  begin
    GCTM(L, True);  //* call one finalizer */
    inc(i);
  end;
  if (g^.tobefnz = nil) then //* nothing more to finalize? */
    g^.gcfinnum := 0
  else
    g^.gcfinnum := g^.gcfinnum * 2;  //* else call a few more next time */
  Result := i;
end;


(*
** call all pending finalizers
*)
//static void callallpendingfinalizers (lua_State *L)
procedure callallpendingfinalizers(const L: Plua_State);
var
  g: Pglobal_State;
begin
  g := L^.l_G;
  while (g^.tobefnz <> nil) do
    GCTM(L, False);
end;


(*
** find last 'next' field in list 'p' list (to add elements in its end)
*)
//static GCObject **findlast (GCObject **p)
function findlast(p: PPGCObject): PPGCObject;
begin
  while (p^ <> Nil) do
    p := @(p^)^.next;
  Result := p;
end;


(*
** move all unreachable objects (or 'all' objects) that need
** finalization from list 'finobj' to list 'tobefnz' (to be finalized)
*)
//static void separatetobefnz (global_State *g, int all)
procedure separatetobefnz(const g: Pglobal_State; const all: Boolean);
var
  curr: PGCObject;
  p, lastnext: PPGCObject;
begin
  p := @g^.finobj;
  lastnext := findlast(@g^.tobefnz);
  while (p^ <> Nil) do  //* traverse all finalizable objects */
  begin
    curr := p^;
    lua_assert(tofinalize(curr));
    if (not (iswhite(curr) or all)) then //* not being collected? */
      p := @curr^.next  //* don't bother with it */
    else
    begin
      p^ := curr^.next;  //* remove 'curr' from 'finobj' list */
      curr^.next := lastnext^;  //* link at the end of 'tobefnz' list */
      lastnext^ := curr;
      lastnext := @curr^.next;
    end;
  end;
end;

(* ======================================================= *)


(*
** =======================================================
** GC control
** =======================================================
*)


(*
** Set a reasonable "time" to wait before starting a new GC cycle; cycle
** will start when memory use hits threshold. (Division by 'estimate'
** should be OK: it cannot be zero (because Lua cannot even start with
** less than PAUSEADJ bytes).
*)
//static void setpause (global_State *g)
procedure setpause(const g: Pglobal_State);
var
  threshold, debt, estimate: l_mem;
begin
  estimate := g^.GCestimate div PAUSEADJ;  //* adjust 'estimate' */
  lua_assert(estimate > 0);
  if g^.gcpause < (MAX_LMEM div estimate) then //* overflow? */
    threshold := estimate * g^.gcpause  //* no overflow */
  else
    threshold := MAX_LMEM;  //* overflow; truncate to maximum */
  debt := gettotalbytes(g) - threshold;
  luaE_setdebt(g, debt);
end;


(*
** Enter first sweep phase.
** The call to 'sweeplist' tries to make pointer point to an object
** inside the list (instead of to the header), so that the real sweep do
** not need to skip objects created between "now" and the start of the
** real sweep.
*)
//static void entersweep (lua_State *L)
procedure entersweep(const L: Plua_State);
var
  g: Pglobal_State;
begin
  g := L^.l_G;
  g^.gcstate := GCSswpallgc;
  lua_assert(g^.sweepgc = Nil);
  g^.sweepgc := sweeplist(L, @g^.allgc, 1);
end;


//static l_mem atomic (lua_State *L)
function atomic(const L: Plua_State): l_mem;
var
  g: Pglobal_State;
  work: l_mem;
  origweak, origall, grayagain: PGCObject;
begin
  g := L^.l_G;
  grayagain := g^.grayagain;  //* save original list */
  lua_assert((g^.ephemeron = Nil) and (g^.weak = Nil));
  lua_assert(not iswhite(PGCObject(g^.mainthread)));
  g^.gcstate := GCSinsideatomic;
  g^.GCmemtrav := 0;  //* start counting work */
  markobject(g, L);  //* mark running thread */
  //* registry and global metatables may be changed by API */
  markvalue(g, @g^.l_registry);
  markmt(g);  //* mark global metatables */
  //* remark occasional upvalues of (maybe) dead threads */
  remarkupvals(g);
  propagateall(g);  //* propagate changes */
  work := g^.GCmemtrav;  //* stop counting (do not recount 'grayagain') */
  g^.gray := grayagain;
  propagateall(g);  //* traverse 'grayagain' list */
  g^.GCmemtrav := 0;  //* restart counting */
  convergeephemerons(g);
  //* at this point, all strongly accessible objects are marked. */
  //* Clear values from weak tables, before checking finalizers */
  clearvalues(g, g^.weak, Nil);
  clearvalues(g, g^.allweak, Nil);
  origweak := g^.weak;
  origall := g^.allweak;
  work := work + g^.GCmemtrav;  //* stop counting (objects being finalized) */
  separatetobefnz(g, False);  //* separate objects to be finalized */
  g^.gcfinnum := 1;  //* there may be objects to be finalized */
  markbeingfnz(g);  //* mark objects that will be finalized */
  propagateall(g);  //* remark, to propagate 'resurrection' */
  g^.GCmemtrav := 0;  //* restart counting */
  convergeephemerons(g);
  //* at this point, all resurrected objects are marked. */
  //* remove dead objects from weak tables */
  clearkeys(g, g^.ephemeron, Nil);  //* clear keys from all ephemeron tables */
  clearkeys(g, g^.allweak, Nil);  //* clear keys from all 'allweak' tables */
  //* clear values from resurrected weak tables */
  clearvalues(g, g^.weak, origweak);
  clearvalues(g, g^.allweak, origall);
  luaS_clearcache(g);
  g^.currentwhite := otherwhite(g);  //* flip current white */
  work := work + g^.GCmemtrav;  //* complete counting */
  Result := work;  //* estimate of memory marked by 'atomic' */
end;


//static lu_mem sweepstep (lua_State *L, global_State *g,
//                         int nextstate, GCObject **nextlist)
function sweepstep(const L: Plua_State; const g: Pglobal_State;
  const nextstate: Integer; const nextlist: PPGCObject): lu_mem;
var
  olddebt: l_mem;
begin
  if (g^.sweepgc <> nil) then
  begin
    olddebt := g^.GCdebt;
    g^.sweepgc := sweeplist(L, g^.sweepgc, GCSWEEPMAX);
    g^.GCestimate := g^.GCestimate + (g^.GCdebt - olddebt);  //* update estimate */
    if (g^.sweepgc <> nil) then //* is there still something to sweep? */
      Exit(GCSWEEPMAX * GCSWEEPCOST);
  end;
  //* else enter next state */
  g^.gcstate := nextstate;
  g^.sweepgc := nextlist;
  Result := 0;
end;


//static lu_mem singlestep (lua_State *L)
function singlestep(const L: Plua_State): lu_mem;
var
  g: Pglobal_State;
  work: lu_mem;
  n: Integer;
begin
  g := L^.l_G;
  case (g^.gcstate) of
    GCSpause: begin
      g^.GCmemtrav := g^.strt.size * sizeof(PGCObject);
      restartcollection(g);
      g^.gcstate := GCSpropagate;
      Result := g^.GCmemtrav;
    end;
    GCSpropagate: begin
      g^.GCmemtrav := 0;
      lua_assert(g^.gray <> nil);
      propagatemark(g);
      if (g^.gray = Nil) then //* no more gray objects? */
        g^.gcstate := GCSatomic;  //* finish propagate phase */
      Result := g^.GCmemtrav;  //* memory traversed in this step */
    end;
    GCSatomic: begin
      propagateall(g);  //* make sure gray list is empty */
      work := atomic(L);  //* work is what was traversed by 'atomic' */
      entersweep(L);
      g^.GCestimate := gettotalbytes(g);  //* first estimate */;
      Result := work;
    end;
    GCSswpallgc:   //* sweep "regular" objects */
      Result := sweepstep(L, g, GCSswpfinobj, @g^.finobj);

    GCSswpfinobj:   //* sweep objects with finalizers */
      Result := sweepstep(L, g, GCSswptobefnz, @g^.tobefnz);

    GCSswptobefnz:   //* sweep objects to be finalized */
      Result := sweepstep(L, g, GCSswpend, Nil);

    GCSswpend: begin  //* finish sweeps */
      makewhite(g, PGCObject(g^.mainthread));  //* sweep main thread */
      checkSizes(L, g);
      g^.gcstate := GCScallfin;
      Result := 0;
    end;
    GCScallfin: begin  //* call remaining finalizers */
      if (g^.tobefnz <> nil) and (g^.gckind <> KGC_EMERGENCY) then
      begin
        n := runafewfinalizers(L);
        Result := (n * GCFINALIZECOST);
      end
      else  //* emergency mode or no more finalizers */
      begin
        g^.gcstate := GCSpause;  //* finish collection */
        Result := 0;
      end;
    end;
    else begin
      lua_assert(0);
      Result := 0;
    end
  end;
end;


(*
** get GC debt and convert it from Kb to 'work units' (avoid zero debt
** and overflows)
*)
//static l_mem getdebt (global_State *g)
function getdebt(const g: Pglobal_State): l_mem;
var
  debt: l_mem;
  stepmul: Integer;
begin
  debt := g^.GCdebt;
  stepmul := g^.gcstepmul;
  if (debt <= 0) then
    Result := 0  //* minimal debt */
  else
  begin
    debt := (debt div STEPMULADJ) + 1;
    if debt < (MAX_LMEM div stepmul) then
      debt := debt * stepmul
    else
      debt := MAX_LMEM;
    Result := debt;
  end;
end;

(* ======================================================= *)


procedure luaC_fix(const L: Plua_State; const o: PGCObject);
var
  gs: Pglobal_State;
begin
  gs := L^.l_G;
  lua_assert(gs^.allgc = o);  //* object must be 1st in 'allgc' list! */
  white2gray(o);  //* they will be gray forever */
  gs^.allgc := o^.next;  //* remove object from 'allgc' list */
  o^.next := gs^.fixedgc;  //* link it to 'fixedgc' list */
  gs^.fixedgc := o;
end;

procedure luaC_freeallobjects(const L: Plua_State);
var
  g: Pglobal_State;
begin
  g := L^.l_G;
  separatetobefnz(g, True);  //* separate all objects with finalizers */
  lua_assert(g^.finobj = Nil);
  callallpendingfinalizers(L);
  lua_assert(g^.tobefnz = Nil);
  g^.currentwhite := WHITEBITS; //* this "white" makes all objects look dead */
  g^.gckind := KGC_NORMAL;
  sweepwholelist(L, @g^.finobj);
  sweepwholelist(L, @g^.allgc);
  sweepwholelist(L, @g^.fixedgc);  //* collect fixed objects */
  lua_assert(g^.strt.nuse = 0);
end;

(*
** performs a basic GC step when collector is running
*)
procedure luaC_step(const L: Plua_State);
var
  g: Pglobal_State;
  debt: l_mem;
  work: lu_mem;
begin
  g := L^.l_G;
  debt := getdebt(g);  //* GC deficit (be paid now) */
  if (g^.gcrunning = 0) then   //* not running? */
  begin
    luaE_setdebt(g, -GCSTEPSIZE * 10);  //* avoid being called too often */
    Exit;
  end;
  repeat  //* repeat until pause or enough "credit" (negative debt) */
    work := singlestep(L);  //* perform one single step */
    debt := debt - work;
  until (debt <= -GCSTEPSIZE) or (g^.gcstate = GCSpause);
  if (g^.gcstate = GCSpause) then
    setpause(g)  //* pause until next cycle */
  else
  begin
    debt := (debt div g^.gcstepmul) * STEPMULADJ;  //* convert 'work units' to Kb */
    luaE_setdebt(g, debt);
    runafewfinalizers(L);
  end;
end;

(*
** advances the garbage collector until it reaches a state allowed
** by 'statemask'
*)
procedure luaC_runtilstate(const L: Plua_State; const statesmask: Integer);
var
  g: Pglobal_State;
begin
  g := L^.l_G;
  //while (!testbit(statesmask, g->gcstate))
  while (statesmask and (1 shl g^.gcstate)) = 0 do
    singlestep(L);
end;

(*
** Performs a full GC cycle; if 'isemergency', set a flag to avoid
** some operations which could change the interpreter state in some
** unexpected ways (running finalizers and shrinking some structures).
** Before running the collection, check 'keepinvariant'; if it is true,
** there may be some objects marked as black, so the collector has
** to sweep all objects to turn them back to white (as white has not
** changed, nothing will be collected).
*)
procedure luaC_fullgc(const L: Plua_State; const isemergency: Boolean);
var
  g: Pglobal_State;
begin
  g := L^.l_G;
  lua_assert(g^.gckind = KGC_NORMAL);
  if (isemergency) then g^.gckind := KGC_EMERGENCY;  //* set flag */
  if (keepinvariant(g)) then  //* black objects? */
    entersweep(L); //* sweep everything to turn them back to white */

  //* finish any pending sweep phase to start a new cycle */
  luaC_runtilstate(L, (1 shl GCSpause));
  luaC_runtilstate(L, not (1 shl GCSpause));  //* start new collection */
  luaC_runtilstate(L, (1 shl GCScallfin));  //* run up to finalizers */
  //* estimate must be correct after a full GC cycle */
  lua_assert(g^.GCestimate = gettotalbytes(g));
  luaC_runtilstate(L, (1 shl GCSpause));  //* finish collection */
  g^.gckind := KGC_NORMAL;
  setpause(g);
end;

(*
** create a new collectable object (with given type and size) and link
** it to 'allgc' list.
*)
function luaC_newobj(const L: Plua_State; const tt: Integer; const sz: SizeUInt): PGCObject;
var
  g: Pglobal_State;
begin
  g := L^.l_G;
  Result := luaM_newobject(L, novariant(tt), sz);
  Result^.marked := luaC_white(g);
  Result^.tt := tt;
  {$ifdef LUA_DEBUG}
  Result^.debug_index := debug_counter();
  {$endif}
  Result^.next := g^.allgc;
  g^.allgc := Result;
end;

procedure luaC_checkfinalizer(const L: Plua_State; const o: PGCObject; const mt: PTable);
var
  g: Pglobal_State;
  p: PPGCObject;
begin
  g := L^.l_G;
  if tofinalize(o) or                  //* obj. is already marked... */
     (gfasttm(g, mt, TM_GC) = Nil) then //* or has no finalizer? */
    Exit  //* nothing to be done */
  else   //* move 'o' to 'finobj' list */
  begin
    if (issweepphase(g)) then
    begin
      makewhite(g, o);  //* "sweep" object 'o' */
      if (g^.sweepgc = @o^.next) then //* should not remove 'sweepgc' object */
        g^.sweepgc := sweeptolive(L, g^.sweepgc);  //* change 'sweepgc' */
    end;
    //* search for pointer pointing to 'o' */
    p := @g^.allgc;
    while (p^ <> o) do
      p := @(p^)^.next;
    p^ := o^.next;  //* remove 'o' from 'allgc' list */
    o^.next := g^.finobj;  //* link it in 'finobj' list */
    g^.finobj := o;
    //l_setbit(o^.marked, FINALIZEDBIT);  //* mark it as such */
    o^.marked := o^.marked or bitmask_FINALIZEDBIT;
  end;
end;

procedure luaC_upvdeccount(const L: Plua_State; const uv: PUpVal);
begin
  lua_assert(uv^.refcount > 0);
  dec(uv^.refcount);
  if (uv^.refcount = 0) and not upisopen(uv) then
    luaM_free(L, uv, sizeof(UpVal));
end;


end.

