unit TestUtf8;

interface

uses
  SysUtils, blaise.testing, document, elements, outbuffer, util, codepage;

type
  TTestUtf8 = class(TTestCase)
  private
    function WrittenUnicode(const ASource: string): string;
    function HasError(const D: TDocument; const APrefix: string): Boolean;
  published
    procedure TestSanitizeValidTextUnchanged;
    procedure TestSanitizeRejectsOverlong;
    procedure TestSanitizeRejectsSurrogate;
    procedure TestSanitizeRejectsAboveMaxCodePoint;
    procedure TestSanitizeRejectsLoneContinuation;
    procedure TestSanitizeRejectsTruncatedSequence;
    procedure TestSanitizeReportsFirstBadOffset;
    procedure TestStripUtf8Bom;
    procedure TestStripUtf8BomAbsent;
    procedure TestTruncateEncodedUtf8Boundary;
    procedure TestTruncateEncodedCodePagePlainCut;
    procedure TestUnicodeHeaderTitleTruncatesOnBoundary;
    procedure TestUnicodeTocTitleTruncatesOnBoundary;
    procedure TestUnicodeDictWordTruncatesOnBoundary;
    procedure TestDecodeInputStripsBom;
    procedure TestDecodeInputInvalidUtf8ReportsError;
    procedure TestDecodeInputAfterLocalization;
    procedure TestDecodeInputCodePageDecodes;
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

function TTestUtf8.HasError(const D: TDocument; const APrefix: string): Boolean;
var
  I: Int;
begin
  Result := False;
  for I := 0 to D.ErrorCount() - 1 do
    if Pos(APrefix, D.ErrorAt(I)) >= 0 then
      Result := True;
end;

function TTestUtf8.WrittenUnicode(const ASource: string): string;
var
  D: TDocument;
  Buf: TOutBuffer;
begin
  D := TDocument.Create();
  try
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

procedure TTestUtf8.TestSanitizeValidTextUnchanged;
var
  Bad: Int;
begin
  Bad := -99;
  AssertEquals('plain', SanitizeUtf8('plain', Bad));
  AssertEquals(-1, Bad);
  Bad := -99;
  AssertEquals('café € 😀', SanitizeUtf8('café € 😀', Bad));
  AssertEquals(-1, Bad);
end;

procedure TTestUtf8.TestSanitizeRejectsOverlong;
var
  Bad: Int;
  Res: string;
begin
  Res := SanitizeUtf8(Chr($C0) + Chr($AF), Bad);
  AssertEquals(0, Bad);
  AssertEquals(6, Length(Res)); // two U+FFFD replacements
end;

procedure TTestUtf8.TestSanitizeRejectsSurrogate;
var
  Bad: Int;
  Res: string;
begin
  Res := SanitizeUtf8(Chr($ED) + Chr($A0) + Chr($80), Bad);
  AssertEquals(0, Bad);
  AssertEquals(9, Length(Res)); // three U+FFFD replacements
end;

procedure TTestUtf8.TestSanitizeRejectsAboveMaxCodePoint;
var
  Bad: Int;
  Res: string;
begin
  Res := SanitizeUtf8(Chr($F4) + Chr($90) + Chr($80) + Chr($80), Bad);
  AssertEquals(0, Bad);
  AssertEquals(12, Length(Res)); // four U+FFFD replacements
end;

procedure TTestUtf8.TestSanitizeRejectsLoneContinuation;
var
  Bad: Int;
  Res: string;
begin
  Res := SanitizeUtf8('a' + Chr($80) + 'b', Bad);
  AssertEquals(1, Bad);
  AssertEquals('a' + Chr($EF) + Chr($BF) + Chr($BD) + 'b', Res);
end;

procedure TTestUtf8.TestSanitizeRejectsTruncatedSequence;
var
  Bad: Int;
  Res: string;
begin
  Res := SanitizeUtf8('x' + Chr($E2) + Chr($80), Bad);
  AssertEquals(1, Bad);
  AssertEquals(1 + 3 + 3, Length(Res)); // 'x' + two U+FFFD
end;

procedure TTestUtf8.TestSanitizeReportsFirstBadOffset;
var
  Bad: Int;
begin
  SanitizeUtf8('ok' + Chr($FF) + 'more' + Chr($80), Bad);
  AssertEquals(2, Bad);
end;

procedure TTestUtf8.TestStripUtf8Bom;
begin
  AssertEquals('hello', StripUtf8Bom(Chr($EF) + Chr($BB) + Chr($BF) + 'hello'));
  AssertEquals('', StripUtf8Bom(Chr($EF) + Chr($BB) + Chr($BF)));
end;

procedure TTestUtf8.TestStripUtf8BomAbsent;
begin
  AssertEquals('hello', StripUtf8Bom('hello'));
  AssertEquals('héllo', StripUtf8Bom('héllo'));
end;

procedure TTestUtf8.TestTruncateEncodedUtf8Boundary;
var
  Cp: TCodePage;
begin
  Cp := CodePageForName('UTF-8');
  try
    AssertEquals('a', Cp.TruncateEncoded('aé', 2));
    AssertEquals('', Cp.TruncateEncoded('€', 1));
    AssertEquals('', Cp.TruncateEncoded('€', 2));
    AssertEquals('€', Cp.TruncateEncoded('€', 3));
    AssertEquals('aé', Cp.TruncateEncoded('aé', 3));
    AssertEquals('', Cp.TruncateEncoded('€', 0));
  finally
    Cp.Free();
  end;
end;

procedure TTestUtf8.TestTruncateEncodedCodePagePlainCut;
var
  Cp: TCodePage;
begin
  Cp := CodePageForName('ibm850');
  try
    AssertEquals('abc', Cp.TruncateEncoded('abcde', 3));
    AssertEquals('abcde', Cp.TruncateEncoded('abcde', 5));
  finally
    Cp.Free();
  end;
end;

procedure TTestUtf8.TestUnicodeHeaderTitleTruncatesOnBoundary;
var
  Data: string;
  I: Int;
begin
  // Title field starts at header offset 107 (48 bytes). 46 ASCII
  // chars + é (2 bytes) = 48 encoded bytes, capped at 47: the é
  // must not be split, so the field holds 46 'A' then NUL.
  Data := WrittenUnicode(':userdoc.' + #10 +
    ':title.' + RepeatChar('A', 46) + 'é' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':euserdoc.' + #10);
  for I := 0 to 45 do
    AssertEquals(Ord('A'), OrdAt(Data, 107 + I));
  AssertEquals(0, OrdAt(Data, 107 + 46));
  AssertTrue(OrdAt(Data, 107 + 46) <> $C3);
end;

procedure TTestUtf8.TestUnicodeTocTitleTruncatesOnBoundary;
var
  D: TDocument;
  Buf: TOutBuffer;
  Data: string;
  TocOff: Int;
  I: Int;
begin
  // One cell: TOC base size 5, cap 250. 249 'A' + é = 251 bytes,
  // so truncation must drop the whole é, not split it.
  D := TDocument.Create();
  try
    D.SetUnicodeMode(True);
    D.ParseString(':userdoc.' + #10 +
      ':h1 res=1.' + RepeatChar('A', 249) + 'é' + #10 +
      ':p. Hello' + #10 +
      ':euserdoc.' + #10);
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
  AssertEquals(254, OrdAt(Data, TocOff)); // hdrsize = base 5 + 249 title bytes
  for I := 0 to 248 do
    AssertEquals(Ord('A'), OrdAt(Data, TocOff + 5 + I));
end;

procedure TTestUtf8.TestUnicodeDictWordTruncatesOnBoundary;
var
  D: TDocument;
  Buf: TOutBuffer;
  Data: string;
  DictOff: Int;
begin
  // 253 'A' + é = 255 encoded bytes; dict word cap 254 must drop
  // the whole é (length byte 254, all 'A' bytes).
  D := TDocument.Create();
  try
    D.SetUnicodeMode(True);
    D.ParseString(':userdoc.' + #10 +
      ':h1 res=1. Heading' + #10 +
      ':p. ' + RepeatChar('A', 253) + 'é' + #10 +
      ':euserdoc.' + #10);
    D.Build();
    Buf := TOutBuffer.Create();
    try
      D.Write(Buf);
      Data := Buf.ToString();
    finally
      Buf.Free();
    end;
    DictOff := Int(D.Header().DictOffset);
  finally
    D.Free();
  end;
  AssertEquals(254, OrdAt(Data, DictOff));
  AssertEquals(Ord('A'), OrdAt(Data, DictOff + 253));
  AssertTrue(OrdAt(Data, DictOff + 254) <> $C3);
end;

procedure TTestUtf8.TestDecodeInputStripsBom;
var
  D: TDocument;
begin
  D := TDocument.Create();
  try
    D.SetUnicodeMode(True);
    AssertEquals(':userdoc.', D.DecodeInput('test.ipf',
      Chr($EF) + Chr($BB) + Chr($BF) + ':userdoc.'));
  finally
    D.Free();
  end;
end;

procedure TTestUtf8.TestDecodeInputInvalidUtf8ReportsError;
var
  D: TDocument;
begin
  D := TDocument.Create();
  try
    D.SetUnicodeMode(True);
    D.DecodeInput('test.ipf', ':userdoc.' + #10 + ':p. bad ' + Chr($FF) + #10);
    AssertTrue(HasError(D, 'Invalid UTF-8'));
    AssertTrue(HasError(D, ':2:'));
  finally
    D.Free();
  end;
end;

procedure TTestUtf8.TestDecodeInputAfterLocalization;
var
  D: TDocument;
begin
  D := TDocument.Create();
  try
    D.SetUnicodeMode(True);
    D.NlsTable().SetLocalization('en_US.UTF-8', '../../helper');
    D.DecodeInput('test.ipf', ':userdoc.' + #10 + ':p. bad ' + Chr($FF) + #10);
    AssertTrue(HasError(D, 'Invalid UTF-8'));
  finally
    D.Free();
  end;
end;

procedure TTestUtf8.TestDecodeInputCodePageDecodes;
var
  D: TDocument;
begin
  D := TDocument.Create();
  try
    // Default converter is ibm850: 0x82 decodes to 'é'.
    AssertEquals('café', D.DecodeInput('test.ipf', 'caf' + Chr($82)));
  finally
    D.Free();
  end;
end;

end.
