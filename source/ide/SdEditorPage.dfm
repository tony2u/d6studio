object EditorPage: TEditorPage
  Left = 0
  Top = 0
  Width = 600
  Height = 400
  AutoScroll = False
  TabOrder = 0
  object DesignPanel: TPanel
    Left = 0
    Top = 0
    Width = 600
    Height = 400
    Align = alClient
    BevelOuter = bvNone
    ParentColor = True
    TabOrder = 0
    Visible = False
  end
  object AutoTimer: TTimer
    Enabled = False
    Interval = 200
    OnTimer = AutoTimerTick
    Left = 8
    Top = 8
  end
  object HintTimer: TTimer
    Enabled = False
    Interval = 100
    OnTimer = HintTimerTick
    Left = 40
    Top = 8
  end
  object DocTimer: TTimer
    Enabled = False
    Interval = 300
    OnTimer = DocTimerTick
    Left = 168
    Top = 8
  end
  object IdentTimer: TTimer
    Enabled = False
    Interval = 250
    OnTimer = IdentTimerTick
    Left = 72
    Top = 8
  end
  object NameTimer: TTimer
    Enabled = False
    OnTimer = NameTimerTick
    Left = 104
    Top = 8
  end
  object ErrorTimer: TTimer
    Enabled = False
    OnTimer = ErrorTimerTick
    Left = 136
    Top = 8
  end
  object UnusedTimer: TTimer
    Enabled = False
    Interval = 1500
    OnTimer = UnusedTimerTick
    Left = 200
    Top = 8
  end
  object LensTimer: TTimer
    Enabled = False
    Interval = 2000
    OnTimer = LensTimerTick
    Left = 232
    Top = 8
  end
  object OverrideTimer: TTimer
    Enabled = False
    Interval = 2000
    OnTimer = OverrideTimerTick
    Left = 264
    Top = 8
  end
  object SpellTimer: TTimer
    Enabled = False
    OnTimer = SpellTimerTick
    Left = 296
    Top = 8
  end
  object GhostTimer: TTimer
    Enabled = False
    Interval = 250
    OnTimer = GhostTimerTick
    Left = 328
    Top = 8
  end
end
