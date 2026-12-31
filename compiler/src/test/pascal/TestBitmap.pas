unit TestBitmap;

interface

uses
  SysUtils, blaise.testing, bitmap, btmpblk, outbuffer;

type
  TTestBitmap = class(TTestCase)
  private
    function Win32Bmp(AWidth, AHeight, ABpp: Int;
      const APalette: string; const APixels: string): string;
    function Win16Bmp(AWidth, AHeight, ABpp: Int;
      const APalette: string; const APixels: string): string;
    function OS2Bmp(AWidth, AHeight, ABpp, AUsedColors: Int;
      const APalette: string; const APixels: string): string;
    function W16(AValue: Int): string;
    function D32(AValue: Int): string;
  published
    procedure TestBlockCompressesRun;
    procedure TestBlockSizeAndType;
    procedure TestWin32EightBpp;
    procedure TestWin32TwentyFourBpp;
    procedure TestWin16OneBpp;
    procedure TestOS2EightBppUsedColors;
    procedure TestBadSignatureRejected;
    procedure TestUnknownHeaderSizeRejected;
  end;

implementation

function TTestBitmap.W16(AValue: Int): string;
begin
  Result := Chr(AValue and $FF) + Chr((AValue shr 8) and $FF);
end;

function TTestBitmap.D32(AValue: Int): string;
begin
  Result := Chr(AValue and $FF) + Chr((AValue shr 8) and $FF) +
            Chr((AValue shr 16) and $FF) + Chr((AValue shr 24) and $FF);
end;

// Builds a Win32 (BITMAPINFOHEADER) BMP: 14-byte file header,
// 40-byte info header, palette of 4-byte RGBA entries, pixel data.
function TTestBitmap.Win32Bmp(AWidth, AHeight, ABpp: Int;
  const APalette: string; const APixels: string): string;
var
  PaletteSize: Int;
  BitsOffset: Int;
begin
  PaletteSize := Length(APalette);
  BitsOffset := 14 + 40 + PaletteSize;
  Result := 'BM' + D32(BitsOffset + Length(APixels)) + W16(0) + W16(0) +
            D32(BitsOffset) + D32(40) +
            D32(AWidth) + D32(AHeight) + W16(1) + W16(ABpp) +
            D32(0) + D32(Length(APixels)) + D32(0) + D32(0) +
            D32(PaletteSize div 4) + D32(0) +
            APalette + APixels;
end;

// Builds a Win16 (BITMAPCOREHEADER) BMP: 14-byte file header,
// 12-byte info header, palette of 3-byte RGB entries.
function TTestBitmap.Win16Bmp(AWidth, AHeight, ABpp: Int;
  const APalette: string; const APixels: string): string;
var
  BitsOffset: Int;
begin
  BitsOffset := 14 + 12 + Length(APalette);
  Result := 'BM' + D32(BitsOffset + Length(APixels)) + W16(0) + W16(0) +
            D32(BitsOffset) + D32(12) +
            W16(AWidth) + W16(AHeight) + W16(1) + W16(ABpp) +
            APalette + APixels;
end;

// Builds an OS/2 2.x BMP: 14-byte file header, 64-byte info header,
// palette of 4-byte RGBA entries.
function TTestBitmap.OS2Bmp(AWidth, AHeight, ABpp, AUsedColors: Int;
  const APalette: string; const APixels: string): string;
var
  BitsOffset: Int;
begin
  BitsOffset := 14 + 64 + Length(APalette);
  Result := 'BM' + D32(BitsOffset + Length(APixels)) + W16(0) + W16(0) +
            D32(BitsOffset) + D32(64) +
            D32(AWidth) + D32(AHeight) + W16(1) + W16(ABpp) +
            D32(0) + D32(Length(APixels)) + D32(0) + D32(0) +
            D32(AUsedColors) + D32(0) +
            W16(0) + W16(0) + W16(0) + W16(0) +
            D32(0) + D32(0) + D32(0) + D32(0) +
            APalette + APixels;
end;

procedure TTestBitmap.TestBlockCompressesRun;
var
  Block: TBitmapBlock;
  Buf: TOutBuffer;
  Data: string;
begin
  // Input 'AAA': codes 65, 258, TERMINATE at 9 bits MSB-first:
  // 001000001 100000010 100000001 -> [$20,$C0,$A0,$20].
  Block := TBitmapBlock.Create(3, 2);
  AssertEquals(3, Block.Compress('AAA'));
  Buf := TOutBuffer.Create();
  Block.Write(Buf);
  Data := Buf.ToString();
  AssertEquals(5, OrdAt(Data, 0)); // size = data + type byte
  AssertEquals(0, OrdAt(Data, 1));
  AssertEquals(2, OrdAt(Data, 2)); // LZW type
  AssertEquals($20, OrdAt(Data, 3));
  AssertEquals($C0, OrdAt(Data, 4));
  AssertEquals($A0, OrdAt(Data, 5));
  AssertEquals($20, OrdAt(Data, 6));
end;

procedure TTestBitmap.TestBlockSizeAndType;
var
  Block: TBitmapBlock;
begin
  Block := TBitmapBlock.Create(8, 2);
  AssertEquals(8, Block.Compress('ABCDEFGH'));
  // size word + type byte + at least one data byte.
  AssertTrue(Block.TotalSize() >= 2 + 1 + 1);
end;

procedure TTestBitmap.TestWin32EightBpp;
var
  B: TBitmap;
  Buf: TOutBuffer;
  Data: string;
  I: Int;
  Palette: string;
begin
  // 4x2, 8 bpp: bytesPerRow 4, one block of 8 bytes. Palette: 256
  // RGBA entries, entry 0 = red (blue 0, green 0, red 255, 0).
  Palette := Chr(0) + Chr(0) + Chr(255) + Chr(0);
  for I := 1 to 255 do
    Palette := Palette + Chr(0) + Chr(0) + Chr(0) + Chr(0);
  B := TBitmap.CreateFromData(Win32Bmp(4, 2, 8, Palette,
    Chr(0) + Chr(1) + Chr(2) + Chr(3) + Chr(4) + Chr(5) + Chr(6) + Chr(7)));
  AssertEquals(4, B.Width());
  AssertEquals(2, B.Height());
  AssertEquals(8, B.BitsPerPixel());
  Buf := TOutBuffer.Create();
  AssertEquals(0, Int(B.Write(Buf)));
  Data := Buf.ToString();
  AssertEquals(Ord('b'), OrdAt(Data, 0)); // 'BM' -> 'bM'
  AssertEquals(Ord('M'), OrdAt(Data, 1));
  AssertEquals(12, OrdAt(Data, 14) + 256 * OrdAt(Data, 15)); // bmihSize
  AssertEquals(4, OrdAt(Data, 18) + 256 * OrdAt(Data, 19)); // width
  AssertEquals(2, OrdAt(Data, 20) + 256 * OrdAt(Data, 21)); // height
  AssertEquals(8, OrdAt(Data, 24) + 256 * OrdAt(Data, 25)); // bpp
  AssertEquals(0, OrdAt(Data, 26)); // palette entry 0: blue
  AssertEquals(255, OrdAt(Data, 28)); // palette entry 0: red
  // Palette is 256 x 3 bytes after the 26-byte headers; then
  // dataSize dword (794..797) and blockSize word = 8 bytes.
  AssertEquals(8, OrdAt(Data, 798) + 256 * OrdAt(Data, 799));
end;

procedure TTestBitmap.TestWin32TwentyFourBpp;
var
  B: TBitmap;
  Buf: TOutBuffer;
  Data: string;
begin
  // 2x1, 24 bpp: bytesPerRow 8 (6 padded), block = 8 bytes.
  B := TBitmap.CreateFromData(Win32Bmp(2, 1, 24, '',
    Chr(1) + Chr(2) + Chr(3) + Chr(4) + Chr(5) + Chr(6) + Chr(0) + Chr(0)));
  AssertEquals(24, B.BitsPerPixel());
  Buf := TOutBuffer.Create();
  B.Write(Buf);
  Data := Buf.ToString();
  AssertEquals(12, OrdAt(Data, 14) + 256 * OrdAt(Data, 15));
  // No palette: dataSize dword + blockSize word right after 26 bytes.
  AssertEquals(8, OrdAt(Data, 30) + 256 * OrdAt(Data, 31)); // blockSize
end;

procedure TTestBitmap.TestWin16OneBpp;
var
  B: TBitmap;
  Buf: TOutBuffer;
  Data: string;
begin
  // 8x1, 1 bpp: bytesPerRow 4 (1 padded), palette 2 x 3 bytes.
  B := TBitmap.CreateFromData(Win16Bmp(8, 1, 1,
    Chr(0) + Chr(0) + Chr(0) + Chr(255) + Chr(255) + Chr(255),
    Chr($AA) + Chr(0) + Chr(0) + Chr(0)));
  AssertEquals(1, B.BitsPerPixel());
  Buf := TOutBuffer.Create();
  B.Write(Buf);
  Data := Buf.ToString();
  AssertEquals(12, OrdAt(Data, 14) + 256 * OrdAt(Data, 15));
  AssertEquals(8, OrdAt(Data, 18) + 256 * OrdAt(Data, 19));
  AssertEquals(1, OrdAt(Data, 24) + 256 * OrdAt(Data, 25));
  AssertEquals(255, OrdAt(Data, 31)); // palette entry 1 red
end;

procedure TTestBitmap.TestOS2EightBppUsedColors;
var
  B: TBitmap;
  Buf: TOutBuffer;
  Data: string;
begin
  // 2x1, 8 bpp, usedColors=1: palette padded to 256 RGB entries.
  B := TBitmap.CreateFromData(OS2Bmp(2, 1, 8, 1,
    Chr(9) + Chr(8) + Chr(7) + Chr(0),
    Chr(0) + Chr(1) + Chr(0) + Chr(0)));
  AssertEquals(8, B.BitsPerPixel());
  Buf := TOutBuffer.Create();
  B.Write(Buf);
  Data := Buf.ToString();
  AssertEquals(9, OrdAt(Data, 26)); // palette entry 0 blue
  AssertEquals(7, OrdAt(Data, 28)); // palette entry 0 red
  AssertEquals(0, OrdAt(Data, 29)); // padding entries are black
end;

procedure TTestBitmap.TestBadSignatureRejected;
begin
  try
    TBitmap.CreateFromData('ZZ' + D32(14) + W16(0) + W16(0) + D32(14) + D32(12));
    AssertTrue('Expected exception for bad signature', False);
  except
    on E: Exception do
      AssertTrue(True);
  end;
end;

procedure TTestBitmap.TestUnknownHeaderSizeRejected;
begin
  try
    TBitmap.CreateFromData('BM' + D32(18) + W16(0) + W16(0) + D32(18) + D32(99));
    AssertTrue('Expected exception for unknown header size', False);
  except
    on E: Exception do
      AssertTrue(True);
  end;
end;

end.
