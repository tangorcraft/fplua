unit lparser;
(*
** Lua Parser
** See Copyright Notice in fp_lua.pas
*)
{$i defines.inc}

interface

uses
  fplua_common, fplua_types, fplua_lp_common, lzio;


//LUAI_FUNC LClosure *luaY_parser (lua_State *L, ZIO *z, Mbuffer *buff,
//                                 Dyndata *dyd, const char *name, int firstchar);
function luaY_parser(const L: Plua_State; const z: PZIO; const buff: PMbuffer;
  const dyd: PDyndata; const name: PChar; const firstchar: Integer): PLClosure;

implementation

uses
  lcode, ldo, lfunc, lgc, llex, lmem, lobject, lopcodes, lstate, lstring, ltable;

(* maximum number of local variables per function (must be smaller
   than 250, due to the bytecode format) *)
const
  MAXVARS = 200;


//#define hasmultret(k)           ((k) == VCALL || (k) == VVARARG)
function hasmultret(const k: expkind): Boolean;
begin
  Result := (k = VCALL) or (k = VVARARG);
end;

(* because all strings are unified by the scanner, the parser
   can use pointer equality for string equality *)
//#define eqstr(a,b)      ((a) == (b))
function eqstr(const a, b: PTString): Boolean;
begin
  Result := (a = b);
end;

(*
** nodes for block list (list of active blocks)
** BlockCnt defined in fplua_lp_common.pas
*)


(*
** prototypes for recursive non-terminal functions
*)
//static void statement (LexState *ls);
//static void expr (LexState *ls, expdesc *v);
procedure statement(const ls: PLexState); forward;
procedure expr(const ls: PLexState; const v: Pexpdesc); forward;


(* semantic error *)
//static l_noret semerror (LexState *ls, const char *msg)
procedure semerror(const ls: PLexState; const msg: PChar);
begin
  ls^.t.token := 0;  //* remove "near <token>" from final message */
  luaX_syntaxerror(ls, msg);
end;


//static l_noret error_expected (LexState *ls, int token)
procedure error_expected(const ls: PLexState; const token: Integer);
begin
  luaX_syntaxerror(ls,
      luaO_pushfstring(ls^.L, '%s expected', [luaX_token2str(ls, token)]));
end;


//static l_noret errorlimit (FuncState *fs, int limit, const char *what)
procedure errorlimit(const fs: PFuncState; const limit: Integer; const what: PChar);
var
  L: Plua_State;
  msg, where: PChar;
  line: Integer;
begin
  L := fs^.ls^.L;
  line := fs^.f^.linedefined;
  if (line = 0) then
    where := 'main function'
  else
    where := luaO_pushfstring(L, 'function at line %d', [line]);
  msg := luaO_pushfstring(L, 'too many %s (limit is %d) in %s',
                             [what, limit, where]);
  luaX_syntaxerror(fs^.ls, msg);
end;


//static void checklimit (FuncState *fs, int v, int l, const char *what)
procedure checklimit(const fs: PFuncState; const v, l: Integer; const what: PChar);
begin
  if (v > l) then errorlimit(fs, l, what);
end;


//static int testnext (LexState *ls, int c)
function testnext(const ls: PLexState; const c: Integer): Boolean;
begin
  if (ls^.t.token = c) then
  begin
    luaX_next(ls);
    Result := True;
  end
  else Result := False;
end;
function testnext(const ls: PLexState; const c: Char): Boolean;
begin
  Result := testnext(ls, ord(c));
end;


//static void check (LexState *ls, int c)
procedure check(const ls: PLexState; const c: Integer);
begin
  if (ls^.t.token <> c) then
    error_expected(ls, c);
end;
procedure check(const ls: PLexState; const c: Char);
begin
  if (ls^.t.token <> ord(c)) then
    error_expected(ls, ord(c));
end;


//static void checknext (LexState *ls, int c)
procedure checknext(const ls: PLexState; const c: Integer);
begin
  check(ls, c);
  luaX_next(ls);
end;
procedure checknext(const ls: PLexState; const c: Char);
begin
  check(ls, ord(c));
  luaX_next(ls);
end;


//#define check_condition(ls,c,msg)       { if (!(c)) luaX_syntaxerror(ls, msg); }
procedure check_condition(const ls: PLexState; const c: Boolean; const msg: PChar);
begin
  if (not c) then luaX_syntaxerror(ls, msg);
end;

//static void check_match (LexState *ls, int what, int who, int where)
procedure check_match(const ls: PLexState; const what, who, where: Integer);
begin
  if (not testnext(ls, what)) then
  begin
    if (where = ls^.linenumber) then
      error_expected(ls, what)
    else
    begin
      luaX_syntaxerror(ls, luaO_pushfstring(ls^.L,
             '%s expected (to close %s at line %d)',
              [luaX_token2str(ls, what), luaX_token2str(ls, who), where]));
    end;
  end;
end;
procedure check_match(const ls: PLexState; const what, who: Char; const where: Integer);
begin
  check_match(ls, ord(what), ord(who), where);
end;


//static TString *str_checkname (LexState *ls)
function str_checkname(const ls: PLexState): PTString;
begin
  check(ls, TK_NAME);
  Result := ls^.t.seminfo.ts;
  luaX_next(ls);
end;


//static void init_exp (expdesc *e, expkind k, int i)
procedure init_exp(const e: Pexpdesc; const k: expkind; const i: Integer);
begin
  e^.f := NO_JUMP;
  e^.t := NO_JUMP;
  e^.k := k;
  e^.u.info := i;
end;


//static void codestring (LexState *ls, expdesc *e, TString *s)
procedure codestring(const ls: PLexState; const e: Pexpdesc; const s: PTString);
begin
  init_exp(e, VK, luaK_stringK(ls^.fs, s));
end;


//static void checkname (LexState *ls, expdesc *e)
procedure checkname(const ls: PLexState; const e: Pexpdesc);
begin
  codestring(ls, e, str_checkname(ls));
end;


//static int registerlocalvar (LexState *ls, TString *varname)
function registerlocalvar(const ls: PLexState; const varname: PTString): Integer;
var
  fs: PFuncState;
  f: PProto;
  oldsize: Integer;
begin
  fs := ls^.fs;
  f := fs^.f;
  oldsize := f^.sizelocvars;
  luaM_growvector(ls^.L, f^.locvars, fs^.nlocvars, f^.sizelocvars,
                  sizeof(LocVar), SHRT_MAX, 'local variables');
  while (oldsize < f^.sizelocvars) do
  begin
    f^.locvars[oldsize].varname := Nil;
    inc(oldsize);
  end;
  f^.locvars[fs^.nlocvars].varname := varname;
  luaC_objbarrier(ls^.L, obj2gco(f), obj2gco(varname));
  Result := fs^.nlocvars;
  inc(fs^.nlocvars);
end;


//static void new_localvar (LexState *ls, TString *name)
procedure new_localvar(const ls: PLexState; const name: PTString);
var
  fs: PFuncState;
  dyd: PDyndata;
  reg: Integer;
begin
  fs := ls^.fs;
  dyd := ls^.dyd;
  reg := registerlocalvar(ls, name);
  checklimit(fs, dyd^.actvar.n + 1 - fs^.firstlocal,
                  MAXVARS, 'local variables');
  luaM_growvector(ls^.L, dyd^.actvar.arr, dyd^.actvar.n + 1,
                  dyd^.actvar.size, sizeof(Vardesc), MAX_INT, 'local variables');
  dyd^.actvar.arr[dyd^.actvar.n].idx := lu_short(reg);
  inc(dyd^.actvar.n);
end;


//static void new_localvarliteral_ (LexState *ls, const char *name, size_t sz)
procedure new_localvarliteral_(const ls: PLexState; const name: PChar; const sz: SizeUInt);
begin
  new_localvar(ls, luaX_newstring(ls, name, sz));
end;


//#define new_localvarliteral(ls,v) \
//        new_localvarliteral_(ls, "" v, (sizeof(v)/sizeof(char))-1)
procedure new_localvarliteral(const ls: PLexState; const v: String);
begin
  new_localvar(ls, luaX_newstring(ls, @v[1], length(v)));
end;

//static LocVar *getlocvar (FuncState *fs, int i)
function getlocvar(const fs: PFuncState; const i: Integer): PLocVar;
var
  idx: Integer;
begin
  idx := fs^.ls^.dyd^.actvar.arr[fs^.firstlocal + i].idx;
  lua_assert(idx < fs^.nlocvars);
  Result := @fs^.f^.locvars[idx];
end;


//static void adjustlocalvars (LexState *ls, int nvars)
procedure adjustlocalvars(const ls: PLexState; nvars: Integer);
var
  fs: PFuncState;
begin
  fs := ls^.fs;
  fs^.nactvar := cast_byte(fs^.nactvar + nvars);
  while (nvars <> 0) do
  begin
    getlocvar(fs, fs^.nactvar - nvars)^.startpc := fs^.pc;
    dec(nvars);
  end;
end;


//static void removevars (FuncState *fs, int tolevel)
procedure removevars(const fs: PFuncState; const tolevel: Integer);
begin
  fs^.ls^.dyd^.actvar.n := fs^.ls^.dyd^.actvar.n - (fs^.nactvar - tolevel);
  while (fs^.nactvar > tolevel) do
  begin
    dec(fs^.nactvar);
    getlocvar(fs, fs^.nactvar)^.endpc := fs^.pc;
  end;
end;


//static int searchupvalue (FuncState *fs, TString *name)
function searchupvalue(const fs: PFuncState; const name: PTString): Integer;
var
  i: Integer;
  up: PUpvaldesc;
begin
  up := fs^.f^.upvalues;
  i := 0;
  while i < fs^.nups do
  begin
    if (eqstr(up[i].name, name)) then
      Exit(i);
    inc(i);
  end;
  Result := -1;  //* not found */
end;


//static int newupvalue (FuncState *fs, TString *name, expdesc *v)
function newupvalue(const fs: PFuncState; const name: PTString; const v: Pexpdesc): Integer;
var
  f: PProto;
  oldsize: Integer;
begin
  f := fs^.f;
  oldsize := f^.sizeupvalues;
  checklimit(fs, fs^.nups + 1, MAXUPVAL, 'upvalues');
  luaM_growvector(fs^.ls^.L, f^.upvalues, fs^.nups, f^.sizeupvalues,
                  sizeof(Upvaldesc), MAXUPVAL, 'upvalues');
  while (oldsize < f^.sizeupvalues) do
  begin
    f^.upvalues[oldsize].name := Nil;
    inc(oldsize);
  end;
  f^.upvalues[fs^.nups].instack := lu_byte(v^.k = VLOCAL);
  f^.upvalues[fs^.nups].idx := cast_byte(v^.u.info);
  f^.upvalues[fs^.nups].name := name;
  luaC_objbarrier(fs^.ls^.L, obj2gco(f), obj2gco(name));
  Result := fs^.nups;
  inc(fs^.nups);
end;


//static int searchvar (FuncState *fs, TString *n)
function searchvar(const fs: PFuncState; const n: PTString): Integer;
var
  i: Integer;
begin
  i := fs^.nactvar;
  while i > 0 do
  begin
    dec(i);
    if (eqstr(n, getlocvar(fs, i)^.varname)) then
      Exit(i);
  end;
  Result := -1;  //* not found */
end;


(*
  Mark block where variable at given level was defined
  (to emit close instructions later).
*)
//static void markupval (FuncState *fs, int level)
procedure markupval(const fs: PFuncState; const level: Integer);
var
  bl: PBlockCnt;
begin
  bl := fs^.bl;
  while (bl^.nactvar > level) do
    bl := bl^.previous;
  bl^.upval := True;
end;


(*
  Find variable with given name 'n'. If it is an upvalue, add this
  upvalue into all intermediate functions.
*)
//static void singlevaraux (FuncState *fs, TString *n, expdesc *var, int base)
procedure singlevaraux(const fs: PFuncState; const n: PTString; const var_: Pexpdesc;
  const base: Boolean);
var
  v, idx: Integer;
begin
  if (fs = Nil) then //* no more levels? */
    init_exp(var_, VVOID, 0)  //* default is global */
  else
  begin
    v := searchvar(fs, n);  //* look up locals at current level */
    if (v >= 0) then  //* found? */
    begin
      init_exp(var_, VLOCAL, v);  //* variable is local */
      if (not base) then
        markupval(fs, v);  //* local will be used as an upval */
    end
    else   //* not found as local at current level; try upvalues */
    begin
      idx := searchupvalue(fs, n);  //* try existing upvalues */
      if (idx < 0) then  //* not found? */
      begin
        singlevaraux(fs^.prev, n, var_, False);  //* try upper levels */
        if (var_^.k = VVOID) then //* not found? */
          Exit;  //* it is a global */
        //* else was LOCAL or UPVAL */
        idx := newupvalue(fs, n, var_);  //* will be a new upvalue */
      end;
      init_exp(var_, VUPVAL, idx);  //* new or old upvalue */
    end;
  end;
end;


//static void singlevar (LexState *ls, expdesc *var)
procedure singlevar(const ls: PLexState; const var_: Pexpdesc);
var
  varname: PTString;
  fs: PFuncState;
  key: expdesc;
begin
  varname := str_checkname(ls);
  fs := ls^.fs;
  singlevaraux(fs, varname, var_, True);
  if (var_^.k = VVOID) then  //* global name? */
  begin
    singlevaraux(fs, ls^.envn, var_, True);  //* get environment variable */
    lua_assert(var_^.k <> VVOID);  //* this one must exist */
    codestring(ls, @key, varname);  //* key is variable name */
    luaK_indexed(fs, var_, @key);  //* env[varname] */
  end;
end;


//static void adjust_assign (LexState *ls, int nvars, int nexps, expdesc *e)
procedure adjust_assign(const ls: PLexState; const nvars, nexps: Integer; const e: Pexpdesc);
var
  fs: PFuncState;
  extra, reg: Integer;
begin
  fs := ls^.fs;
  extra := nvars - nexps;
  if (hasmultret(e^.k)) then
  begin
    inc(extra);  //* includes call itself */
    if (extra < 0) then extra := 0;
    luaK_setreturns(fs, e, extra);  //* last exp. provides the difference */
    if (extra > 1) then luaK_reserveregs(fs, extra-1);
  end
  else
  begin
    if (e^.k <> VVOID) then luaK_exp2nextreg(fs, e);  //* close last expression */
    if (extra > 0) then
    begin
      reg := fs^.freereg;
      luaK_reserveregs(fs, extra);
      luaK_nil(fs, reg, extra);
    end;
  end;
  if (nexps > nvars) then
    ls^.fs^.freereg := ls^.fs^.freereg - (nexps - nvars);  //* remove extra values */
end;


//static void enterlevel (LexState *ls)
procedure enterlevel(const ls: PLexState);
var
  L: Plua_State;
begin
  L := ls^.L;
  inc(L^.nCcalls);
  checklimit(ls^.fs, L^.nCcalls, LUAI_MAXCCALLS, 'C levels');
end;


//#define leavelevel(ls)  ((ls)^.L^.nCcalls--)
procedure leavelevel(const ls: PLexState);
begin
  dec(ls^.L^.nCcalls);
end;

//static void closegoto (LexState *ls, int g, Labeldesc *label)
procedure closegoto(const ls: PLexState; const g: Integer; const label_: PLabeldesc);
var
  i: Integer;
  fs: PFuncState;
  gl: PLabellist;
  gt: PLabeldesc;
  vname: PTString;
  msg: PChar;
begin
  fs := ls^.fs;
  gl := @ls^.dyd^.gt;
  gt := @gl^.arr[g];
  lua_assert(eqstr(gt^.name, label_^.name));
  if (gt^.nactvar < label_^.nactvar) then
  begin
    vname := getlocvar(fs, gt^.nactvar)^.varname;
    msg := luaO_pushfstring(ls^.L,
      '<goto %s> at line %d jumps into the scope of local "%s"',
      [getstr(gt^.name), gt^.line, getstr(vname)]);
    semerror(ls, msg);
  end;
  luaK_patchlist(fs, gt^.pc, label_^.pc);
  //* remove goto from pending list */
  for i := g to gl^.n - 2 do
    gl^.arr[i] := gl^.arr[i + 1];
  dec(gl^.n);
end;


(*
** try to close a goto with existing labels; this solves backward jumps
*)
//static int findlabel (LexState *ls, int g)
function findlabel(const ls: PLexState; const g: Integer): Boolean;
var
  i: Integer;
  bl: PBlockCnt;
  dyd: PDyndata;
  gt, lb: PLabeldesc;
begin
  bl := ls^.fs^.bl;
  dyd := ls^.dyd;
  gt := @dyd^.gt.arr[g];
  //* check labels in current block for a match */
  for i := bl^.firstlabel to dyd^.label_.n-1 do
  begin
    lb := @dyd^.label_.arr[i];
    if (eqstr(lb^.name, gt^.name)) then  //* correct label_? */
    begin
      if (gt^.nactvar > lb^.nactvar) and
          (bl^.upval or (dyd^.label_.n > bl^.firstlabel)) then
        luaK_patchclose(ls^.fs, gt^.pc, lb^.nactvar);
      closegoto(ls, g, lb);  //* close it */
      Exit(True);
    end;
  end;
  Result := False;  //* label not found; cannot close goto */
end;


//static int newlabelentry (LexState *ls, Labellist *l, TString *name,
//                          int line, int pc)
function newlabelentry(const ls: PLexState; const l: PLabellist; const name: PTString;
  const line, pc: Integer): Integer;
begin
  Result := l^.n;
  luaM_growvector(ls^.L, l^.arr, Result, l^.size,
                  sizeof(Labeldesc), SHRT_MAX, 'labels/gotos');
  l^.arr[Result].name := name;
  l^.arr[Result].line := line;
  l^.arr[Result].nactvar := ls^.fs^.nactvar;
  l^.arr[Result].pc := pc;
  l^.n := Result + 1;
end;


(*
** check whether new label 'lb' matches any pending gotos in current
** block; solves forward jumps
*)
//static void findgotos (LexState *ls, Labeldesc *lb)
procedure findgotos(const ls: PLexState; const lb: PLabeldesc);
var
  gl: PLabellist;
  i: Integer;
begin
  gl := @ls^.dyd^.gt;
  i := ls^.fs^.bl^.firstgoto;
  while (i < gl^.n) do
  begin
    if (eqstr(gl^.arr[i].name, lb^.name)) then
      closegoto(ls, i, lb)
    else
      inc(i);
  end;
end;


(*
** export pending gotos to outer level, to check them against
** outer labels; if the block being exited has upvalues, and
** the goto exits the scope of any variable (which can be the
** upvalue), close those variables being exited.
*)
//static void movegotosout (FuncState *fs, BlockCnt *bl)
procedure movegotosout(const fs: PFuncState; const bl: PBlockCnt);
var
  i: Integer;
  gl: PLabellist;
  gt: PLabeldesc;
begin
  i := bl^.firstgoto;
  gl := @fs^.ls^.dyd^.gt;
  (* correct pending gotos to current block and try to close it
     with visible labels *)
  while (i < gl^.n) do
  begin
    gt := @gl^.arr[i];
    if (gt^.nactvar > bl^.nactvar) then
    begin
      if (bl^.upval) then
        luaK_patchclose(fs, gt^.pc, bl^.nactvar);
      gt^.nactvar := bl^.nactvar;
    end;
    if (not findlabel(fs^.ls, i)) then
      inc(i);  //* move to next one */
  end;
end;


//static void enterblock (FuncState *fs, BlockCnt *bl, lu_byte isloop)
procedure enterblock(const fs: PFuncState; const bl: PBlockCnt; const isloop: Boolean);
begin
  bl^.isloop := isloop;
  bl^.nactvar := fs^.nactvar;
  bl^.firstlabel := fs^.ls^.dyd^.label_.n;
  bl^.firstgoto := fs^.ls^.dyd^.gt.n;
  bl^.upval := False;
  bl^.previous := fs^.bl;
  fs^.bl := bl;
  lua_assert(fs^.freereg = fs^.nactvar);
end;


(*
** create a label named 'break' to resolve break statements
*)
//static void breaklabel (LexState *ls)
procedure breaklabel(const ls: PLexState);
var
  n: PTString;
  l: Integer;
begin
  n := luaS_new(ls^.L, 'break');
  l := newlabelentry(ls, @ls^.dyd^.label_, n, 0, ls^.fs^.pc);
  findgotos(ls, @ls^.dyd^.label_.arr[l]);
end;

(*
** generates an error for an undefined 'goto'; choose appropriate
** message when label name is a reserved word (which can only be 'break')
*)
//static l_noret undefgoto (LexState *ls, Labeldesc *gt)
procedure undefgoto(const ls: PLexState; var gt: Labeldesc);
var
  msg: PChar;
begin
  if isreserved(gt.name) then
    msg := '<%s> at line %d not inside a loop'
  else
    msg := 'no visible label "%s" for <goto> at line %d';
  msg := luaO_pushfstring(ls^.L, msg, [getstr(gt.name), gt.line]);
  semerror(ls, msg);
end;


//static void leaveblock (FuncState *fs)
procedure leaveblock(const fs: PFuncState);
var
  bl: PBlockCnt;
  ls: PLexState;
  j: Integer;
begin
  bl := fs^.bl;
  ls := fs^.ls;
  if (bl^.previous <> nil) and bl^.upval then
  begin
    //* create a 'jump to here' to close upvalues */
    j := luaK_jump(fs);
    luaK_patchclose(fs, j, bl^.nactvar);
    luaK_patchtohere(fs, j);
  end;
  if (bl^.isloop) then
    breaklabel(ls);  //* close pending breaks */
  fs^.bl := bl^.previous;
  removevars(fs, bl^.nactvar);
  lua_assert(bl^.nactvar = fs^.nactvar);
  fs^.freereg := fs^.nactvar;  //* free registers */
  ls^.dyd^.label_.n := bl^.firstlabel;  //* remove local labels */
  if (bl^.previous <> nil) then //* inner block? */
    movegotosout(fs, bl)  //* update pending gotos to outer block */
  else if (bl^.firstgoto < ls^.dyd^.gt.n) then //* pending gotos in outer block? */
    undefgoto(ls, ls^.dyd^.gt.arr[bl^.firstgoto]);  //* error */
end;


(*
** adds a new prototype into list of prototypes
*)
//static Proto *addprototype (LexState *ls)
function addprototype(const ls: PLexState): PProto;
var
  L: Plua_State;
  fs: PFuncState;
  f: PProto;
  oldsize: Integer;
begin
  //Proto *Result;
  L := ls^.L;
  fs := ls^.fs;
  f := fs^.f;  //* prototype of current function */
  if (fs^.np >= f^.sizep) then
  begin
    oldsize := f^.sizep;
    luaM_growvector(L, f^.p, fs^.np, f^.sizep, sizeof(PProto), MAXARG_Bx, 'functions');
    while (oldsize < f^.sizep) do
    begin
      f^.p[oldsize] := Nil;
      inc(oldsize);
    end;
  end;
  Result := luaF_newproto(L);
  f^.p[fs^.np] := Result;
  inc(fs^.np);
  luaC_objbarrier(L, obj2gco(f), obj2gco(Result));
  //return Result;
end;


(*
** codes instruction to create new closure in parent function.
** The OP_CLOSURE instruction must use the last available register,
** so that, if it invokes the GC, the GC knows which registers
** are in use at that time.
*)
//static void codeclosure (LexState *ls, expdesc *v)
procedure codeclosure(const ls: PLexState; const v: Pexpdesc);
var
  fs: PFuncState;
begin
  fs := ls^.fs^.prev;
  init_exp(v, VRELOCABLE, luaK_codeABx(fs, OP_CLOSURE, 0, fs^.np - 1));
  luaK_exp2nextreg(fs, v);  //* fix it at the last register */
end;


//static void open_func (LexState *ls, FuncState *fs, BlockCnt *bl)
procedure open_func(const ls: PLexState; const fs: PFuncState; const bl: PBlockCnt);
var
  f: PProto;
begin
  fs^.prev := ls^.fs;  //* linked list of funcstates */
  fs^.ls := ls;
  ls^.fs := fs;
  fs^.pc := 0;
  fs^.lasttarget := 0;
  fs^.jpc := NO_JUMP;
  fs^.freereg := 0;
  fs^.nk := 0;
  fs^.np := 0;
  fs^.nups := 0;
  fs^.nlocvars := 0;
  fs^.nactvar := 0;
  fs^.firstlocal := ls^.dyd^.actvar.n;
  fs^.bl := Nil;
  f := fs^.f;
  f^.source := ls^.source;
  luaC_objbarrier(ls^.L, obj2gco(f), obj2gco(f^.source));
  f^.maxstacksize := 2;  //* registers 0/1 are always valid */
  enterblock(fs, bl, False);
end;


//static void close_func (LexState *ls)
procedure close_func(const ls: PLexState);
var
  L: Plua_State;
  fs: PFuncState;
  f: PProto;
begin
  L := ls^.L;
  fs := ls^.fs;
  f := fs^.f;
  luaK_ret(fs, 0, 0);  //* final return */
  leaveblock(fs);
  luaM_reallocvector(L, f^.code, f^.sizecode, fs^.pc, sizeof(Instruction));
  f^.sizecode := fs^.pc;
  luaM_reallocvector(L, f^.lineinfo, f^.sizelineinfo, fs^.pc, sizeof(Integer));
  f^.sizelineinfo := fs^.pc;
  luaM_reallocvector(L, f^.k, f^.sizek, fs^.nk, sizeof(TValue));
  f^.sizek := fs^.nk;
  luaM_reallocvector(L, f^.p, f^.sizep, fs^.np, sizeof(PProto));
  f^.sizep := fs^.np;
  luaM_reallocvector(L, f^.locvars, f^.sizelocvars, fs^.nlocvars, sizeof(LocVar));
  f^.sizelocvars := fs^.nlocvars;
  luaM_reallocvector(L, f^.upvalues, f^.sizeupvalues, fs^.nups, sizeof(Upvaldesc));
  f^.sizeupvalues := fs^.nups;
  lua_assert(fs^.bl = Nil);
  ls^.fs := fs^.prev;
  luaC_checkGC(L);
end;



(*============================================================*/
/* GRAMMAR RULES */
/*============================================================*)


(*
** check whether current token is in the follow set of a block.
** 'until' closes syntactical blocks, but do not close scope,
** so it is handled in separate.
*)
//static int block_follow (LexState *ls, int withuntil)
function block_follow(const ls: PLexState; const withuntil: Boolean): Boolean;
begin
  case (ls^.t.token) of
    TK_ELSE, TK_ELSEIF,
    TK_END, TK_EOS:
      Result := True;
    TK_UNTIL: Result := withuntil;
    else Result := False;
  end;
end;


//static void statlist (LexState *ls)
procedure statlist(const ls: PLexState);
begin
  //* statlist -> { stat [';'] } */
  while (not block_follow(ls, True)) do
  begin
    if (ls^.t.token = TK_RETURN) then
    begin
      statement(ls);
      Exit;  //* 'return' must be last statement */
    end;
    statement(ls);
  end;
end;


//static void fieldsel (LexState *ls, expdesc *v)
procedure fieldsel(const ls: PLexState; const v: Pexpdesc);
var
  fs: PFuncState;
  key: expdesc;
begin
  //* fieldsel -> ['.' | ':'] NAME */
  fs := ls^.fs;
  luaK_exp2anyregup(fs, v);
  luaX_next(ls);  //* skip the dot or colon */
  checkname(ls, @key);
  luaK_indexed(fs, v, @key);
end;


//static void yindex (LexState *ls, expdesc *v)
procedure yindex(const ls: PLexState; const v: Pexpdesc);
begin
  //* index -> '[' expr ']' */
  luaX_next(ls);  //* skip the '[' */
  expr(ls, v);
  luaK_exp2val(ls^.fs, v);
  checknext(ls, ']');
end;


(*
** =======================================================================
** Rules for Constructors
** =======================================================================
*)


type
  ConsControl = record
    v: expdesc;  //* last list item read */
    t: Pexpdesc;  //* table descriptor */
    nh: Integer;  //* total number of 'record' elements */
    na: Integer;  //* total number of array elements */
    tostore: Integer;  //* number of array elements pending to be stored */
  end;


//static void recfield (LexState *ls, struct ConsControl *cc)
procedure recfield(const ls: PLexState; var cc: ConsControl);
var
  fs: PFuncState;
  reg, rkkey: Integer;
  key, val: expdesc;
begin
  //* recfield -> (NAME | '['exp1']') = exp1 */
  fs := ls^.fs;
  reg := ls^.fs^.freereg;
  if (ls^.t.token = TK_NAME) then
  begin
    checklimit(fs, cc.nh, MAX_INT, 'items in a constructor');
    checkname(ls, @key);
  end
  else  //* ls->t.token == '[' */
    yindex(ls, @key);
  inc(cc.nh);
  checknext(ls, '=');
  rkkey := luaK_exp2RK(fs, @key);
  expr(ls, @val);
  luaK_codeABC(fs, OP_SETTABLE, cc.t^.u.info, rkkey, luaK_exp2RK(fs, @val));
  fs^.freereg := reg;  //* free registers */
end;


//static void closelistfield (FuncState *fs, struct ConsControl *cc)
procedure closelistfield(const fs: PFuncState; var cc: ConsControl);
begin
  if (cc.v.k = VVOID) then Exit;  //* there is no list item */
  luaK_exp2nextreg(fs, @cc.v);
  cc.v.k := VVOID;
  if (cc.tostore = LFIELDS_PER_FLUSH) then
  begin
    luaK_setlist(fs, cc.t^.u.info, cc.na, cc.tostore);  //* flush */
    cc.tostore := 0;  //* no more items pending */
  end;
end;


//static void lastlistfield (FuncState *fs, struct ConsControl *cc)
procedure lastlistfield(const fs: PFuncState; var cc: ConsControl);
begin
  if (cc.tostore = 0) then Exit;
  if (hasmultret(cc.v.k)) then
  begin
    luaK_setmultret(fs, @cc.v);
    luaK_setlist(fs, cc.t^.u.info, cc.na, LUA_MULTRET);
    dec(cc.na);  //* do not count last expression (unknown number of elements) */
  end
  else
  begin
    if (cc.v.k <> VVOID) then
      luaK_exp2nextreg(fs, @cc.v);
    luaK_setlist(fs, cc.t^.u.info, cc.na, cc.tostore);
  end;
end;


//static void listfield (LexState *ls, struct ConsControl *cc)
procedure listfield(const ls: PLexState; var cc: ConsControl);
begin
  //* listfield -> exp */
  expr(ls, @cc.v);
  checklimit(ls^.fs, cc.na, MAX_INT, 'items in a constructor');
  inc(cc.na);
  inc(cc.tostore);
end;


//static void field (LexState *ls, struct ConsControl *cc)
procedure field(const ls: PLexState; var cc: ConsControl);
begin
  //* field -> listfield | recfield */
  case(ls^.t.token) of
    TK_NAME: begin  //* may be 'listfield' or 'recfield' */
      if (luaX_lookahead(ls) <> ord('=')) then //* expression? */
        listfield(ls, cc)
      else
        recfield(ls, cc);
    end;
    ord('['):
      recfield(ls, cc);
    else
      listfield(ls, cc);
  end;
end;


//static void constructor (LexState *ls, expdesc *t)
procedure constructor_(const ls: PLexState; const t: Pexpdesc);
var
  fs: PFuncState;
  line, pc: Integer;
  cc: ConsControl;
begin
  (* constructor -> '{' [ field { sep field } [sep] ] '}'
     sep -> ',' | ';' *)
  fs := ls^.fs;
  line := ls^.linenumber;
  pc := luaK_codeABC(fs, OP_NEWTABLE, 0, 0, 0);
  cc.na := 0;
  cc.nh := 0;
  cc.tostore := 0;
  cc.t := t;
  init_exp(t, VRELOCABLE, pc);
  init_exp(@cc.v, VVOID, 0);  //* no value (yet) */
  luaK_exp2nextreg(ls^.fs, t);  //* fix it at stack top */
  checknext(ls, '{');
  repeat
    lua_assert((cc.v.k = VVOID) or (cc.tostore > 0));
    if (ls^.t.token = ord('}')) then break;
    closelistfield(fs, cc);
    field(ls, cc);
  until not (testnext(ls, ',') or testnext(ls, ';'));
  check_match(ls, '}', '{', line);
  lastlistfield(fs, cc);
  SETARG_B(fs^.f^.code[pc], luaO_int2fb(cc.na)); //* set initial array size */
  SETARG_C(fs^.f^.code[pc], luaO_int2fb(cc.nh));  //* set initial table size */
end;

(* ======================================================================= *)



//static void parlist (LexState *ls)
procedure parlist(const ls: PLexState);
var
  fs: PFuncState;
  f: PProto;
  nparams: Integer;
begin
  //* parlist -> [ param { ',' param } ] */
  fs := ls^.fs;
  f := fs^.f;
  nparams := 0;
  f^.is_vararg := 0;
  if (ls^.t.token <> ord(')')) then  //* is 'parlist' not empty? */
  begin
    repeat
      case (ls^.t.token) of
        TK_NAME: begin  //* param -> NAME */
          new_localvar(ls, str_checkname(ls));
          inc(nparams);
        end;
        TK_DOTS: begin  //* param -> '...' */
          luaX_next(ls);
          f^.is_vararg := 1;  //* declared vararg */
        end;
        else luaX_syntaxerror(ls, '<name> or "..." expected');
      end;
    until not ((f^.is_vararg = 0) and testnext(ls, ','));
  end;
  adjustlocalvars(ls, nparams);
  f^.numparams := fs^.nactvar;
  luaK_reserveregs(fs, fs^.nactvar);  //* reserve register for parameters */
end;


//static void body (LexState *ls, expdesc *e, int ismethod, int line)
procedure body(const ls: PLexState; const e: Pexpdesc; const ismethod: Boolean;
  const line: Integer);
var
  new_fs: FuncState;
  bl: BlockCnt;
begin
  //* body ->  '(' parlist ')' block END */
  new_fs.f := addprototype(ls);
  new_fs.f^.linedefined := line;
  open_func(ls, @new_fs, @bl);
  checknext(ls, '(');
  if (ismethod) then
  begin
    new_localvarliteral(ls, 'self');  //* create 'self' parameter */
    adjustlocalvars(ls, 1);
  end;
  parlist(ls);
  checknext(ls, ')');
  statlist(ls);
  new_fs.f^.lastlinedefined := ls^.linenumber;
  check_match(ls, TK_END, TK_FUNCTION, line);
  codeclosure(ls, e);
  close_func(ls);
end;


//static int explist (LexState *ls, expdesc *v)
function explist(const ls: PLexState; const v: Pexpdesc): Integer;
begin
  //* explist -> expr { ',' expr } */
  Result := 1;  //* at least one expression */
  expr(ls, v);
  while (testnext(ls, ',')) do
  begin
    luaK_exp2nextreg(ls^.fs, v);
    expr(ls, v);
    inc(Result);
  end;
  //return Result;
end;


//static void funcargs (LexState *ls, expdesc *f, int line)
procedure funcargs(const ls: PLexState; const f: Pexpdesc; const line: Integer);
var
  fs: PFuncState;
  args: expdesc;
  base, nparams: Integer;
begin
  fs := ls^.fs;
  case (ls^.t.token) of
    ord('('): begin  //* funcargs -> '(' [ explist ] ')' */
      luaX_next(ls);
      if ls^.t.token = ord(')') then //* arg list is empty? */
        args.k := VVOID
      else
      begin
        explist(ls, @args);
        luaK_setmultret(fs, @args);
      end;
      check_match(ls, ')', '(', line);
    end;
    ord('{'):   //* funcargs -> constructor */
      constructor_(ls, @args);
    TK_STRING: begin  //* funcargs -> STRING */
      codestring(ls, @args, ls^.t.seminfo.ts);
      luaX_next(ls);  //* must use 'seminfo' before 'next' */
    end;
    else
      luaX_syntaxerror(ls, 'function arguments expected');
  end;
  lua_assert(f^.k = VNONRELOC);
  base := f^.u.info;  //* base register for call */
  if (hasmultret(args.k)) then
    nparams := LUA_MULTRET  //* open call */
  else
  begin
    if (args.k <> VVOID) then
      luaK_exp2nextreg(fs, @args);  //* close last argument */
    nparams := fs^.freereg - (base+1);
  end;
  init_exp(f, VCALL, luaK_codeABC(fs, OP_CALL, base, nparams+1, 2));
  luaK_fixline(fs, line);
  fs^.freereg := base+1;  (* call remove function and arguments and leaves
                            (unless changed) one result *)
end;


(*
** =======================================================================
** Expression parsing
** =======================================================================
*)


//static void primaryexp (LexState *ls, expdesc *v)
procedure primaryexp(const ls: PLexState; const v: Pexpdesc);
var
  line: Integer;
begin
  //* primaryexp -> NAME | '(' expr ')' */
  case (ls^.t.token) of
    ord('('): begin
      line := ls^.linenumber;
      luaX_next(ls);
      expr(ls, v);
      check_match(ls, ')', '(', line);
      luaK_dischargevars(ls^.fs, v);
      Exit;
    end;
    TK_NAME: begin
      singlevar(ls, v);
      Exit;
    end;
    else
      luaX_syntaxerror(ls, 'unexpected symbol');
  end;
end;


//static void suffixedexp (LexState *ls, expdesc *v)
procedure suffixedexp(const ls: PLexState; const v: Pexpdesc);
var
  fs: PFuncState;
  line: Integer;
  key: expdesc;
begin
  (* suffixedexp ->
       primaryexp { '.' NAME | '[' exp ']' | ':' NAME funcargs | funcargs } *)
  fs := ls^.fs;
  line := ls^.linenumber;
  primaryexp(ls, v);
  while true do
  begin
    case (ls^.t.token) of
      ord('.'):  //* fieldsel */
        fieldsel(ls, v);
      ord('['): begin  //* '[' exp1 ']' */
        luaK_exp2anyregup(fs, v);
        yindex(ls, @key);
        luaK_indexed(fs, v, @key);
      end;
      ord(':'): begin  //* ':' NAME funcargs */
        luaX_next(ls);
        checkname(ls, @key);
        luaK_self(fs, v, @key);
        funcargs(ls, v, line);
      end;
      ord('('), TK_STRING, ord('{'): begin  //* funcargs */
        luaK_exp2nextreg(fs, v);
        funcargs(ls, v, line);
      end;
      else Exit;
    end;
  end;
end;


//static void simpleexp (LexState *ls, expdesc *v)
procedure simpleexp(const ls: PLexState; const v: Pexpdesc);
var
  fs: PFuncState;
begin
  (* simpleexp -> FLT | INT | STRING | NIL | TRUE | FALSE | ... |
                  constructor | FUNCTION body | suffixedexp *)
  case (ls^.t.token) of
    TK_FLT: begin
      init_exp(v, VKFLT, 0);
      v^.u.nval := ls^.t.seminfo.r;
    end;
    TK_INT: begin
      init_exp(v, VKINT, 0);
      v^.u.ival := ls^.t.seminfo.i;
    end;
    TK_STRING:
      codestring(ls, v, ls^.t.seminfo.ts);

    TK_NIL:
      init_exp(v, VNIL, 0);

    TK_TRUE:
      init_exp(v, VTRUE, 0);

    TK_FALSE:
      init_exp(v, VFALSE, 0);

    TK_DOTS: begin  //* vararg */
      fs := ls^.fs;
      check_condition(ls, fs^.f^.is_vararg,
                      'cannot use "..." outside a vararg function');
      init_exp(v, VVARARG, luaK_codeABC(fs, OP_VARARG, 0, 1, 0));
    end;
    ord('{'): begin  //* constructor */
      constructor_(ls, v);
      Exit;
    end;
    TK_FUNCTION: begin
      luaX_next(ls);
      body(ls, v, False, ls^.linenumber);
      Exit;
    end;
    else begin
      suffixedexp(ls, v);
      Exit;
    end;
  end;
  luaX_next(ls);
end;


//static UnOpr getunopr (int op)
function getunopr(const op: Integer): UnOpr;
begin
  case (op) of
    TK_NOT: Result := OPR_NOT;
    ord('-'): Result := OPR_MINUS;
    ord('~'): Result := OPR_BNOT;
    ord('#'): Result := OPR_LEN;
    else Result := OPR_NOUNOPR;
  end;
end;


//static BinOpr getbinopr (int op)
function getbinopr(const op: Integer): BinOpr;
begin
  case (op) of
    ord('+'): Result := OPR_ADD;
    ord('-'): Result := OPR_SUB;
    ord('*'): Result := OPR_MUL;
    ord('%'): Result := OPR_MOD;
    ord('^'): Result := OPR_POW;
    ord('/'): Result := OPR_DIV;
    TK_IDIV: Result := OPR_IDIV;
    ord('&'): Result := OPR_BAND;
    ord('|'): Result := OPR_BOR;
    ord('~'): Result := OPR_BXOR;
    TK_SHL: Result := OPR_SHL;
    TK_SHR: Result := OPR_SHR;
    TK_CONCAT: Result := OPR_CONCAT;
    TK_NE: Result := OPR_NE;
    TK_EQ: Result := OPR_EQ;
    ord('<'): Result := OPR_LT;
    TK_LE: Result := OPR_LE;
    ord('>'): Result := OPR_GT;
    TK_GE: Result := OPR_GE;
    TK_AND: Result := OPR_AND;
    TK_OR: Result := OPR_OR;
    else Result := OPR_NOBINOPR;
  end;
end;


type
  priority_rec___ = record
    left: lu_byte;  //* left priority for each binary operator */
    right: lu_byte; //* right priority */
  end;
const
  priority: array[BinOpr_range] of priority_rec___ = (
  //* ORDER OPR */
   (left:10; right:10), (left:10; right:10),           //* '+' '-' */
   (left:11; right:11), (left:11; right:11),           //* '*' '%' */
   (left:14; right:13),                                //* '^' (right associative) */
   (left:11; right:11), (left:11; right:11),           //* '/' '//' */
   (left:6; right:6), (left:4; right:4), (left:5; right:5),   //* '&' '|' '~' */
   (left:7; right:7), (left:7; right:7),               //* '<<' '>>' */
   (left:9; right:8),                                  //* '..' (right associative) */
   (left:3; right:3), (left:3; right:3), (left:3; right:3),   //* ==, <, <= */
   (left:3; right:3), (left:3; right:3), (left:3; right:3),   //* ~=, >, >= */
   (left:2; right:2), (left:1; right:1)                //* and, or */
  );

  UNARY_PRIORITY = 12;  //* priority for unary operators */


(*
** subexpr -> (simpleexp | unop subexpr) { binop subexpr }
** where 'binop' is any binary operator with a priority higher than 'limit'
*)
//static BinOpr subexpr (LexState *ls, expdesc *v, int limit)
function subexpr(const ls: PLexState; const v: Pexpdesc; const limit: Integer): BinOpr;
var
  op, nextop: BinOpr;
  uop: UnOpr;
  line: Integer;
  v2: expdesc;
begin
  enterlevel(ls);
  uop := getunopr(ls^.t.token);
  if (uop <> OPR_NOUNOPR) then
  begin
    line := ls^.linenumber;
    luaX_next(ls);
    subexpr(ls, v, UNARY_PRIORITY);
    luaK_prefix(ls^.fs, uop, v, line);
  end
  else simpleexp(ls, v);
  //* expand while operators have priorities higher than 'limit' */
  op := getbinopr(ls^.t.token);
  while (op <> OPR_NOBINOPR) and (priority[op].left > limit) do
  begin
    line := ls^.linenumber;
    luaX_next(ls);
    luaK_infix(ls^.fs, op, v);
    //* read sub-expression with higher priority */
    nextop := subexpr(ls, @v2, priority[op].right);
    luaK_posfix(ls^.fs, op, v, @v2, line);
    op := nextop;
  end;
  leavelevel(ls);
  Result := op;  //* return first untreated operator */
end;


//static void expr (LexState *ls, expdesc *v)
procedure expr(const ls: PLexState; const v: Pexpdesc);
begin
  subexpr(ls, v, 0);
end;

(* ===================================================================== *)



(*
** =======================================================================
** Rules for Statements
** =======================================================================
*)


//static void block (LexState *ls)
procedure block(const ls: PLexState);
var
  fs: PFuncState;
  bl: BlockCnt;
begin
  //* block -> statlist */
  fs := ls^.fs;
  enterblock(fs, @bl, False);
  statlist(ls);
  leaveblock(fs);
end;


(*
** structure to chain all variables in the left-hand side of an
** assignment
*)
type
  PLHS_assign = ^LHS_assign;
  LHS_assign = record
    prev: PLHS_assign;
    v: expdesc;  //* variable (global, local, upvalue, or indexed) */
  end;


(*
** check whether, in an assignment to an upvalue/local variable, the
** upvalue/local variable is begin used in a previous assignment to a
** table. If so, save original upvalue/local value in a safe place and
** use this safe copy in the previous assignment.
*)
//static void check_conflict (LexState *ls, struct LHS_assign *lh, expdesc *v)
procedure check_conflict(const ls: PLexState; lh: PLHS_assign; const v: Pexpdesc);
var
  fs: PFuncState;
  extra: Integer;
  conflict: Boolean;
  op: OpCode;
begin
  fs := ls^.fs;
  extra := fs^.freereg;  //* eventual position to save local variable */
  conflict := False;
  while (lh <> nil) do  //* check all previous assignments */
  begin
    if (lh^.v.k = VINDEXED) then  //* assigning to a table? */
    begin
      //* table is the upvalue/local being assigned now? */
      if (lh^.v.u.ind.vt = ord(v^.k)) and (lh^.v.u.ind.t = v^.u.info) then
      begin
        conflict := True;
        lh^.v.u.ind.vt := ord(VLOCAL);
        lh^.v.u.ind.t := extra;  //* previous assignment will use safe copy */
      end;
      //* index is the local being assigned? (index cannot be upvalue) */
      if (v^.k = VLOCAL) and (lh^.v.u.ind.idx = v^.u.info) then
      begin
        conflict := True;
        lh^.v.u.ind.idx := extra;  //* previous assignment will use safe copy */
      end;
    end;
    lh := lh^.prev;
  end;
  if (conflict) then
  begin
    //* copy upvalue/local value to a temporary (in position 'extra') */
    if (v^.k = VLOCAL) then
      op := OP_MOVE
    else
      op := OP_GETUPVAL;
    luaK_codeABC(fs, op, extra, v^.u.info, 0);
    luaK_reserveregs(fs, 1);
  end;
end;


//static void assignment (LexState *ls, struct LHS_assign *lh, int nvars)
procedure assignment(const ls: PLexState; const lh: PLHS_assign; const nvars: Integer);
var
  e: expdesc;
  nv: LHS_assign;
  nexps: Integer;
begin
  check_condition(ls, vkisvar(lh^.v.k), 'syntax error');
  if (testnext(ls, ',')) then  //* assignment -> ',' suffixedexp assignment */
  begin
    nv.prev := lh;
    suffixedexp(ls, @nv.v);
    if (nv.v.k <> VINDEXED) then
      check_conflict(ls, lh, @nv.v);
    checklimit(ls^.fs, nvars + ls^.L^.nCcalls, LUAI_MAXCCALLS,
                    'C levels');
    assignment(ls, @nv, nvars+1);
  end
  else  //* assignment -> '=' explist */
  begin
    checknext(ls, '=');
    nexps := explist(ls, @e);
    if (nexps <> nvars) then
      adjust_assign(ls, nvars, nexps, @e)
    else
    begin
      luaK_setoneret(ls^.fs, @e);  //* close last expression */
      luaK_storevar(ls^.fs, @lh^.v, @e);
      Exit; //* avoid default */
    end;
  end;
  init_exp(@e, VNONRELOC, ls^.fs^.freereg-1);  //* default assignment */
  luaK_storevar(ls^.fs, @lh^.v, @e);
end;


//static int cond (LexState *ls)
function cond(const ls: PLexState): Integer;
var
  v: expdesc;
begin
  //* cond -> exp */
  expr(ls, @v);  //* read condition */
  if (v.k = VNIL) then v.k := VFALSE;  //* 'falses' are all equal here */
  luaK_goiftrue(ls^.fs, @v);
  Result := v.f;
end;


//static void gotostat (LexState *ls, int pc)
procedure gotostat(const ls: PLexState; const pc: Integer);
var
  line, g: Integer;
  label_: PTString;
begin
  line := ls^.linenumber;
  if (testnext(ls, TK_GOTO)) then
    label_ := str_checkname(ls)
  else
  begin
    luaX_next(ls);  //* skip break */
    label_ := luaS_new(ls^.L, 'break');
  end;
  g := newlabelentry(ls, @ls^.dyd^.gt, label_, line, pc);
  findlabel(ls, g);  //* close it if label_ already defined */
end;


(* check for repeated labels on the same block *)
//static void checkrepeated (FuncState *fs, Labellist *ll, TString *label)
procedure checkrepeated(const fs: PFuncState; const ll: PLabellist; const label_: PTString);
var
  i: Integer;
  msg: PChar;
begin
  for i := fs^.bl^.firstlabel to ll^.n-1 do
  begin
    if (eqstr(label_, ll^.arr[i].name)) then
    begin
      msg := luaO_pushfstring(fs^.ls^.L,
             'label_ "%s" already defined on line %d',
             [getstr(label_), ll^.arr[i].line]);
      semerror(fs^.ls, msg);
    end;
  end;
end;


(* skip no-op statements *)
//static void skipnoopstat (LexState *ls)
procedure skipnoopstat(const ls: PLexState);
begin
  while (ls^.t.token = ord(';')) or (ls^.t.token = TK_DBCOLON) do
    statement(ls);
end;


//static void labelstat (LexState *ls, TString *label, int line)
procedure labelstat(const ls: PLexState; const label_: PTString; const line: Integer);
var
  fs: PFuncState;
  ll: PLabellist;
  l: Integer; //* index of new label_ being created */
begin
  //* label -> '::' NAME '::' */
  fs := ls^.fs;
  ll := @ls^.dyd^.label_;
  checkrepeated(fs, ll, label_);  //* check for repeated labels */
  checknext(ls, TK_DBCOLON);  //* skip double colon */
  //* create new entry for this label_ */
  l := newlabelentry(ls, ll, label_, line, luaK_getlabel(fs));
  skipnoopstat(ls);  //* skip other no-op statements */
  if (block_follow(ls, False)) then  //* label_ is last no-op statement in the block? */
  begin
    //* assume that locals are already out of scope */
    ll^.arr[l].nactvar := fs^.bl^.nactvar;
  end;
  findgotos(ls, @ll^.arr[l]);
end;


//static void whilestat (LexState *ls, int line)
procedure whilestat(const ls: PLexState; const line: Integer);
var
  fs: PFuncState;
  whileinit, condexit: Integer;
  bl: BlockCnt;
begin
  //* whilestat -> WHILE cond DO block END */
  fs := ls^.fs;
  luaX_next(ls);  //* skip WHILE */
  whileinit := luaK_getlabel(fs);
  condexit := cond(ls);
  enterblock(fs, @bl, True);
  checknext(ls, TK_DO);
  block(ls);
  luaK_jumpto(fs, whileinit);
  check_match(ls, TK_END, TK_WHILE, line);
  leaveblock(fs);
  luaK_patchtohere(fs, condexit);  //* false conditions finish the loop */
end;


//static void repeatstat (LexState *ls, int line)
procedure repeatstat(const ls: PLexState; const line: Integer);
var
  condexit, repeat_init: Integer;
  fs: PFuncState;
  bl1, bl2: BlockCnt;
begin
  //* repeatstat -> REPEAT block UNTIL cond */
  fs := ls^.fs;
  repeat_init := luaK_getlabel(fs);
  enterblock(fs, @bl1, True);  //* loop block */
  enterblock(fs, @bl2, False);  //* scope block */
  luaX_next(ls);  //* skip REPEAT */
  statlist(ls);
  check_match(ls, TK_UNTIL, TK_REPEAT, line);
  condexit := cond(ls);  //* read condition (inside scope block) */
  if (bl2.upval) then //* upvalues? */
    luaK_patchclose(fs, condexit, bl2.nactvar);
  leaveblock(fs);  //* finish scope */
  luaK_patchlist(fs, condexit, repeat_init);  //* close the loop */
  leaveblock(fs);  //* finish loop */
end;


//static int exp1 (LexState *ls)
function exp1(const ls: PLexState): Integer;
var
  e: expdesc;
  reg: Integer;
begin
  expr(ls, @e);
  luaK_exp2nextreg(ls^.fs, @e);
  lua_assert(e.k = VNONRELOC);
  reg := e.u.info;
  Result := reg;
end;


//static void forbody (LexState *ls, int base, int line, int nvars, int isnum)
procedure forbody(const ls: PLexState; const base, line, nvars: Integer;
  const isnum: Boolean);
var
  bl: BlockCnt;
  fs: PFuncState;
  prep, endfor: Integer;
begin
  //* forbody -> DO block */
  fs := ls^.fs;
  adjustlocalvars(ls, 3);  //* control variables */
  checknext(ls, TK_DO);
  if isnum then
    prep := luaK_codeAsBx(fs, OP_FORPREP, base, NO_JUMP)
  else prep := luaK_jump(fs);
  enterblock(fs, @bl, False);  //* scope for declared variables */
  adjustlocalvars(ls, nvars);
  luaK_reserveregs(fs, nvars);
  block(ls);
  leaveblock(fs);  //* end of scope for declared variables */
  luaK_patchtohere(fs, prep);
  if (isnum) then //* numeric for? */
    endfor := luaK_codeAsBx(fs, OP_FORLOOP, base, NO_JUMP)
  else  //* generic for */
  begin
    luaK_codeABC(fs, OP_TFORCALL, base, 0, nvars);
    luaK_fixline(fs, line);
    endfor := luaK_codeAsBx(fs, OP_TFORLOOP, base + 2, NO_JUMP);
  end;
  luaK_patchlist(fs, endfor, prep + 1);
  luaK_fixline(fs, line);
end;


//static void fornum (LexState *ls, TString *varname, int line)
procedure fornum(const ls: PLexState; const varname: PTString; const line: Integer);
var
  fs: PFuncState;
  base: Integer;
begin
  //* fornum -> NAME = exp1,exp1[,exp1] forbody */
  fs := ls^.fs;
  base := fs^.freereg;
  new_localvarliteral(ls, '(for index)');
  new_localvarliteral(ls, '(for limit)');
  new_localvarliteral(ls, '(for step)');
  new_localvar(ls, varname);
  checknext(ls, '=');
  exp1(ls);  //* initial value */
  checknext(ls, ',');
  exp1(ls);  //* limit */
  if (testnext(ls, ',')) then
    exp1(ls)  //* optional step */
  else  //* default step = 1 */
  begin
    luaK_codek(fs, fs^.freereg, luaK_intK(fs, 1));
    luaK_reserveregs(fs, 1);
  end;
  forbody(ls, base, line, 1, True);
end;


//static void forlist (LexState *ls, TString *indexname)
procedure forlist(const ls: PLexState; const indexname: PTString);
var
  fs: PFuncState;
  e: expdesc;
  nvars, line, base: Integer;
begin
  //* forlist -> NAME {,NAME} IN explist forbody */
  fs := ls^.fs;
  nvars := 4;  //* gen, state, control, plus at least one declared var */
  base := fs^.freereg;
  //* create control variables */
  new_localvarliteral(ls, '(for generator)');
  new_localvarliteral(ls, '(for state)');
  new_localvarliteral(ls, '(for control)');
  //* create declared variables */
  new_localvar(ls, indexname);
  while (testnext(ls, ',')) do
  begin
    new_localvar(ls, str_checkname(ls));
    inc(nvars);
  end;
  checknext(ls, TK_IN);
  line := ls^.linenumber;
  adjust_assign(ls, 3, explist(ls, @e), @e);
  luaK_checkstack(fs, 3);  //* extra space to call generator */
  forbody(ls, base, line, nvars - 3, False);
end;


//static void forstat (LexState *ls, int line)
procedure forstat(const ls: PLexState; const line: Integer);
var
  fs: PFuncState;
  varname: PTString;
  bl: BlockCnt;
begin
  //* forstat -> FOR (fornum | forlist) END */
  fs := ls^.fs;
  enterblock(fs, @bl, True);  //* scope for loop and control variables */
  luaX_next(ls);  //* skip 'for' */
  varname := str_checkname(ls);  //* first variable name */
  case (ls^.t.token) of
    ord('='): fornum(ls, varname, line);
    ord(','), TK_IN: forlist(ls, varname);
    else luaX_syntaxerror(ls, '"=" or "in" expected');
  end;
  check_match(ls, TK_END, TK_FOR, line);
  leaveblock(fs);  //* loop scope ('break' jumps to this point) */
end;


//static void test_then_block (LexState *ls, int *escapelist)
procedure test_then_block(const ls: PLexState; var escapelist: Integer);
var
  bl: BlockCnt;
  fs: PFuncState;
  v: expdesc;
  jf: Integer; //* instruction to skip 'then' code (if condition is false) */
begin
  //* test_then_block -> [IF | ELSEIF] cond THEN block */
  fs := ls^.fs;
  luaX_next(ls);  //* skip IF or ELSEIF */
  expr(ls, @v);  //* read condition */
  checknext(ls, TK_THEN);
  if (ls^.t.token = TK_GOTO) or (ls^.t.token = TK_BREAK) then
  begin
    luaK_goiffalse(ls^.fs, @v);  //* will jump to label if condition is true */
    enterblock(fs, @bl, False);  //* must enter block before 'goto' */
    gotostat(ls, v.t);  //* handle goto/break */
    while (testnext(ls, ';')) do
      begin end; //* skip colons */
    if (block_follow(ls, False)) then  //* 'goto' is the entire block? */
    begin
      leaveblock(fs);
      Exit;  //* and that is it */
    end
    else  //* must skip over 'then' part if condition is false */
      jf := luaK_jump(fs);
  end
  else  //* regular case (not goto/break) */
  begin
    luaK_goiftrue(ls^.fs, @v);  //* skip over block if condition is false */
    enterblock(fs, @bl, False);
    jf := v.f;
  end;
  statlist(ls);  //* 'then' part */
  leaveblock(fs);
  if (ls^.t.token = TK_ELSE) or
     (ls^.t.token = TK_ELSEIF) then //* followed by 'else'/'elseif'? */
    luaK_concat(fs, escapelist, luaK_jump(fs));  //* must jump over it */
  luaK_patchtohere(fs, jf);
end;


//static void ifstat (LexState *ls, int line)
procedure ifstat(const ls: PLexState; const line: Integer);
var
  fs: PFuncState;
  escapelist: Integer;
begin
  //* ifstat -> IF cond THEN block {ELSEIF cond THEN block} [ELSE block] END */
  fs := ls^.fs;
  escapelist := NO_JUMP;  //* exit list for finished parts */
  test_then_block(ls, escapelist);  //* IF cond THEN block */
  while (ls^.t.token = TK_ELSEIF) do
    test_then_block(ls, escapelist);  //* ELSEIF cond THEN block */
  if (testnext(ls, TK_ELSE)) then
    block(ls);  //* 'else' part */
  check_match(ls, TK_END, TK_IF, line);
  luaK_patchtohere(fs, escapelist);  //* patch escape list to 'if' end */
end;


//static void localfunc (LexState *ls)
procedure localfunc(const ls: PLexState);
var
  b: expdesc;
  fs: PFuncState;
begin
  fs := ls^.fs;
  new_localvar(ls, str_checkname(ls));  //* new local variable */
  adjustlocalvars(ls, 1);  //* enter its scope */
  body(ls, @b, False, ls^.linenumber);  //* function created in next register */
  //* debug information will only see the variable after this point! */
  getlocvar(fs, b.u.info)^.startpc := fs^.pc;
end;


//static void localstat (LexState *ls)
procedure localstat(const ls: PLexState);
var
  nvars, nexps: Integer;
  e: expdesc;
begin
  //* stat -> LOCAL NAME {',' NAME} ['=' explist] */
  nvars := 0;
  repeat
    new_localvar(ls, str_checkname(ls));
    inc(nvars);
  until not (testnext(ls, ','));
  if (testnext(ls, '=')) then
    nexps := explist(ls, @e)
  else
  begin
    e.k := VVOID;
    nexps := 0;
  end;
  adjust_assign(ls, nvars, nexps, @e);
  adjustlocalvars(ls, nvars);
end;


//static int funcname (LexState *ls, expdesc *v)
function funcname(const ls: PLexState; const v: Pexpdesc): Boolean;
var
  ismethod: Boolean;
begin
  //* funcname -> NAME {fieldsel} [':' NAME] */
  ismethod := False;
  singlevar(ls, v);
  while ls^.t.token = ord('.') do
    fieldsel(ls, v);
  if ls^.t.token = ord(':') then
  begin
    ismethod := True;
    fieldsel(ls, v);
  end;
  Result := ismethod;
end;


//static void funcstat (LexState *ls, int line)
procedure funcstat(const ls: PLexState; const line: Integer);
var
  ismethod: Boolean;
  v, b: expdesc;
begin
  //* funcstat -> FUNCTION funcname body */
  luaX_next(ls);  //* skip FUNCTION */
  ismethod := funcname(ls, @v);
  body(ls, @b, ismethod, line);
  luaK_storevar(ls^.fs, @v, @b);
  luaK_fixline(ls^.fs, line);  //* definition "happens" in the first line */
end;


//static void exprstat (LexState *ls)
procedure exprstat(const ls: PLexState);
var
  fs: PFuncState;
  v: LHS_assign;
begin
  //* stat -> func | assignment */
  fs := ls^.fs;
  suffixedexp(ls, @v.v);
  if (ls^.t.token = ord('=')) or (ls^.t.token = ord(',')) then //* stat -> assignment ? */
  begin
    v.prev := Nil;
    assignment(ls, @v, 1);
  end
  else  //* stat -> func */
  begin
    check_condition(ls, v.v.k = VCALL, 'syntax error');
    SETARG_C(getinstruction(fs, @v.v)^, 1);  //* call statement uses no results */
  end;
end;


//static void retstat (LexState *ls)
procedure retstat(const ls: PLexState);
var
  fs: PFuncState;
  e: expdesc;
  first, nret: Integer;  //* registers with returned values */
begin
  //* stat -> RETURN [explist] [';'] */
  fs := ls^.fs;
  if block_follow(ls, True) or (ls^.t.token = ord(';')) then
  begin
    first := 0; nret := 0;  //* return no values */
  end
  else
  begin
    nret := explist(ls, @e);  //* optional return values */
    if (hasmultret(e.k)) then
    begin
      luaK_setmultret(fs, @e);
      if (e.k = VCALL) and (nret = 1) then //* tail call? */
      begin
        SET_OPCODE(getinstruction(fs,@e)^, OP_TAILCALL);
        lua_assert(GETARG_A(getinstruction(fs,@e)^) = fs^.nactvar);
      end;
      first := fs^.nactvar;
      nret := LUA_MULTRET;  //* return all values */
    end
    else
    begin
      if (nret = 1) then //* only one single value? */
        first := luaK_exp2anyreg(fs, @e)
      else
      begin
        luaK_exp2nextreg(fs, @e);  //* values must go to the stack */
        first := fs^.nactvar;  //* return all active values */
        lua_assert(nret = (fs^.freereg - first));
      end;
    end;
  end;
  luaK_ret(fs, first, nret);
  testnext(ls, ';');  //* skip optional semicolon */
end;


//static void statement (LexState *ls)
procedure statement(const ls: PLexState);
var
  line: Integer;
begin
  line := ls^.linenumber;  //* may be needed for error messages */
  enterlevel(ls);
  case (ls^.t.token) of
    ord(';'):   //* stat -> ';' (empty statement) */
      luaX_next(ls);  //* skip ';' */

    TK_IF:   //* stat -> ifstat */
      ifstat(ls, line);

    TK_WHILE:   //* stat -> whilestat */
      whilestat(ls, line);

    TK_DO: begin  //* stat -> DO block END */
      luaX_next(ls);  //* skip DO */
      block(ls);
      check_match(ls, TK_END, TK_DO, line);
    end;
    TK_FOR:   //* stat -> forstat */
      forstat(ls, line);

    TK_REPEAT:   //* stat -> repeatstat */
      repeatstat(ls, line);

    TK_FUNCTION:   //* stat -> funcstat */
      funcstat(ls, line);

    TK_LOCAL: begin  //* stat -> localstat */
      luaX_next(ls);  //* skip LOCAL */
      if (testnext(ls, TK_FUNCTION)) then //* local function? */
        localfunc(ls)
      else
        localstat(ls);
    end;
    TK_DBCOLON: begin  //* stat -> label */
      luaX_next(ls);  //* skip double colon */
      labelstat(ls, str_checkname(ls), line);
    end;
    TK_RETURN: begin  //* stat -> retstat */
      luaX_next(ls);  //* skip RETURN */
      retstat(ls);
    end;
    TK_BREAK,   //* stat -> breakstat */
    TK_GOTO:   //* stat -> 'goto' NAME */
      gotostat(ls, luaK_jump(ls^.fs));

    else   //* stat -> func | assignment */
      exprstat(ls);
  end;
  lua_assert((ls^.fs^.f^.maxstacksize >= ls^.fs^.freereg) and
             (ls^.fs^.freereg >= ls^.fs^.nactvar));
  ls^.fs^.freereg := ls^.fs^.nactvar;  //* free registers */
  leavelevel(ls);
end;

(* ======================================================================= *)


(*
** compiles the main function, which is a regular vararg function with an
** upvalue named LUA_ENV
*)
//static void mainfunc (LexState *ls, FuncState *fs)
procedure mainfunc(const ls: PLexState; const fs: PFuncState);
var
  bl: BlockCnt;
  v: expdesc;
begin
  open_func(ls, fs, @bl);
  fs^.f^.is_vararg := 1;  //* main function is always declared vararg */
  init_exp(@v, VLOCAL, 0);  //* create and... */
  newupvalue(fs, ls^.envn, @v);  //* ...set environment upvalue */
  luaC_objbarrier(ls^.L, obj2gco(fs^.f), obj2gco(ls^.envn));
  luaX_next(ls);  //* read first token */
  statlist(ls);  //* parse main body */
  check(ls, TK_EOS);
  close_func(ls);
end;

function luaY_parser(const L: Plua_State; const z: PZIO; const buff: PMbuffer;
  const dyd: PDyndata; const name: PChar; const firstchar: Integer): PLClosure;
var
  lexstate_: LexState;
  funcstate_: FuncState;
  cl: PLClosure;
begin
  cl := luaF_newLclosure(L, 1);  //* create main closure */
  setclLvalue(L, L^.top, cl);  //* anchor it (to avoid being collected) */
  luaD_inctop(L);
  lexstate_.h := luaH_new(L);  //* create table for scanner */
  sethvalue(L, L^.top, lexstate_.h);  //* anchor it */
  luaD_inctop(L);
  cl^.p := luaF_newproto(L);
  funcstate_.f := cl^.p;
  luaC_objbarrier(L, obj2gco(cl), obj2gco(cl^.p));
  funcstate_.f^.source := luaS_new(L, name);  //* create and anchor TString */
  lua_assert(iswhite(PGCObject(funcstate_.f)));  //* do not need barrier here */
  lexstate_.buff := buff;
  lexstate_.dyd := dyd;
  dyd^.actvar.n := 0;
  dyd^.gt.n := 0;
  dyd^.label_.n := 0;
  luaX_setinput(L, @lexstate_, z, funcstate_.f^.source, firstchar);
  mainfunc(@lexstate_, @funcstate_);
  lua_assert((funcstate_.prev = nil) and (funcstate_.nups = 1) and (lexstate_.fs = nil));
  //* all scopes should be correctly finished */
  lua_assert((dyd^.actvar.n = 0) and (dyd^.gt.n = 0) and (dyd^.label_.n = 0));
  dec(L^.top);  //* remove scanner's table */
  Result := cl;  //* closure is on the stack, too */
end;

end.

