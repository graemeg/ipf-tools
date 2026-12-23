program TestRunner;

uses
  SysUtils, blaise.testing, blaise.testing.runner.text, TestLexer, TestOutBuffer, TestGDict, TestCell, TestNls, TestDocument;

begin
  RegisterTest(TTestLexer);
  RegisterTest(TTestOutBuffer);
  RegisterTest(TTestGDict);
  RegisterTest(TTestCell);
  RegisterTest(TTestNls);
  RegisterTest(TTestDocument);
  Halt(RunAll());
end.
