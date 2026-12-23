program TestRunner;

uses
  SysUtils, blaise.testing, blaise.testing.runner.text, TestLexer, TestOutBuffer, TestGDict, TestCell, TestNls, TestDocument, TestBuildWrite, TestCompiler, TestOl;

begin
  RegisterTest(TTestLexer);
  RegisterTest(TTestOutBuffer);
  RegisterTest(TTestGDict);
  RegisterTest(TTestCell);
  RegisterTest(TTestNls);
  RegisterTest(TTestDocument);
  RegisterTest(TTestBuildWrite);
  RegisterTest(TTestCompiler);
  RegisterTest(TTestOl);
  Halt(RunAll());
end.
