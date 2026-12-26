unit fplua_sysutils;
(*
** OS specific untility functions (file I/O, etc)
** See Copyright Notice in fp_lua.pas
*)
{$i defines.inc}

interface

uses
  {$ifdef MSWINDOWS}Windows,{$endif}
  fplua_common, fplua_types;

const
  BUFSIZ = 8192;
  EOF = -1;

  TMP_MAX = $FFFFF;

  {$ifdef MSWINDOWS}
  SEEK_SET = FILE_BEGIN;
  SEEK_CUR = FILE_CURRENT;
  SEEK_END = FILE_END;

  _IONBF = 0; // no buff
  _IOFBF = 1; // full buff
  _IOLBF = 2; // line buff
  {$endif}

type
  Tchar_set = set of AnsiChar;

procedure memcpy(const dest, source: Pointer; const count: SizeUInt); inline;
function memcmp(const p1, p2: Pointer; const count: SizeInt): boolean; inline;
function strpbrk(const dest: PChar; const breakset: PChar): PChar;
function strpbrk(const dest: PChar; const breakset: Tchar_set): PChar;
function strspn(const str1, str2: PChar): SizeUInt;
function strspn(const str1: PChar; const str2_set: Tchar_set): SizeUInt;
function strchr(const str: PChar; const c: Char): Boolean;
function strerror(const err: integer): PChar;
function errno: Integer;

function lua_stdin_is_tty(): Boolean;

type
  fplua_Handle_Type = ShortInt;
  fplua_FileRec = record
    h: THandle;
    htype: fplua_Handle_Type;
    flags: Byte;
    size: Word;
    // index of first unread byte in read buffer or first free byte in write buffer
    pCursor: Integer;
    nRead: Integer; // number of unread bytes in buffer
    last_err: Integer;
  end;
  pFile = ^fplua_FileRec;

function pStdIn(const Binary: Boolean = False): pFile;
function pStdOut(const Binary: Boolean = False): pFile;
function pStdErr(const Binary: Boolean = False): pFile;

function getc(const f: pFile): Integer;
function ungetc(const ch: Integer; const f: pFile): Integer;
function setvbuf(const f: pFile; const buff: Pointer; const mode: Integer;
  const size: SizeUInt): Integer;
function fflush(const f: pFile): Integer;
function fEof(const f: pFile): Boolean;
function fRead(const f: pFile; Buf: Pointer; count: Integer): Integer;
function fWrite(const f: pFile; Buf: Pointer; count: Integer): Integer;
function fPrintf(const f: pFile; const fmt: string; const args: array of const): Integer;
function fopen(const fn: PChar; mode: PChar): pFile;
function freopen(const fn, mode: PChar; var f: pFile): pFile;
function fseek64(const f: pFile; offset: Int64; const whence: Integer): Integer;
function ftell64(const f: pFile): Int64;
function fclose(var f: pFile): Integer;
function ferror(const f: pFile): Integer;
procedure clearerr(const f: pFile);

function fgets(s: PChar; count: Integer; const stream: pFile): PChar;

function tmpfile(): pFile;

implementation

uses
  {$ifdef UNIX}unistd,{$endif}
  SysUtils, lctype;

procedure memcpy(const dest, source: Pointer; const count: SizeUInt);
begin
  Move(source^, dest^, count);
end;

function memcmp(const p1, p2: Pointer; const count: SizeInt): boolean;
begin
  Result := CompareByte(p1^, p2^, count) = 0;
end;

{$ifdef FPC_HAS_FEATURE_THREADING}
ThreadVar
{$else FPC_HAS_FEATURE_THREADING}
Var
{$endif FPC_HAS_FEATURE_THREADING}
  last_error: String;
  fpStdIn, fpStdOut, fpStdErr: pFile;

function strpbrk(const dest: PChar; const breakset: PChar): PChar;
begin
  Result := dest;
  while Result^ <> #0 do
  begin
    if strscan(breakset, Result^) <> nil then
      Exit;
    inc(Result);
  end;
  Result := nil;
end;

function strpbrk(const dest: PChar; const breakset: Tchar_set): PChar;
begin
  Result := dest;
  while Result^ <> #0 do
  begin
    if Result^ in breakset then
      Exit;
    inc(Result);
  end;
  Result := nil;
end;

function strspn(const str1, str2: PChar): SizeUInt;
begin
  Result := 0;
  while str1[Result] <> #0 do
  begin
    if StrScan(str2, str1[Result]) = nil then
      Exit;
    inc(Result);
  end;
end;

function strspn(const str1: PChar; const str2_set: Tchar_set): SizeUInt;
begin
  Result := 0;
  while str1[Result] <> #0 do
  begin
    if not (str1[Result] in str2_set) then
      Exit;
    inc(Result);
  end;
end;

function strchr(const str: PChar; const c: Char): Boolean;
begin
  Result := strscan(str, c) <> nil;
end;

function strerror(const err: integer): PChar;
begin
  last_error := SysErrorMessage(err) + #0;
  Result := @last_error[1];
end;

function errno: Integer;
begin
  Result := GetLastOSError;
end;

//#if !defined(lua_stdin_is_tty)  /* { */

//#if defined(LUA_USE_POSIX)      /* { */

//#include <unistd.h>
//#define lua_stdin_is_tty()      isatty(0)

//#elif defined(LUA_USE_WINDOWS)  /* }{ */

//#include <io.h>
//#include <windows.h>

//#define lua_stdin_is_tty()      _isatty(_fileno(stdin))

//#else                           /* }{ */

(* ISO C definition *)
//#define lua_stdin_is_tty()      1  /* assume stdin is a tty */

//#endif                          /* } */

//#endif                          /* } */
function lua_stdin_is_tty(): Boolean;
{$IFDEF MSWINDOWS}
var
  mode: DWORD;
{$ENDIF}
begin
  {$IF DEFINED(MSWINDOWS)}
  Result := (GetFileType(StdInputHandle) = FILE_TYPE_CHAR) and GetConsoleMode(StdInputHandle, mode);
  {$ELSEIF DEFINED(UNIX)}
  Result := isatty(STDIN_FILENO) <> 0;
  {$ELSE}
  Result := True; //* assume stdin is a tty */
  {$ENDIF}
end;

const
  ht_invalid = 0;
  ht_file = 1;
  ht_console = 2;
  ht_pipe = 3;
  ht_socket = 4;
  ht_unk = -1;
  pFile_MODE_BINARY = $01;
  pFile_MODE_APPEND = $02;
  pFile_STD_HANDLE  = $04;
  pFile_AT_EOF      = $08;
  pFile_CAN_READ    = $10;
  pFile_CAN_WRITE   = $20;
//  pFile_CAN_SEEK    = $40;
  pFile_TEMP_FILE   = $80;
  // flags for pFile_handle_open
  pFile_OPEN_CREATE = $0100;
  pFile_OPEN_CLEAR  = $0200;

  FILE_BUFF_MIN = 8;
  FILE_BUFF_DEFAULT = 128;

function new_pfile(buff_size: Word): pFile;
begin
  if buff_size < FILE_BUFF_MIN then
    buff_size := FILE_BUFF_MIN
  else if (buff_size and 7) <> 0 then // not evenly divisible by 8
    buff_size := (buff_size and $FFF8) + 8;
  Result := GetMem(sizeof(fplua_FileRec) + buff_size);
  Result^.h := THandle(-1);
  Result^.size := buff_size;
  Result^.htype := ht_invalid;
  Result^.last_err := 0;
  Result^.pCursor := 0;
  Result^.nRead := 0;
end;

procedure free_pfile(const f: pFile);
begin
  Freemem(f, sizeof(fplua_FileRec) + f^.size);
end;

procedure pfile_set_at_eof(var f: fplua_FileRec; const at_eof: Boolean);
begin
  if at_eof then
    f.flags := f.flags or pFile_AT_EOF
  else
    f.flags := f.flags and not pFile_AT_EOF;
end;

function pfile_is_at_eof(var f: fplua_FileRec): Boolean;
begin
  Result := (f.flags and pFile_AT_EOF) <> 0;
end;

function pfile_buff_read(var f: fplua_FileRec; var dest: Pointer; var count: Integer): Integer;
var
  buff: PByte;
  n: Integer;
begin
  Result := 0;
  n := f.nRead;
  if n > count then
    n := count;
  if n > 0 then // have something to read
  begin
    buff := PByte(@f) + sizeof(fplua_FileRec) + f.pCursor;
    memcpy(dest, buff, n);
    inc(Result, n);
    dec(count, n);
    inc(dest, n);
    dec(f.nRead, n);
    if f.nRead > 0 then
      inc(f.pCursor, n)
    else
      f.pCursor := 0;
  end;
end;

procedure pfile_buff_read_char(var f: fplua_FileRec; var dest: Char);
var
  buff: Pointer;
  n: Integer;
begin
  buff := @dest;
  n := sizeof(char);
  pfile_buff_read(f, buff, n);
end;

procedure pfile_buff_flush(const f: pFile);
var
  buff: Pointer;
  {$ifdef MSWINDOWS}
  nw: DWORD;
  {$endif}
begin
  if (f^.nRead = 0) and (f^.pCursor > 0) then
  begin  // buffer has unwritten data
    buff := Pointer(f) + sizeof(fplua_FileRec);

    {$ifdef MSWINDOWS}
    if (f^.last_err <> 0) then
      Exit;
    while f^.pCursor > 0 do
    begin
      if WriteFile(f^.h, buff^, f^.pCursor, nw, nil) then
      begin
        if nw = f^.pCursor then Break
        else
        begin
          dec(f^.pCursor, nw);
          inc(buff, nw);
          { continue loop, until remaining data is written or error }
        end;
      end
      else
      begin
        f^.last_err := GetLastError();
        Break;
      end;
    end;
    {$endif}
  end;
  f^.nRead := 0;
  f^.pCursor := 0;
end;

function pfile_buff_can_read(const f: pFile; const wait_for_data: Boolean): Boolean;
var
  buff: Pointer;
{$ifdef MSWINDOWS}
  nr: DWORD;
{$endif}
begin
  Result := f^.nRead > 0;
  if Result or (fEof(f) and not wait_for_data) then
    Exit;
  pfile_buff_flush(f);
  buff := Pointer(f) + sizeof(fplua_FileRec);

  {$ifdef MSWINDOWS}
  if (f^.last_err <> 0) then
    Exit;
  if ReadFile(f^.h, buff^, f^.size, nr, nil) then
  begin
    if nr > 0 then
      f^.nRead := nr
    else // readfile return true but bytes read = 0 means EOF
      pfile_set_at_eof(f^, True);
  end
  else
    f^.last_err := GetLastError();
  {$endif}

  Result := f^.nRead > 0;
end;

function pfile_buff_write(const f: pFile; var data: Pointer; var count: Integer): Integer;
var
  buff: Pointer;
  n: Integer;
begin
  if (f^.nRead > 0) or (f^.pCursor = f^.size) then
    pfile_buff_flush(f);

  Result := 0;
  n := f^.size - f^.pCursor;
  if n > count then
    n := count;
  if n > 0 then
  begin
    buff := Pointer(f) + sizeof(fplua_FileRec) + f^.pCursor;
    memcpy(buff, data, n);
    inc(Result, n);
    inc(data, n);
    dec(count, n);
    inc(f^.pCursor, n);
  end;
end;

function HandleType(const h: THandle): fplua_Handle_Type;
begin
  {$ifdef MSWINDOWS}
  case GetFileType(h) of
    FILE_TYPE_UNKNOWN: begin
      if GetLastError = NO_ERROR then
        Exit(ht_unk)
      else
        Exit(ht_invalid);
    end;
    FILE_TYPE_DISK: Exit(ht_file);
    FILE_TYPE_CHAR: Exit(ht_console);
    FILE_TYPE_PIPE: Exit(ht_pipe);
  end;
  {$endif}
  Result := ht_invalid;
end;

function pfile_handle_open(const fname: PChar; const flags: Cardinal): pFile;
var
  h: THandle;
  {$ifdef MSWINDOWS}
  access, dispo, attr, share: DWORD;
  {$endif}
begin
  {$ifdef MSWINDOWS}
  access := 0;

  if (flags and pFile_CAN_READ) <> 0 then
    access := access or GENERIC_READ;
  if (flags and pFile_CAN_WRITE) <> 0 then
    access := access or GENERIC_WRITE;
  if (flags and pFile_OPEN_CREATE) <> 0 then // can create new file
  begin
    if (flags and pFile_OPEN_CLEAR) <> 0 then // new file overwrite existing
      dispo := CREATE_ALWAYS
    else
      dispo := OPEN_ALWAYS;
  end
  else
    dispo := OPEN_EXISTING;
  attr := FILE_ATTRIBUTE_NORMAL;
  if (flags and pFile_TEMP_FILE) <> 0 then
  begin
    attr := attr or FILE_FLAG_DELETE_ON_CLOSE;
    share := 0;
  end
  else
    share := FILE_SHARE_READ or FILE_SHARE_WRITE;
  h := CreateFile(fname, access, share, nil, dispo, attr, 0);
  if h <> INVALID_HANDLE_VALUE then
  begin
    Result := new_pfile(FILE_BUFF_DEFAULT);
    Result^.h := h;
    Result^.htype := HandleType(h);
    Result^.flags := flags and $FF;
  end
  else
    Result := nil;
  {$endif}
end;

function pStdIn(const Binary: Boolean): pFile;
begin
  if fpStdIn = nil then
  begin
    fpStdIn := new_pfile(FILE_BUFF_DEFAULT);
    fpStdIn^.h := StdInputHandle;
    fpStdIn^.htype := HandleType(fpStdIn^.h);
    fpStdIn^.last_err := 0;
    if Binary then
      fpStdIn^.flags := pFile_STD_HANDLE or pFile_MODE_BINARY
    else fpStdIn^.flags := pFile_STD_HANDLE;
  end;
  Result := fpStdIn;
end;

function pStdOut(const Binary: Boolean): pFile;
begin
  if fpStdOut = nil then
  begin
    fpStdOut := new_pfile(0);
    fpStdOut^.h := StdOutputHandle;
    fpStdOut^.htype := HandleType(fpStdOut^.h);
    fpStdOut^.last_err := 0;
    if Binary then
      fpStdOut^.flags := pFile_STD_HANDLE or pFile_MODE_BINARY
    else fpStdOut^.flags := pFile_STD_HANDLE;
  end;
  Result := fpStdOut;
end;

function pStdErr(const Binary: Boolean): pFile;
begin
  if fpStdErr = nil then
  begin
    fpStdErr := new_pfile(0);
    fpStdErr^.h := StdErrorHandle;
    fpStdErr^.htype := HandleType(fpStdErr^.h);
    fpStdErr^.last_err := 0;
    if Binary then
      fpStdErr^.flags := pFile_STD_HANDLE or pFile_MODE_BINARY
    else fpStdErr^.flags := pFile_STD_HANDLE;
  end;
  Result := @fpStdErr;
end;

{$ifdef MSWINDOWS}
const
  kernel32 = 'kernel32.dll';
  advapi32 = 'advapi32.dll';
function SetFilePointerEx(hFile: HANDLE; liDistanceToMove: TLargeInteger;
  lpNewFilePointer: PLargeInteger; dwMoveMethod: DWORD): BOOL; stdcall; external kernel32 name 'SetFilePointerEx';
{$EXTERNALSYM SetFilePointerEx}
function GetFileSizeEx(hFile: HANDLE; var lpFileSize: TLargeInteger): BOOL; stdcall; external kernel32 name 'GetFileSizeEx';
{$EXTERNALSYM GetFileSizeEx}

function peek_file_eof(var f: fplua_FileRec): Boolean;
var
  curr, size: Int64;
begin
  if SetFilePointerEx(f.h, 0, @curr, FILE_CURRENT) and GetFileSizeEx(f.h, size) then
    Exit (curr >= size);
  f.last_err := GetLastError();
  Result := True;
end;

function peek_console_eof(var f: fplua_FileRec): Boolean;
var
  nr: DWORD;
  ir: INPUT_RECORD;
begin
  while PeekConsoleInput(f.h, ir, 1, nr) do
  begin
    if nr = 0 then
      Exit(True);
    if ir.EventType = KEY_EVENT then
      Exit(False)
    else
      ReadConsoleInput(f.h, ir, 1, nr); // discard non-key events
  end;
  f.last_err := GetLastError();
  Result := True;
end;

function peek_pipe_eof(var f: fplua_FileRec): Boolean;
var
  total: DWORD;
begin
  if PeekNamedPipe(f.h, nil, 0, nil, @total, nil) then
    Exit(total = 0);
  f.last_err := GetLastError();
  Result := True;
end;
{$endif MSWINDOWS}

function setvbuf(const f: pFile; const buff: Pointer; const mode: Integer;
  const size: SizeUInt): Integer;
begin
  // TODO
  Result := 0;
end;

function fflush(const f: pFile): Integer;
begin
  pfile_buff_flush(f);
  Result := f^.last_err;
end;

function fEof(const f: pFile): Boolean;
begin
  if f^.nRead > 0 then
    Exit(False);
  {$ifdef MSWINDOWS}
  case f^.htype of
    ht_file: Result := peek_file_eof(f^);
    ht_console: Result := peek_console_eof(f^);
    ht_pipe: Result := peek_pipe_eof(f^);
    else
      Result := True;
  end;
  {$endif}
  pfile_set_at_eof(f^, Result);
end;

function fRead(const f: pFile; Buf: Pointer; count: Integer): Integer;
begin
  Result := 0;
  while pfile_buff_can_read(f, True) do
  begin
    Result := Result + pfile_buff_read(f^, Buf, count);
    if count = 0 then
      Exit;
  end;
end;

function fWrite(const f: pFile; Buf: Pointer; count: Integer): Integer;
begin
  Result := 0;
  {$ifdef MSWINDOWS}
  if f^.last_err = ERROR_HANDLE_EOF then
    f^.last_err := 0;
  {$endif}
  while f^.last_err = 0 do
  begin
    Result := Result + pfile_buff_write(f, Buf, count);
    if count = 0 then
      Exit;
  end;
end;

function fPrintf(const f: pFile; const fmt: string; const args: array of const): Integer;
const
  cr: char = ESC_r;
var
  s: String;
  i, n: Integer;
begin
  s := Format(fmt, args);
  Result := 0;
  for i := 1 to length(s) do
  begin
    {$ifdef MSWINDOWS} // in text mode convert \n to \r\n when writing
    if ((f^.flags and pFile_MODE_BINARY) = 0) and
       (s[i] = ESC_n) and ((i = 1) or (s[i-1] <> ESC_r)) then
    begin
      if fWrite(f, @cr, sizeof(char)) <> sizeof(char) then
        Exit(-1);
    end;
    {$endif}
    if fWrite(f, @s[i], sizeof(char)) <> sizeof(char) then
      Exit(-1);
    inc(Result);
  end;
end;

function fopen(const fn: PChar; mode: PChar): pFile;
var
  flags: Cardinal;
begin
  if mode = nil then
    exit(nil);
  case mode^ of
    'r','R':begin
      flags := pFile_CAN_READ;
    end;
    'w','W':begin
      flags := pFile_CAN_WRITE or pFile_OPEN_CREATE or pFile_OPEN_CLEAR;
    end;
    'a','A':begin
      flags := pFile_CAN_WRITE or pFile_MODE_APPEND or pFile_OPEN_CREATE;
      // TODO implement append behavior
    end;
    else exit(nil);
  end;
  inc(mode);
  if mode^ = '+' then
  begin
    inc(mode);
    flags := flags or pFile_CAN_READ or pFile_CAN_WRITE;
  end;
  if mode^ = 'b' then
    flags := flags or pFile_MODE_BINARY;

  Result := pfile_handle_open(fn, flags);
end;

function freopen(const fn, mode: PChar; var f: pFile): pFile;
begin
  // TODO in-place reopen; std handle redirects
  fclose(f);
  f := fopen(fn, mode);
  Result := f;
end;

function fseek64(const f: pFile; offset: Int64; const whence: Integer): Integer;
begin
  if whence = SEEK_CUR then // adjust current position depending on buffered data
  begin
    if f^.nRead > 0 then // read buffer not empty
      dec(offset, f^.nRead); // actual position is farther, decrease offset
    // if write buffer not empty actual position will move forward after flush
    // no action needed
  end;
  pfile_buff_flush(f);
  {$ifdef MSWINDOWS}
  if SetFilePointerEx(f^.h, offset, nil, whence) then
    Result := 0
  else
  begin
    f^.last_err := GetLastError();
    Result := f^.last_err;
  end;
  {$else}
  Result := -1;
  {$endif}
end;

function ftell64(const f: pFile): Int64;
begin
  {$ifdef MSWINDOWS}
  if SetFilePointerEx(f^.h, 0, @Result, FILE_CURRENT) then
  begin
    if f^.nRead > 0 then // read buffer not empty
      dec(Result, f^.nRead) // subtract read buffer count from actual position
    else if f^.pCursor > 0 then // write buffer not empty
      inc(Result, f^.pCursor); // add unwritten count to actual position
  end
  else
  begin
    f^.last_err := GetLastError();
    Result := -1;
  end;
  {$else}
  Result := -1;
  {$endif}
end;

function fclose(var f: pFile): Integer;
begin
  pfile_buff_flush(f);
  if f^.last_err = 0 then
    Result := 0
  else
  begin
    {$ifdef MSWINDOWS}
    SetLastError(f^.last_err);
    {$endif}
    Result := EOF;
  end;
  if (f^.flags and pFile_STD_HANDLE) = 0 then
  begin // only close handle when not stdin/out/err handles
    {$ifdef MSWINDOWS}
    if not CloseHandle(f^.h) then
      Result := EOF;
    {$endif}
    free_pfile(f);
  end;
  f := nil;
end;

function ferror(const f: pFile): Integer;
begin
  Result := f^.last_err;
end;

procedure clearerr(const f: pFile);
begin
  pfile_set_at_eof(f^, False);
  f^.last_err := 0;
end;

function ungetc(const ch: Integer; const f: pFile): Integer;
var
  buff: PChar;
  dest: Pointer;
  i: Integer;
begin
  if ch = EOF then Exit(EOF);
  if f^.nRead = 0 then // read buffer is empty
  begin
    if f^.pCursor > 0 then // something is in write buffer
      pfile_buff_flush(f);
    buff := Pointer(f) + sizeof(fplua_FileRec);
  end
  else if (f^.nRead + sizeof(Char)) >= f^.size then
    // read buffer is full
    // should not happen if something was read from buffer before 'ungetc'
    Exit(EOF) // TODO maybe realloc buffer for extra space?
  else
  begin
    if f^.pCursor >= SizeOf(Char) then // there is enough space to step back
    begin
      Dec(f^.pCursor, sizeof(Char));
      buff := Pointer(f) + sizeof(fplua_FileRec) + f^.pCursor;
    end
    else
    begin
      // move data in buffer to make space
      buff := Pointer(f) + sizeof(fplua_FileRec) + f^.pCursor;
      dest := Pointer(buff) + sizeof(Char);
      Move(buff^, dest^, f^.nRead);
    end;
  end;
  buff^ := chr(ch);
  Result := ord(buff^);
  inc(f^.nRead, SizeOf(Char));
  pfile_set_at_eof(f^, False);
end;

function getc(const f: pFile): Integer;
var
  c: Char;
begin
  if pfile_buff_can_read(f, True) then
  begin
    pfile_buff_read_char(f^, c);
    {$ifdef MSWINDOWS}
    if (c = ESC_r) and ((f^.flags and pFile_MODE_BINARY) = 0) then // text mode convert \r\n to \n when reading
    begin
      if pfile_buff_can_read(f, False) then
      begin
        pfile_buff_read_char(f^, c);
        if c <> ESC_n then // no \n after \r?
          Exit(ESC_ri); // put skipped \r into result
        // else \r skipped, go normal route to put \n into result
      end;
      // nothing left to read, so no \n after \r, put \r into result
    end;
    {$endif}
    Result := ord(c);
  end
  else
    Result := EOF;
end;

function fgets(s: PChar; count: Integer; const stream: pFile): PChar;
var
  c: Char;
begin
  Result := s;
  dec(count); // reserve for '\0'
  while (count > 0) and pfile_buff_can_read(stream, True) do
  begin
    pfile_buff_read_char(stream^, c); // must succeed after pfile_buff_can_read returned true
    {$ifdef MSWINDOWS}
    if (c = ESC_r) and ((stream^.flags and pFile_MODE_BINARY) = 0) then // text mode convert \r\n to \n when reading
    begin
      if pfile_buff_can_read(stream, False) then
      begin
        pfile_buff_read_char(stream^, c);
        if c <> ESC_n then // no \n after \r?
        begin
          s^ := ESC_r; // put skipped \r into result
          Inc(s);
          dec(count);
        end;
        // else \r skipped, go normal route to put \n into result
      end;
      // nothing left to read, so no \n after \r, put \r into result
    end;
    {$endif}
    s^ := c;
    Inc(s);
    dec(count);
    if (c = ESC_n) then
      Break;
  end;
  s^ := #0;
  if (stream^.last_err <> 0) or (Result = s) then // error or nothing been read
    Result := Nil;
end;

function tmpfile(): pFile;
var
  tmpI: Integer;
  tmpS: string;
  flags: Cardinal;
begin
  tmpI := -1;
  repeat
    inc(tmpI);
    if tmpI >= TMP_MAX then
      Exit(nil);
    tmpS := Format('fpl%.5x.tmp',[tmpI]);
  until not FileExists(tmpS);
  flags := pFile_CAN_READ or pFile_CAN_WRITE or pFile_MODE_BINARY or pFile_TEMP_FILE
    or pFile_OPEN_CREATE or pFile_OPEN_CLEAR;
  Result := pfile_handle_open(PChar(tmpS), flags);
  if Result = nil then
  begin
    // try creating file in system temp folder
    tmpS := SysUtils.GetTempDir() + tmpS;
    Result := pfile_handle_open(PChar(tmpS), flags);
  end;
end;

initialization
finalization
  if pStdIn <> nil then
    free_pfile(pStdIn);
  if pStdOut <> nil then
    free_pfile(pStdOut);
  if pStdErr <> nil then
    free_pfile(pStdErr);
end.

