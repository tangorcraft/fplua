![Lazarus v4.8](https://img.shields.io/badge/Lazarus-v4.8-blue)
![FPC v3.2.2](https://img.shields.io/badge/FPC-v3.2.2-orange)
[![Donate](https://img.shields.io/badge/Donate-Boosty-%23F15F2C)](https://boosty.to/tangorcraft/donate)

# FP-Lua: Free Pascal implementation of Lua - A Scripting Language

## Overview

This implementation is based on C code for Lua version 5.3.6, released on 14 Sep 2020:
> Lua is free software distributed under the terms of the MIT license, Copyright © 1994-2020 Lua.org, PUC-Rio.

While translating as close to C implementation as possible, there is
a lof of differences between C and Pascal, here some important ones:
* `lua_yield` function (macros over 'lua_yieldk') renamed to `lua_yield_fn`
to differentiate from `LUA_YIELD` constant (Pascal is case-insensitive);
* `lua_version` function renamed to `lua_version_n`;
* `Boolean` type used instead of `int` where it's applicable;
* all procedures and functions use default calling conventions,
i.e. `lua_CFunction`, `lua_KFunction` etc., are **not** delared as `cdecl`;
  * This also means that libraries loaded with `lloadlib` are expected to be compiled
  with FPC/Delphi for FP-Lua;
  * it may be possible to load libraries compiled for original C implementation of Lua by
  adding `{$calling cdecl}` to `fp_lua/defines.inc`, but it will most likely not work;
* functions with variable argument number (vararg) use `array of const` argument;
* Main porpose of this project is to make Lua virtual machine that can be integrated directly
into Pascal/Delphi program, so integration with C libs or building a dynamic library to link
with another program with this project is not considered;


## Work In Progress

* Objectives:
  * While making code for Free Pascal, do not use any features not available in Delphi:
    * Macros;
    * SetJmp/LongJmp;
  * Make code compile with Delphi too;
  * Make LuaVM classes and maybe LCL/VCL components;
  * (Big maybe) Upgrade to latest Lua versions;

* Translating code
  * TODO libs: `loslib.c lstrlib.c ltablib.c lutf8lib.c`

## Support this project

I'm doing this project in free time, while learning about register-based interpreters.
If you find this project interesting or useful, please do star this repository.
Knowing that people are interested in this project give me extra motivation to work on it.
If you want to support me financially, you may do it here:
* [Boosty](https://boosty.to/tangorcraft/donate)
* [Yoomoney](https://yoomoney.ru/to/410015556739874)

Any amount of help is appreciated and allows me to have more free time to dedicate to study and completing this project.

FP-Lua is free software distributed under the terms of the MIT license, see [LICENSE](LICENSE).
