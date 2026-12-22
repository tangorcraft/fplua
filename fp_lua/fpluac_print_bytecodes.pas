unit fpluac_print_bytecodes;
(*
** print bytecodes
** See Copyright Notice in fp_lua.pas
*)

{$i defines.inc}
interface

uses
  fplua_common, fplua_types;

//static void PrintFunction(const Proto* f, int full);
procedure PrintFunction(const f: PProto; const full: Boolean);

implementation

uses
  {$ifdef LUA_DEBUG}fplua_debug,{$endif}
  SysUtils, fplua_sysutils,
  lobject, lctype, ldebug, lopcodes;

//#define VOID(p)       ((const void*)(p))

procedure print(const msg: String);
begin
  {$ifdef LUA_DEBUG}
  debug_out(msg);
  {$else}
  Write(msg);
  {$endif}
end;

procedure println(const msg: String = '');
begin
  {$ifdef LUA_DEBUG}
  debug_outln(msg);
  {$else}
  Writeln(msg);
  {$endif}
end;

procedure printf(const f: string; const arg: array of const);
begin
  {$ifdef LUA_DEBUG}
  debug_out(f,arg);
  {$else}
  Write(Format(f, arg));
  {$endif}
end;

//static void PrintString(const TString* ts)
procedure PrintString(const ts: PTString);
var
  s: PChar;
  i, n: SizeUInt;
  c: Char;
begin
 s := getstr(ts);
 n := tsslen(ts);
 //printf("%c",'"');
 print('"');
 for i := 0 to n-1 do
 begin
  c := s[i];
  case (c) of
   '"':  print('\"');
   '\': print('\\');
   ESC_a: print('\a');
   ESC_b: print('\b');
   ESC_f: print('\f');
   ESC_n: print('\n');
   ESC_r: print('\r');
   ESC_t: print('\t');
   ESC_v: print('\v');
   else
     if lisprint(ord(c)) then
       print(c)
     else
       printf('\%.3d',[ord(c)]);
  end;
 end;
 //printf("%c",'"');
 print('"');
end;

//static void PrintConstant(const Proto* f, int i)
procedure PrintConstant(const f: PProto; const i: Integer);
var
  o: PTValue;
  buff_: String;
  buff: PChar;
begin
 o := @f^.k[i];
 case (ttype(o)) of
  LUA_TNIL:
    print('nil');
  LUA_TBOOLEAN: begin
    if bvalue(o) then
      print('true')
    else
      print('false');
  end;
  LUA_TNUMFLT:
  begin
    //char buff[100];
    buff_ :=  Format(LUA_NUMBER_FMT, [fltvalue(o)]);
    print(buff_);
    buff := PChar(buff_);
    if (buff[strspn(buff,'-0123456789')] = #0) then
      print('.0');
  end;
  LUA_TNUMINT:
    printf(LUA_INTEGER_FMT, [ivalue(o)]);
  LUA_TSHRSTR, LUA_TLNGSTR:
    PrintString(tsvalue(o));
  else                              //* cannot happen */
    printf('? type=%d',[ttype(o)]);
 end;
end;

//static void PrintCode(const Proto* f)
procedure PrintCode(const f: PProto);
var
  code: PInstruction;
  pc, n: Integer;
  i: Instruction;
  o: OpCode;
  a, b, c,
  ax, bx, sbx, line: Integer;

  //#define UPVALNAME(x) ((f->upvalues[x].name) ? getstr(f->upvalues[x].name) : "-")
  function UPVALNAME(const x: Integer): String;
  begin
    if (f^.upvalues[x].name <> nil) then
      Result := getstr(f^.upvalues[x].name)
    else Result := '-';
  end;

  //#define MYK(x)        (-1-(x))
  function MYK(const x: Integer): Integer;
  begin
    Result := -1-x;
  end;

begin
 code := f^.code;
 n := f^.sizecode;
 pc := 0;
 while pc < n do
 begin
  i := code[pc];
  o := GET_OPCODE(i);
  a := GETARG_A(i);
  b := GETARG_B(i);
  c := GETARG_C(i);
  ax := GETARG_Ax(i);
  bx := GETARG_Bx(i);
  sbx := GETARG_sBx(i);
  line := getfuncline(f,pc);
  printf(ESC_t+'%d'+ESC_t, [pc+1]);
  if (line>0) then
    printf('[%d]'+ESC_t, [line])
  else print('[-]'+ESC_t);
  printf('%-9s'+ESC_t, [luaP_opnames[ord(o)]]);
  case (getOpMode(o)) of
    iABC: begin
      printf('%d',[a]);
      if (getBMode(o)<>OpArgN) then
      begin
        if ISK(b) then
          printf(' %d', [MYK(INDEXK(b))])
        else
          printf(' %d', [b]);
      end;
      if (getCMode(o)<>OpArgN) then
      begin
        if ISK(c) then
          printf(' %d', [MYK(INDEXK(c))])
        else
          printf(' %d', [c]);
      end;
    end;
    iABx: begin
      printf('%d',[a]);
      if (getBMode(o)=OpArgK) then
        printf(' %d',[MYK(bx)]);
      if (getBMode(o)=OpArgU) then
        printf(' %d',[bx]);
    end;
    iAsBx:
      printf('%d %d',[a,sbx]);
    iAx:
      printf('%d',[MYK(ax)]);
  end;
  case (o) of
    OP_LOADK: begin
      print(ESC_t+'; ');
      PrintConstant(f, bx);
    end;
    OP_GETUPVAL,
    OP_SETUPVAL:
      printf(ESC_t+'; %s',[UPVALNAME(b)]);
    OP_GETTABUP: begin
      printf(ESC_t+'; %s',[UPVALNAME(b)]);
      if (ISK(c)) then
      begin
        print(' ');
        PrintConstant(f, INDEXK(c));
      end;
    end;
    OP_SETTABUP: begin
      printf(ESC_t+'; %s',[UPVALNAME(a)]);
      if (ISK(b)) then
      begin
        print(' ');
        PrintConstant(f,INDEXK(b));
      end;
      if (ISK(c)) then
      begin
        print(' ');
        PrintConstant(f,INDEXK(c));
      end;
    end;
    OP_GETTABLE,
    OP_SELF: begin
      if (ISK(c)) then
      begin
        print(ESC_t+'; ');
        PrintConstant(f,INDEXK(c));
      end;
    end;
    OP_SETTABLE,
    OP_ADD,
    OP_SUB,
    OP_MUL,
    OP_MOD,
    OP_POW,
    OP_DIV,
    OP_IDIV,
    OP_BAND,
    OP_BOR,
    OP_BXOR,
    OP_SHL,
    OP_SHR,
    OP_EQ,
    OP_LT,
    OP_LE: begin
      if ISK(b) or ISK(c) then
      begin
        print(ESC_t+'; ');
        if (ISK(b)) then
          PrintConstant(f,INDEXK(b))
        else print('-');
        print(' ');
        if (ISK(c)) then
          PrintConstant(f,INDEXK(c))
        else print('-');
      end
    end;
    OP_JMP,
    OP_FORLOOP,
    OP_FORPREP,
    OP_TFORLOOP:
      printf(ESC_t+'; to %d', [sbx+pc+2]);
    OP_CLOSURE:
      printf(ESC_t+'; %p',[Pointer(f^.p[bx])]);
    OP_SETLIST: begin
      if (c=0) then
      begin
        inc(pc);
        printf(ESC_t+'; %d',[code[pc]]);
      end
      else printf(ESC_t+'; %d', [c]);
    end;
    OP_EXTRAARG: begin
      print(ESC_t+'; ');
      PrintConstant(f, ax);
    end;
  end;
  printLn;
  inc(pc);
 end;
end;

//#define SS(x) ((x==1)?"":"s")
function SS(const x: Integer): String;
begin
  if x = 1 then Result := ''
  else Result := 's';
end;

//#define S(x)  (int)(x),SS(x)

//static void PrintHeader(const Proto* f)
procedure PrintHeader(const f: PProto);
var
  s: PChar;
  tmp: String;
begin
 if f^.source <> nil then
   s := getstr(f^.source)
 else s := '=?';
 if (s^='@') or (s^='=') then
   inc(s)
 else if (s^=LUA_SIGNATURE[0]) then
   s := '(bstring)'
 else
   s := '(string)';
 if (f^.linedefined=0) then
   tmp := 'main' else tmp := 'function';
 printLn();
 printf('%s <%s:%d,%d> (%d instruction%s at %p)',
        [tmp, s, f^.linedefined, f^.lastlinedefined,
        f^.sizecode,SS(f^.sizecode),Pointer(f)]);
 printLn();
 if f^.is_vararg <> 0 then
   tmp := '+' else tmp := '';
 printf('%d%s param%s, %d slot%s, %d upvalue%s, ',
        [f^.numparams, tmp, SS(f^.numparams),
        f^.maxstacksize, SS(f^.maxstacksize),
        f^.sizeupvalues, SS(f^.sizeupvalues)]);
 printf('%d local%s, %d constant%s, %d function%s',
        [f^.sizelocvars, SS(f^.sizelocvars),
        f^.sizek, SS(f^.sizek),
        f^.sizep, SS(f^.sizep)]);
 printLn();
end;

//static void PrintDebug(const Proto* f)
procedure PrintDebug(const f: PProto);
var
  i, n: Integer;

  function UPVALNAME(const x: Integer): String;
  begin
    if (f^.upvalues[x].name <> nil) then
      Result := getstr(f^.upvalues[x].name)
    else Result := '-';
  end;

begin
  n := f^.sizek;
  printf('constants (%d) for %p:',[n,Pointer(f)]);
  printLn();
  for i := 0 to n-1 do
  begin
    printf(ESC_t+'%d'+ESC_t,[i+1]);
    PrintConstant(f,i);
    printLn();
  end;
  n := f^.sizelocvars;
  printf('locals (%d) for %p:',[n,Pointer(f)]);
  printLn();
  for i := 0 to n-1 do
  begin
    printf(ESC_t+'%d'+ESC_t+'%s'+ESC_t+'%d'+ESC_t+'%d',
          [i, getstr(f^.locvars[i].varname), f^.locvars[i].startpc+1, f^.locvars[i].endpc+1]);
    printLn();
  end;
  n := f^.sizeupvalues;
  printf('upvalues (%d) for %p:',[n,Pointer(f)]);
  println();
  for i := 0 to n-1 do
  begin
    printf(ESC_t+'%d'+ESC_t+'%s'+ESC_t+'%d'+ESC_t+'%d',
          [i, UPVALNAME(i), f^.upvalues[i].instack, f^.upvalues[i].idx]);
    printLn();
  end;
end;

//static void PrintFunction(const Proto* f, int full)
procedure PrintFunction(const f: PProto; const full: Boolean);
var
  i, n: Integer;
begin
 n := f^.sizep;
 PrintHeader(f);
 PrintCode(f);
 if (full) then PrintDebug(f);
 for i := 0 to n-1 do PrintFunction(f^.p[i], full);
end;

end.

