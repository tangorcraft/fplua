program fpluac;
(*
** Free pascal implementation of Lua stand-alone interpreter
** See Copyright Notice in fp_lua.pas
*)

{$i fp_lua/defines.inc}
{$apptype console}

uses
  {$ifdef MSWINDOWS}
  //Windows,
  {$endif}
  {$ifdef LUA_DEBUG}fplua_debug,{$endif}
  SysUtils, fplua_common, fplua_types, fp_lua, fpluac_print_bytecodes, lauxlib, lobject,
  lstate, lundump, lctype, fplua_sysutils;


//#define luaU_print    PrintFunction
procedure luaU_print(const f: PProto; const full: Boolean);
begin
  PrintFunction(f, full);
end;

const
  PROGNAME_  =  'luac';             //* default program name */
  OUTPUT_    =  PROGNAME_ + '.out'; //* default output file */

var
  listing: Integer = 0;          //* list bytecodes? */
  dumping: Boolean = True;       //* dump bytecodes? */
  stripping: Boolean = False;    //* strip debug information? */
  //OutputDef: String = OUTPUT_; //* default output file name */
  output: String = OUTPUT_;      //* actual output file name */
  progname: String = PROGNAME_;  //* actual program name */

const
  EXIT_SUCCESS = 0;
  EXIT_FAILURE = 1;

procedure fprintf(var F: Text; const fmt: string; const arg: array of const);
begin
  Write(F, Format(fmt, arg));
end;

procedure fprintfln(var F: Text; const fmt: string; const arg: array of const);
begin
  WriteLn(F, Format(fmt, arg));
end;

procedure printfln(const fmt: string; const arg: array of const);
begin
  WriteLn(Format(fmt, arg));
end;

//static void fatal(const char* message)
procedure fatal(const message: String);
begin
  fprintfln(stderr,'%s: %s',[progname,message]);
  Halt(EXIT_FAILURE);
end;

//static void cannot(const char* what)
procedure cannot(const what: String);
begin
  fprintfln(stderr,'%s: cannot %s %s: %s', [progname,what,output,strerror(errno)]);
  Halt(EXIT_FAILURE);
end;

//static void usage(const char* message)
procedure usage(const message: String);
begin
  if (message[1]='-') then
    fprintfln(stderr,'%s: unrecognized option "%s"',[progname,message])
  else
    fprintfln(stderr,'%s: %s',[progname,message]);
  fprintfln(stderr,
    'usage: %s [options] [filenames]'+ESC_n+
    'Available options are:'+ESC_n+
    '  -l       list (use -l -l for full listing)'+ESC_n+
    '  -o name  output to file "name" (default is "%s")'+ESC_n+
    '  -p       parse only'+ESC_n+
    '  -s       strip debug information'+ESC_n+
    '  -v       show version information'+ESC_n+
    '  --       stop handling options'+ESC_n+
    '  -        stop handling options and process stdin'
    ,[progname,Output]);
  Halt(EXIT_FAILURE);
end;

//#define IS(s) (strcmp(argv[i],s)==0)

//static int doargs(int argc, char* argv[])
function doargs(const argv: PPChar): Integer;
var
  i, version: Integer;
  argc: Integer;
begin
  version := 0;
  argc := ParamCount + 1;
  if (ParamStr(0)<>'') then
    progname := ParamStr(0);
  i := 1;
  while i < argc do
  begin
    if ( ParamStr(i)[1]<>'-') then        //* end of options; keep it */
      break
    else if (ParamStr(i) = '--') then     //* end of options; skip it */
    begin
      inc(i);
      if (version<>0) then inc(version);
      break;
    end
    else if (ParamStr(i) = '-') then      //* end of options; use stdin */
      break
    else if (ParamStr(i) = '-l') then     //* list */
      inc(listing)
    else if (ParamStr(i) = '-o') then     //* output file */
    begin
      inc(i);
      output := ParamStr(i);
      if (output = '') or ((output[1] = '-') and (output <> '-')) then
        usage('"-o" needs argument');
      if (ParamStr(i) = '-') then
        output := '';
    end
    else if (ParamStr(i) = '-p') then     //* parse only */
      dumping := False
    else if (ParamStr(i) = '-s') then     //* strip debug information */
      stripping := True
    else if (ParamStr(i) = '-v') then     //* show version */
      inc(version)
    else                                  //* unknown option */
      usage(ParamStr(i));
    inc(i);
  end;
  if (i = argc) and ((listing <> 0) or not dumping) then
  begin
    dumping := False;
    dec(i);
    argv[i] := @Output[1];
  end;
  if (version <> 0) then
  begin
    printfln('%s', [LUA_COPYRIGHT]);
    if version = (argc-1) then
      Halt(EXIT_SUCCESS);
  end;
  Result := i;
end;

const
  FUNCTION_ = '(function()end)();';

//static const char* reader(lua_State *L, void *ud, size_t *size)
function reader(const L: Plua_State; const ud: Pointer; out size: SizeUInt): PChar;
var
  pint: PInteger;
begin
  //UNUSED(L);
  pint := PInteger(ud);
  if pint^ <> 0 then //if ((*(int*)ud)--)
  begin
    dec(pint^);
    size := Length(FUNCTION_);
    Result := FUNCTION_;
  end
  else
  begin
    dec(pint^);
    size := 0;
    Result := Nil;
  end;
end;

//#define toproto(L,i) getproto(L^.top+(i))
function toproto(const L: Plua_State; const i: Integer): PProto;
begin
  Result := getproto(L^.top + i);
end;

//static const Proto* combine(lua_State* L, int n)
function combine(const L: Plua_State; const n: Integer): PProto;
var
  f: PProto;
  i: Integer;
begin
  if (n = 1) then
    Result := toproto(L,-1)
  else
  begin
    i := n;
    if (lua_load(L, @reader, @i, '=(' + PROGNAME_ + ')', Nil) <> LUA_OK) then
      fatal(lua_tostring(L,-1));
    f := toproto(L,-1);
    for i := 0 to n-1 do
    begin
      f^.p[i] := toproto(L, i-n-1);
      if (f^.p[i]^.sizeupvalues > 0) then
        f^.p[i]^.upvalues[0].instack := 0;
    end;
    f^.sizelineinfo := 0;
    Result := f;
  end;
end;

//static int writer(lua_State* L, const void* p, size_t size, void* u)
function writer(const L: Plua_State; const p: Pointer; const size: SizeUInt; const u: Pointer): Integer;
begin
  //UNUSED(L);
  if (fWrite(pFile(u),p,size) <> size) and (size <> 0) then
    Result := 1
  else Result := 0;
end;

//static int pmain(lua_State* L)
function pmain(const L: Plua_State): Integer;
var
  argc: Integer;
  argv: PPChar;
  f: PProto;
  i: Integer;
  filename: PChar;
  D: pFile;
begin
  argc := lua_tointeger(L,1);
  argv := lua_touserdata(L,2);
  if (not lua_checkstack(L,argc)) then
    fatal('too many input files');
  for i := 0 to argc-1 do
  begin
    if strcomp(argv[i], '-')=0 then
      filename := Nil
    else filename := argv[i];
    if (luaL_loadfile(L,filename) <> LUA_OK) then
      fatal(lua_tostring(L,-1));
  end;
  f := combine(L, argc);
  if (listing <> 0) then
    luaU_print(f,listing>1);
  if (dumping) then
  begin
    if (output = '') then
      D := pStdOut(True)
    else D := fopen(PChar(output),'wb');
    if (D=Nil) then
      cannot('open');
    lua_lock(L);
    luaU_dump(L, f, @writer, D, stripping);
    lua_unlock(L);
    if (ferror(D) <> 0) then cannot('write');
    if (fclose(D) <> 0) then cannot('close');
  end;
  Result := 0;
end;


var
  i: Integer;
  L: Plua_State;
  // since program going to change these, it need a full copy
  // to not mess with variables in FPC System unit
  argc: Integer;
  argv: PPChar;
  argstr: array of string;
  argv_: array of PChar;

begin
  { create C-style argc argv }
  SetLength(argstr, ParamCount+1);
  SetLength(argv_, ParamCount+2);
  for argc := 0 to ParamCount do
  begin
    argstr[argc] := ParamStr(argc);
    argv_[argc] := PChar(argstr[argc]);
  end;
  argc := ParamCount + 1;
  argv_[argc] := nil;
  argv := @argv_[0];

  i := doargs(argv);
  dec(argc,i);
  inc(argv,i);
  if (argc<=0) then
    usage('no input files given');
  L := luaL_newstate();
  if (L=Nil) then
    fatal('cannot create state: not enough memory');
  lua_pushcfunction(L, @pmain);
  lua_pushinteger(L, argc);
  lua_pushlightuserdata(L, argv);
  if (lua_pcall(L,2,0,0)<>LUA_OK) then
    fatal(lua_tostring(L,-1));
  lua_close(L);
  ExitCode := EXIT_SUCCESS;

  SetLength(argv_, 0);
  for argc := 0 to ParamCount do
    argstr[argc] := '';
  SetLength(argstr, 0);
  {$ifdef LUA_DEBUG}
  writeln(StdErr,'Debug: execution finished, press <Enter> to continue');
  readln;
  {$endif}
end.

