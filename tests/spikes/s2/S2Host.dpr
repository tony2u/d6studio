program S2Host;
{$APPTYPE CONSOLE}
uses
  Windows, SysUtils, Classes, Graphics, Controls, Forms, StdCtrls,
  DesignIntf, DesignEditors, Proxies, ComponentDesigner;

type
  TButtonProxy = class(TButton)
  end;

procedure Report(const S: string);
begin
  Writeln(S);
  Flush(Output);
end;

var
  F: TForm;
  B: TButton;
  CE: IComponentEditor;
  M: HMODULE;
begin
  Report('exe started');
  Report('designide60 loaded = ' + BoolToStr(GetModuleHandle('designide60.bpl') <> 0, True));
  Report('coreide60 loaded   = ' + BoolToStr(GetModuleHandle('coreide60.bpl') <> 0, True));
  Report('vcl60 loaded       = ' + BoolToStr(GetModuleHandle('vcl60.bpl') <> 0, True));
  try
    M := LoadPackage('dclstd60.bpl');
    Report('LoadPackage dclstd60 = ok, hmodule=' + IntToHex(M, 8));
  except
    on E: Exception do Report('LoadPackage dclstd60 FAILED: ' + E.ClassName + ': ' + E.Message);
  end;
  F := TForm.CreateNew(Application);
  try
    F.Name := 'Form1';
    B := TButton.Create(F);
    B.Parent := F;
    B.Name := 'Button1';
    B.Caption := 'Hello D6';
    Report('form=' + F.ClassName + ' button=' + B.ClassName + ' parentok=' + BoolToStr(B.Parent = F, True));
    try
      ChangeToProxyClass(B, TButtonProxy);
      Report('ChangeToProxyClass ok, class now = ' + B.ClassName);
    except
      on E: Exception do Report('ChangeToProxyClass FAILED: ' + E.ClassName + ': ' + E.Message);
    end;
    try
      CE := GetComponentEditor(B, nil);
      if CE = nil then Report('GetComponentEditor = nil')
      else Report('GetComponentEditor <> nil');
    except
      on E: Exception do Report('GetComponentEditor FAILED: ' + E.ClassName + ': ' + E.Message);
    end;
    B.Free;
  finally
    F.Free;
  end;
  Report('done');
end.
