unit TestNls;

interface

uses
  SysUtils, blaise.testing, Streams, nls, outbuffer;

type
  TTestNls = class(TTestCase)
  published
    procedure TestDefaultTexts;
    procedure TestEntityCharKnown;
    procedure TestEntityCharUnknownRaises;
    procedure TestTryEntityChar;
    procedure TestLoadNlsFileOverrides;
    procedure TestWriteSbcsLayout;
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
  WriteTempFile('infwright-test-entity.txt', '<&lt.' + #10 + '>&gt.' + #10);
  N := TNls.Create();
  N.LoadEntityFile('infwright-test-entity.txt');
  AssertEquals('<', N.EntityChar('&lt.'));
  AssertEquals('>', N.EntityChar('&gt.'));
  DeleteFile('infwright-test-entity.txt');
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
  WriteTempFile('infwright-test-entity.txt', '*&ast.' + #10);
  N := TNls.Create();
  N.LoadEntityFile('infwright-test-entity.txt');
  AssertTrue(N.TryEntityChar('&ast.', Ch));
  AssertEquals('*', Ch);
  AssertFalse(N.TryEntityChar('&nosuch.', Ch));
  DeleteFile('infwright-test-entity.txt');
end;

procedure TTestNls.TestLoadNlsFileOverrides;
var
  N: TNls;
begin
  WriteTempFile('infwright-test.nls', 'Note=CustomNote' + #10 + 'Reference=Ref' + #10);
  N := TNls.Create();
  N.LoadNlsFile('infwright-test.nls');
  AssertEquals('CustomNote', N.NoteText());
  AssertEquals('Ref', N.ReferenceText());
  AssertEquals('CAUTION&colon.', N.CautionText());
  DeleteFile('infwright-test.nls');
end;

procedure TTestNls.TestWriteSbcsLayout;
var
  N: TNls;
  Buf: TOutBuffer;
  Data: string;
  I: Int;
  TextBits: array[0..31] of Byte;
  GraphicBits: array[0..31] of Byte;
begin
  TextBits[0] := $00; TextBits[1] := $00; TextBits[2] := $00;
  TextBits[3] := $00; TextBits[4] := $00; TextBits[5] := $00;
  TextBits[6] := $FF; TextBits[7] := $C0; TextBits[8] := $7F;
  TextBits[9] := $FF; TextBits[10] := $FF; TextBits[11] := $E0;
  TextBits[12] := $7F; TextBits[13] := $FF; TextBits[14] := $FF;
  TextBits[15] := $E0;
  GraphicBits[0] := $7F; GraphicBits[1] := $FF; GraphicBits[2] := $FF;
  GraphicBits[3] := $FF; GraphicBits[16] := $FF; GraphicBits[17] := $FF;
  GraphicBits[18] := $FF; GraphicBits[19] := $FF; GraphicBits[20] := $FF;
  GraphicBits[21] := $FF; GraphicBits[22] := $FF; GraphicBits[23] := $FF;
  GraphicBits[24] := $FF; GraphicBits[25] := $FF; GraphicBits[26] := $FF;
  GraphicBits[27] := $FF; GraphicBits[28] := $FF; GraphicBits[29] := $FF;
  GraphicBits[30] := $FF; GraphicBits[31] := $FF;
  N := TNls.Create();
  Buf := TOutBuffer.Create();
  AssertEquals(0, Int(N.Write(Buf)));
  Data := Buf.ToString();
  AssertEquals(84, Length(Data));
  // CountryDef: size 12, type CONTROL(0), format 0, value 256,
  // country 1, code page 850 (0x0352), reserved 0.
  AssertEquals(12, OrdAt(Data, 0));
  AssertEquals(0, OrdAt(Data, 1));
  AssertEquals(0, OrdAt(Data, 2));
  AssertEquals(0, OrdAt(Data, 3));
  AssertEquals(0, OrdAt(Data, 4));
  AssertEquals(1, OrdAt(Data, 5));
  AssertEquals(1, OrdAt(Data, 6));
  AssertEquals(0, OrdAt(Data, 7));
  AssertEquals(82, OrdAt(Data, 8));
  AssertEquals(3, OrdAt(Data, 9));
  AssertEquals(0, OrdAt(Data, 10));
  AssertEquals(0, OrdAt(Data, 11));
  // SBCS TEXT grammar def at 12: size 36, type TEXT(1), format 0.
  AssertEquals(36, OrdAt(Data, 12));
  AssertEquals(0, OrdAt(Data, 13));
  AssertEquals(1, OrdAt(Data, 14));
  AssertEquals(0, OrdAt(Data, 15));
  for I := 0 to 31 do
    AssertEquals(Ord(TextBits[I]), OrdAt(Data, 16 + I));
  // SBCS GRAPHIC grammar def at 48: size 36, type GRAPHIC(2).
  AssertEquals(36, OrdAt(Data, 48));
  AssertEquals(0, OrdAt(Data, 49));
  AssertEquals(2, OrdAt(Data, 50));
  AssertEquals(0, OrdAt(Data, 51));
  for I := 0 to 31 do
    AssertEquals(Ord(GraphicBits[I]), OrdAt(Data, 52 + I));
end;

end.
