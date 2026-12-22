program TestRunner;

uses
  SysUtils, blaise.testing, blaise.testing.runner.text, TestLexer, TestOutBuffer;

begin
  RegisterTest(TTestLexer);
  RegisterTest(TTestOutBuffer);
  Halt(RunAll());
end.
