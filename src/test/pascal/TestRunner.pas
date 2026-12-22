program TestRunner;

uses
  SysUtils, blaise.testing, blaise.testing.runner.text;

type
  { Sample test case - replace with your actual tests }
  TSampleTest = class(TTestCase)
  published
    procedure TestExample;
  end;

procedure TSampleTest.TestExample;
begin
  AssertEquals('Sample test', 2, 1 + 1);
end;

begin
  RegisterTest(TSampleTest);
  Halt(RunAll());
end.
