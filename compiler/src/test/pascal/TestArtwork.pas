unit TestArtwork;

interface

uses
  SysUtils, blaise.testing, Streams, document, elements, cell, outbuffer,
  bitmap;

type
  TTestArtwork = class(TTestCase)
  private
    function ParseBuilt(const ASource: string): TDocument;
    function CellByte(const ACell: TCell; AIndex: Int): Int;
    procedure WriteBinaryFile(const APath: string; const AContent: string);
    function Win16Bmp: string;
    procedure WritePic(const APath: string);
  published
    procedure TestCGraphicEncodesMonospaced;
    procedure TestEndCGraphicWithAttributeErrors;
    procedure TestCGraphicBlockTagCleanedUp;
    procedure TestArtworkEncodesBitmapImage;
    procedure TestArtworkAlignAndFitFlags;
    procedure TestArtworkWithArtlinkIsHypergraphic;
    procedure TestArtlinkLinkEncodesHypergraphic;
    procedure TestSecondBitmapGetsNonzeroOffset;
    procedure TestArtworkWritesImageBlob;
    procedure TestArtworkSearchesArtworkPaths;
    procedure TestArtworkMissingFileRecordsError;
    procedure TestArtworkLinkFileProvidesArtlink;
    procedure TestArtworkMissingLinkFileRecordsError;
    procedure TestArtworkBadAlignKeepsPreviousAlign;
    procedure TestArtworkAlignReplacesPreviousAlign;
    procedure TestArtworkErrorEntityBeforeArtlinkStillHypergraphic;
    procedure TestArtlinkAttributeOnTagErrors;
    procedure TestArtlinkBadTagErrorsAndLinkStillParsed;
  end;

implementation

// Minimal 8x1 1bpp Win16 BMP (14 + 12 + 6 palette + 4 pixel bytes).
function TTestArtwork.Win16Bmp: string;
begin
  Result := 'BM' +
    Chr(36) + Chr(0) + Chr(0) + Chr(0) + Chr(0) + Chr(0) +
    Chr(0) + Chr(0) + Chr(32) + Chr(0) + Chr(0) + Chr(0) +
    Chr(12) + Chr(0) + Chr(0) + Chr(0) +
    Chr(8) + Chr(0) + Chr(1) + Chr(0) + Chr(1) + Chr(0) + Chr(1) + Chr(0) +
    Chr(0) + Chr(0) + Chr(0) + Chr(255) + Chr(255) + Chr(255) +
    Chr($AA) + Chr(0) + Chr(0) + Chr(0);
end;

procedure TTestArtwork.WriteBinaryFile(const APath: string;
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

procedure TTestArtwork.WritePic(const APath: string);
begin
  WriteBinaryFile(APath, Win16Bmp());
end;

function TTestArtwork.ParseBuilt(const ASource: string): TDocument;
begin
  WritePic('infwright-test-pic.bmp');
  Result := TDocument.Create();
  Result.ParseString(ASource);
  Result.Build();
end;

function TTestArtwork.CellByte(const ACell: TCell; AIndex: Int): Int;
begin
  Result := OrdAt(ACell.EncodedText, AIndex);
end;

procedure TTestArtwork.TestCGraphicEncodesMonospaced;
var
  D: TDocument;
  C: TCell;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':cgraphic.' + #10 +
    'text' + #10 +
    ':ecgraphic.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  AssertEquals($FF, CellByte(C, 0));
  AssertEquals(2, CellByte(C, 1));
  AssertEquals($0B, CellByte(C, 2));
  AssertEquals($FF, CellByte(C, C.TextCount() - 3));
  AssertEquals(2, CellByte(C, C.TextCount() - 2));
  AssertEquals($0C, CellByte(C, C.TextCount() - 1));
end;

procedure TTestArtwork.TestEndCGraphicWithAttributeErrors;
var
  D: TDocument;
begin
  // ECGraphic has no parse() in the C++, so Tag::parseAttributes
  // reports attributes instead of skipping them.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':cgraphic.' + #10 +
    'text' + #10 +
    ':ecgraphic foo=bar.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
end;

procedure TTestArtwork.TestCGraphicBlockTagCleanedUp;
var
  D: TDocument;
  C: TCell;
begin
  // A block tag inside :cgraphic is a parseCleanup error, but
  // the :cgraphic keeps scanning for :ecgraphic.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':cgraphic.' + #10 +
    'before :p. after' + #10 +
    ':ecgraphic.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
  C := D.CellAt(0);
  AssertEquals($0C, CellByte(C, C.TextCount() - 1));
end;

procedure TTestArtwork.TestArtworkEncodesBitmapImage;
var
  D: TDocument;
  C: TCell;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':artwork name="infwright-test-pic.bmp".' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  // ESC, size 7, 0x0E, flags 0, dword bitmap offset 0.
  AssertEquals($FF, CellByte(C, 0));
  AssertEquals(7, CellByte(C, 1));
  AssertEquals($0E, CellByte(C, 2));
  AssertEquals(0, CellByte(C, 3));
  AssertEquals(0, CellByte(C, 4));
  AssertEquals(0, CellByte(C, 5));
  AssertEquals(0, CellByte(C, 6));
  AssertEquals(0, CellByte(C, 7));
end;

procedure TTestArtwork.TestArtworkAlignAndFitFlags;
var
  D: TDocument;
  C: TCell;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':artwork name="infwright-test-pic.bmp" align=center fit.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  // CENTER (4) | FIT (8) = 12.
  AssertEquals(12, CellByte(C, 3));
end;

procedure TTestArtwork.TestArtworkWithArtlinkIsHypergraphic;
var
  D: TDocument;
  C: TCell;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1 id=target. Target' + #10 +
    ':h1 res=2. Heading' + #10 +
    ':artwork name="infwright-test-pic.bmp".' + #10 +
    ':artlink.' + #10 +
    ':link refid=target.' + #10 +
    ':eartlink.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(1);
  // ESC, size 8, 0x0F, 0x00 (define hypergraphic), flags 0, dword 0.
  AssertEquals($FF, CellByte(C, 0));
  AssertEquals(8, CellByte(C, 1));
  AssertEquals($0F, CellByte(C, 2));
  AssertEquals(0, CellByte(C, 3));
  AssertEquals(0, CellByte(C, 4));
end;

procedure TTestArtwork.TestArtlinkLinkEncodesHypergraphic;
var
  D: TDocument;
  C: TCell;
  N: Int;
  I: Int;
  Found: Boolean;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1 id=target. Target' + #10 +
    ':h1 res=2. Heading' + #10 +
    ':artwork name="infwright-test-pic.bmp".' + #10 +
    ':artlink.' + #10 +
    ':link refid=target.' + #10 +
    ':eartlink.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(1);
  N := C.TextCount();
  // ESC, size 4, 0x04 (full bitmap), tocIndex word 0.
  Found := False;
  for I := 0 to N - 4 do
    if (CellByte(C, I) = $FF) and (CellByte(C, I + 1) = 4) and
       (CellByte(C, I + 2) = 4) and (CellByte(C, I + 3) = 0) then
      Found := True;
  AssertTrue(Found);
end;

procedure TTestArtwork.TestSecondBitmapGetsNonzeroOffset;
var
  D: TDocument;
  C: TCell;
  Buf: TOutBuffer;
  FirstSize: Int;
begin
  WritePic('infwright-test-pic2.bmp');
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. First' + #10 +
    ':artwork name="infwright-test-pic.bmp".' + #10 +
    ':h1 res=2. Second' + #10 +
    ':artwork name="infwright-test-pic2.bmp".' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Buf := TOutBuffer.Create();
  TBitmap.CreateFromData(Win16Bmp()).Write(Buf);
  FirstSize := Buf.Size();
  C := D.CellAt(1);
  AssertEquals(FirstSize, CellByte(C, 4) + 256 * CellByte(C, 5) +
    65536 * CellByte(C, 6) + 16777216 * CellByte(C, 7));
end;

procedure TTestArtwork.TestArtworkWritesImageBlob;
var
  D: TDocument;
  Buf: TOutBuffer;
  Data: string;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':artwork name="infwright-test-pic.bmp".' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Buf := TOutBuffer.Create();
  D.Write(Buf);
  Data := Buf.ToString();
  AssertTrue(Int(D.Header().ImageOffset) > 0);
  AssertEquals(Ord('b'), OrdAt(Data, Int(D.Header().ImageOffset)));
  AssertEquals(Ord('M'), OrdAt(Data, Int(D.Header().ImageOffset) + 1));
end;

procedure TTestArtwork.TestArtworkSearchesArtworkPaths;
var
  D: TDocument;
begin
  ForceDirectories('infwright-test-artwork-dir');
  WritePic('infwright-test-artwork-dir' + DirectorySeparator +
    'infwright-test-search.bmp');
  D := TDocument.Create();
  D.SetArtworkSearchPaths('infwright-test-artwork-dir');
  D.ParseString(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':artwork name="infwright-test-search.bmp".' + #10 +
    ':euserdoc.' + #10);
  D.Build();
  AssertEquals(0, D.ErrorCount());
  AssertEquals(0, Int(D.BitmapOffset('infwright-test-search.bmp')));
end;

procedure TTestArtwork.TestArtworkLinkFileProvidesArtlink;
var
  D: TDocument;
  C: TCell;
  I: Int;
  Found: Boolean;
begin
  WriteBinaryFile('infwright-test-links.txt',
    ':artlink.' + #10 +
    ':link refid=target.' + #10 +
    ':eartlink.' + #10);
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1 id=target. Target' + #10 +
    ':h1 res=2. Heading' + #10 +
    ':artwork name="infwright-test-pic.bmp" linkfile="infwright-test-links.txt".' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(1);
  // The :artlink from the link file makes the artwork a
  // hypergraphic: ESC, size 8, 0x0F, 0x00, flags, dword offset.
  AssertEquals($FF, CellByte(C, 0));
  AssertEquals(8, CellByte(C, 1));
  AssertEquals($0F, CellByte(C, 2));
  AssertEquals(0, CellByte(C, 3));
  // The :link from the link file must also be encoded: ESC, size
  // 4, 0x04 (full bitmap), tocIndex word 0.
  Found := False;
  for I := 0 to C.TextCount() - 4 do
    if (CellByte(C, I) = $FF) and (CellByte(C, I + 1) = 4) and
       (CellByte(C, I + 2) = 4) and (CellByte(C, I + 3) = 0) then
      Found := True;
  AssertTrue(Found);
end;

procedure TTestArtwork.TestArtworkMissingLinkFileRecordsError;
var
  D: TDocument;
begin
  WritePic('infwright-test-pic.bmp');
  D := TDocument.Create();
  D.ParseString(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':artwork name="infwright-test-pic.bmp" linkfile="infwright-test-no-links.txt".' + #10 +
    ':euserdoc.' + #10);
  D.Build();
  AssertTrue(D.ErrorCount() > 0);
end;

procedure TTestArtwork.TestArtworkMissingFileRecordsError;
var
  D: TDocument;
begin
  D := TDocument.Create();
  D.ParseString(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':artwork name="infwright-test-no-such.bmp".' + #10 +
    ':euserdoc.' + #10);
  D.Build();
  AssertTrue(D.ErrorCount() > 0);
  AssertEquals(0, Int(D.BitmapOffset('infwright-test-no-such.bmp')));
end;

procedure TTestArtwork.TestArtworkBadAlignKeepsPreviousAlign;
var
  D: TDocument;
  C: TCell;
begin
  // The C++ only masks the align bits on a valid align value;
  // a bad value reports ERR2_VALUE and leaves LEFT set.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':artwork name="infwright-test-pic.bmp" align=left align=bogus.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
  C := D.CellAt(0);
  AssertEquals(1, CellByte(C, 3));
end;

procedure TTestArtwork.TestArtworkAlignReplacesPreviousAlign;
var
  D: TDocument;
  C: TCell;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':artwork name="infwright-test-pic.bmp" align=left align=right.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  AssertEquals(2, CellByte(C, 3));
end;

procedure TTestArtwork.TestArtworkErrorEntityBeforeArtlinkStillHypergraphic;
var
  D: TDocument;
  C: TCell;
begin
  // The C++ reports ERR1_TAGNOTDEF for an error token between
  // :artwork and :artlink and keeps scanning, so the :artlink
  // still makes the artwork a hypergraphic.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1 id=target. Target' + #10 +
    ':h1 res=2. Heading' + #10 +
    ':artwork name="infwright-test-pic.bmp".' + #10 +
    '&copy' + #10 +
    ':artlink.' + #10 +
    ':link refid=target.' + #10 +
    ':eartlink.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
  C := D.CellAt(1);
  AssertEquals($FF, CellByte(C, 0));
  AssertEquals(8, CellByte(C, 1));
  AssertEquals($0F, CellByte(C, 2));
  AssertEquals(0, CellByte(C, 3));
end;

procedure TTestArtwork.TestArtlinkAttributeOnTagErrors;
var
  D: TDocument;
begin
  // Tag::parseAttributes reports ERR1_NOATTR for attributes
  // and flags on a tag that takes none.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1 id=target. Target' + #10 +
    ':h1 res=2. Heading' + #10 +
    ':artwork name="infwright-test-pic.bmp".' + #10 +
    ':artlink foo=bar.' + #10 +
    ':link refid=target.' + #10 +
    ':eartlink.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
end;

procedure TTestArtwork.TestArtlinkBadTagErrorsAndLinkStillParsed;
var
  D: TDocument;
  C: TCell;
  I: Int;
  Found: Boolean;
begin
  // parseCleanup reports the bad tag, skips its attributes
  // and the :artlink loop continues with the following :link.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1 id=target. Target' + #10 +
    ':h1 res=2. Heading' + #10 +
    ':artwork name="infwright-test-pic.bmp".' + #10 +
    ':artlink.' + #10 +
    ':p.' + #10 +
    ':link refid=target.' + #10 +
    ':eartlink.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
  C := D.CellAt(1);
  Found := False;
  for I := 0 to C.TextCount() - 4 do
    if (CellByte(C, I) = $FF) and (CellByte(C, I + 1) = 4) and
       (CellByte(C, I + 2) = 4) and (CellByte(C, I + 3) = 0) then
      Found := True;
  AssertTrue(Found);
end;

end.
