unit TestNls;

interface

uses
  SysUtils, blaise.testing, Streams, nls;

type
  TTestNls = class(TTestCase)
  published
    procedure TestDefaultTexts;
    procedure TestEntityCharKnown;
    procedure TestEntityCharUnknownRaises;
    procedure TestTryEntityChar;
    procedure TestLoadNlsFileOverrides;
  end;

implementation

procedure WriteTempFile(const APath, AContent: string);
var
  FileOut: TFileOutputStream;
begin
  FileOut := TFileOutputStream.Create(APath, fmCreate);
  try
    FileOut.Write(Pointer(AContent), Length(AContent));
    FileOut.Flush();
  finally
    FileOut.Free();
  end;
end;

procedure TTestNls.TestDefaultTexts;
var
  N: TNls;
begin
  N := TNls.Create();
  AssertEquals('Note&colon.', N.NoteText());
  AssertEquals('CAUTION&colon.', N.CautionText());
  AssertEquals('Warning&colon.', N.WarningText());
  AssertEquals('Reference', N.ReferenceText());
  AssertEquals('abcdefghijklmnopqrstuvwxyz', N.OLChars());
end;

procedure TTestNls.TestEntityCharKnown;
var
  N: TNls;
begin
  WriteTempFile('wipfc-test-entity.txt', '<&lt.' + #10 + '>&gt.' + #10);
  N := TNls.Create();
  N.LoadEntityFile('wipfc-test-entity.txt');
  AssertEquals('<', N.EntityChar('&lt.'));
  AssertEquals('>', N.EntityChar('&gt.'));
  DeleteFile('wipfc-test-entity.txt');
end;

procedure TTestNls.TestEntityCharUnknownRaises;
var
  N: TNls;
  Raised: Boolean;
begin
  N := TNls.Create();
  Raised := False;
  try
    N.EntityChar('&nosuch.');
  except
    on E: Exception do
      Raised := True;
  end;
  AssertTrue(Raised);
end;

procedure TTestNls.TestTryEntityChar;
var
  N: TNls;
  Ch: string;
begin
  WriteTempFile('wipfc-test-entity.txt', '*&ast.' + #10);
  N := TNls.Create();
  N.LoadEntityFile('wipfc-test-entity.txt');
  AssertTrue(N.TryEntityChar('&ast.', Ch));
  AssertEquals('*', Ch);
  AssertFalse(N.TryEntityChar('&nosuch.', Ch));
  DeleteFile('wipfc-test-entity.txt');
end;

procedure TTestNls.TestLoadNlsFileOverrides;
var
  N: TNls;
begin
  WriteTempFile('wipfc-test.nls', 'Note=CustomNote' + #10 + 'Reference=Ref' + #10);
  N := TNls.Create();
  N.LoadNlsFile('wipfc-test.nls');
  AssertEquals('CustomNote', N.NoteText());
  AssertEquals('Ref', N.ReferenceText());
  AssertEquals('CAUTION&colon.', N.CautionText());
  DeleteFile('wipfc-test.nls');
end;

end.
