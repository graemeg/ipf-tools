unit TestNlsLocale;

interface

uses
  SysUtils, blaise.testing, Streams, nls, outbuffer;

type
  TTestNlsLocale = class(TTestCase)
  published
    procedure TestSetLocalizationExactLocale;
    procedure TestSetLocalizationFallsBackToDefault;
    procedure TestSetLocalizationMissingConfigRaises;
    procedure TestLoadNlsFileBulletsClosersAndFont;
    procedure TestLoadNlsFileGrammarRanges;
    procedure TestEntityFileNonAsciiFirstChar;
    procedure TestEntityFileCp850;
    procedure TestGrammarRangesAreCodePoints;
    procedure TestWriteDbcsLayout;
    procedure TestWriteUsesConfiguredCountryAndCodePage;
  end;

implementation

procedure WriteFile(const APath, AContent: string);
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

function WordAt(const Data: string; APos: Int): Int32;
begin
  Result := OrdAt(Data, APos) + OrdAt(Data, APos + 1) * 256;
end;

procedure MakeConfigDir;
begin
  ForceDirectories('infwright-locale');
  WriteFile('infwright-locale/nlsconf.txt',
    '# locale    nls file        entity file     ICU converter   country  codepage' + #10 +
    'en_US       en_US.nls       entity.txt      ibm850          1        850' + #10 +
    'ja_JA       ja_JA.nls       enti0932.txt    ibm943          81       932' + #10 +
    'default     en_US.nls       entity.txt      ibm437          1        437' + #10);
  WriteFile('infwright-locale/en_US.nls',
    'Note="Note&colon."' + #10 +
    'ulItemId1=' + Chr(7) + #10 +   // CP850 0x07: bullet
    'ulItemId2=-' + #10 +
    'ulItemId3=--' + #10 +
    'olClose1=.' + #10 +
    'olClose2=)' + #10);
  WriteFile('infwright-locale/ja_JA.nls',
    'Note="Note&colon."' + #10 +
    'ulItemId1=o' + #10 +
    'ulItemId2=-' + #10 +
    'ulItemId3=' + #10 +
    'cgraphicFontFaceName=MINCHO' + #10 +
    'cgraphicFontWidth=6' + #10 +
    'cgraphicFontHeight=8' + #10 +
    'Grammar' + #10 +
    'Words=a-z+A-Z+0-9' + #10 +
    'eGrammar' + #10);
  WriteFile('infwright-locale/entity.txt', 'amp; &' + #10);
  WriteFile('infwright-locale/enti0932.txt', 'amp; &' + #10);
end;

procedure TTestNlsLocale.TestSetLocalizationExactLocale;
var
  N: TNls;
begin
  MakeConfigDir();
  N := TNls.Create();
  try
    N.SetLocalization('ja_JA', 'infwright-locale');
    AssertEquals(81, Int32(N.Country()));
    AssertEquals(932, Int32(N.CodePage()));
    AssertTrue('ja_JA converter is DBCS', N.Converter().IsDBCS());
    AssertEquals('MINCHO', N.CGraphicFontFace());
    AssertEquals(6, Int32(N.CGraphicFontWidth()));
    AssertEquals(8, Int32(N.CGraphicFontHeight()));
    AssertEquals('o', N.UlBullet(0));
    AssertEquals('-', N.UlBullet(1));
    AssertEquals('o', N.UlBullet(3));   // level mod 3
    AssertEquals('Note&colon.', N.NoteText());
  finally
    N.Free();
  end;
end;

procedure TTestNlsLocale.TestSetLocalizationFallsBackToDefault;
var
  N: TNls;
begin
  MakeConfigDir();
  N := TNls.Create();
  try
    N.SetLocalization('xx_YY', 'infwright-locale');
    AssertEquals(437, Int32(N.CodePage()));
    AssertTrue('default converter is SBCS', not N.Converter().IsDBCS());
  finally
    N.Free();
  end;
end;

procedure TTestNlsLocale.TestSetLocalizationMissingConfigRaises;
var
  N: TNls;
  Raised: Boolean;
begin
  Raised := False;
  N := TNls.Create();
  try
    try
      N.SetLocalization('en_US', 'infwright-locale-missing');
    except
      on Exception do
        Raised := True;
    end;
  finally
    N.Free();
  end;
  AssertTrue('missing nlsconf.txt raises', Raised);
end;

procedure TTestNlsLocale.TestLoadNlsFileBulletsClosersAndFont;
var
  N: TNls;
begin
  MakeConfigDir();
  N := TNls.Create();
  try
    N.LoadNlsFile('infwright-locale/en_US.nls');
    // CP850 0x07 decodes to U+0007 (primary |0 mapping); encoding
    // it back yields 0x07 again, as in C++.
    AssertEquals(Chr(7), N.UlBullet(0));
    AssertEquals('-', N.UlBullet(1));
    AssertEquals('--', N.UlBullet(2));
    AssertEquals('.', N.OlClose(0));
    AssertEquals(')', N.OlClose(1));
    AssertEquals('.', N.OlClose(2));   // level mod 2
  finally
    N.Free();
  end;
end;

procedure TTestNlsLocale.TestLoadNlsFileGrammarRanges;
var
  N: TNls;
begin
  MakeConfigDir();
  N := TNls.Create();
  try
    N.LoadNlsFile('infwright-locale/ja_JA.nls');
    AssertEquals(6, N.DbcsRangeCount());
    // First range: 'a'-'z' = $61-$7A; last: '0'-'9' = $30-$39.
    AssertEquals($61, Int32(N.DbcsRangeAt(0)));
    AssertEquals($7A, Int32(N.DbcsRangeAt(1)));
    AssertEquals($30, Int32(N.DbcsRangeAt(4)));
    AssertEquals($39, Int32(N.DbcsRangeAt(5)));
  finally
    N.Free();
  end;
end;

procedure TTestNlsLocale.TestEntityFileNonAsciiFirstChar;
var
  N: TNls;
begin
  N := TNls.Create();
  try
    // helper/nlsconf.txt: en_US.UTF-8 uses the utf-8 converter and
    // enti0000.txt, whose first character is a multi-byte UTF-8
    // sequence. The split must be after the first code point.
    N.SetLocalization('en_US.UTF-8', '../../helper');
    AssertEquals(Chr($E2) + Chr($80) + Chr($94), N.EntityChar('&mdash.'));
    AssertEquals(Chr($C3) + Chr($A9), N.EntityChar('&ea.'));
  finally
    N.Free();
  end;
end;

procedure TTestNlsLocale.TestEntityFileCp850;
var
  N: TNls;
begin
  // TNls.Create installs the ibm850 converter; helper/entity.txt is
  // raw CP850 (0x82 = U+00E9).
  N := TNls.Create();
  try
    N.LoadEntityFile('../../helper/entity.txt');
    AssertEquals(Chr($C3) + Chr($A9), N.EntityChar('&ea.'));
  finally
    N.Free();
  end;
end;

procedure TTestNlsLocale.TestGrammarRangesAreCodePoints;
var
  N: TNls;
begin
  N := TNls.Create();
  try
    // jaJAUTF8.nls: Words=0-9+A-Z+a-z+FULLWIDTH DIGIT ZERO..NINE...
    // Ranges must hold code points, not UTF-8 bytes.
    N.SetLocalization('ja_JA.UTF-8', '../../helper');
    AssertEquals(12, N.DbcsRangeCount());
    AssertEquals($30, Int32(N.DbcsRangeAt(0)));
    AssertEquals($39, Int32(N.DbcsRangeAt(1)));
    AssertEquals($FF10, Int32(N.DbcsRangeAt(6)));
    AssertEquals($FF19, Int32(N.DbcsRangeAt(7)));
    AssertEquals($FF21, Int32(N.DbcsRangeAt(8)));
    AssertEquals($FF3A, Int32(N.DbcsRangeAt(9)));
    AssertEquals($FF41, Int32(N.DbcsRangeAt(10)));
    AssertEquals($FF5A, Int32(N.DbcsRangeAt(11)));
  finally
    N.Free();
  end;
end;

procedure TTestNlsLocale.TestWriteDbcsLayout;
var
  N: TNls;
  OutBuf: TOutBuffer;
  Data: string;
begin
  MakeConfigDir();
  N := TNls.Create();
  try
    N.SetLocalization('ja_JA', 'infwright-locale');
    OutBuf := TOutBuffer.Create();
    try
      AssertEquals(0, Int32(N.Write(OutBuf)));
      // CountryDef (12) + TEXT grammar (4 + 3 ranges*2*2) + GRAPHIC (4).
      AssertEquals(32, Int32(N.ByteLength()));
      Data := OutBuf.ToString();
      AssertEquals(12, WordAt(Data, 0));
      AssertEquals(81, WordAt(Data, 6));
      AssertEquals(932, WordAt(Data, 8));
      // TEXT grammar def starts at 12: size 16, type 1, format 1.
      AssertEquals(16, WordAt(Data, 12));
      AssertEquals(1, OrdAt(Data, 14));
      AssertEquals(1, OrdAt(Data, 15));
      AssertEquals($61, WordAt(Data, 16));
      // GRAPHIC grammar def at 28: size 4, type 2, format 1, no ranges.
      AssertEquals(4, WordAt(Data, 28));
      AssertEquals(2, OrdAt(Data, 30));
      AssertEquals(1, OrdAt(Data, 31));
    finally
      OutBuf.Free();
    end;
  finally
    N.Free();
  end;
end;

procedure TTestNlsLocale.TestWriteUsesConfiguredCountryAndCodePage;
var
  N: TNls;
  OutBuf: TOutBuffer;
  Data: string;
begin
  MakeConfigDir();
  N := TNls.Create();
  try
    N.SetLocalization('en_US', 'infwright-locale');
    OutBuf := TOutBuffer.Create();
    try
      N.Write(OutBuf);
      Data := OutBuf.ToString();
      AssertEquals(1, WordAt(Data, 6));
      AssertEquals(850, WordAt(Data, 8));
      AssertEquals(84, Int32(N.ByteLength()));
    finally
      OutBuf.Free();
    end;
  finally
    N.Free();
  end;
end;

end.
