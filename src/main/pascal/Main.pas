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
  if not TCompiler.WipfcEnvironmentSet() then
  begin
    C.PrintBanner();
    WriteLn('The ''WIPFC'' environment variable needs to be set. ');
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
