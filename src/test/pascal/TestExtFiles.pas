unit TestExtFiles;

interface

uses
  SysUtils, blaise.testing, extfiles, outbuffer, codepage;

type
  TTestExtFiles = class(TTestCase)
  published
    procedure TestAddFileDeduplicates;
    procedure TestConvertAssignsSortedIndexes;
    procedure TestWriteLengthPrefixed;
    procedure TestWriteEmptyReturnsZero;
    procedure TestWriteTruncatesLongNames;
    procedure TestTooManyFilesRejected;
    procedure TestWriteConvertsWithConverter;
  end;

implementation

procedure TTestExtFiles.TestAddFileDeduplicates;
var
  F: TExternalFiles;
begin
  F := TExternalFiles.Create();
  AssertTrue(F.AddFile('beta.hlp'));
  AssertTrue(F.AddFile('alpha.hlp'));
  AssertTrue(F.AddFile('beta.hlp'));
  AssertEquals(2, F.Size());
end;

procedure TTestExtFiles.TestConvertAssignsSortedIndexes;
var
  F: TExternalFiles;
begin
  F := TExternalFiles.Create();
  F.AddFile('beta.hlp');
  F.AddFile('alpha.hlp');
  F.Convert();
  AssertEquals(0, Int(F.IndexOf('alpha.hlp')));
  AssertEquals(1, Int(F.IndexOf('beta.hlp')));
end;

procedure TTestExtFiles.TestWriteLengthPrefixed;
var
  F: TExternalFiles;
  Buf: TOutBuffer;
  Data: string;
begin
  F := TExternalFiles.Create();
  F.AddFile('beta.hlp');
  F.AddFile('alpha.hlp');
  F.Convert();
  Buf := TOutBuffer.Create();
  AssertEquals(0, Int(F.Write(Buf)));
  Data := Buf.ToString();
  // Sorted: 'alpha.hlp' (10 bytes incl. length) then 'beta.hlp'.
  AssertEquals(10, OrdAt(Data, 0));
  AssertEquals(Ord('a'), OrdAt(Data, 1));
  AssertEquals(9, OrdAt(Data, 10));
  AssertEquals(Ord('b'), OrdAt(Data, 11));
  AssertEquals(19, Length(Data));
  AssertEquals(19, Int(F.ByteLength()));
end;

procedure TTestExtFiles.TestWriteEmptyReturnsZero;
var
  F: TExternalFiles;
  Buf: TOutBuffer;
begin
  F := TExternalFiles.Create();
  Buf := TOutBuffer.Create();
  AssertEquals(0, Int(F.Write(Buf)));
  AssertEquals(0, Buf.Position());
  AssertEquals(0, F.Size());
  AssertEquals(0, Int(F.ByteLength()));
end;

procedure TTestExtFiles.TestWriteTruncatesLongNames;
var
  F: TExternalFiles;
  Buf: TOutBuffer;
  Data: string;
  I: Int;
  LongName: string;
begin
  LongName := '';
  for I := 1 to 300 do
    LongName := LongName + 'x';
  F := TExternalFiles.Create();
  F.AddFile(LongName);
  F.Convert();
  Buf := TOutBuffer.Create();
  F.Write(Buf);
  Data := Buf.ToString();
  AssertEquals(255, OrdAt(Data, 0));
  AssertEquals(255, Length(Data));
end;

procedure TTestExtFiles.TestTooManyFilesRejected;
var
  F: TExternalFiles;
  I: Int;
begin
  F := TExternalFiles.Create();
  for I := 0 to 254 do
    AssertTrue(F.AddFile('file' + IntToStr(I) + '.hlp'));
  AssertTrue(not F.AddFile('one-too-many.hlp'));
  AssertEquals(255, F.Size());
end;

procedure TTestExtFiles.TestWriteConvertsWithConverter;
var
  F: TExternalFiles;
  Buf: TOutBuffer;
  Data: string;
  Cp: TCodePage;
begin
  F := TExternalFiles.Create();
  Cp := CodePageForName('ibm850');
  try
    F.SetConverter(Cp);
    F.AddFile('café.hlp');
    Buf := TOutBuffer.Create();
    try
      F.Write(Buf);
      Data := Buf.ToString();
      AssertEquals(9, OrdAt(Data, 0));  // 8 encoded bytes + 1
      AssertEquals($82, OrdAt(Data, 4));  // é in CP850
    finally
      Buf.Free();
    end;
  finally
    Cp.Free();
  end;
end;

end.
