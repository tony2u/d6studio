program S2Host2;
{$APPTYPE CONSOLE}
uses
  Windows, SysUtils, Classes, Graphics, Controls, Forms, StdCtrls,
  DesignIntf, DesignEditors, Proxies;

procedure Report(const S: string);
begin
  Writeln(S);
  Flush(Output);
end;

var
  F: TForm;
  B: TButton;
  S: TMemoryStream;
  T: TStringStream;
begin
  Report('exe started');
  F := TForm.CreateNew(Application);
  try
    F.Name := 'Form1';
    try
      CreateSubClass(F, 'TForm1', '', TForm);
      Report('CreateSubClass(form) ok, class = ' + F.ClassName);
    except
      on E: Exception do Report('CreateSubClass(form) FAILED: ' + E.ClassName + ': ' + E.Message);
    end;
    B := TButton.Create(F);
    B.Parent := F;
    B.Name := 'Button1';
    B.Caption := 'Hello D6';
    try
      CreateSubClass(B, 'TButton1', '', TButton);
      Report('CreateSubClass(button) ok, class = ' + B.ClassName + ' name = ' + B.Name);
    except
      on E: Exception do Report('CreateSubClass(button) FAILED: ' + E.ClassName + ': ' + E.Message);
    end;
    { now try ChangeToProxyClass to a second subclass made for another instance }
    try
      ChangeToProxyClass(B, F.ClassType);
      Report('ChangeToProxyClass(unrelated) returned, class = ' + B.ClassName);
    except
      on E: Exception do Report('ChangeToProxyClass(unrelated) FAILED: ' + E.ClassName + ': ' + E.Message);
    end;
    { DFM streaming of the designed form }
    S := TMemoryStream.Create;
    T := TStringStream.Create('');
    try
      S.WriteComponent(F);
      S.Position := 0;
      ObjectBinaryToText(S, T);
      Report('DFM streamed, ' + IntToStr(T.Size) + ' chars, first line: ' + Copy(T.DataString, 1, 40));
    finally
      T.Free;
      S.Free;
    end;
    B.Free;
  finally
    F.Free;
  end;
  Report('done');
end.
