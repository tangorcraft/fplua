unit fplua_types;
(*
** Complex types, that may need cross-referencing
** See Copyright Notice in fp_lua.pas
*)
{$i defines.inc}

interface

uses
  fplua_common;

{ Types needing forward declarations must be defined inside the same type block }
type
  { All pointer forward declarations }
  PGCObject = ^GCObject;
  PPGCObject = ^PGCObject;

  PUpVal = ^UpVal;
  PPUpVal = ^PUpVal;

  PTValue = ^TValue;
  PPTValue = ^PTValue;
  Plua_TValue = ^lua_TValue;

  //PTKey = ^TKey;
  PNode = ^Node;
  PTable = ^Table;

  PTString = ^TString;
  PPTString = ^PTString;
  PUdata = ^Udata;
  PUpvaldesc = ^Upvaldesc;
  PLocVar = ^LocVar;

  PProto = ^Proto;
  PPProto = ^PProto;

  PCClosure = ^CClosure;
  PPCClosure = ^PCClosure;
  PLClosure = ^LClosure;
  PClosure = ^Closure;

  Pglobal_State = ^global_State;
  Plua_State = ^lua_State;
  PPlua_State = ^Plua_State;

  Plua_longjmp = ^lua_longjmp;

  Plua_Debug = ^lua_Debug; //* activation record */

  (*
  ** Type for C functions registered with Lua
  *)
  //typedef int (*lua_CFunction) (lua_State *L);
  lua_CFunction = function (const L: Plua_State): Integer;

  (*
  ** Type for continuation functions
  *)
  //typedef int (*lua_KFunction) (lua_State *L, int status, lua_KContext ctx);
  lua_KFunction = function (const L: Plua_State; const status: Integer; const ctx: lua_KContext): Integer;

  (*
  ** Type for functions that read/write blocks when loading/dumping Lua chunks
  *)
  //typedef const char * (*lua_Reader) (lua_State *L, void *ud, size_t *sz);
  lua_Reader = function (const L: Plua_State; const ud: Pointer; out sz: SizeUInt): PChar;

  //typedef int (*lua_Writer) (lua_State *L, const void *p, size_t sz, void *ud);
  lua_Writer = function (const L: Plua_State; const p: Pointer; const sz: SizeUInt; const ud: Pointer): Integer;

  (* Functions to be called by the debugger in specific events *)
  //typedef void (*lua_Hook) (lua_State *L, lua_Debug *ar);
  lua_Hook = procedure (const L: Plua_State; const ar: Plua_Debug);

  (*
  ** Common Header for all collectable objects (in macro form, to be
  ** included in other objects)
  *)
  //CommonHeader = record
  //  next: PGCObject;
  //  tt: lu_byte;
  //  marked: lu_byte;
  //end;

  (*
  ** Common type for all collectable objects
  ** Common type has only the common header
  *)
  GCObject = record
    //header: CommonHeader;
    next: PGCObject;
    tt: lu_byte;
    marked: lu_byte;
    {$ifdef LUA_DEBUG}
    debug_index: Int64;
    {$endif}
  end;

  Value = record case Byte of
    1:(gc: PGCObject);    //* collectable objects */
    2:(p: Pointer);       //* light userdata */
    3:(b: lu_int);        //* booleans */ TODO is it posible to use Boolean type here?
    4:(f: lua_CFunction); //* light C functions */
    5:(i: lua_Integer);   //* integer numbers */
    6:(n: lua_Number);    //* float numbers */
  end;

//#define TValuefields    Value value_; int tt_
  //TValuefields = record
  //  value_: Value;
  //  tt_: Integer;
  //end;

  TValue = record
    value_: Value;
    tt_: Integer;
  end;
  lua_TValue = TValue;

  //typedef TValue *StkId;  (* index to stack elements *)
  StkId = type PTValue;
  PStkId = ^StkId;

  (*
  ** Upvalues for Lua closures
  *)
  UpVal = record
    v: PTValue; //* points to stack or to its own value */
    refcount: lu_mem; //* reference counter */
    case Byte of
    1:( //* (when open) */
      u_open_next: PUpVal; //* linked list */
      u_open_touched: Integer; //* mark to avoid cycles with dead threads */
    );
    2:(u_value: TValue) //* the value (when closed) */
  end;

  TKey_nk = record
    v: TValue;
    next: Integer; //* for chaining (offset for next node) */
  end;

  //TKey = record case Byte of
  //  1:(nk: TKey_nk);
  //  2:(tvk: TValue); // same as nk.v
  //end;

  Node = record
    i_val: TValue;
    i_key: TKey_nk; // TKey;
  end;

  Table = record
    header: GCObject;
    flags: lu_byte;  //* 1<<p means tagmethod(p) is not present */
    lsizenode: lu_byte;  //* log2 of size of 'node' array */
    sizearray: Cardinal;  //* size of 'array' array */
    array_: PTValue;  //* array part */
    node_: PNode;
    lastfree: PNode;  //* any free position is before this position */
    metatable: PTable;
    gclist: PGCObject;
  end;

  (*
  ** Header for string value; string bytes follow the end of this structure
  ** (aligned according to 'UTString'; see next).
  *)
  TString = record
    header: GCObject;
    extra: lu_byte;  //* reserved words for short strings; "has hash" for longs */
    shrlen: lu_byte;  //* length for short strings */
    hash: Cardinal;
    case Byte of
      1:(u_lnglen: SizeUInt);  //* length for long strings */
      2:(u_hnext: PTString);  //* linked list for hash table */
  end;
  (*
  ** Ensures that address after this type is always fully aligned.
  *)
  UTString = record case Byte of
    1:(dummy: L_Umaxalign);  //* ensures maximum alignment for strings */
    2:(tsv: TString);
  end;

  (*
  ** Header for userdata; memory area follows the end of this structure
  ** (aligned according to 'UUdata'; see next).
  *)
  Udata = record
    header: GCObject;
    ttuv_: lu_byte;  //* user value's tag */
    metatable: PTable;
    len: size_t;  //* number of bytes */
    user_: Value;  //* user value */
  end;

  (*
  ** Ensures that address after this type is always fully aligned.
  *)
  UUdata = record case Byte of
    1:(dummy: L_Umaxalign);  ///* ensures maximum alignment for 'local' udata */
    2:(uv: Udata);
  end;

  (*
  ** Description of an upvalue for function prototypes
  *)
  Upvaldesc = record
    name: PTString;  //* upvalue name (for debug information) */
    instack: lu_byte;  //* whether it is in stack (register) */
    idx: lu_byte;  //* index of upvalue (in stack or in outer function's list) */
  end;

  (*
  ** Description of a local variable for function prototypes
  ** (used for debug information)
  *)
  LocVar = record
    varname: PTString;
    startpc: Integer;  //* first point where variable is active */
    endpc: Integer;    //* first point where variable is dead */
  end;

  (*
  ** Function Prototypes
  *)
  Proto = record
    header: GCObject;
    numparams: lu_byte;  //* number of fixed parameters */
    is_vararg: lu_byte;
    maxstacksize: lu_byte;  //* number of registers needed by this function */
    sizeupvalues: Integer;  //* size of 'upvalues' */
    sizek: Integer;  //* size of 'k' */
    sizecode: Integer;
    sizelineinfo: Integer;
    sizep: Integer;  //* size of 'p' */
    sizelocvars: Integer;
    linedefined: Integer;  //* debug information  */
    lastlinedefined: Integer;  //* debug information  */
    k: PTValue;  //* constants used by the function */
    code: PInstruction;  //* opcodes */
    p: PPProto;  //* functions defined inside the function */
    lineinfo: PInteger;  //* map from opcodes to source lines (debug information) */
    locvars: PLocVar;  //* information about local variables (debug information) */
    upvalues: PUpvaldesc;  //* upvalue information */
    cache: PLClosure;  //* last-created closure with this prototype */
    source: PTString;  //* used for debug information */
    gclist: PGCObject;
  end;

  //#define ClosureHeader \
  //        CommonHeader; lu_byte nupvalues; GCObject *gclist
  ClosureHeader = record
    header: GCObject;
    nupvalues: lu_byte;
    gclist: PGCObject;
  end;

  CClosure = record
    header: ClosureHeader;
    f: lua_CFunction;
    //upvalue[1] TValue;  //* list of upvalues */
    upvalue_0: TValue;
  end;

  LClosure = record
    header: ClosureHeader;
    p: PProto;
    //*upvals[1] UpVal;  //* list of upvalues */
    upvals_0: PUpVal;
  end;

  Closure = record case Byte of
    1:(c: CClosure);
    2:(l: LClosure);
    3:(header: ClosureHeader);
  end;

  stringtable = record
    hash: PPTString;
    nuse: Integer; //* number of elements */
    size: Integer;
  end;
  Pstringtable = ^stringtable;

  (*
  ** Information about a call.
  ** When a thread yields, 'func' is adjusted to pretend that the
  ** top function has only the yielded values in its stack; in that
  ** case, the actual 'func' value is saved in field 'extra'.
  ** When a function calls another with a continuation, 'extra' keeps
  ** the function index so that, in case of errors, the continuation
  ** function can be called with the correct top.
  *)
  CallInfo_union = record case Byte of
  1:( //* only for Lua functions */
    l_base: StkId; //* base for this function */
    l_savedpc: PInstruction;
  );
  2:( //* only for C functions */
    c_k: lua_KFunction; //* continuation in case of yields */
    c_old_errfunc: PtrInt;
    c_ctx: lua_KContext; //* context info. in case of yields */
  );
  end;

  PCallInfo = ^CallInfo;
  CallInfo = record
    func: StkId; //* function index in the stack */
    top: StkId;  //* top for this function */
    previous, next: PCallInfo; //* dynamic call link */
    u: CallInfo_union;
    extra: PtrInt;
    nresults: ShortInt; //* expected number of results from this function */
    callstatus: Word;
  end;

  (*
  ** 'global state', shared by all threads of this state
  *)
  global_State = record
    frealloc: lua_Alloc; //* function to reallocate memory */
    ud: Pointer; //* auxiliary data to 'frealloc' */
    totalbytes: l_mem; //* number of bytes currently allocated - GCdebt */
    GCdebt: l_mem;  //* bytes allocated not yet compensated by the collector */
    GCmemtrav: lu_mem;  //* memory traversed by the GC */
    GCestimate: lu_mem;  //* an estimate of the non-garbage memory in use */
    strt: stringtable;  //* hash table for strings */
    l_registry: TValue;
    seed: Cardinal;  //* randomized seed for hashes */
    currentwhite: lu_byte;
    gcstate: lu_byte;  //* state of garbage collector */
    gckind: lu_byte;  //* kind of GC running */
    gcrunning: lu_byte;  //* true if GC is running */
    allgc: PGCObject;  //* list of all collectable objects */
    sweepgc: PPGCObject;  //* current position of sweep in list */
    finobj: PGCObject;  //* list of collectable objects with finalizers */
    gray: PGCObject;  //* list of gray objects */
    grayagain: PGCObject;  //* list of objects to be traversed atomically */
    weak: PGCObject;  //* list of tables with weak values */
    ephemeron: PGCObject;  //* list of ephemeron tables (weak keys) */
    allweak: PGCObject;  //* list of all-weak tables */
    tobefnz: PGCObject;  //* list of userdata to be GC */
    fixedgc: PGCObject;  //* list of objects not to be collected */
    twups: Plua_State;  //* list of threads with open upvalues */
    gcfinnum: Cardinal;  //* number of finalizers to call in each GC step */
    gcpause: Integer;  //* size of pause between successive GCs */
    gcstepmul: Integer;  //* GC 'granularity' */
    panic: lua_CFunction;  //* to be called in unprotected errors */
    mainthread: Plua_State;
    version: Plua_Number;  //* pointer to version number */
    memerrmsg: PTString;  //* memory-error message */
    //tmname: array[0..TM_N-1] of PTString;  //* array with tag-method names */
    tmname: array[TMS] of PTString;  //* array with tag-method names */
    mt: array[0..LUA_NUMTAGS-1] of PTable;  //* metatables for basic types */
    strcache: array[0..STRCACHE_N-1, 0..STRCACHE_M-1] of PTString;  //* cache for strings in API */
  end;

  (*
  ** Atomic type (relative to signals) to better ensure that 'lua_sethook'
  ** is thread safe
  *)
  //#if !defined(l_signalT)
  //#include <signal.h>
  //#define l_signalT     sig_atomic_t
  //#endif
  l_signalT = Cardinal;

  (*
  ** 'per thread' state
  *)
  lua_State = record
    header: GCObject;
    nci: Word;  //* number of items in 'ci' list */
    status: lu_byte;
    top: StkId;  //* first free slot in the stack */
    l_G: Pglobal_State;
    ci: PCallInfo;  //* call info for current function */
    oldpc: PInstruction;  //* last pc traced */
    stack_last: StkId;  //* last free slot in the stack */
    stack: StkId;  //* stack base */
    openupval: PUpVal;  //* list of open upvalues in this stack */
    gclist: PGCObject;
    twups: Plua_State;  //* list of threads with open upvalues */
    errorJmp: Plua_longjmp;  //* current error recover point */
    base_ci: CallInfo;  //* CallInfo for first level (C calling Lua) */
    hook: lua_Hook;
    errfunc: PtrInt;  //* current error handling function (stack index) */
    stacksize: Integer;
    basehookcount: Integer;
    hookcount: Integer;
    nny: Word;  //* number of non-yieldable calls in stack */
    nCcalls: Word;  //* number of nested C calls */
    hookmask: l_signalT;
    allowhook: lu_byte;
  end;

  //struct lua_longjmp;
  (* chain list of long jump buffers *)
  lua_longjmp = record
    previous: Plua_longjmp;
    //luai_jmpbuf b; // always using exceptions, no need for dummy variable
    status: Integer; //volatile int //* error code */
  end;

  (* activation record *)
  lua_Debug = record
    event: Integer;
    name: pchar;               //* (n) */
    namewhat: pchar;           //* (n) 'global', 'local', 'field', 'method' */
    what: pchar;               //* (S) 'Lua', 'C', 'main', 'tail' */
    source: pchar;             //* (S) */
    currentline: Integer;      //* (l) */
    linedefined: Integer;      //* (S) */
    lastlinedefined: Integer;  //* (S) */
    nups: Byte;                //* (u) number of upvalues */
    nparams: Byte;             //* (u) number of parameters */
    isvararg: lu_byte;         //* (u) */
    istailcall: lu_byte;       //* (t) */
    short_src: array[0..LUA_IDSIZE-1] of char; //* (S) */
    //* private part */
    i_ci: PCallInfo;  //* active function */
  end;

(*
** assertion for checking API calls
*)
//#if !defined(luai_apicheck)
//#define luai_apicheck(l,e)      lua_assert(e)
//#endif

//#define api_check(l,e,msg)      luai_apicheck(l,(e) && msg)
{$ifdef LUA_USE_APICHECK}
type
  fplua_apicheck_fn = procedure (const L: Plua_State; const e: Boolean; const msg: PChar);
var
  fplua_apicheck: fplua_apicheck_fn;
{$endif}
procedure api_check(const L: Plua_State; const e: Boolean; const msg: PChar);


(*
** macro to control inclusion of some hard tests on stack reallocation
*)
//#if !defined(HARDSTACKTESTS)
//#define condmovestack(L,pre,pos)        ((void)0)
//#else
///* realloc stack keeping its size */
//#define condmovestack(L,pre,pos)  \
//        { int sz_ = (L)->stacksize; pre; luaD_reallocstack((L), sz_); pos; }
//#endif
// this macro need to be unwrapped when used with pre/pos
// a "common" version without pre/pos
procedure condmovestack(const L: Plua_State);

//#if !defined(HARDMEMTESTS)
//#define condchangemem(L,pre,pos)        ((void)0)
//#else
//#define condchangemem(L,pre,pos)  \
//        { if (G(L)->gcrunning) { pre; luaC_fullgc(L, 0); pos; } }
//#endif
// this macro need to be unwrapped when used with pre/pos
// a "common" version without pre/pos
procedure condchangemem(const L: Plua_State);

function CClosure_upvalue(const v: PCClosure): PTValue;
function CClosure_upvalueN(const v: PCClosure; const n: Integer): PTValue;
function LClosure_upvals(const v: PLClosure): PPUpVal;
function LClosure_upvalsN(const v: PLClosure; const n: Integer): PUpVal;

implementation

uses
  SysUtils,
  lgc, ldo;

procedure api_check(const L: Plua_State; const e: Boolean; const msg: PChar);
begin
  {$ifdef LUA_USE_APICHECK}

  if Assigned(fplua_apicheck) then
    fplua_apicheck(L, e, msg)
  {$ifdef FPLUA_ASSERT}
  else if not e then
    begin
      if Assigned(fplua_assert) then
        fplua_assert(e)
      else raise EAssertionFailed.CreateFmt('fp-lua api-check assert: %s',[msg]) at
      {$IFDEF FPC}
      get_caller_addr(get_frame);
      {$else Delphi}
      ReturnAddress;
      {$endif}
    end;
  {$endif}

  {$else not LUA_USE_APICHECK}

  {$ifdef FPLUA_ASSERT}
  if not e then
    begin
      if Assigned(fplua_assert) then
        fplua_assert(e)
      else raise EAssertionFailed.CreateFmt('fp-lua api-check assert: %s',[msg]) at
      {$IFDEF FPC}
      get_caller_addr(get_frame);
      {$else Delphi}
      ReturnAddress;
      {$endif}
    end;
  {$endif}

  {$endif LUA_USE_APICHECK}
end;

///* realloc stack keeping its size */
//#define condmovestack(L,pre,pos)  \
//        { int sz_ = (L)->stacksize; pre; luaD_reallocstack((L), sz_); pos; }
procedure condmovestack(const L: Plua_State);
{$ifdef HARDSTACKTESTS}
var
  sz_: Integer;
{$endif}
begin
  {$ifdef HARDSTACKTESTS}
  sz_ := L^.stacksize;
  luaD_reallocstack(L, sz_);
  {$endif}
end;

//#define condchangemem(L,pre,pos)  \
//        { if (G(L)->gcrunning) { pre; luaC_fullgc(L, 0); pos; } }
procedure condchangemem(const L: Plua_State);
begin
  {$ifdef HARDMEMTESTS}
  if L^.l_G^.gcrunning then
    luaC_fullgc(L, 0);
  {$endif}
end;

function CClosure_upvalue(const v: PCClosure): PTValue;
begin
  Result := @v^.upvalue_0;
end;

function CClosure_upvalueN(const v: PCClosure; const n: Integer): PTValue;
begin
  Result := PTValue(@v^.upvalue_0) + n;
end;

function LClosure_upvals(const v: PLClosure): PPUpVal;
begin
  Result := @v^.upvals_0;
end;

function LClosure_upvalsN(const v: PLClosure; const n: Integer): PUpVal;
begin
  Result := (PPUpVal(@v^.upvals_0) + n)^;
end;

end.

