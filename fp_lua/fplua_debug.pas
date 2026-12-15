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
procedure print_value(const v: TValue);
procedure print_stack(const L: lua_State);

var
  debug_watch_obj: PGCObject;
  debug_watch_val: PTValue;

implementation

uses
  SysUtils, fp_lua, lobject, lstate, ltable;

var
  _debug_counter: Int64 = 0;

function str_val(const v: TValue): String;
begin
  case v.tt_ and $0F of
    LUA_TNONE: Result := '<None>';
    LUA_TNIL: Result := '<Nil>';
    LUA_TBOOLEAN: Result := '<bool>';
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
  end;
  if iscollectable(@v) then
    Result := Format('%s{%.4d}',[Result, v.value_.gc^.debug_index]);
end;

procedure debug_out(const msg: String);
begin
  Write(StdErr, msg);
end;

procedure debug_out(const fmt: String; const args: array of const);
begin
  Write(StdErr, Format(fmt, args));
end;

procedure debug_outln(const msg: String);
begin
  Writeln(StdErr, msg);
end;

procedure debug_outln(const fmt: String; const args: array of const);
begin
  Writeln(StdErr, Format(fmt, args));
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
begin
  debug_outln( '<table>{%.4d} array: %d hash: %d',
               [t.header.debug_index, t.sizearray, (1 shl t.lsizenode) - ord(t.lastfree = nil)]);
  skiped := false;
  i := 0;
  while i < t.sizearray do
  begin
    v := @t.array_[i];
    if not ttisnil(v) then
    begin
      debug_outln('%.3d = %s',[i, str_val(v^)]);
      skiped := False;
    end
    else if not skiped then
    begin
      debug_outln('...');
      skiped := True;
    end;
    inc(i);
  end;

  if t.lastfree = nil then exit;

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
end;

procedure print_value(const v: TValue);
begin
  if ttistable(@v) then
    print_table(hvalue(@v)^)
  else
    debug_outln(str_val(v));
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


end.
