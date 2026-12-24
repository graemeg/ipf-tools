unit TestStrings;

interface

uses
  SysUtils, blaise.testing, strings, outbuffer, codepage;

type
  TTestStrings = class(TTestCase)
  published
    procedure TestWriteConvertsWithConverter;
  end;

implementation

procedure TTestStrings.TestWriteConvertsWithConverter;
var
  Table: TStringTable;
  Buf: TOutBuffer;
  Data: string;
  Cp: TCodePage;
begin
  Table := TStringTable.Create();
  Cp := CodePageForName('ibm850');
  try
    Table.SetConverter(Cp);
    Table.Add('café');
    Buf := TOutBuffer.Create();
    try
      Table.Write(Buf);
      Data := Buf.ToString();
      AssertEquals(5, OrdAt(Data, 0));  // 4 encoded bytes + 1
      AssertEquals($82, OrdAt(Data, 4));  // é in CP850
    finally
      Buf.Free();
    end;
  finally
    Cp.Free();
  end;
end;

end.
