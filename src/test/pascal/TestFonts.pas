unit TestFonts;

interface

uses
  SysUtils, blaise.testing, fonts, outbuffer, codepage;

type
  TTestFonts = class(TTestCase)
  published
    procedure TestWriteConvertsFaceNameWithConverter;
  end;

implementation

procedure TTestFonts.TestWriteConvertsFaceNameWithConverter;
var
  Fonts: TFontCollection;
  Buf: TOutBuffer;
  Data: string;
  Cp: TCodePage;
  Idx: Byte;
begin
  Fonts := TFontCollection.Create();
  Cp := CodePageForName('ibm850');
  try
    Fonts.SetConverter(Cp);
    AssertTrue(Fonts.Add('Fönth', 10, 6, 850, Idx));
    Buf := TOutBuffer.Create();
    try
      Fonts.Write(Buf);
      Data := Buf.ToString();
      AssertEquals(Ord('F'), OrdAt(Data, 0));
      AssertEquals($94, OrdAt(Data, 1));  // ö in CP850
      AssertEquals(33, Length(Data) - 6);  // 33-byte name field
      AssertEquals(10, OrdAt(Data, 33) + OrdAt(Data, 34) * 256);
    finally
      Buf.Free();
    end;
  finally
    Cp.Free();
  end;
end;

end.
