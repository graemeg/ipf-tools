{
  infwright — INF/HLP help compiler (Object Pascal port of Open Watcom wipfc)
  SPDX-License-Identifier: Watcom-1.0

  Portions Copyright (c) 2009-2026 The Open Watcom Contributors.  All Rights Reserved.
  Copyright (c) 2026 The infwright contributors.

  This file contains Original Code and/or Modifications of Original Code as
  defined in and that are subject to the Sybase Open Watcom Public License
  version 1.0 (the 'License').  You may not use this file except in compliance
  with the License.  BY USING THIS FILE YOU AGREE TO ALL TERMS AND CONDITIONS OF
  THE LICENSE.  A copy of the License is provided with the Original Code and
  Modifications (see LICENSE-OWPL.txt), and is also available at
  www.sybase.com/developer/opensource.

  The Original Code and all software distributed under the License are
  distributed on an 'AS IS' basis, WITHOUT WARRANTY OF ANY KIND, EITHER EXPRESS
  OR IMPLIED, AND SYBASE AND ALL CONTRIBUTORS HEREBY DISCLAIM ALL SUCH
  WARRANTIES, INCLUDING WITHOUT LIMITATION, ANY WARRANTIES OF MERCHANTABILITY,
  FITNESS FOR A PARTICULAR PURPOSE, QUIET ENJOYMENT OR NON-INFRINGEMENT.  Please
  see the License for the specific language governing rights and limitations
  under the License.

  This file is a translation to Object Pascal (Blaise) of, and was changed
  from, the Open Watcom wipfc C++ sources (bld/wipfc/cpp). Changed 2026.
}

program Main;

uses
  SysUtils, Generics.Collections, compiler;

var
  C: TCompiler;
  Args: TList<string>;
  I: Int;
  Code: Int;

begin
  C := TCompiler.Create();
  if not TCompiler.InfwrightEnvironmentSet() then
  begin
    C.PrintBanner();
    WriteLn('The ''INFWRIGHT'' environment variable needs to be set. ');
    WriteLn('It should contain the name of the directory containing .nls and entity.txt files.');
    Halt(1);
  end;
  Args := TList<string>.Create();
  for I := 1 to ParamCount() do
    Args.Add(ParamStr(I));
  Code := C.ParseCommandLine(Args);
  if Code = 1 then
  begin
    C.PrintUsage();
    Halt(1);
  end
  else if Code = 2 then
  begin
    WriteLn(C.InfoMessage());
    Halt(0);
  end;
  if C.Banner() then
    C.PrintBanner();
  Halt(C.Compile());
end.
