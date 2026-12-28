unit TestUnicodeText;

interface

uses
  SysUtils, blaise.testing, document, elements, outbuffer;

type
  TTestUnicodeText = class(TTestCase)
  private
    function WrittenMode(const ASource: string; AUnicode: Boolean): string;
    function WordAt(const Data: string; APos: Int): Int32;
    function HasError(const D: TDocument; const APrefix: string): Boolean;
  published
    procedure TestUnicodeDictContainsUtf8Words;
    procedure TestCodePageDictContainsConvertedWords;
    procedure TestUnicodeHeaderTitleUtf8;
    procedure TestUnicodeTocTitleUtf8;
    procedure TestUnicodeIndexEntryUtf8;
    procedure TestUnicodeFontCodePageForced;
    procedure TestUnicodeFontCodePageWarning;
    procedure TestUnicodeI1ByteLimit;
    procedure TestAsciiStructureIdentical;
  end;

implementation

function RepeatChar(const ACh: string; ACount: Int): string;
var
  I: Int;
begin
  Result := '';
  for I := 1 to ACount do
    Result := Result + ACh;
end;

function TTestUnicodeText.WordAt(const Data: string; APos: Int): Int32;
begin
  Result := OrdAt(Data, APos) + OrdAt(Data, APos + 1) * 256;
end;

function TTestUnicodeText.HasError(const D: TDocument;
  const APrefix: string): Boolean;
var
  I: Int;
begin
  Result := False;
  for I := 0 to D.ErrorCount() - 1 do
    if Pos(APrefix, D.ErrorAt(I)) >= 0 then
      Result := True;
end;

function TTestUnicodeText.WrittenMode(const ASource: string;
  AUnicode: Boolean): string;
var
  D: TDocument;
  Buf: TOutBuffer;
begin
  D := TDocument.Create();
  try
    if AUnicode then
      D.SetUnicodeMode(True);
    D.ParseString(ASource);
    D.Build();
    Buf := TOutBuffer.Create();
    try
      D.Write(Buf);
      Result := Buf.ToString();
    finally
      Buf.Free();
    end;
  finally
    D.Free();
  end;
end;

const
  UnicodeSource =
    ':userdoc.' + #10 +
    ':title.Café ☕ 日本' + #10 +
    ':h1 res=1.Résumé 日本語' + #10 +
    ':p.naïve café • 漢字' + #10 +
    ':i1.Índice' + #10 +
    ':euserdoc.' + #10;

procedure TTestUnicodeText.TestUnicodeDictContainsUtf8Words;
var
  Data: string;
begin
  Data := WrittenMode(UnicodeSource, True);
  // Dict entries are length-prefixed with the entry size (encoded
  // length + 1): 'café' (5 bytes) and '漢字' (6 bytes) as UTF-8.
  AssertTrue(Pos(Chr(6) + 'caf' + Chr($C3) + Chr($A9), Data) >= 0);
  AssertTrue(Pos(Chr(7) + Chr($E6) + Chr($BC) + Chr($A2) +
    Chr($E5) + Chr($AD) + Chr($97), Data) >= 0);
end;

procedure TTestUnicodeText.TestCodePageDictContainsConvertedWords;
var
  Data: string;
begin
  Data := WrittenMode(UnicodeSource, False);
  // Default locale converter is ibm850: 'café' -> c a f $82.
  AssertTrue(Pos(Chr(5) + 'caf' + Chr($82), Data) >= 0);
  AssertTrue(Pos(Chr(6) + 'caf' + Chr($C3) + Chr($A9), Data) < 0);
  AssertTrue(Pos(Chr(7) + Chr($E6) + Chr($BC) + Chr($A2) +
    Chr($E5) + Chr($AD) + Chr($97), Data) < 0);
end;

procedure TTestUnicodeText.TestUnicodeHeaderTitleUtf8;
var
  Data: string;
  I: Int;
  Expected: array[0..16] of Int;
begin
  // 'Café ☕ 日本' in UTF-8 (17 bytes).
  Expected[0] := Ord('C'); Expected[1] := Ord('a');
  Expected[2] := Ord('f'); Expected[3] := $C3;
  Expected[4] := $A9; Expected[5] := Ord(' ');
  Expected[6] := $E2; Expected[7] := $98;
  Expected[8] := $95; Expected[9] := Ord(' ');
  Expected[10] := $E6; Expected[11] := $97;
  Expected[12] := $A5; Expected[13] := $E6;
  Expected[14] := $9C; Expected[15] := $AC;
  Expected[16] := 0;
  Data := WrittenMode(UnicodeSource, True);
  // Header title field starts at offset 107.
  for I := 0 to 16 do
    AssertEquals(Expected[I], OrdAt(Data, 107 + I));
end;

procedure TTestUnicodeText.TestUnicodeTocTitleUtf8;
var
  D: TDocument;
  Buf: TOutBuffer;
  Data: string;
  TocOff: Int;
  I: Int;
  Expected: array[0..17] of Int;
begin
  // 'Résumé 日本語' in UTF-8 (18 bytes).
  Expected[0] := Ord('R'); Expected[1] := $C3;
  Expected[2] := $A9; Expected[3] := Ord('s');
  Expected[4] := Ord('u'); Expected[5] := Ord('m');
  Expected[6] := $C3; Expected[7] := $A9;
  Expected[8] := Ord(' '); Expected[9] := $E6;
  Expected[10] := $97; Expected[11] := $A5;
  Expected[12] := $E6; Expected[13] := $9C;
  Expected[14] := $AC; Expected[15] := $E8;
  Expected[16] := $AA; Expected[17] := $9E;
  D := TDocument.Create();
  try
    D.SetUnicodeMode(True);
    D.ParseString(UnicodeSource);
    D.Build();
    Buf := TOutBuffer.Create();
    try
      D.Write(Buf);
      Data := Buf.ToString();
    finally
      Buf.Free();
    end;
    TocOff := Int(D.Header().TocOffset);
  finally
    D.Free();
  end;
  AssertEquals(23, OrdAt(Data, TocOff)); // 5-byte header + 18 title bytes
  for I := 0 to 17 do
    AssertEquals(Expected[I], OrdAt(Data, TocOff + 5 + I));
end;

procedure TTestUnicodeText.TestUnicodeIndexEntryUtf8;
var
  D: TDocument;
  Buf: TOutBuffer;
  Data: string;
  Off: Int;
begin
  // 'Índice' in UTF-8: $C3 $8D n d i c e (7 bytes).
  D := TDocument.Create();
  try
    D.SetUnicodeMode(True);
    D.ParseString(UnicodeSource);
    D.Build();
    Buf := TOutBuffer.Create();
    try
      D.Write(Buf);
      Data := Buf.ToString();
    finally
      Buf.Free();
    end;
    Off := Int(D.Header().IndexOffset);
  finally
    D.Free();
  end;
  AssertEquals(7, OrdAt(Data, Off));
  AssertEquals($C3, OrdAt(Data, Off + 5));
  AssertEquals($8D, OrdAt(Data, Off + 6));
  AssertEquals(Ord('n'), OrdAt(Data, Off + 7));
  AssertEquals(Ord('e'), OrdAt(Data, Off + 11));
end;

procedure TTestUnicodeText.TestUnicodeFontCodePageForced;
var
  D: TDocument;
  Buf: TOutBuffer;
  Data: string;
  FontOff: Int;
begin
  D := TDocument.Create();
  try
    D.SetUnicodeMode(True);
    D.ParseString(':userdoc.' + #10 +
      ':h1 res=1. Heading' + #10 +
      ':p. :font facename=Courier size=10x12 codepage=850. one' + #10 +
      ':p. :font facename=Courier size=10x12 codepage=437. two' + #10 +
      ':euserdoc.' + #10);
    D.Build();
    Buf := TOutBuffer.Create();
    try
      D.Write(Buf);
      Data := Buf.ToString();
    finally
      Buf.Free();
    end;
    // Dedup uses the effective (forced) code page: one entry.
    AssertEquals(1, D.FontCount());
    FontOff := Int(D.ExtHeader().FontOffset);
    AssertEquals(Ord('C'), OrdAt(Data, FontOff));
    AssertEquals(10, WordAt(Data, FontOff + 33));
    AssertEquals(12, WordAt(Data, FontOff + 35));
    AssertEquals(65001, WordAt(Data, FontOff + 37));
  finally
    D.Free();
  end;
end;

procedure TTestUnicodeText.TestUnicodeFontCodePageWarning;
var
  D: TDocument;
begin
  D := TDocument.Create();
  try
    D.SetUnicodeMode(True);
    D.ParseString(':userdoc.' + #10 +
      ':h1 res=1. Heading' + #10 +
      ':p. :font facename=Courier size=10x12 codepage=850. one' + #10 +
      ':euserdoc.' + #10);
    AssertTrue(HasError(D, '201'));
    AssertTrue(HasError(D, 'codepage ignored in v3 output'));
  finally
    D.Free();
  end;
  D := TDocument.Create();
  try
    D.SetUnicodeMode(True);
    D.ParseString(':userdoc.' + #10 +
      ':h1 res=1. Heading' + #10 +
      ':p. :font facename=Courier size=10x12 codepage=65001. one' + #10 +
      ':euserdoc.' + #10);
    AssertTrue(not HasError(D, 'codepage ignored in v3 output'));
  finally
    D.Free();
  end;
  D := TDocument.Create();
  try
    D.ParseString(':userdoc.' + #10 +
      ':h1 res=1. Heading' + #10 +
      ':p. :font facename=Courier size=10x12 codepage=850. one' + #10 +
      ':euserdoc.' + #10);
    AssertTrue(not HasError(D, 'codepage ignored in v3 output'));
  finally
    D.Free();
  end;
end;

procedure TTestUnicodeText.TestUnicodeI1ByteLimit;
var
  D: TDocument;
  Source: string;
begin
  Source := ':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':i1.' + RepeatChar('日', 100) + #10 +
    ':euserdoc.' + #10;
  D := TDocument.Create();
  try
    D.SetUnicodeMode(True);
    D.ParseString(Source);
    // 100 code points but 300 UTF-8 bytes: too long in v3.
    AssertTrue(HasError(D, 'Title or index text is too long'));
  finally
    D.Free();
  end;
  D := TDocument.Create();
  try
    D.ParseString(Source);
    // v2.2 measures wstring (codepoint) length: 100, no error.
    AssertTrue(not HasError(D, 'Title or index text is too long'));
  finally
    D.Free();
  end;
end;

procedure TTestUnicodeText.TestAsciiStructureIdentical;
var
  D: TDocument;
  Buf: TOutBuffer;
  V2: string;
  V3: string;
  V2Toc: UInt32;
  V2Dict: UInt32;
  V2Nls: UInt32;
  V2Ext: UInt32;
  V2FontOff: UInt32;
begin
  // ASCII-only document written in both modes: same length and
  // section offsets; only the version, CountryDef code page,
  // grammar tables and font code pages differ.
  D := TDocument.Create();
  try
    D.ParseString(':userdoc.' + #10 +
      ':title.Ascii Title' + #10 +
      ':h1 res=1. Heading' + #10 +
      ':p. :font facename=Courier size=10x12. plain text' + #10 +
      ':euserdoc.' + #10);
    D.Build();
    Buf := TOutBuffer.Create();
    try
      D.Write(Buf);
      V2 := Buf.ToString();
    finally
      Buf.Free();
    end;
    V2Toc := D.Header().TocOffset;
    V2Dict := D.Header().DictOffset;
    V2Nls := D.Header().NlsOffset;
    V2Ext := D.Header().ExtOffset;
    V2FontOff := D.ExtHeader().FontOffset;
  finally
    D.Free();
  end;
  D := TDocument.Create();
  try
    D.SetUnicodeMode(True);
    D.ParseString(':userdoc.' + #10 +
      ':title.Ascii Title' + #10 +
      ':h1 res=1. Heading' + #10 +
      ':p. :font facename=Courier size=10x12. plain text' + #10 +
      ':euserdoc.' + #10);
    D.Build();
    Buf := TOutBuffer.Create();
    try
      D.Write(Buf);
      V3 := Buf.ToString();
    finally
      Buf.Free();
    end;
    AssertEquals(Length(V2), Length(V3));
    AssertEquals(2, OrdAt(V2, 6));
    AssertEquals(2, OrdAt(V2, 7));
    AssertEquals(3, OrdAt(V3, 6));
    AssertEquals(0, OrdAt(V3, 7));
    AssertEquals(Int(V2Toc), Int(D.Header().TocOffset));
    AssertEquals(Int(V2Dict), Int(D.Header().DictOffset));
    AssertEquals(Int(V2Nls), Int(D.Header().NlsOffset));
    AssertEquals(Int(V2Ext), Int(D.Header().ExtOffset));
    // No codepage= given: v2.2 keeps the $FFFF default, v3 forces 65001.
    AssertEquals(65535, WordAt(V2, Int(V2FontOff) + 37));
    AssertEquals(65001, WordAt(V3, Int(D.ExtHeader().FontOffset) + 37));
  finally
    D.Free();
  end;
end;

end.
