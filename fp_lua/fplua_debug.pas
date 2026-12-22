unit fplua_debug;
(*
** Utility functions to print debug info
** Prints to StdErr
** See Copyright Notice in lua.h
*)
{$i defines.inc}

interface

uses
  fplua_types, fplua_common;

procedure debug_out(const msg: String); overload;
procedure debug_out(const fmt: String; const args: array of const); overload;
procedure debug_outln(const msg: String = ''); overload;
procedure debug_outln(const fmt: String; const args: array of const); overload;

function debug_counter(): Int64;

procedure print_table(const t: Table);
procedure print_LClosure(const cl: LClosure);
procedure print_value(const v: TValue);
procedure print_obj(const o: GCObject);
procedure print_stack(const L: lua_State);
procedure print_stack_line(const L: lua_State);
procedure print_state(const L: lua_State);
procedure print_instruction(const I: Instruction);
procedure print_binary(const v: Cardinal); overload;
procedure print_binary(const v: UInt64); overload;
procedure print_proto(const f: PProto);

var
  debug_watch_obj: PGCObject;
  debug_watch_val: PTValue;

implementation

uses
  SysUtils, fp_lua, lobject, lstate, ltable, fpluac_print_bytecodes, lopcodes;

var
  _debug_counter: Int64 = 0;
  prefix: string = '';
  prefix_line: Boolean = True;

function add_prefix(const add: String): String;
begin
  Result := Copy(prefix, 1, MaxInt);
  prefix := prefix + add;
end;

procedure set_prefix(const s: string);
begin
  prefix := s;
end;

procedure do_prefix();
begin
  if prefix_line then
  begin
    Write(StdErr, prefix);
    prefix_line := False;
  end;
end;

function str_type(const tt: Integer): String;
begin
  if tt = LUA_TNONE then
    Result := '<None>'
  else
  case tt and $0F of
    LUA_TNIL: Result := '<Nil>';
    LUA_TBOOLEAN: Result := '<bool>';
    LUA_TLIGHTUSERDATA: Result := '<LightUserData>';
    LUA_TNUMBER: Result := '<Number>';
    LUA_TSTRING: Result := '<String>';
    LUA_TTABLE: Result := '<Table>';
    LUA_TFUNCTION: Result := '<Function>';
    LUA_TUSERDATA: Result := '<FullUserData>';
    LUA_TTHREAD: Result := '<Thread>';
    LUA_TPROTO: Result := '<Proto>';
    LUA_TDEADKEY: Result := '<DeadKey>';
    else Result := format('<TT#%d>',[tt]);
  end;
end;

function str_val(const v: TValue): String;
begin
  if v.tt_ = LUA_TNONE then
    Result := '<None>'
  else
  case v.tt_ and $0F of
    LUA_TNIL: Result := '<Nil>';
    LUA_TBOOLEAN: Result := Format('<bool(%d)>',[v.value_.b]);
    LUA_TLIGHTUSERDATA: Result := '<LightUserData>';
    LUA_TNUMBER: begin
      if v.tt_ = LUA_TNUMFLT then
        Result := Format('%.2f',[v.value_.n])
      else
        Result := Format('%d',[v.value_.i]);
    end;
    LUA_TSTRING: Result := Format('"%s"',[svalue(@v)]);
    LUA_TTABLE: Result := '<Table>';
    LUA_TFUNCTION: Result := '<Function>';
    LUA_TUSERDATA: Result := '<FullUserData>';
    LUA_TTHREAD: Result := '<Thread>';
    LUA_TPROTO: Result := '<Proto>';
    LUA_TDEADKEY: Result := '<DeadKey>';
    else Result := format('<TT#%d>',[v.tt_]);
  end;
  if iscollectable(@v) then
    Result := Format('%s{%.4d}',[Result, v.value_.gc^.debug_index]);
end;

procedure debug_out(const msg: String);
begin
  do_prefix();
  Write(StdErr, msg);
end;

procedure debug_out(const fmt: String; const args: array of const);
begin
  do_prefix();
  Write(StdErr, Format(fmt, args));
end;

procedure debug_outln(const msg: String);
begin
  do_prefix();
  Writeln(StdErr, msg);
  prefix_line := True;
end;

procedure debug_outln(const fmt: String; const args: array of const);
begin
  do_prefix();
  Writeln(StdErr, Format(fmt, args));
  prefix_line := True;
end;

function debug_counter(): Int64;
begin
  Result := _debug_counter;
  inc(_debug_counter);
end;

procedure print_table(const t: Table);
var
  i, len: Integer;
  v: PTValue;
  n: PNode;
  skiped: Boolean;
  oldp: String;
begin
  debug_outln( '<table>{%.4d} array: %d hash: %d',
               [t.header.debug_index, t.sizearray, (1 shl t.lsizenode) - ord(t.lastfree = nil)]);
  oldp := add_prefix('  ');
  skiped := false;
  i := 0;
  while i < t.sizearray do
  begin
    v := @t.array_[i];
    if not ttisnil(v) then
    begin
      debug_outln('[%.3d] = %s',[i+1, str_val(v^)]);
      skiped := False;
    end
    else if not skiped then
    begin
      debug_outln('...');
      skiped := True;
    end;
    inc(i);
  end;

  if t.lastfree = nil then
  begin
    set_prefix(oldp);
    exit;
  end;

  len := 1 shl t.lsizenode;
  skiped := false;
  for i := 0 to len-1 do
  begin
    n := @t.node_[i];
    if not ttisnil(@n^.i_key.v) then
    begin
      debug_outln( '%.3d: [%s] = %s; -> %d',
                   [i, str_val(n^.i_key.v), str_val(n^.i_val), n^.i_key.next]);
      skiped := False;
    end
    else if not skiped then
    begin
      debug_outln('...');
      skiped := True;
    end;
  end;
  set_prefix(oldp);
end;

procedure print_LClosure(const cl: LClosure);
var
  i: Integer;
  oldp: String;
begin
  debug_outln('<Lua Function nup=%d>',[cl.header.nupvalues]);
  oldp := add_prefix('  ');
  print_proto(cl.p);
  for i := 0 to cl.header.nupvalues-1 do
    debug_outln('upv_%d: %s',[i, str_val(LClosure_upvalsN(@cl,i)^.v^)]);
  set_prefix(oldp);
end;

procedure print_value(const v: TValue);
begin
  if ttistable(@v) then
    print_table(hvalue(@v)^)
  else if ttisLclosure(@v) then
    print_LClosure(clLvalue(@v)^)
  else
    debug_outln(str_val(v));
end;

procedure print_obj(const o: GCObject);
begin
  debug_out(str_type(o.tt));
  if (o.tt and $0F) = LUA_TSTRING then
    debug_out('"%s"',[getstr(gco2ts(@o))]);
  debug_outln('{%.4d}',[o.debug_index]);
end;

procedure print_stack(const L: lua_State);
var
  v: StkId;
  i: Integer;
begin
  v := L.top - 1;
  i := v - L.stack;
  debug_outln('stack top at %d',[i+1]);
  while v >= l.stack do
  begin
    debug_out('stack[%.2d]=',[i]);
    print_value(v^);
    dec(v);
    dec(i);
  end;
end;

procedure print_stack_line(const L: lua_State);
var
  v: StkId;
begin
  v := L.stack;
  if v = L.top then
    debug_out('stack is empty')
  else
    while v < L.top do
    begin
      debug_out('[%s] ',[str_val(v^)]);
      inc(v);
    end;
  debug_outln();
end;

procedure print_state(const L: lua_State);
var
  tmp: PTValue;
begin
  if L.l_G^.mainthread = @L then
    debug_outln('<Main Thread>');
  print_obj(L.header);
  print_stack(L);
  debug_outln('<G.registry>');
  tmp := @L.l_G^.l_registry;
  print_value(tmp^);
  if not ttistable(tmp) then
    Exit;
  tmp := luaH_getint(hvalue(tmp), LUA_RIDX_GLOBALS);
  debug_outln('<G.registry[%d]: IDX_GLOBALS>',[LUA_RIDX_GLOBALS]);
  print_value(tmp^);
end;

function op_str(const o: opcode): string;
begin
  Str(o:12, Result);
end;

function op_mod_str(const om: OpMode): string;
begin
  Str(om:6, Result);
end;

function b_mod_str(const o: opcode): string;
var
  om: OpArgMask;
begin
  om := getBMode(o);
  Str(om:7, Result);
end;

function c_mod_str(const o: opcode): string;
var
  om: OpArgMask;
begin
  om := getCMode(o);
  Str(om:7, Result);
end;

procedure print_instruction(const I: Instruction);
var
  o: OpCode;
  a, b, c,
  ax, bx, sbx, line: Integer;
  om: OpMode;

begin
  print_binary(i);
  debug_outln();
  o := GET_OPCODE(i);
  a := GETARG_A(i);
  b := GETARG_B(i);
  c := GETARG_C(i);
  ax := GETARG_Ax(i);
  bx := GETARG_Bx(i);
  sbx := GETARG_sBx(i);
  om := getOpMode(o);
  debug_out('%s: %s A=%d T=%d',[op_str(o), op_mod_str(om), ord(testAMode(o)), ord(testTMode(o))]);
  case om of
    iABC: begin
      if ISK(a) then debug_out(' a=K(%d)',[INDEXK(a)])
      else debug_out(' a=%d',[a]);
      if ISK(b) then debug_out(' b=K(%d)',[INDEXK(b)])
      else debug_out(' b=%d',[b]);
      if ISK(c) then debug_out(' c=K(%d)',[INDEXK(c)])
      else debug_out(' c=%d',[c]);
    end;
    iABx: begin
      debug_out(' a=%d bx=%d',[a, bx]);
    end;
    iAsBx: begin
      debug_out(' a=%d sbx=%d',[a, sbx]);
    end;
    iAx: begin
      debug_out(' ax=%d',[ax]);
    end;
  end;
  debug_outln();
end;

procedure print_binary(const v: Cardinal);
begin
  debug_out('%-10d: %.8x %s', [v, v, BinStr(v, 32)]);
end;

procedure print_binary(const v: UInt64);
begin
  debug_out('%-20d: %.16x %s', [v, v, BinStr(v, 64)]);
end;

procedure print_proto(const f: PProto);
begin
  PrintFunction(f, True);
end;


end.
