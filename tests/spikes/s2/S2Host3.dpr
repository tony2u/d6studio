program S2Host3;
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
  B1, B2: TButton;
  Fr1, Fr2: TFrame;
  CE: IComponentEditor;
begin
  Report('exe started');
  F := TForm.CreateNew(Application);
  try
    F.Name := 'Form1';
    B1 := TButton.Create(F);
    B1.Parent := F;
    B1.Name := 'Button1';
    CreateSubClass(B1, 'TButton1', '', TButton);
    Report('B1 class = ' + B1.ClassName);
    B2 := TButton.Create(F);
    B2.Parent := F;
    B2.Name := 'Button2';
    ChangeToProxyClass(B2, B1.ClassType);
    Report('B2 class after ChangeToProxyClass = ' + B2.ClassName + ' (expected TButton1)');
    CE := GetComponentEditor(B2, nil);
    Report('GetComponentEditor(B2) <> nil = ' + BoolToStr(CE <> nil, True));
    Fr1 := TFrame.Create(F);
    Fr1.Name := 'Frame1';
    CreateSubClass(Fr1, 'TFrame1', '', TFrame);
    Fr2 := TFrame.Create(F);
    Fr2.Name := 'Frame2';
    ChangeToProxyClass(Fr2, Fr1.ClassType);
    Report('Fr2 class after ChangeToProxyClass = ' + Fr2.ClassName + ' (expected TFrame1)');
    Fr2.Free;
    Fr1.Free;
    B2.Free;
    B1.Free;
  finally
    F.Free;
  end;
  Report('done');
end.
