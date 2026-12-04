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
    Left = 200
    Top = 257
    Width = 239
    Height = 14
    Alignment = taRightJustify
    AutoSize = False
    Font.Charset = DEFAULT_CHARSET
    Font.Color = 12880
    Font.Height = -11
    Font.Name = 'Tahoma'
    Font.Style = [fsBold]
    ParentFont = False
    Transparent = True
  end
end