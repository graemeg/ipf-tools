program TestRunner;

uses
  SysUtils, blaise.testing, blaise.testing.runner.text, TestLexer, TestOutBuffer, TestGDict, TestCell, TestNls, TestDocument, TestBuildWrite, TestCompiler, TestOl, TestSlXmpHide, TestDl, TestParmlCallouts;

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
  RegisterTest(TTestSlXmpHide);
  RegisterTest(TTestDl);
  RegisterTest(TTestParmlCallouts);
  Halt(RunAll());
end.
