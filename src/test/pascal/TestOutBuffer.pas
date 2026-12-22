unit TestOutBuffer;

interface

uses
  SysUtils, blaise.testing, outbuffer, ipfheader;

type
  TTestOutBuffer = class(TTestCase)
  published
    procedure TestPutByteWordDWordLittleEndian;
    procedure TestPutString;
    procedure TestPositionAndSeek;
    procedure TestPatchWord;
    procedure TestHeaderDefaultsAndSize;
    procedure TestHeaderWriteLayout;
    procedure TestExtHeaderWriteLayout;
  end;

implementation

procedure TTestOutBuffer.TestPutByteWordDWordLittleEndian;
var
  B: TOutBuffer;
  S: string;
begin
  B := TOutBuffer.Create;
  B.PutByte($41);
  B.PutWord($1234);
  B.PutDWord($89ABCDEF);
  S := B.ToString();
  AssertEquals(7, Length(S));
  AssertEquals($41, OrdAt(S, 0));
  AssertEquals($34, OrdAt(S, 1));
  AssertEquals($12, OrdAt(S, 2));
  AssertEquals($EF, OrdAt(S, 3));
  AssertEquals($CD, OrdAt(S, 4));
  AssertEquals($AB, OrdAt(S, 5));
  AssertEquals($89, OrdAt(S, 6));
end;

procedure TTestOutBuffer.TestPutString;
var
  B: TOutBuffer;
begin
  B := TOutBuffer.Create;
  B.PutString('HSP');
  AssertEquals('HSP', B.ToString());
  AssertEquals(3, B.Position());
end;

procedure TTestOutBuffer.TestPositionAndSeek;
var
  B: TOutBuffer;
begin
  B := TOutBuffer.Create;
  B.PutByte(1);
  B.PutByte(2);
  B.PutByte(3);
  B.Seek(1);
  AssertEquals(1, B.Position());
  B.PutByte($FF);
  AssertEquals($FF, OrdAt(B.ToString(), 1));
  AssertEquals(3, Length(B.ToString()));
  AssertEquals(3, B.Size());
end;

procedure TTestOutBuffer.TestPatchWord;
var
  B: TOutBuffer;
begin
  B := TOutBuffer.Create;
  B.PutDWord($AABBCCDD);
  B.PatchWord(1, $1122);
  AssertEquals($DD, OrdAt(B.ToString(), 0));
  AssertEquals($22, OrdAt(B.ToString(), 1));
  AssertEquals($11, OrdAt(B.ToString(), 2));
  AssertEquals($AA, OrdAt(B.ToString(), 3));
  AssertEquals(4, B.Position());
end;

procedure TTestOutBuffer.TestHeaderDefaultsAndSize;
var
  H: TIpfHeader;
begin
  H := TIpfHeader.Create;
  AssertEquals(155, H.Size());
  AssertEquals(155, H.HdrSize);
  AssertEquals(2, H.VersionHi);
  AssertEquals(2, H.VersionLo);
  AssertEquals($10, H.Flags);
  AssertEquals(245, H.MaxLocalIndex);
  AssertEquals('H', Chr(H.IdByte(0)));
  AssertEquals('S', Chr(H.IdByte(1)));
  AssertEquals('P', Chr(H.IdByte(2)));
end;

procedure TTestOutBuffer.TestHeaderWriteLayout;
var
  H: TIpfHeader;
  B: TOutBuffer;
  S: string;
begin
  H := TIpfHeader.Create;
  H.TocCount := 7;
  H.TocOffset := $1000;
  H.Title := 'Test Title';
  B := TOutBuffer.Create;
  H.WriteTo(B);
  S := B.ToString();
  AssertEquals(155, Length(S));
  AssertEquals(Ord('H'), OrdAt(S, 0));
  AssertEquals(Ord('S'), OrdAt(S, 1));
  AssertEquals(Ord('P'), OrdAt(S, 2));
  AssertEquals($10, OrdAt(S, 3));
  AssertEquals(155, OrdAt(S, 4) + 256 * OrdAt(S, 5));
  AssertEquals(2, OrdAt(S, 6));
  AssertEquals(2, OrdAt(S, 7));
  AssertEquals(7, OrdAt(S, 8) + 256 * OrdAt(S, 9));
  AssertEquals($00, OrdAt(S, 10));
  AssertEquals($10, OrdAt(S, 11));
  AssertEquals(245, OrdAt(S, 82));
  AssertEquals(Ord('T'), OrdAt(S, 107));
  AssertEquals(Ord('e'), OrdAt(S, 108));
  AssertEquals(0, OrdAt(S, 155 - 48 + 10));
end;

procedure TTestOutBuffer.TestExtHeaderWriteLayout;
var
  H: TIpfExtHeader;
  B: TOutBuffer;
  S: string;
begin
  H := TIpfExtHeader.Create;
  AssertEquals(64, H.Size());
  H.FontCount := 3;
  H.FontOffset := $2000;
  H.GIndexCount := 42;
  B := TOutBuffer.Create;
  H.WriteTo(B);
  S := B.ToString();
  AssertEquals(64, Length(S));
  AssertEquals(3, OrdAt(S, 0));
  AssertEquals($00, OrdAt(S, 2));
  AssertEquals($20, OrdAt(S, 3));
  AssertEquals(42, OrdAt(S, 36));
end;

end.
