unit TestUnicodeNls;

interface

uses
  SysUtils, blaise.testing, nls, outbuffer;

type
  TTestUnicodeNls = class(TTestCase)
  published
    procedure TestUnicodeNlsSectionShape;
    procedure TestUnicodeTextBits;
    procedure TestCodePageNlsUnchanged;
  end;

implementation

procedure TTestUnicodeNls.TestUnicodeNlsSectionShape;
var
  N: TNls;
  Buf: TOutBuffer;
  Data: string;
begin
  N := TNls.Create();
  N.SetUnicodeMode(True);
  Buf := TOutBuffer.Create();
  AssertEquals(0, Int(N.Write(Buf)));
  Data := Buf.ToString();
  // CountryDef (12) + two SBCS grammar defs (36 each) = 84 bytes,
  // as in code-page mode.
  AssertEquals(84, Length(Data));
  // CountryDef: size 12, type CONTROL(0), format 0, value 256,
  // country 1, code page 65001 (0xFDE9), reserved 0.
  AssertEquals(12, OrdAt(Data, 0));
  AssertEquals(0, OrdAt(Data, 1));
  AssertEquals(0, OrdAt(Data, 2));
  AssertEquals(0, OrdAt(Data, 3));
  AssertEquals(0, OrdAt(Data, 4));
  AssertEquals(1, OrdAt(Data, 5));
  AssertEquals(1, OrdAt(Data, 6));
  AssertEquals(0, OrdAt(Data, 7));
  AssertEquals(233, OrdAt(Data, 8));  // 65001 low byte (0xE9)
  AssertEquals(253, OrdAt(Data, 9));  // 65001 high byte (0xFD)
  AssertEquals(0, OrdAt(Data, 10));
  AssertEquals(0, OrdAt(Data, 11));
  // TEXT grammar def at 12: size 36, type TEXT(1), format 0.
  AssertEquals(36, OrdAt(Data, 12));
  AssertEquals(0, OrdAt(Data, 13));
  AssertEquals(1, OrdAt(Data, 14));
  AssertEquals(0, OrdAt(Data, 15));
  // GRAPHIC grammar def at 48: size 36, type GRAPHIC(2), format 0.
  AssertEquals(36, OrdAt(Data, 48));
  AssertEquals(0, OrdAt(Data, 49));
  AssertEquals(2, OrdAt(Data, 50));
  AssertEquals(0, OrdAt(Data, 51));
end;

procedure TTestUnicodeNls.TestUnicodeTextBits;
var
  N: TNls;
  Buf: TOutBuffer;
  Data: string;
  I: Int;
  TextBits: array[0..31] of Byte;
  GraphicBits: array[0..31] of Byte;
begin
  // TEXT: ASCII alphanumerics (as the SBCS default) plus every byte
  // of a valid multi-byte UTF-8 sequence: $80-$BF and $C2-$F4.
  // Bit layout: byte value v is table byte v div 8, bit 7 - v mod 8.
  TextBits[0] := $00; TextBits[1] := $00; TextBits[2] := $00;
  TextBits[3] := $00; TextBits[4] := $00; TextBits[5] := $00;
  TextBits[6] := $FF; TextBits[7] := $C0;   // 0-9
  TextBits[8] := $7F; TextBits[9] := $FF;   // A-Z
  TextBits[10] := $FF; TextBits[11] := $E0;
  TextBits[12] := $7F; TextBits[13] := $FF; // a-z
  TextBits[14] := $FF; TextBits[15] := $E0;
  for I := 16 to 23 do
    TextBits[I] := $FF;                     // $80-$BF continuation
  TextBits[24] := $3F;                      // $C2-$C7 ($C0/$C1 excluded)
  for I := 25 to 29 do
    TextBits[I] := $FF;                     // $C8-$EF
  TextBits[30] := $F8;                      // $F0-$F4
  TextBits[31] := $00;                      // $F8-$FF excluded
  // GRAPHIC: control characters $01-$1F only.
  GraphicBits[0] := $7F;
  GraphicBits[1] := $FF; GraphicBits[2] := $FF; GraphicBits[3] := $FF;
  N := TNls.Create();
  N.SetUnicodeMode(True);
  Buf := TOutBuffer.Create();
  N.Write(Buf);
  Data := Buf.ToString();
  for I := 0 to 31 do
    AssertEquals(Ord(TextBits[I]), OrdAt(Data, 16 + I));
  for I := 0 to 31 do
    AssertEquals(Ord(GraphicBits[I]), OrdAt(Data, 52 + I));
end;

procedure TTestUnicodeNls.TestCodePageNlsUnchanged;
var
  N: TNls;
  Buf: TOutBuffer;
  Data: string;
  I: Int;
  TextBits: array[0..31] of Byte;
  GraphicBits: array[0..31] of Byte;
begin
  // v2.2 (code-page) mode keeps the SBCS default tables exactly:
  // TEXT is alphanumerics only and GRAPHIC also covers $80-$FF.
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
  AssertEquals(82, OrdAt(Data, 8));  // code page 850 low byte
  AssertEquals(3, OrdAt(Data, 9));   // code page 850 high byte
  for I := 0 to 31 do
    AssertEquals(Ord(TextBits[I]), OrdAt(Data, 16 + I));
  for I := 0 to 31 do
    AssertEquals(Ord(GraphicBits[I]), OrdAt(Data, 52 + I));
end;

end.
