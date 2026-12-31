unit TestImages;

interface

uses
  SysUtils, blaise.testing, Streams, document, elements, cell, outbuffer,
  images;

type
  TTestImages = class(TTestCase)
  private
    function ReadFixture(const AName: string): string;
    procedure WriteBinaryFile(const APath: string; const AContent: string);
    function Win16Bmp: string;
    function PngHeader(AWidth, AHeight: UInt32): string;
    function HasError(const D: TDocument; const AText: string): Boolean;
  published
    procedure TestDetectImageFormats;
    procedure TestReadPngSizes;
    procedure TestReadPngSizeRejectsBadHeaders;
    procedure TestReadWebPSizes;
    procedure TestReadWebPSizeRejectsBadHeaders;
    procedure TestWriteImageRecord;
    procedure TestUnicodePngRecord;
    procedure TestMixedBmpAndPng;
    procedure TestV22RejectsPng;
    procedure TestTruncatedPngErrors;
  end;

implementation

// Fixtures are copied from src/test/resources/images/ into the
// working directory by PasBuild before the tests run.
function TTestImages.ReadFixture(const AName: string): string;
var
  Reader: TStreamReader;
begin
  Reader := TStreamReader.Create(TFileInputStream.Create(
    'images' + DirectorySeparator + AName));
  try
    Result := Reader.ReadAll();
  finally
    Reader.Free();
  end;
end;

procedure TTestImages.WriteBinaryFile(const APath: string;
  const AContent: string);
var
  FileOut: TFileOutputStream;
begin
  FileOut := TFileOutputStream.Create(APath, fmCreate);
  try
    if Length(AContent) > 0 then
      FileOut.Write(Pointer(AContent), Length(AContent));
    FileOut.Flush();
  finally
    FileOut.Close();
  end;
end;

// Minimal 8x1 1bpp Win16 BMP (as in TestArtwork).
function TTestImages.Win16Bmp: string;
begin
  Result := 'BM' +
    Chr(36) + Chr(0) + Chr(0) + Chr(0) + Chr(0) + Chr(0) +
    Chr(0) + Chr(0) + Chr(32) + Chr(0) + Chr(0) + Chr(0) +
    Chr(12) + Chr(0) + Chr(0) + Chr(0) +
    Chr(8) + Chr(0) + Chr(1) + Chr(0) + Chr(1) + Chr(0) + Chr(1) + Chr(0) +
    Chr(0) + Chr(0) + Chr(0) + Chr(255) + Chr(255) + Chr(255) +
    Chr($AA) + Chr(0) + Chr(0) + Chr(0);
end;

// 24-byte PNG header: signature + IHDR length/type + BE width/height.
function TTestImages.PngHeader(AWidth, AHeight: UInt32): string;
begin
  Result := Chr($89) + 'PNG' + Chr(13) + Chr(10) + Chr(26) + Chr(10) +
    Chr(0) + Chr(0) + Chr(0) + Chr(13) + 'IHDR' +
    Chr(Byte(AWidth shr 24)) + Chr(Byte(AWidth shr 16)) +
    Chr(Byte(AWidth shr 8)) + Chr(Byte(AWidth)) +
    Chr(Byte(AHeight shr 24)) + Chr(Byte(AHeight shr 16)) +
    Chr(Byte(AHeight shr 8)) + Chr(Byte(AHeight));
end;

function TTestImages.HasError(const D: TDocument;
  const AText: string): Boolean;
var
  I: Int;
begin
  Result := False;
  for I := 0 to D.ErrorCount() - 1 do
    if Pos(AText, D.ErrorAt(I)) >= 0 then
      Result := True;
end;

procedure TTestImages.TestDetectImageFormats;
begin
  AssertEquals(Ord(ifPng), Ord(DetectImageFormat(ReadFixture('pixel.png'))));
  AssertEquals(Ord(ifPng), Ord(DetectImageFormat(ReadFixture('wide.png'))));
  AssertEquals(Ord(ifWebP), Ord(DetectImageFormat(ReadFixture('lossy.webp'))));
  AssertEquals(Ord(ifWebP), Ord(DetectImageFormat(ReadFixture('lossless.webp'))));
  AssertEquals(Ord(ifWebP), Ord(DetectImageFormat(ReadFixture('alpha.webp'))));
  AssertEquals(Ord(ifBmp), Ord(DetectImageFormat(Win16Bmp())));
  AssertEquals(Ord(ifUnknown), Ord(DetectImageFormat('not an image')));
  AssertEquals(Ord(ifUnknown), Ord(DetectImageFormat('')));
  // Bare 'BM' is the BMP signature; TBitmap validates the rest.
  AssertEquals(Ord(ifBmp), Ord(DetectImageFormat('BM')));
  // RIFF + WEBP magic is enough to detect; ReadWebPSize rejects
  // the short file.
  AssertEquals(Ord(ifWebP), Ord(DetectImageFormat('RIFF....WEBP')));
  AssertEquals(Ord(ifUnknown), Ord(DetectImageFormat('RIFF....XXXX')));
end;

procedure TTestImages.TestReadPngSizes;
var
  W: UInt32;
  H: UInt32;
begin
  AssertTrue(ReadPngSize(ReadFixture('pixel.png'), W, H));
  AssertEquals(1, Int(W));
  AssertEquals(1, Int(H));
  AssertTrue(ReadPngSize(ReadFixture('wide.png'), W, H));
  AssertEquals(300, Int(W));
  AssertEquals(2, Int(H));
  AssertTrue(not ReadPngSize(ReadFixture('truncated.png'), W, H));
end;

procedure TTestImages.TestReadPngSizeRejectsBadHeaders;
var
  W: UInt32;
  H: UInt32;
begin
  AssertTrue(not ReadPngSize('', W, H));
  AssertTrue(not ReadPngSize(Copy(PngHeader(4, 4), 0, 23), W, H));
  AssertTrue(not ReadPngSize(PngHeader(0, 4), W, H));
  AssertTrue(not ReadPngSize(PngHeader(4, 0), W, H));
  // Wrong chunk type at 12..15.
  AssertTrue(not ReadPngSize(Copy(PngHeader(4, 4), 0, 12) + 'XXXX' +
    Copy(PngHeader(4, 4), 16, 8), W, H));
  AssertTrue(ReadPngSize(PngHeader(65535, 65535), W, H));
  AssertEquals(65535, Int(W));
  AssertEquals(65535, Int(H));
end;

procedure TTestImages.TestReadWebPSizes;
var
  W: UInt32;
  H: UInt32;
begin
  AssertTrue(ReadWebPSize(ReadFixture('lossy.webp'), W, H));
  AssertEquals(3, Int(W));
  AssertEquals(2, Int(H));
  AssertTrue(ReadWebPSize(ReadFixture('lossless.webp'), W, H));
  AssertEquals(3, Int(W));
  AssertEquals(2, Int(H));
  AssertTrue(ReadWebPSize(ReadFixture('alpha.webp'), W, H));
  AssertEquals(3, Int(W));
  AssertEquals(2, Int(H));
end;

procedure TTestImages.TestReadWebPSizeRejectsBadHeaders;
var
  W: UInt32;
  H: UInt32;
begin
  AssertTrue(not ReadWebPSize('', W, H));
  AssertTrue(not ReadWebPSize('RIFF', W, H));
  // RIFF but not WEBP.
  AssertTrue(not ReadWebPSize('RIFF....XXXXVP8 ', W, H));
  // Unknown chunk FourCC.
  AssertTrue(not ReadWebPSize('RIFF....WEBPXXXX....', W, H));
  // VP8L without the $2F signature at 20.
  AssertTrue(not ReadWebPSize('RIFF....WEBPVP8L....' + Chr(0) +
    Chr(0) + Chr(0) + Chr(0) + Chr(0), W, H));
  // VP8 without the 9D 01 2A start code at 23.
  AssertTrue(not ReadWebPSize('RIFF....WEBPVP8 ' + Chr(0) + Chr(0) +
    Chr(0) + Chr(0) + Chr(0) + Chr(0) + Chr(0) + Chr(0) + Chr(0) +
    Chr(0) + Chr(0) + Chr(0) + Chr(0) + Chr(0) + Chr(0), W, H));
end;

procedure TTestImages.TestWriteImageRecord;
var
  Buf: TOutBuffer;
  Data: string;
  Off: UInt32;
begin
  Buf := TOutBuffer.Create();
  Off := WriteImageRecord(Buf, ifPng, 7, 9, 'HELLO');
  AssertEquals(0, Int(Off));
  Data := Buf.ToString();
  AssertEquals(17, Length(Data)); // 12-byte header + 5 payload bytes
  AssertEquals(Ord('i'), OrdAt(Data, 0));
  AssertEquals(Ord('M'), OrdAt(Data, 1));
  AssertEquals(1, OrdAt(Data, 2)); // PNG
  AssertEquals(0, OrdAt(Data, 3));
  AssertEquals(5, OrdAt(Data, 4)); // length dword (LE)
  AssertEquals(0, OrdAt(Data, 5));
  AssertEquals(0, OrdAt(Data, 6));
  AssertEquals(0, OrdAt(Data, 7));
  AssertEquals(7, OrdAt(Data, 8));
  AssertEquals(0, OrdAt(Data, 9));
  AssertEquals(9, OrdAt(Data, 10));
  AssertEquals(0, OrdAt(Data, 11));
  AssertEquals('HELLO', Copy(Data, 12, 5));
  Buf.Free();

  Buf := TOutBuffer.Create();
  Off := WriteImageRecord(Buf, ifWebP, 3, 2, 'X');
  AssertEquals(0, Int(Off));
  Data := Buf.ToString();
  AssertEquals(2, OrdAt(Data, 2)); // WebP
  AssertEquals(3, OrdAt(Data, 8));
  AssertEquals(2, OrdAt(Data, 10));
  AssertEquals('X', Copy(Data, 12, 1));
  Buf.Free();
end;

procedure TTestImages.TestUnicodePngRecord;
var
  D: TDocument;
  Buf: TOutBuffer;
  Data: string;
  Fixture: string;
  Img: Int;
begin
  Fixture := ReadFixture('pixel.png');
  D := TDocument.Create();
  D.SetUnicodeMode(True);
  D.SetArtworkSearchPaths('images');
  D.ParseString(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':artwork name="pixel.png".' + #10 +
    ':euserdoc.' + #10);
  D.Build();
  AssertEquals(0, D.ErrorCount());
  AssertEquals(0, Int(D.BitmapOffset('pixel.png')));
  Buf := TOutBuffer.Create();
  D.Write(Buf);
  Data := Buf.ToString();
  Img := Int(D.Header().ImageOffset);
  AssertTrue(Img > 0);
  AssertEquals(Ord('i'), OrdAt(Data, Img));
  AssertEquals(Ord('M'), OrdAt(Data, Img + 1));
  AssertEquals(1, OrdAt(Data, Img + 2)); // PNG
  AssertEquals(0, OrdAt(Data, Img + 3));
  AssertEquals(Length(Fixture), OrdAt(Data, Img + 4) +
    256 * OrdAt(Data, Img + 5) + 65536 * OrdAt(Data, Img + 6) +
    16777216 * OrdAt(Data, Img + 7));
  AssertEquals(1, OrdAt(Data, Img + 8));  // width 1
  AssertEquals(0, OrdAt(Data, Img + 9));
  AssertEquals(1, OrdAt(Data, Img + 10)); // height 1
  AssertEquals(0, OrdAt(Data, Img + 11));
  AssertEquals(Fixture, Copy(Data, Img + 12, Length(Fixture)));
end;

procedure TTestImages.TestMixedBmpAndPng;
var
  D: TDocument;
  Buf: TOutBuffer;
  Data: string;
  Img: Int;
begin
  WriteBinaryFile('infwright-test-mixed.bmp', Win16Bmp());
  D := TDocument.Create();
  D.SetUnicodeMode(True);
  D.SetArtworkSearchPaths('images');
  D.ParseString(':userdoc.' + #10 +
    ':h1 res=1. First' + #10 +
    ':artwork name="infwright-test-mixed.bmp".' + #10 +
    ':h1 res=2. Second' + #10 +
    ':artwork name="pixel.png".' + #10 +
    ':euserdoc.' + #10);
  D.Build();
  AssertEquals(0, D.ErrorCount());
  // Sorted name order: infwright-test-mixed.bmp comes before pixel.png.
  AssertEquals(0, Int(D.BitmapOffset('infwright-test-mixed.bmp')));
  AssertTrue(D.BitmapOffset('pixel.png') > 0);
  Buf := TOutBuffer.Create();
  D.Write(Buf);
  Data := Buf.ToString();
  Img := Int(D.Header().ImageOffset);
  AssertEquals(Ord('i'), OrdAt(Data, Img + Int(D.BitmapOffset('pixel.png'))));
  AssertEquals(Ord('M'), OrdAt(Data, Img + Int(D.BitmapOffset('pixel.png')) + 1));
  AssertEquals(Ord('b'), OrdAt(Data, Img + Int(D.BitmapOffset('infwright-test-mixed.bmp'))));
  AssertEquals(Ord('M'), OrdAt(Data, Img + Int(D.BitmapOffset('infwright-test-mixed.bmp')) + 1));
end;

procedure TTestImages.TestV22RejectsPng;
var
  D: TDocument;
begin
  D := TDocument.Create();
  D.SetArtworkSearchPaths('images');
  D.ParseString(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':artwork name="pixel.png".' + #10 +
    ':euserdoc.' + #10);
  D.Build();
  AssertTrue(D.ErrorCount() >= 1);
  AssertTrue(HasError(D, 'infwright does not support this graphics file format'));
  AssertEquals(0, Int(D.BitmapOffset('pixel.png')));
end;

procedure TTestImages.TestTruncatedPngErrors;
var
  D: TDocument;
begin
  D := TDocument.Create();
  D.SetUnicodeMode(True);
  D.SetArtworkSearchPaths('images');
  D.ParseString(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':artwork name="truncated.png".' + #10 +
    ':euserdoc.' + #10);
  D.Build();
  AssertTrue(D.ErrorCount() >= 1);
  AssertTrue(HasError(D, 'Bad or truncated image header'));
  AssertEquals(0, Int(D.BitmapOffset('truncated.png')));
end;

end.
