program TestRunner;

uses
  SysUtils, blaise.testing, blaise.testing.runner.text, TestLexer;

begin
  RegisterTest(TTestLexer);
  Halt(RunAll());
end.
