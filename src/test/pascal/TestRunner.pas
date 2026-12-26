program TestRunner;

uses
  SysUtils, blaise.testing, blaise.testing.runner.text, TestLexer, TestOutBuffer, TestGDict, TestCell, TestNls, TestDocument, TestBuildWrite, TestCompiler, TestOl, TestSlXmpHide, TestDl, TestParmlCallouts, TestFontColor, TestIndex, TestHdrefFig, TestCtrlDef, TestTable, TestDocProf, TestGNames, TestNt, TestDlHdDdf, TestCeCmd, TestArtwork, TestAcViewport, TestImbed, TestFts, TestExtFiles, TestBitmap, TestHpn, TestHn, TestLink, TestUl, TestCodePage, TestNlsLocale, TestFonts, TestStrings, TestIpfInput, TestFig, TestInf, TestFn;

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
  RegisterTest(TTestFontColor);
  RegisterTest(TTestIndex);
  RegisterTest(TTestHdrefFig);
  RegisterTest(TTestCtrlDef);
  RegisterTest(TTestTable);
  RegisterTest(TTestDocProf);
  RegisterTest(TTestGNames);
  RegisterTest(TTestNt);
  RegisterTest(TTestDlHdDdf);
  RegisterTest(TTestCeCmd);
  RegisterTest(TTestArtwork);
  RegisterTest(TTestAcViewport);
  RegisterTest(TTestImbed);
  RegisterTest(TTestFts);
  RegisterTest(TTestExtFiles);
  RegisterTest(TTestBitmap);
  RegisterTest(TTestHpn);
  RegisterTest(TTestHn);
  RegisterTest(TTestUl);
  RegisterTest(TTestLink);
  RegisterTest(TTestCodePage);
  RegisterTest(TTestNlsLocale);
  RegisterTest(TTestFonts);
  RegisterTest(TTestStrings);
  RegisterTest(TTestIpfInput);
  RegisterTest(TTestFig);
  RegisterTest(TTestInf);
  RegisterTest(TTestFn);
  Halt(RunAll());
end.
