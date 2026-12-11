object SplashForm: TSplashForm
  Left = 300
  Top = 200
  BorderStyle = bsNone
  Caption = 'D6 Studio'
  ClientHeight = 300
  ClientWidth = 450
  Color = clWhite
  Font.Charset = DEFAULT_CHARSET
  Font.Color = clWindowText
  Font.Height = -12
  Font.Name = 'Arial'
  Font.Style = []
  OldCreateOrder = False
  Position = poDesigned
  OnCreate = FormCreate
  PixelsPerInch = 96
  TextHeight = 15
  object imgSplash: TImage
    Left = 0
    Top = 0
    Width = 450
    Height = 300
  end
  object lblStatus: TLabel
    Left = 12
    Top = 282
    Width = 279
    Height = 14
    Alignment = taLeftJustify
    AutoSize = False
    Font.Charset = DEFAULT_CHARSET
    Font.Color = 1973790
    Font.Height = -11
    Font.Name = 'Tahoma'
    Font.Style = [fsBold]
    ParentFont = False
    Transparent = True
  end
end