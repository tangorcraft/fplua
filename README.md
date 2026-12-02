![Lazarus v4.8](https://img.shields.io/badge/Lazarus-v4.8-blue)
![FPC v3.2.2](https://img.shields.io/badge/FPC-v3.2.2-orange)
[![Donate](https://img.shields.io/badge/Donate-Yoomoney-green)](https://yoomoney.ru/to/410015556739874)

# FP-Lua: Free Pascal implementation of Lua - A Scripting Language

This implementation is based on C code for Lua version 5.3.6, released on 14 Sep 2020:
Lua is free software distributed under the terms of the MIT license, Copyright © 1994-2020 Lua.org, PUC-Rio.

## Work In Progress

* Objectives:
  * While making code for Free Pascal, do not use any features not available in Delphi:
    * Macros;
    * SetJmp/LongJmp;
  * Make code compile with Delphi too;
  * Make LuaVM classes and maybe LCL/VCL components;
  * (Big maybe) Upgrade to latest Lua versions;

* Translating code

## Differnces

While I try to write code as close to C implementation as possible, there is
a lof of differences between C and Pascal, here some important ones:
* `lua_yield` function (macros over 'lua_yieldk') renamed to `lua_yield0` to differentiate from `LUA_YIELD` constant;
* all procedures and functions use default calling conventions, i.e. `lua_CFunction`, `lua_KFunction` etc, are **not** `cdecl`;

# FP-Lua License

Copyright (C) 2026  Ivan Markov (TangorCraft)

Permission is hereby granted, free of charge, to any person obtaining
a copy of this software and associated documentation files (the “Software”),
to deal in the Software without restriction, including without limitation
the rights to use, copy, modify, merge, publish, distribute, sublicense,
and/or sell copies of the Software, and to permit persons to whom
the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included
in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED “AS IS”, WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL
THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

## Support this project

I'm doing this project in free time, while learning about register-based interpreters.
If you find this project interesting or useful, please do star this repository.
Knowing that people are interested in this project give me extra motivation to work on it.
If you want to support me financially, you may do it here:
* [Yoomoney](https://yoomoney.ru/to/410015556739874)

Any amount of help is appreciated and allows me to have more free time to dedicate to study and completing this project.
