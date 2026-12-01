# Delphi 6 Studio（d6studio）：可行性评估与实施计划

> 结论先行：**可行**。它不是"从零写一个 IDE"，而是"把 d7studio 的 23 万行 IDE 源码 + RTL/VCL 现代化补丁，移植到 Delphi 6 / 编译器 14.0，同时守住 D6 的二进制兼容"。
> 难度 **中高**，现实工作量约 **100 人日**（乐观 70，保守 140）。
> 真正的风险不在"能不能编译"，而在两处硬约束：**D6 的 VCL 类布局不能变**（否则 designide60.bpl / dcl*60.bpl / 第三方 DCU 全部失效），以及 **D6 根本没有主题子系统**（Themes / UxTheme / XPMan 都不存在）。
> 本文件只做评估与计划，不含实现代码。

---

## 0. 已确定的决策（2026-11-30）

| # | 问题 | 决定 |
|---|---|---|
| 1 | 范围 | **IDE + 完整补丁**（D6 用户项目同样现代化） |
| 2 | D6 基线 | **仅 Update 2 英文**，与当前开发机一致 |
| 3 | 视觉标准 | **先 2a（功能可用），再 2b（移植 D7 主题绘制）；最终版必须完成 2b** |
| 4 | 专家兼容 | **只保证 D6 OTA 子集** |
| 5 | 代码组织 | **独立 fork**，单独维护，代码放在 `d6studio\` |
| 6 | 交付形态 | 与 d7studio 一致（EXE + 补丁安装器 + 可还原）；**安装器要能在干净虚拟机里测试** |

由此确定的四个直接结论：
1. `d6studio\` 是独立代码树（从 d7studio 复制一份后独立演进），不回头追 d7studio 的更新；上游修复按需手工挑选。
2. 补丁只需一个变体（`Update2`，英文），但安装器仍必须**只读注册表定位 D6、按 SHA-256 识别文件、失败即恢复**，并能在干净 VM 上从零安装与还原。
3. 主题必须做完 2b，因此 VCL 补丁不能停在"能编译"，WP2 不能压缩。
4. fork 已建立：2026-11-30 将 d7studio 全量复制到 `d6studio\`（875 个文件、26.5 MB，含源码/补丁/组件/文档），后续只在此树演进；本 PLAN.md 保留在树根。上游同日发布 1.1.0.2，已同步：差异只有 IDE 源码与 W11 组件（31 个文件，新增 `SdCaptionBox.pas`、`W11D2D.pas`），`patch\`（RTL/VCL 现代化源码）在 1.1.0.1 与 1.1.0.2 之间**逐字节相同**，所以 Phase 1/2 的合并依据不受影响。

---

## 1. 目标与边界

### 1.1 交付物

| 编号 | 交付物 | 说明 |
|---|---|---|
| D1 | `d6studio.exe` | 现代 IDE：Scintilla 编辑器、代码洞察、调试器、表单设计器、组件面板、Git、AI、导入/迁移等（继承 d7studio 功能集） |
| D2 | Delphi 6 的 RTL/VCL 现代化补丁 | 形式同 d7studio/patch：只含 delta + 新单元，就地打补丁，可还原；对 D6 Update 2 变体做 SHA-256 识别 |
| D3 | 安装器 / 卸载器 / 还原脚本 | 与 d7studio 同构（Elevated PowerShell + 备份/回滚） |
| D4 | 文档 | 现代化特性说明、与 D6 的差异、开发者须知、补丁审计方法 |

### 1.2 非目标

- 不做 64 位、不做跨平台、不做 CLX。
- 不追求与 D6Studio 100% 功能等价：D7 专有的 OTA 接口/Code Insight 扩展在 D6 上按 D6 ToolsAPI 裁剪。
- 不重新实现设计器；继续复用 Borland 的 `designide60.bpl` + `dcl*60.bpl`（这是 D6 上唯一可行的设计器路线）。

### 1.3 硬约束（决定了整个技术路线）

1. **ABI 冻结**：运行期 VCL 必须与 `designide60.bpl`、`dcl*60.bpl`、以及用户已有的第三方 DCU/BPL 二进制兼容。等价于：
   - 不得给已有 VCL 类**增加字段**（`TCustomForm`、`TApplication`、`TCustomComboBox`、`TPageControl`、`TToolBar`、`TCustomPanel`、`TStrings`、`TThread`、ActnMan 各类……）；
   - 不得改变已有方法的签名、调用约定、虚方法顺序；
   - 只能"追加"：新方法、新属性、新枚举成员（集合仍 ≤32 位）、新单元、新导出。
2. **运行时 VCL 必须唯一**：`designide60.bpl` 链接的是 `vcl60.bpl`。IDE 若静态链接自己的 VCL 副本，设计器会在"另一个 VCL"上工作，RTTI/`is`/DFM 流式全部错乱。所以**必须就地替换 `rtl60/vcl60/...` 运行时包**，与 d7studio 的做法一致。换句话说：补丁不是"给用户项目的增值项"，而是 IDE 能运行的前提。
3. **补丁不得携带 Borland 代码**：只能发 delta（在用户本机用自己的文件还原），沿用 d7studio 的合规模型。

---

## 2. 现状取证（已量化的事实）

以下全部在本机实测（D6 Update 2 + 已被 d7studio 打补丁的 D7 Update 1）。

### 2.1 两套源码的规模

| 项 | Delphi 6 | Delphi 7（已现代化） |
|---|---|---|
| Source 下 `.pas` | 549 | 709 |
| 主题相关（Themes/UxTheme/XPMan） | **无** | 有（Themes 1816 行、UxTheme 3226 行） |
| `TFrame` / `DoubleBuffered` / `WorkareaRect` / `UTF8Encode` | 有 | 有 |
| 编译器内建 `UInt64` | **无** | 有（编译器级，非 System.pas 声明） |
| 运行时包 | `rtl60/vcl60/vclx60/dbrtl60/vcldb60`（SysWOW64） | `*70`（Bin） |

### 2.2 d7studio 的补丁可移植性（关键可行性证据）

d7studio 的补丁只改 38 个 Borland 文件。把这 38 个文件的"现代化改动"用三方合并打到 D6 源文件上（base = D7 原版，ours = D7 现代化版，theirs = D6 版）：

| 指标 | 数值 |
|---|---|
| 冲突块总数 | **30** |
| 冲突最多的文件 | ActnMan 5、System 4、Tabs 3、CheckLst 3、StdCtrls 3、Forms 2、ComCtrls 2 |
| 零冲突文件 | UrlMon、Outline、ImgList 等 |
| 冲突占合并后行数比例 | < 0.5%（如 ComCtrls 21,269 行仅 2 处） |

即：**D7 的 6.0→7.0 演进与现代化的改动几乎是正交的**，补丁可以搬。冲突集中在"两边都动过的段落"，可逐个手工裁决。

参考量级：
- D6→D7 原始差异（38 文件）：**+12,322 / −5,179 行**（SysUtils +5,786/−2,595、System +954/−1,105、ActnMan +1,424/−380、Classes +784/−368、ComCtrls +611/−155）。
- D7 原版→D7 现代化版：**+22,867 / −1,594 行**（其中 getmem.inc +12,445、ShlObj +1,746、ImgList +1,396、CommCtrl +1,256、Dialogs +947）。

### 2.3 ToolsAPI / 设计包

| 项 | 数值 | 含义 |
|---|---|---|
| ToolsAPI 接口数 | D6 **100** / D7 **127** | D7 是超集，D6 无独有接口 |
| D7 独有接口 | **27**（IOTAServices60、IOTAEditorServices60、IOTACodeInsight*、IOTAHighlighter、IOTAMessageServices50/60、IOTAThread60、IOTAToolsFilter* …） | 全部是"追加型"，可裁剪 |
| IDE 从 designide70 导入的符号 | 251 | — |
| 这 251 个里 designide60 缺的 | **8**（6 个是 D7 新增 Code Insight 接口类型 + `Vcleditors.RegActions/UnRegActions`） | 设计器 API 基本齐备 |
| IDE 从 vcl70 导入的符号 | 822（缺 14） | 缺的全是 Themes/DPI（主题子系统） |
| IDE 从 rtl70 导入的符号 | 699（缺 38） | TFormatSettings、Variants 内部例程、UxTheme、Utf8Mode、TStrings.NameValueSeparator/GetValueFromIndex、StrUtils.PosEx |
| designide 单元（IDE 用了 16 个） | designide60 全部具备（DesignIntf、DesignEditors、Proxies、ComponentDesigner、PicEdit、DeskUtil、DeskForm、DockForm、DesignWindows、DesignMenus、IStreams、EditIntf、FileIntf、Events、ExptIntf、ToolIntf、ToolsAPI、VCLeditors） | 设计器路线成立 |
| coreide 导出 | coreide60 **10,074** / coreide70 **10,524** | 专家兼容所需的 `GetTextAtLine`、`GetAttributeAtPos`、`MarkLinesDirty`、`EdRefresh`、`TIVCSClient`、`TCompilerOptions`、`TResEntry` 在 coreide60 中都存在 |

### 2.4 IDE 源码对 D7 的依赖面（很小）

| 依赖项 | 数量 | 备注 |
|---|---|---|
| `Themes` 单元 | 12 个文件 | — |
| `ThemeServices` 调用 | 20 处 | 设计器绘制、边框等 |
| `UxTheme` 单元 | 3 个文件 | — |
| `XPMan` 引用 | 2 处（仅字符串/注释） | 换成 ModernMan 逻辑 |
| DFM 里的 `ParentBackground` | **122 行 / 80 个 DFM** | D6 VCL 无此属性 → 唯一真正的 DFM 阻塞项 |
| DFM 里其他 D6 缺失属性 | **0** | `DesignSize`/`TextHeight` 在 D6 也由 `DefineProperties` 提供 |
| DFM 里 D7 专有 VCL 类 | **0** | 159 个类全部在 D6 中存在 |
| `UInt64`（IDE 源码） | 2 处 | 编译器级缺失 |
| `TFormatSettings` | 1 处（SdCompBar） | — |
| `NameValueSeparator` | 2 处 | — |
| 27 个 D7 专有 OTA 接口的使用 | 每个 1–2 行，最多 38 行（IOTAMessageGroup） | 可条件裁剪 |

### 2.5 与版本无关、可直接复用的部分

- **Scintilla 集成**：`Scintilla.dll` + `Lexilla.dll`（预编译 32 位）与 Delphi 版本无关。
- **UTF-8 编译技巧**：`dcc32u8.exe` 与 `dcc32.exe` **字节完全相同**，只是旁边多了 `dcc32u8.exe.manifest`（`activeCodePage=UTF-8`）。D6 照做即可。
- **FastMM4**：源码有 `VER140 / Delphi6` 分支（`BCB6OrDelphi6AndUp`），D6 可编译。
- **manifest 单元**：ModernMan/ModernManUtf8 只有 26/33 行，纯资源；D6 可直接用。
- **UxTheme.pas**：用 D6 编译器实测 **0 错误**编译通过；Themes.pas 只差 `ShellScaling.dcu`。
- **IDE 主体**：设计器宿主、编辑器、调试器、专家、W11 组件、Git、AI 等约 23 万行中的 **95%+ 可原样复用**。

---

## 3. 可行性逐项判定

| 问题 | 判定 | 依据 |
|---|---|---|
| IDE 源码能在 D6 编译？ | **能** | D7 专有 API 的接触面约 100–200 行；其余是 D6 已有的 RTL/VCL API |
| 设计器能复用 Borland 设计包？ | **能（待 spike 确认行为差异）** | designide60 具备全部 16 个所需单元；缺的 8 个符号是 D7 追加项 |
| RTL/VCL 现代化能移植？ | **能** | 三方合并仅 30 处冲突；补丁以"追加"为主 |
| UTF-8 模式能实现？ | **能** | dcc32u8 技巧与 Utf8Mode shim 与版本无关；D6 有 UTF8Encode |
| 每显示器 DPI 能实现？ | **能，但有边界** | 只能在"不改类布局"的前提下做；designide60 的对话框由 VCL 创建，会跟随缩放，但 Borland 手绘/固定尺寸的部分可能模糊 |
| 补丁/安装器能做？ | **能，但要自己写生成器** | d7studio 只发布了 `patch.ps1`（应用/还原），**生成器 `build.ps1` 未随仓库发布**，需要重写 delta 生成 + 包重编译流水线 |
| 第三方专家能跑？ | **大概率能，需实测** | D6 OTA 是子集；coreide60 具备关键导出；CnWizards/GExperts 的 D6 版用的是 D6 OTA |

---

## 4. 坑（按严重程度分级）

### P0 — 会直接毁掉路线

**P0-1 给 VCL 类加字段 = 全线崩塌**
D7 相对 D6 在核心类上加了字段（实测）：`TCustomForm` +`FScreenSnap/FSnapBuffer`、`TApplication` +`FModalLevel/FOnModalBegin/FOnModalEnd`、`TCustomComboBox` +`FAutoCloseUp`、`TPageControl` +`FInSetActivePage`、`TToolBar` +`FTransparentSet/FHideClippedButtons`、`TCustomPanel` +`FParentBackgroundSet`、`TStrings` +`FNameValueSeparator`、`TThread` +`FSynchronize`、`TCustomActionManager` +10 个字段……
**影响**：`designide60.bpl` 里 `TCustomForm`/`TPanel` 的子类按旧偏移放自己的字段 → 内存错乱；D6 自带的 dcl 包同理。
**对策**：
- 只允许追加方法与属性；主题/DPI 需要的"状态"用三种手段替代：①既有 `FControlStyle` 集合位（`csParentBackground`/`csNeedsBorderPaint` 追加到枚举尾部，集合仍是 4 字节，**布局不变**）；②侧表（`TObject → 状态` 的哈希/列表，d7studio 已用 `TFrameDpiTracker` 侧对象做过同类事）；③全局/每窗口表。
- 建立"ABI 守门"检查：每次构建后对比补丁前后 `rtl60/vcl60` 的**类实例大小与 VMT 布局**（可用 `tdump` + 自写比对），任何字段变化即失败。

**P0-2 D6 没有主题子系统**
D6 完全没有 `Themes.pas`/`UxTheme.pas`/`XPMan.pas`；而 IDE 12 个单元用 `Themes`、20 处 `ThemeServices`、122 行 DFM `ParentBackground`。
**影响**：不解决就编译不过；勉强删掉则界面回到 D6 的经典外观，且 DFM 流式报 "Property ParentBackground does not exist"。
**对策**（分两步，见 WP2）：
- 2a 功能优先：把 D7 的 `UxTheme.pas`（3,226 行，已证 D6 可编译）+ `Themes.pas` 子集移植为新单元；`TWinControl.ParentBackground` 属性用控制样式位实现（无字段）；`stored` 用函数比较默认值，保证 `ParentBackground = False` 仍会被写回 DFM。
- 2b 视觉还原：把 D7 VCL 的主题绘制分支（Menus/ToolBar/PageControl/TreeView/ListView/Buttons/Panel）按需移植。

**P0-3 编译器没有 `UInt64`**
D7 的 `UInt64` 是编译器内建类型，D6 无法声明。现代化源码里有 **57 行**使用（Windows.pas、WindowsEx.pas、DwmApi.pas、ToolsAPI.pas）。
**影响**：WindowsEx（10,052 行）大量指针/句柄/尺寸运算，直接替换可能引入无符号语义错误。
**对策**：`UInt64 → Int64`（数值域内）或 `NativeUInt`；逐处审查比较、移位、除法；必要时拆成两个 32 位。写一组单元测试覆盖边界。

### P1 — 会显著增加工作量或限制功能

**P1-1 OTA 版本差**：27 个 D7 专有接口；否则 `ToolsAPI.pas` 一旦"升级"成 D7 版，`designide60.bpl`（用 D6 ToolsAPI 编译）会 QueryInterface 到错位的 vtable。
**对策**：`ToolsAPI.pas` 保持 D6 原版声明（GUID 与方法顺序一字不改）；IDE 需要的扩展接口放到私有单元，不进入 `ToolsAPI`；IDE 的 OTA 对象只在 D6 接口上对外暴露。D7 专有实现（`IOTACodeInsightViewer`、`IOTAHighlighter`、`IOTAMessageServices50/60` 等）用 `{$IFDEF}` 整体裁掉，功能上对应"D6 专家看不到这些扩展"。

**P1-2 designide60 与 designide70 的行为差异**：D6Studio 的设计器深度依赖 `Proxies.ChangeToProxyClass`、`IDesigner`、设计通知、属性编辑器注册。D6 的 designide60 是更早的版本（缺 8 个符号，其中 `Vcleditors.RegActions` 是 IDE 的 `InstallIdeHooks` 直接引用的）。
**对策**：**已由 S2 关闭主要风险**——d7studio 并不使用 Borland 的 `TDesigner`，而是自己实现 `IDesigner`；它真正依赖的是 `Proxies.CreateSubClass/ChangeToProxyClass`（proxy 类缓存）、设计包注册与 DFM 流式，这三项在 D6 上实测可用。剩余：`RegActions/UnRegActions` 改为条件编译（D6 上跳过 IDE 动作注册），并逐项处理缺的 8 个符号。

**P1-3 包名/路径/注册表的硬编码**：`Software\Borland\Delphi\7.0`、`designide70.bpl`、`dclstd70/dcldb70/dclsmp70`、`coreide70.bpl`、`LIBSUFFIX '70'`、`.dof` 的 `FileVersion=7.0`、bugreport 的 `rtl70/vcl70/...`、Debug DCU 路径 `$(DELPHI)\Lib\Debug`、`FramesBitmapModule`。
**对策**：抽出 `SdTarget.pas`（约 30 处常量），一处切换；`coreide60.bpl` 的 frames 位图资源名要单独核对。

**P1-4 编译器集成差异（14.0 vs 15.0）**：`-V`（TD32）、`-B`、`-$D`、`-LU`、包编译、`.dof/.cfg` 写法、警告编号（H2xxx 集合不同）、输出消息格式。
**对策**：S4 已确认 `dcc32 -?` 帮助文本除版本号外逐字节相同、错误消息格式相同；包编译、`-B/-LU` 与警告编号在 WP1 首日建一条最小测试线复核，消息解析仍按版本分支。

**P1-5 调试器符号**：IDE 自带 TD32 解析（`SdDbgTD32`）。D6 的 `dcc32 -V` 产生的 TD32 段/版本可能与 D7 不同。
**对策**：S3 已静态确认 D6 与 D7 的 EXE 尾部都是 `FB09` 签名；M1 时用真实 D6 工程复测 `SdDbgTD32` 的解析路径，不兼容再补版本分支。

**P1-6 设计包加载**：D6 的 46 个 `dcl*60.bpl` 要在打了补丁的 `vcl60` 上加载；`PACKAGEINFO` 格式相同，但包内可能检查 VCL 版本，或按资源名取位图。
**对策**：逐个加载冒烟，记录失败清单；必要时跳过个别包。

**P1-7 补丁生成器与"包重建"流水线缺失**：d7studio 仓库只发布应用脚本，`build.ps1` 不在其中；而 Borland 也没有提供 `rtl60/vcl60` 的 `.dpk`（D6 安装目录里只有 Demo 的包工程）。
**对策**：照 d7studio 的构建模型自写：①用 `CreateDeltaW` 生成 delta（已实测可逐字节复现 d7studio 的 delta）；②从 Borland BPL 读包元数据（description / unit 列表 / requires / 加载地址）生成 `.dpk`，未改动的单元直接链接 Borland 的 DCU；③生成 manifest；④把"重编译后的包导出表 ⊇ Borland 导出表"作为构建门禁（`tdump -ee` 比对）。

### P2 — 中等

- **D6 语言方言**：`$WARN` 分组、可能的 `Exit(x)`、字符串 `case` 等零星不兼容；D6 编译器会一次性暴露，量级预计 <100 处。
- **包间内存管理**：D6 用 `ShareMem/borlndmm.dll`；替换成 FastMM 版 `borlndmm.dll` 时，必须保持 Borland 的全部导出，且 `rtl60.bpl` 的内存管理器导出不变。
- **UTF-8 shim 覆盖面**：`Utf8Mode` 要对进程内**所有** Delphi 模块（含 designide60/dcl*60）改 IAT，需逐包验证；老系统（< Win10 1903）自动退化。
- **DPI 的边界**：`designide60` 的对话框会跟着我们的 VCL 缩放（它们是 `TForm`），但属性编辑器等手绘/固定行高的部分可能不随 DPI 变。
- **补丁变体**：D6 有 Update 1/2、语言版本（英/德/法/日）、以及不同 SKU 的文件差异；SHA-256 变体表要重建，安装器要能识别并拒绝未知变体。
- **32/64 位系统**：D6 的运行时包可能装在 `System32`（32 位系统）或 `SysWOW64`（64 位系统），两处都要处理。

### P3 — 低

- 667 处 "Delphi 7" 文本（绝大多数是注释）。
- 图标/位图/模板等资源里的 D7 痕迹。
- 文档与帮助链接。

---

## 5. 工作量估算

> 以"熟悉 Delphi/VCL 与 d7studio 代码库"的 1 名工程师计；含测试但不含产品化包装。

| WP | 内容 | 人日 | 不确定度 |
|---|---|---|---|
| WP0 | 基线 + 5 个 spike（designide60、dcc32 14.0、TD32、包加载、构建流水线） | 5 | 低 |
| WP1 | RTL 补丁移植：Windows/Messages/CommCtrl/ShlObj/ShellAPI/CommDlg/WinSvc/UrlMon/ActiveX/Ole2/WinInet/Nsapi、System/SysUtils/Classes/Variants、FastMM、新单元（WindowsEx/ShellScaling/Utf8Mode/DwmApi/ShLwApi/BCrypt/WtsApi32/PowrProf/UserEnv/WinSock2）、UInt64 改造、重编译 `rtl60/dbrtl60` 并校验导出表 | 15 | 中 |
| WP2 | VCL 补丁移植：Controls/Forms/StdCtrls/ComCtrls/Buttons/CheckLst/ExtCtrls/Grids/DBCtrls/DBGrids/FileCtrl/Outline/Tabs/ImgList/Menus/Dialogs/Clipbrd/ActnMan/Graphics；主题子系统（UxTheme + Themes + ModernMan）；ParentBackground；DPI 缩放；重编译 `vcl60/vclx60/vcldb60` | 20 | 中高 |
| WP3 | IDE 源码 D6 化：OTA 裁剪、D7 API 替换、`SdTarget` 参数化（包名/注册表/后缀/.dof/coreide）、编译器集成、调试器、代码洞察、导入/模板/更新器 | 18 | 中 |
| WP4 | 设计器与设计包集成：designide60/dcl*60 加载、proxy 表单、组件面板、属性编辑器、设计通知、专家冒烟 | 10 | 高 |
| WP5 | 补丁与安装器：delta 生成器、包重编译流水线、`Update2` 变体/SHA 表、回滚、SysWOW64、卸载、VM 可测 | 8 | 中 |
| WP6 | QA + 文档：Win10/11、D6 Update 2、locale、200%/150% DPI、第三方 expert、回归 | 12 | 中 |
| — | 缓冲（约 22%） | 19 | — |
| **合计** | | **≈ 108 人日** | |

换算：1 人 **5 个月**左右；2 人并行 **2.5–3 个月**（WP1/WP2 可并行，WP3 依赖 WP1 的 Windows/RTL 单元，WP4 依赖 WP2）。

里程碑：
- **M1（WP0–WP3 结束）**：`d6studio.exe` 能启动、编辑/保存/编译/运行一个 D6 控制台工程（暂无设计器）。
- **M2（WP4 结束）**：表单设计器 + 组件面板可用，D6 第三方专家（CnWizards 等）冒烟通过。
- **M3（WP5–WP6 结束）**：安装包 + 补丁 + 还原 + 文档，在干净的 D6 Update 2 上从零安装成功。

---

## 6. 实施计划（阶段、交付物、验收）

### Phase 0 — 预研 spike（5 人日）｜门禁 G0

| Spike | 内容 | 状态 | 结论 |
|---|---|---|---|
| S1 | D6 编译现代化新单元 + 关键 RTL 文件的最小集 | 部分完成 | `UxTheme.pas` 用 D6 编译 **0 错误**；`WindowsEx.pas` 卡在 `UInt64`/`LONG_PTR` 等 6 个标识符（即 P0-3，已列入 WP1）；`Themes.pas` 只差 `ShellScaling.dcu`（依赖顺序问题，非阻塞） |
| S2 | 宿主加载 `designide60.bpl` + `dclstd60.bpl`，走 proxy 类/设计器路径 | **通过（关键）** | D6 控制台宿主以 `-LUrtl;vcl;designide` 编译：designide60 静态加载成功、`LoadPackage('dclstd60.bpl')` 成功；`TForm`/`TButton` 创建与父子关系正常；`Proxies.CreateSubClass` + `ChangeToProxyClass`（d7studio 用于 frame 的同一模式）在 `TButton` 与 `TFrame` 上均生效，第二个实例正确变成缓存的 proxy 类；`GetComponentEditor` 返回非 nil；`WriteComponent` + `ObjectBinaryToText` 能流式出 `object Form1: TForm1`。唯一失败是"把普通子类当 proxy 类"的非法用法（AV，属预期） |
| S3 | D6 `dcc32 -V` 产物能否被 `SdDbgTD32` 解析 | **通过（静态）** | D6 与 D7 的 EXE 尾部都是 `FB09` TD32 签名（`SdDbgTD32` 首先校验的就是它）；运行时解析待 IDE 编译后复测 |
| S4 | D6 `dcc32` 命令行/输出/包编译实测 | **通过** | `dcc32 -?` 帮助文本除版本号外**逐字节相同**；错误消息格式相同（`File(line) Error: ...`） |
| S5 | msdelta 生成/应用 | **通过（关键）** | 用 `CreateDeltaW(FileTypeSet=RAW, 0, 0, src, tgt, nil, nil, zeroGlobalOptions, nil, 0, deltaPath)` 重新生成 `Lib\Buttons.dcu` 的 delta，**与 d7studio 发布的 delta 逐字节相同**（7749 字节），`ApplyDeltaW` 回放后哈希一致 |

> G0 判据：**五项全部通过**（S3 为静态通过，运行时复测放到 IDE 能编译之后）。S2 证明的正是 d7studio 实际依赖的路径——它不用 Borland 的 `TDesigner`，而是自己实现 `IDesigner`，但依赖 designide 的 proxy 类机制、设计包注册与 DFM 流式，这些在 D6 上均可用。
> 结论：Phase 0 关闭，可以进入 WP1；fork 已就位（`d6studio\`）。
> 仍需在后续阶段盯住的两项：重编译 `rtl60/vcl60` 的"导出表 ⊇ Borland"（S5 只证明了 delta 生成），以及 `Utf8Mode` 的 IAT shim（见第 9 节）。

### Phase 1 — RTL 补丁（15 人日）
- 三方合并 38 个文件中的 RTL 部分，裁决 30 处冲突里的 RTL 项（System 4、getmem.inc 1、Messages 1、CommDlg 1、ShlObj 1）。
- `UInt64` 57 处改造 + 单测。
- 新单元编译：WindowsEx、ShellScaling、Utf8Mode、DwmApi、ShLwApi、BCrypt、WtsApi32、PowrProf、UserEnv、WinSock2、FastMM4。
- 重编译 `rtl60.bpl`、`dbrtl60.bpl`，**导出表 ⊇ Borland**，并用 D6 原版 `dcl*60.bpl` 加载验证。
- 验收：`tdump` 导出对比通过；`Utf8Mode` 在 Win10 1903+ 生效；老系统退化正常。

### Phase 2 — VCL 补丁（20 人日）
- 2a（先做，约 8 人日）：UxTheme + Themes 子集 + `ParentBackground` + `csParentBackground/csNeedsBorderPaint` + 让 DFM 能流式；`vcl60.bpl` 可重编译、可被 `designide60` 加载。
- 2b（约 7 人日）：主题绘制（Menus/ToolBar/PageControl/Tree/List/Buttons/Panel）。
- 2c（约 5 人日）：DPI 缩放（Forms/Controls + 控件尺寸），**不得新增字段**。
- 验收：D6 原版 dcl 包加载无错；IDE 的 122 个 DFM 全部能流式；200% DPI 下窗体缩放正确。

### Phase 3 — IDE 移植（18 人日）
- 先"能启动"：切断 D7 专有 OTA、`SdTarget` 参数化、编译器集成、编辑器可读写。
- 再"能跑"：编译/运行/错误列表/代码洞察。
- 最后"能调试"：TD32/断点/求值。
- 验收：M1。

### Phase 4 — 设计器与设计包（10 人日）
- designide60 proxy 表单、设计通知、组件面板（PACKAGEINFO + 位图）、属性编辑器、`RegisterActionsProc` 条件化、coreide60 的 4 个编辑器例程与 `TIVCSClient` 兼容。
- 验收：M2；组件面板拖放、双击事件、DFM 保存/加载、第三方 expert 加载。

### Phase 5 — 补丁与安装器（8 人日）
- 写 delta 生成器（msdelta P/Invoke）、清单、变体探测、回滚、SysWOW64、`-Check/-Restore`。
- 验收：干净 D6 Update 2 上安装 → IDE 启动 → 还原 → D6 恢复原状（SHA 一致）。

### Phase 6 — QA 与发布（12 人日）
- 矩阵：Win10 21H2/22H2、Win11；D6 Update 2 英文；100/150/200% DPI；单/多显示器；UTF-8 模式开/关。
- 第三方：CnWizards、GExperts（D6 版）、常见组件包的 DCU 链接。
- 文档：现代化说明（对齐 MODERNIZATION.md）、差异与已知问题、补丁审计指南。

---

## 7. 技术路线（已选定：方案 B）

| 方案 | 做法 | 优点 | 缺点 | 结论 |
|---|---|---|---|---|
| **B（已选）** | 复制 d7studio 为 `d6studio`，独立演进 | 改动自由；不必为保持双目标而到处条件编译，D6 化可以一次做彻底 | d7studio 的后续修复要手工挑选；两棵树会漂移 | ✅ 2026-11-30 决策，fork 已建立 |
| A | 单一代码树 + `{$IFDEF D6STUDIO}` 目标开关 | 上游修复可合并；一套测试 | 23 万行里长期维护两套分支，移植期每一步都要双目标验证 | ❌ 未采用 |
| C | 重写 IDE | — | 10 人年级别 | ❌ |

实现约定（方案 B）：
- 直接在副本上改，不背 `{$IFDEF D6STUDIO}` 的长期负担；D7 专有单元整段删除或替换。
- 仍保留一个 `SdTarget.pas`（或等价单元）集中 D6 常量：包名、注册表根、`LIBSUFFIX`、`.dof` 版本、编译器名、RTL 模块名表，便于测试替换与将来复盘。
- 补丁侧：`patch/` 下改为 D6 的 `Update2`（单一变体），`patch.ps1` 与 manifest 结构保持同构，只换文件名与哈希。
- d7studio 的后续修复以"补丁/提交说明"形式手工挑选，不做自动 merge。
- 名字层面：源码里 `D6Studio` / `designide70` / `coreide70` 等硬编码统一在 WP3 一次性改为 D6 值（清单见 P1-3），不提前零散改。

---

## 8. 决策记录（2026-11-30，已确认）

| # | 问题 | 决定 |
|---|---|---|
| 1 | 范围 | IDE + 完整补丁（D6 用户项目也现代化） |
| 2 | D6 基线 | 仅 Update 2 英文 |
| 3 | 视觉标准 | 先 2a，再 2b；最终版必须完成 D7 主题绘制移植 |
| 4 | 专家兼容 | 只保证 D6 OTA 子集 |
| 5 | 代码组织 | 独立 fork（`d6studio\`），单独维护 |
| 6 | 交付形态 | 与 d7studio 一致；安装器需可在干净虚拟机中测试 |

> 仍然开放、但不阻塞 Phase 1 的两项：第三方专家（CnWizards/GExperts D6 版）的冒烟清单，以及安装器在 VM 中的测试基线镜像（Win10 22H2 + 干净 D6 Update 2）。

---

## 9. 未关闭项（Phase 0 之后的剩余风险）

| # | 项目 | 状态 | 关闭时机 |
|---|---|---|---|
| 1 | designide60 的 `Proxies` / 设计包行为 | **已关闭**（S2：designide60 加载、dclstd60 加载、proxy 类缓存、组件编辑器、DFM 流式全部通过） | — |
| 2 | `dcc32` 14.0 命令行/消息格式 | **已关闭**（S4：帮助文本除版本号外逐字节相同、错误格式相同；WP1 已实跑 5 个包的 `-B/-U/-R/-E/-N` 全流程） | — |
| 3 | D6 TD32 是否被 `SdDbgTD32` 接受 | **静态通过**（S3：EXE 尾部同为 `FB09`）；运行时解析在 M1 复测 | M1 |
| 4 | 补丁后 VCL 上 `dcl*60.bpl` 的加载 | 未测（需要先有打补丁的 `vcl60`） | Phase 2 |
| 5 | 重编译 `rtl60/vcl60` 的导出表超集 | **已关闭**（WP1：从 BPL 元数据生成包工程，5 个包全部 link 成功；vcl/dbrtl/vcldb/vclx 导出集合与 Borland **完全相同**，rtl 少 41 个 Update 2 专有符号，见第 11 节裁决） | — |
| 6 | `Utf8Mode` 的 IAT shim 对 Borland 包的安全性 | 未测 | Phase 1 |

> 追加一个 Phase 0 才发现的事实：Borland 没有随 D6 提供 `rtl60/vcl60` 的 `.dpk` 工程（`Delphi6` 下只有 Demo 的 dpk）。d7studio 的做法是从 Borland BPL 里读**包元数据**（description、unit 列表、requires、加载地址）生成包工程，未改动的单元直接链接 Borland 的 DCU。D6 的构建器必须照此实现，这不是可选项。

---

## 10. 附录：关键数据出处

| 结论 | 证据 |
|---|---|
| 38 个补丁文件、30 处冲突 | `git merge-file --diff3`（D7 原版为 base，D7 现代化版/D6 版为两侧） |
| D6 无 `UInt64` | `dcc32` 14.0 编译 modernized `Windows.pas` 报 `Undeclared identifier: 'UInt64'` |
| D6 无主题 | `Delphi6\Source` 无 `Themes.pas`/`UxTheme.pas`/`XPMan.pas` |
| `UxTheme.pas` 可在 D6 编译 | 实测 3,471 行 / 0 错误 |
| designide60 缺 8 个符号 | `tdump -ee` 导出对比（251 个导入符号） |
| coreide60 具备专家例程 | `tdump -ee`（10,074 导出，含 4 个编辑器例程） |
| DFM 仅缺 `ParentBackground` | 187 个属性名全量比对 + `DefineProperties` 核实 |
| `dcc32u8` 与 `dcc32` 同哈希 | SHA-256 相同，差异只在 `.manifest` |
| FastMM4 支持 D6 | 源码 `{$ifdef ver140} Delphi6` 与 `BCB6OrDelphi6AndUp` |
| 补丁生成器未发布 | `patch/README.md` 指向 `build.ps1`，仓库/压缩包内均无该文件 |
| delta 可逐字节复现 | `CreateDeltaW(RAW, 0, 0, src, tgt, nil, nil, zeroGlobalOptions, nil, 0, out)` 对 `Lib\Buttons.dcu` 生成的 delta 与 d7studio 发布件 SHA 相同（7749 字节） |
| designide60 可被 D6 宿主使用 | S2：`-LUrtl;vcl;designide` 宿主加载 designide60 + dclstd60，`CreateSubClass/ChangeToProxyClass` 缓存、`GetComponentEditor`、`WriteComponent` 全部通过 |
| Borland 不提供 rtl/vcl 的 `.dpk` | `Delphi6` 树内只有 Demo 的包工程；包工程必须由 BPL 元数据生成 |
| 包元数据可读、内容已导出 | `GetPackageInfo` 实测：rtl60 = 76 units（无 requires）、vcl60 = 35（requires rtl60）、dbrtl60 = 7、vcldb60 = 10、vclx60 = 10；清单见 `tests/spikes/s6/packages.txt` |

---

## 11. WP1 进展（2026-11-30）：RTL/VCL 重建流水线已跑通

### 11.1 工具

| 工具 | 作用 |
|---|---|
| `tools/pkg/New-DpkFromBpl.ps1` | 按 `packages.txt` 生成 `.dpk`：unit 列表 + `requires`（BPL 名去掉 `60.bpl` 即包名） |
| `tools/pkg/Build-RtlPackages.ps1` | 按 `rtl → vcl → dbrtl → vcldb → vclx` 顺序编译，自动比对导出表，产出 `*-missing-exports.txt` |
| `tests/compat/LoadPkgs.dpr` | 逐包 `LoadPackage`，带日志（`/log=`，默认 exe 目录）、关崩溃弹窗 |
| `tests/compat/Run-LoadGate.ps1` | 原版运行时 vs 重建运行时各跑一遍同一批包，只报"原版通过、重建失败" |

生成 `.dpk` 的两处细节：
- `System`、`SysInit` **必须**排除：编译器自带，写进 `contains` 会报 `Cannot use reserved unit name 'System'`。
- `flags = 03` 的条目就是包自身（`rtl`/`vcl`/…），不是单元，跳过。

### 11.2 D6 `dcc32` 的两个坑（已规避）

1. **`.bpl` 和 `<包名>.dcp` 写到当前目录**，`-E` 对它们无效；`-E/-N` 指向的目录还必须预先存在。→ 每次编译都 `Push-Location` 到包输出目录。
2. **包接口按当前目录优先解析**：仓库根残留一个自建的 `rtl.dcp` 时，会以 `Bad packaged unit format: ...\lib\rtl.dcp.Windows` 失败。→ 构建目录必须干净（`rtl60.bpl`/`rtl.dcp` 已从仓库根清掉）。

另外 `-R` 必须指向 `Delphi6\Lib`：`Controls.res`、`Buttons.res`、`ExtDlgs.res`、`DBCTRLs.res`、`DBGrids.res`、`Tabs.res`、`Outline.res`、`FileCtrl.res`、`MPlayer.res` 都在那里，缺了会以 `File not found: 'CONTROLS.RES'` 报错（BPL 仍会生成，但资源没进去）。

### 11.3 结果：5 个包全部 link 成功，导出表对齐

| 包 | Borland 导出 | 重建导出 | 缺 | 多 |
|---|---:|---:|---:|---:|
| rtl60 | 4698 | 4657 | 41 | 0 |
| vcl60 | 6339 | 6339 | 0 | 0 |
| dbrtl60 | 1314 | 1314 | 0 | 0 |
| vcldb60 | 931 | 931 | 0 | 0 |
| vclx60 | 617 | 617 | 0 | 0 |

旁证：BPL 体积略小（`vcl60` 1,324,544 vs 1,326,080），DCU 体积稳定 **+50 字节**（`Classes` +57），差值正好是内嵌源文件路径字符串——说明重建几乎逐字节还原了 Borland 的编译结果。资源也已嵌入（DCU 体积与 `Lib\*.dcu` 对齐）。

### 11.4 rtl 少的那 41 个导出：判为可接受

- 全部来自 `Variants`(16) / `VarUtils`(22) / `SysConst`(3)，即 **RTL Update 2** 新增的变体比较与错误机制（`VarIsError`、`NullCompareRule`、`VarAdd`、`_SInvalidVarNullOp` …）。
- 本机 `rtl60.bpl` 是 6.0.6.243（2003-01-30），而 `Source\Rtl\Sys\Variants.pas`、`Lib\*.dcu`、`rtl.dcp` 全是 6.0.6.240（2002-02-15）——**Update 2 只换了运行时二进制，没随附源码/DCU/DCP**，D6 源码里根本没有这些符号。
- 可达性核查：`rtl.dcp`/`vcl.dcp`/`designide.dcp` 与 68 个 `Bin\*.bpl` 中均无这些名字 → 用户代码在编译期也引用不到（DCP 中不存在），加载期也没有任何包导入它们。
- 结论：接受该偏差。要补只能从 Update 2 二进制反推，不值当。

### 11.5 加载兼容性门（新增，已自动化）

`Run-LoadGate.ps1` 对 68 个 Borland 包各跑两遍（各自独立进程 + 独立日志），判据是"原版能加载、重建不能 = 回归"：

- **58 same-ok**、**10 same-fail**、**0 regression**。
- 10 个 same-fail 为 `coreide / dbx / dclbde / dclunidac / delphiclxide / delphihtm / dfm / direct / rc` + `delphide60`（挂起），用 Borland 原版运行时同样失败——与重建无关（多为依赖缺失或需 IDE 上下文）。
- `delphide60.bpl` 在裸宿主里 `LoadPackage` 会一直不返回（两边一致），说明它必须由 IDE 启动流程加载；超时后日志停在 `calling LoadPackage ...`，可用于定位。

### 11.6 下一步

进入内容修改（38 文件三方合并 + `UInt64` 57 处 + 新单元），每次改动后跑 `Build-RtlPackages.ps1` + `Run-LoadGate.ps1` 双门，另加 `Lib\*.dcu` 的 delta 回放校验。

### 11.7 工作源树与三方合并（已就位）

采用"工作副本"方案，不动 `Delphi6` 安装目录：

| 路径 | 内容 | 是否入库 |
|---|---|---|
| `work\orig\Source` | D6 原始源码快照（649 文件 / 24.3 MB） | 否（`.gitignore` 已排除 `work/`） |
| `work\src\Source` | 工作副本，合并结果就地写入 | 否 |
| `work\merge-report.csv` | 每个单元冲突数 | 否 |

- `tools/merge/Merge-D7ToD6.ps1`：base = `D6Studio\Backup\Source`（正好 38 个原始文件），ours = `work\src` 的 D6 文件，theirs = 已装 `Delphi7\Source`（现代化版）。用 `git merge-file --diff3` 就地写结果（保持字节与 CRLF），退出码即冲突数；`-Restore` 可从 `work\orig` 还原单个单元。
- `tools/merge/Show-Conflicts.ps1`：冲突清单（每个 hunk 的 D6/base/D7 行数 + 两侧首行），`-Show <file> -Hunk n` 看单个 hunk。

**实测结果与 PLAN 预测完全一致：38 个单元 → 21 个干净合并、15 个有冲突、合计 30 处 hunk。**

RTL 部分共 8 处，分布与规模：

| 单元 | hunk | D6 / base / D7 行数 | 性质 |
|---|---:|---|---|
| `Rtl\Sys\getmem.inc` | 1 | 32 / 37 / 103 | 分配器区域三方都改过 |
| `Rtl\Sys\System.pas` | 1 | 18 / 0 / 57 | D6 加了 LINUX 分支、d7studio 加了 MSWINDOWS 分支 |
| | 2 | 10 / 10 / 1 | D7 把 10 行压成 1 行 |
| | 3 | 23 / 26 / 16 | UTF-8 转换逻辑重写 |
| | 4 | 0 / 3 / 7 | D6 删、D7 改写 |
| `Rtl\Win\CommDlg.pas` | 1 | 28 / 40 / 43 | API 声明差异 |
| `Rtl\Win\Messages.pas` | 1 | 0 / 9 / 131 | D7 扩成 `TWMPrint` 等一大批 |
| `Rtl\Win\ShlObj.pas` | 1 | 0 / 43 / 1252 | d7studio 整段换成现代 shell API（最大一处） |

其余 22 处属 Phase 2（VCL）：`ActnMan` 5、`CheckLst` 3、`StdCtrls` 3、`Tabs` 3、`ComCtrls` 2、`Forms` 2、`Buttons`/`Controls`/`Grids`/`Menus` 各 1。
`UxTheme.pas`、`Themes.pas` 在 D6 侧没有对应源文件，作为新增单元处理（Phase 2）。

### 11.8 WP1 第一段完成：RTL 8 处冲突已裁决，rtl60 重建并通过加载门（2026-11-30）

新增工具 `tools/merge/Resolve-Conflict.ps1`：按 hunk 号取 `D6` / `D7` / `Both`（D6 在前）一侧，文件用 Latin-1 往返，保证 hunk 之外的字节与 CRLF 完全不动。裁决时**从最大编号倒着裁**，否则前面的 hunk 消失会让后面的编号前移。

| 单元 | hunk | 裁决 | 理由 |
|---|---:|---|---|
| `Rtl\Sys\getmem.inc` | 1 | 整文件取 d7studio | d7studio 把分配器整体换成 FastMM4 4.993（40 KB → 454 KB / 12785 行），没有逐行可裁的公共部分 |
| `Rtl\Sys\System.pas` | 1 | **Both** | D6 的 `{$IFDEF LINUX}` 调试器解锁块 + d7studio 的 `{$IFDEF MSWINDOWS}` FastMM4 声明块，互不冲突 |
| | 2、3 | **D7** | `Utf8ToUnicode` 整体重写：d7studio 版同时支持 `Dest = nil` 的计数模式、代理对（4 字节 UTF-8）和严格校验，是 D6 实现的超集 |
| | 4 | **D7** | 初始化处加 `StartMemoryManager`（FastMM4），D6 原本删掉的 `_setlocale` 只在 LINUX 分支 |
| `Rtl\Win\CommDlg.pas` | 1 | **D7** | 只多出 `PrintDlgEx/A/W`（Windows 2000 打印属性表），D6 无冲突语义 |
| `Rtl\Win\Messages.pas` | 1 | **D7** | d7studio 新增 `TWMPrint`、`WM_TOUCH/GESTURE/POINTER/CLIPBOARDUPDATE` 等消息记录 |
| `Rtl\Win\ShlObj.pas` | 1 | **D7** | d7studio 整段换成现代 shell API（1252 行），D6 侧本就没有这段 |

D6 缺而 d7studio 用到的符号，补在 `Windows.pas` 的 “Modernization additions” 区块（只追加）：
`CSTR_LESS_THAN/EQUAL/GREATER_THAN`、`SM_CXFOCUSBORDER`/`SM_CYFOCUSBORDER`；
`ULONGLONG` 声明为 `Int64`（D6 无无符号 64 位类型，尺寸/布局相同）。
`WindowsEx.pas` 里 53 处 `UInt64` 同理改为 `Int64`（全是 Win32 结构字段与 out 参数，不做算术）。

**新增单元入包**：`tools/pkg/extra-units.txt` 声明 `rtl|UxTheme`、`Utf8Mode`、`WindowsEx`、`DwmApi`、`ShellScaling`。
依据是把 `PkgInfoProbe` 跑在已装的 D7 上：这 5 个正好在 `rtl70.bpl` 里，`Themes`/`XPMan` 在 `vcl70.bpl` 里，而 `ShLwApi`/`BCrypt`/`PowrProf`/`UserEnv`/`WinSock2`/`WtsApi32`/`ModernMan*` 不属于任何包（只发 DCU）。D6 侧照此放置。

**双门结果**（`-SourceRoot work\src\Source`）：

| 包 | 导出 orig/new | 缺 | 多 |
|---|---|---:|---:|
| rtl60 | 4698 / 4768 | 41 | 111 |
| vcl60 | 6339 / 6339 | 0 | 0 |
| dbrtl60 | 1314 / 1314 | 0 | 0 |
| vcldb60 | 931 / 931 | 0 | 0 |
| vclx60 | 617 / 617 | 0 | 0 |

- 多的 111 个全是新增单元的导出（UxTheme/WindowsEx/DwmApi/ShellScaling/Utf8Mode），属预期；后续要落成白名单，改由“缺 0、多 ⊆ 白名单”判定。
- 加载门：68 包 **58 same-ok / 10 same-fail / 0 regression**。这一轮所有包都在 FastMM4 分配器上跑过（`System` 的 `GetMem` 已换），没有出现新的加载失败。
- 为了能逐步验证，`Run-LoadGate.ps1` 改成“只覆盖真正重建的包，其余仍用 Borland 的”，因此 rtl 单独重建也能跑完整门。

**VCL 侧暂缓**：VCL 那 22 处冲突属 Phase 2（主题/DPI），期间把 `work\src\Source\Vcl` 还原成 D6 原样，保证 vcl60 仍可编译参与加载门。裁决脚本可随时重放。

### 11.9 System.pas 真正重建：FastMM4 进 rtl60.bpl（2026-11-30）

11.8 第 465 行那句“所有包都在 FastMM4 上跑过”不准确：那时包链接的仍是 `Lib\System.dcu`，`getmem.inc` 只是被换掉了，没有编进去。要让 `rtl60.bpl`（以及将来的 `Lib\System.dcu` delta）真的带 FastMM4，必须自己编译 `System.pas`。两个坑：

1. **`dcc32 -Y` 只能用在 `System.pas` 上**。不加 `-Y` 编 `System.pas` 报 `Cannot use reserved unit name 'System'`；加了 `-Y` 再编普通单元会假错（`UrlMon.pas(17) Error: Identifier expected but end of file found`）。所以改“两阶段”：先 `-Y` 单独编出 `System.dcu`（连带 `SysInit.dcu`）到 `<out>\_system`，再把这个目录放在 `-U` 最前面编包。实测 `-U` 里先出现的 `System.dcu` 优先于 `<root>\Lib\System.dcu`，两阶段成立。
2. **`getmem.inc` 的版本分支**。FastMM4 对 D6 不定义 `BCB6OrDelphi7AndUp`（`{$ifndef Delphi6}`），于是自己 `reOutOfMemory = 1; reInvalidPtr = 2;`，与 D6 `System.pas` 里 `TRuntimeError` 的枚举成员重名（`Identifier redeclared`），随后 `Error(reOutOfMemory)` 又变成 Integer 对不上 `TRuntimeError`（D7 走 D7+ 分支，没这问题）。修法：在 `getmem.inc` 版本判定处为 `Delphi6` 也定义 `BCB6OrDelphi7AndUp`（已加注释），让 D6 走与 D7 完全相同的分支——本 fork 的 `System.pas` 已并入 D7 的内存管理器接口（`TMemoryManagerState`/`GetMemoryManagerState`）。`Delphi7AndUp`/`BDS2006AndUp` 不受影响。

结果（`C:\build\d6rtl-02`）：

| 包 | 导出 orig/new | 缺 | 多 |
|---|---|---|---|
| rtl60 | 4698 / 4777 | 41 | 120 |
| vcl60 / dbrtl60 / vcldb60 / vclx60 | 不变 | 0 | 0 |

- 多的 120 = 11.8 的 111 个新增单元导出 + 9 个 FastMM4 内存管理器 API（`GetMemoryManagerState`、`GetMemoryMap`、`Register/UnregisterExpectedMemoryLeak`、`AttemptToUseSharedMemoryManager`、`ShareMemoryManager`、`KeepMemoryAtUnload`、`ReportMemoryLeaksOnShutdown`、`TChunkStatus`）。
- 导出白名单已落盘：`tools/pkg/export-baseline/rtl.txt`（`-name` 允许缺失、`+name` 允许新增）。`Build-RtlPackages.ps1` 现在只接受白名单内的差异，其余判失败（新增 `ExportOK` 列）。
- 加载门（5 包全部带 FastMM4 `System`）：68 包 **58 same-ok / 10 same-fail / 0 regression**，与 11.8 持平。
- `borlndmm.dll`、`FastMM_FullDebugMode.dll` 现在能编了（此前 `borlndmm.dpr` 因 `TMemoryManagerState` 未声明失败）：`C:\build\units-02`，19,456 / 109,568 字节。它们必须用带 `System.dcu` 的目录编（`-U <stage>;<Lib>;...`），否则取到 Borland 的 `System.dcu`。
- DCU 兼容性实测：Borland 预编译的 `SysUtils.dcu`/`Classes.dcu` 与补丁版 `System.dcu` 静态链进同一个 EXE 可编译、可运行，没有 “compiled with a different version of System”——D6 的 DCU 版本校验不会因 `System` 接口变大而失效，意味着只发 DCU 的第三方库（非包）仍可用。
- 待办（打包阶段）：正式发补丁时按 Borland 的开关编（断言关、release 不带调试信息），并像 d7studio 那样再编一套 `Lib\Debug`；本节产物是开发构建（默认开关），尺寸/哈希不作发布基线。`patch\Update1\New\Bin\FastMM_FullDebugMode.dll` 在 d7studio 是 58,880 字节，我们这套开关下 109,568，届时一并核对。
- 可重现性：`work\` 是 gitignore 的派生目录，所以“手工补的 D6 专用改动”已固化成 `tools\merge\D6-Fixups.ps1`（幂等，`-Check` 只检查）：`Windows.pas` 的追加块、`WindowsEx.pas` 的 `UInt64 → Int64`、`getmem.inc` 的 `Delphi6 → BCB6OrDelphi7AndUp`。验证办法是“先把改动剥掉、再跑脚本、比对 SHA-256”，三份文件都逐字节回到当前状态；脚本沿用文件原有的换行符，不会在补丁里制造假改动。

### 11.10 VCL 合并收尾：vcl60.bpl 重建通过、加载门 0 regression（2026-11-30）

20 个单元、22 处冲突裁决之后，vcl 进入“按编译错误修合并产物”阶段。这里既有真缺口，也有自己工具链的假错误，分开记：

**A. 工具链假错误（先修脚本，否则会改错地方）**

`Build-RtlPackages.ps1 -Packages vcl` 单独跑时，`-U` 里只有 `vcl` 目录，`vcl60.dpk` 的 `requires rtl` 就从 `Delphi6\Lib\rtl60.dcp`（Borland 原版）解析，于是 `ShlObj`/`Windows` 都是旧的：报 `IShellItem`、`CLSID_FileOpenDialog` 未声明，甚至把 `Dialogs.pas` 报成 `'END' expected but 'FINALLY' found`。修法：

- `-U` 里放**所有已存在**的包目录（rtl/vcl/dbrtl/vcldb/vclx），不再只放 `-Packages` 列出的；
- 非 rtl 包若 `<OutDir>` 里没有 `rtl.dcp` 直接报错，不允许悄悄退回 Borland 的 rtl。

改完后 `-Packages vcl` 只报真实错误。

**B. VCL 合并缺口（`tools\merge\VCL-Fixups.ps1`，幂等，`-Check` 只检查）**

| # | 文件 | 改动 | 原因 |
|---|---|---|---|
| 1 | `Vcl\ComCtrls.pas` | 补 `ComCtlVersionIE6 = $00060000` | 合并保留了 D6 的旧常量块（IE3..IE5），却取了 D7 的 `ViewsComCtl6`；`Themes.pas` 也经 `ComCtrls` 读它 |
| 2 | `Vcl\ComCtrls.pas` | 实现段 uses 加 `UxTheme` | `SetExplorerViewTheme` 用 D7 的 `SetWindowTheme` |
| 3 | `Vcl\StdCtrls.pas` | 给 `TCustomStaticText` 补 `CNCtlColorStatic`/`SetTransparent`/`GetTransparent`、protected `Transparent`，`TStaticText` published 它，构造里去 `csOpaque` | D7 基础特性，D6 没有；合并取了 D7 实现却没取声明。方法非虚、属性落在 `ControlStyle`，**不新增字段、不改 VMT** |
| 4 | `Vcl\Forms.pas` | 删实现段重复的 `SetLayeredWindowAttributes` 变量 | D7 在 interface 声明（已由合并带入），D6 的实现段变量就成了 redeclared |
| 5 | `Vcl\ImgList.pas` | `CopyImages` 去掉 D7 的 `Index` 过滤 | D7 把签名改成 `CopyImages(Value; Index = -1)`；改签名会破坏按 D6 头文件编译的 dcl/第三方后代，所以保留 D6 签名、照 D6 语义复制全部图像 |
| 6 | `Rtl\Win\Windows.pas` | （在 `D6-Fixups.ps1`）追加 `WS_EX_COMPOSITED` | D7 有、D6 没有；`TPageControl` 的 `WMEraseBkGnd` 用它 |

**C. `WindowsXP.res`（D6 没有，必须自带）**

`XPMan.pas` 有 `{$R WindowsXP.res}`。D7 的 `Lib\WindowsXP.res` 是 Borland 文件，不能直接发；改为自制 `patch\Update1\New\Source\Vcl\WindowsXP.{rc,manifest}`（标准 comctl32 6 manifest），由 `tools\pkg\Build-PatchResources.ps1` 调 `brcc32` 生成 `patch\Update1\New\Lib\WindowsXP.res`（628 B，确定性输出），打包时作为 `new|Lib\WindowsXP.res` 安装，编译 `XPMan.pas` 时把 `patch\Update1\New\Lib` 加进 `-R`。

**D. 结果**

| 项 | 结果 |
|---|---|
| vcl60.bpl | 构建成功，0 error |
| 导出 | 6339 → 6451，**缺 0**，多 112 |
| 白名单 | `tools/pkg/export-baseline/vcl.txt`（112 条 `+`，无 `-`） |
| 加载门 | 68 包：58 same-ok / 10 same-fail / **0 regression** |

多的 112 全是现代化的新公开 API：`Themes`/`XPMan` 整单元、`Controls/Forms/ImgList` 的 DPI helper、`Dialogs` 的 Common Item Dialog 入口（`TaskMessageDlg*`）、`TCustomStaticText.Transparent`，以及新开关（`UseLatestCommonDialogs`、`PerMonitorDpiScaling`、`MainFormOnTaskbar` 等）。**没有任何 D6 原有导出消失**，所以 `designide60.bpl`、`dcl*.bpl`、第三方 DCU 的绑定不受影响（加载门实测）。

**E. 加载门的两个环境坑**

1. `dclite60.bpl`（ITE）在注册时会读 `%DELPHI%\Bin\dfm60.bpl`；进程里没有 `DELPHI` 时它弹一个模态 “This package is not a valid translator” 对话框，表现为 60 s TIMEOUT。`Run-LoadGate.ps1` 现在给子进程设 `DELPHI = <Delphi 根目录>`（`$DelphiBin` 的父目录），与 IDE 启动时一致。基线/重建两边都设，判据仍只看 regression。
2. 基线那一轮若先跑成功，会留下 ITE 状态；先清掉 `%APPDATA%\DITE` 再跑即可复现干净结果。

**F. `LoadPkgs.exe` 诊断增强（为 “Out of Memory” 这类报告）**

同一进程里每次加载都记：异常类/消息/`ExceptAddr` 及所在模块（`VirtualQuery` + `GetModuleFileName`，给出 `模块+偏移`）、`LoadPackage` 返回 0 时的 `GetLastError`、加载前后 `GlobalMemoryStatus` + `GetProcessMemoryInfo`（可用/总物理与虚拟、工作集、私有字节）+ RTL 堆、失败时的完整模块列表（exe/dll/bpl + 基址）、`DELPHI` 与 `borlndmm.dll`/`FastMM_FullDebugMode.dll` 是否已加载。宿主自身（加载之外）的异常也会记成 `HOST FAIL ...` 并以退出码 3 结束，不再留下 Delphi 运行时错误框（门会把它当成 TIMEOUT）。判断 “Out of Memory” 时看被加载包那行的 `before/after` 与 `FAIL ... at 模块+偏移`：是宿主地址空间（32 位 2 GB）耗尽，还是包内某个模块抛出。

### 11.11 主题基础回填（`ParentBackground`/`csNeedsBorderPaint`）与 bare 单元名（2026-11-30）

**A. 为什么需要回填 D7 的“未改动代码”**

`VCL-Fixups.ps1` 的背景决定了它只能补“D7 相对 D7-studio 快照没动过、而 D6 没有”的东西：三方合并把 D7 当 base，d7studio 没改的行就等同“ours”，D6 缺声明时合并只会保留删除。主题绘制（2b）要用 `TWinControl.ParentBackground` 和两个控制风格位，而这两样在 D7 里属于 Borland 原始代码、d7studio 没碰，所以合并阶段静默丢掉了。这是第 6 组 fixup：

| 位置 | 改动 |
|---|---|
| `TControlStyle` | 末尾追加 `csNeedsBorderPaint, csParentBackground`（17 → 19 个成员，**仍是 3 字节**，`TControl` 尺寸不变） |
| `TWinControl` | `GetParentBackground`、`SetParentBackground`、`property ParentBackground`（落在 `ControlStyle` 位，**不新增字段**） |
| `TWinControl.WMEraseBkgnd` | 主题启用且父窗口存在时 `ThemeServices.DrawParentBackground` |
| `TWinControl.CMInvalidate` | 勾选 `csParentBackground` 子控件重绘 |
| `TWinControl.WMNCPaint` | `csNeedsBorderPaint` 时 `ThemeServices.PaintBorder` |

**B. `SetParentBackground` 故意不声明为 `virtual`（与 D7 不同）**

D7 写的是 `procedure SetParentBackground(Value: Boolean); virtual;`，并让 `TCustomPanel` 等后代 override。按 D6 头文件编译的第三方后代 VMT 里没有这个槽位：对一个第三方 `TWinControl` 后代调用基类虚方法，会读到 VMT 末尾之外 → AV（而且这类控件是常见容器）。改成非虚只影响“想要 override”的类，而 D6 的 `ExtCtrls` 根本没有这个 override（它不在合并集合里，仍是 Borland 版），所以实际行为无损失。loader 门与 68 包加载实测通过。

**C. 导出白名单**

vcl 导出 6339 → 6453，缺 0，多 114（原 112 + `Get/SetParentBackground`）。两条新导出加进 `tools/pkg/export-baseline/vcl.txt`，其余 112 条不变。`C:\build\d6all-03` 是这一版：rtl/vcl/dbrtl/vcldb/vclx 五包 **ExportOK=True**（dbrtl/vcldb/vclx 导出与 Borland 逐一相同）。

**D. `New-DpkFromBpl.ps1`：生成的 `.dpk` 用 bare 单元名**

`dcc32` 把**源文件名**写进 `.dcu`。`New-DpkFromBpl.ps1` 原来把 BPL 里记录的单元写成 `<Unit> in '<绝对路径>'`，编译出来的 DCU 里就记着本机路径（`C:\Program Files (x86)\Borland\Delphi6\Source\...`），与 Borland 的 `Math.pas` 不一样，补丁一装上去就成了“来源不明”。改成只写单元名、让 `-U` 去解析之后：

- `.dcu` 里记的是 bare 名（`Math.pas`），与 Borland 一致；
- 未改源文件的单元，DCU **尺寸与 Borland 完全相同**（只差时间戳/版本哈希这两个内部常量）；
- 这正是 DCU 发货策略（只发改过/新增的单元）能成立的前提。

### 11.12 DCU 兼容性的真正规则：只能追加，不能改既有声明（2026-11-30）

**A. 发现**

打补丁后的 `Lib` 与 Borland 自己的 DCU 混用时，`uses Forms, Printers` 编译失败：
`Unit Printers was compiled with a different version of Forms.Application`。
这不是 BPL/VMT 的问题，而是 DCU 的**逐符号版本校验**：dcc32 加载一个 DCU 时，
会核对它记录的每个被引用符号的声明哈希；只要那个符号的声明变了，就拒绝。

实测（同一 dcc32、同一包装配开关）：

| 变体 | 结果 |
|---|---|
| D6 原版 `Classes.pas` 原样重编，覆盖 `Lib\Classes.dcu` | `uses Classes, IniFiles` 正常 |
| `TStringList` 只加一个私有字段 | `Unit IniFiles was compiled with a different version of Classes.TStringList`；`Forms` 同样失败 |
| interface 尾部只加一个顶层 `const` | 正常 |

所以约束分三层，越往下越严：

- **BPL/运行期**：不新增字段、不改 VMT、不改签名（`designide60.bpl`、`dcl*.bpl`、第三方 BPL 的二进制布局）；
- **DCU/编译期**：既有声明**一个成员都不能增删改** —— 加一个非虚方法、一个 property 也不行，
  否则所有用 D6 原版编译出来的 DCU（Borland 的 VCL、`dcl*`、第三方组件）全部失配；
- **允许**：在 interface 顶层**追加**新声明（常量、类型、函数、变量），位置不限
  （`ComCtrls` 的 `ComCtlVersionIE6`、`System.pas` 的 FastMM4 API 都是中间插入，实测无影响）。

**B. d7studio 本来就是这么做的**

把 `Delphi7\Source`（已打补丁）与 `Delphi7\D6Studio\Backup\Source` 逐单元比对：
36 个改过的单元，interface 全部是「原文 + 尾部追加」，只有 `System.pas` 例外
（它只做顶层插入，无删除、无修改）。这正是 d7studio 的 DCU 能与 Borland 的
`Printers.dcu`、第三方 DCU 混用的原因。

**C. 本 fork 的修正**

11.11 的「D7 主题基础回填」违反了这条规则，已撤销：

| 位置 | 处理 |
|---|---|
| `TControlStyle` 末尾的 `csNeedsBorderPaint, csParentBackground` | 撤销（枚举成员变化即哈希变化） |
| `TWinControl.Get/SetParentBackground`、`property ParentBackground` | 撤销 |
| `WMEraseBkgnd` / `CMInvalidate` / `WMNCPaint` 的 D7 主题代码 | 回到 D6 原样 |
| `TCustomStaticText.Transparent`（D7 属性 + `CNCtlColorStatic`/getter/setter） | 撤销，`TStaticText` 回到 D6 的 Win32 STATIC |

`VCL-Fixups.ps1` 第 3 组从「补声明」改成「删 D7 实现」，第 6 组（主题基础）整组删除；
`vcl` 导出 6453 → 6448（少 5 个），`tools/pkg/export-baseline/vcl.txt` 同步删掉这 5 个 `+`（109 个新增）。

**后果（Phase 2b 的设计约束）**：主题绘制需要「父控件画背景」时，不能用
`ParentBackground` 属性或 `ControlStyle` 位；只能放**旁表**（Controls 实现段的私有表 +
追加的查询/设置函数），D7 代码里对 `ParentBackground` 的调用改为调用这些函数。
`TStaticText` 在主题背景上保持不透明（D6 本来如此），记为已知限制。

**D. 新门禁**

`tests/compat/Run-CompileGate.ps1`：对打好补丁的 D6 副本，用 5 组单元各编一个小程序
（`Forms+Printers`、整组 VCL、新单元、`XPMan`、`ModernMan`）；任一组失败即说明 `Lib` 里
某个 DCU 与其余不兼容。

- 旧补丁：5/5 失败（`Forms.Application`）；
- 修正后：5/5 通过；
- `Build-RtlPackages.ps1` → `C:\build\d6all-05`：五包 **ExportOK=True**（vcl 缺 0 / 多 109）；
- `Run-LoadGate.ps1` → `gate-7`：68 包 58 same-ok / 10 same-fail / **0 regression**；
- 补丁回放：`patch\Update2` 180 个文件（117 delta + 63 new）应用到干净副本，清单 SHA 全部吻合。

### 11.13 Phase 3 起步：IDE 对 D6 编译到 128/217 个单元（2026-11-30）

**A. 方法与工具**

`tools/port/Compile-IdeUnits.ps1` 逐单元编译 `.dpr` 里列出的 217 个单元（共享输出目录，依赖按需编译），每单元报第一个错误。这样不必被工程的第一个 fatal 卡住，可以看到"这一层还缺什么"，修一个再跑一轮。

**B. 补丁（RTL）新增的 D7 成员（都是追加声明，见 11.12）**

| 单元 | 追加 | 谁需要 |
|---|---|---|
| `StrUtils.pas` | `PosEx`（自带实现） | IDE 16 处 |
| `Messages.pas` | `WM_THEMECHANGED` | IDE 主题重绘 |
| `Windows.pas` | `ICON_SMALL2`、`CS_DROPSHADOW` | 窗体小图标、提示窗阴影 |
| `CommCtrl.pas` | `TBSTYLE_EX_DOUBLEBUFFER` | 工具栏双缓冲 |

全部走 `tools/merge/D6-Fixups.ps1`（第 4–6 组，幂等、`-Check`）；`rtl60` 导出 4777 → 4778（+`Strutils::PosEx`），`tools/pkg/export-baseline/rtl.txt` 同步（121 个新增）。五包重建 `C:\build\d6all-07` 全 `ExportOK`，加载门 `gate-8` 仍是 58 same-ok / 10 same-fail / **0 regression**，补丁回放与编译门全过。

**C. IDE 侧为 D6 做的改动（`source\`）**

| 改动 | 位置 | 原因 |
|---|---|---|
| 新单元 `SdCompat.pas`（`ValueFromIndex`） | 21 个单元加入 uses，45 处 `X.ValueFromIndex[I]` → `ValueFromIndex(X, I)` | `TStrings.ValueFromIndex` 是 D7 成员，不能加进 D6 的类 |
| 去掉 `ParentBackground := False` ×3 | `SdDiffPane`、`SdOtaPalette`、`SdUI` | D6 的控件本来就用自身 Color 填充 |
| 去掉 `csParentBackground` ×5 | `SdDock`（4）、`SdTabStrip`（1）；`SdFormDesigner` 的读取分支简化为"全部重画" | D6 无此 ControlStyle 位 |
| `TFormatSettings` → 临时设置全局 `DecimalSeparator` | `SdCompBar`（`UsageText`/`UsageTime`） | D6 无 `TFormatSettings` |
| `TStrings.NameValueSeparator` → `'='` | `SdCompBar`（2 处） | D6 的分隔符固定 |
| `RegisterComponents/NoIcon/NonActiveX` 钩子去掉数组参数的 `const` | `SdDesignHost` | D6 `Classes.pas` 的这三个变量没有 `const`（D7 加了） |
| `IDesigner60` 从 `TFormDesigner` 的实现列表里去掉 | `SdFormDesigner` | D6 的 designide 只有 `IDesigner` |

结果：可编译单元 **35 → 128**（共 217）。

**D. 已消除的阻塞点**

| 阻塞 | 处理 |
|---|---|
| `IOTAHighlightServices`（`SdOtaHighlight.pas`，438 行） | 整单元删除；编辑器只用 Lexilla |
| `IOTADebuggerServices60` / `IOTAThread50/60` / `IOTAProcess60` | 实现 D6 的 `IOTADebuggerServices`/`IOTAThread`/`IOTAProcess`，删掉 D6 没有的 `TLogItemType`、`TOTAThreadContext`、`TOTAXMMRegs` |
| `IOTACodeInsight*`、`IOTAToolsFilter*`、`IOTAMessageGroup`、`IOTAMessageNotifier`、`TOTAMessageKind` | `SdOtaD7.pas`：D7 ToolsAPI 里这些声明的原样副本，只给 IDE 自己用。IDE 的补全、消息视图分组、编译输出过滤完整保留（D6 专家看不到这些接口） |
| `IOTAServices60`、`IOTAEditorServices60` | 就是 D6 的 `IOTAServices`/`IOTAEditorServices`（GUID 相同），直接实现 D6 的名字 |
| `IOTAEditBuffer60`/`IOTAEditActions60`/`IOTABufferOptions60`/`IOTAEditOptions60` | 同上：D6 的同名接口就是这些 60 修订，去掉重复实现 |
| `CF_DIBV5` | 补丁 `Windows.pas` 追加（`D6-Fixups.ps1` 6b） |
| `IProperty70.IsDefault` | `SdObjInsp.RowIsDefault` 恒为真（D6 的 `IProperty` 问不出来），"加粗非默认值"因此不生效 |
| `sInternetToolBar`/`sCORBAToolBar` | 用字面量（D6 的 ToolsAPI 只到 `sDesktopToolBar`） |

**E. 217/217 个单元全部编译通过**

`tools/port/Compile-IdeUnits.ps1` 现在报 `units: 217 compiled: 217 failed: 0`。

**F. 可运行的 EXE（`tools/port/Build-Ide.ps1`）**

链接阶段发现一个关键问题：`New-DpkFromBpl.ps1` 生成的是 `rtl60.dpk` + `package rtl;`，所以 dcc32 写出的 `.dcp` 里记的是 `rtl.bpl`，而文件叫 `rtl60.bpl` —— 用 `-LUrtl` 链接出来的程序导入的是不存在的 `rtl.bpl`。改为 `rtl.dpk` + `{$LIBSUFFIX '60'}` 后，`.dcp` 与 Borland 的一样记 `rtl60.bpl`。

另一个坑：D6 的 dcc32 在"DCU 与包同时在搜索路径上"时**优先用 DCU**，于是第一次链接把 RTL/VCL 静态链进了 EXE（EXE 里一套 System，designide60.bpl 又带一套），程序启动后 0 CPU、没有窗口。`Build-Ide.ps1` 因此：

- 单元路径 = 源码目录 + `_pkgs`（五个包的 `.dcp` + `designide.dcp`）+ `_units`（不属于任何包的 DCU：`ShLwApi`/`BCrypt`/…/`ActnMan`/`dblookup`），**不含 `Lib`**；
- 在工作目录放一个 `dcc32.cfg`，屏蔽 Delphi 自带那个把未打补丁的 `Lib` 加进路径的 cfg；
- 先用 brcc32 由 `D6StudioRes.rc` 生成 `D6StudioRes.res`。

结果：`D6Studio.exe` 5,293,056 字节，导入 `rtl60.bpl`/`vcl60.bpl`/`designide60.bpl`；旁边放上 patched 的五个 BPL + `designide60.bpl` + `borlndmm.dll` + Scintilla 两个 DLL，启动后主窗口出现（`title='D7 Studio'`，CPU 0.38 s）。

**G. 下一步**

- ~~`SdTarget.pas`~~：已完成（见 11.14）。
- 让 IDE 真正可用：菜单/工具栏/设计器/编辑器逐个冒烟。
- 2b 主题绘制与 `ParentBackground` 旁表仍未做（11.12 C）。
- 安装器（Phase 5）与干净 VM 测试。

### 11.14 IDE 真的起来了（2026-12-01）：构建缓存、DFM 的 D7 属性、启动冒烟

**A. 上一轮"IDE 起得来"是误判**

之前只看"进程存活 + `MainWindowTitle`"，实际抓到的是启动错误框的标题。真实情况是每次启动都弹：

```
D7 Studio could not start.
EAccessViolation: Access violation at address 00639731 ... Write of address 00000090
```

`SdCrashLog` 把异常记在 EXE 旁的 `error.log`，栈是 `TMainForm.Destroy` 里 `AppEvents.OnShowHint := nil`（`AppEvents = nil`），调用者是 `Forms.TApplication.CreateForm` —— 构造函数抛异常后 VCL 释放了半成品窗体，析构函数却假定 `FormCreate` 已经跑完，于是用一个"次生"AV 盖住了真正的错误。

**B. `Build-Ide.ps1` 一直在用旧 DCU（真凶）**

- dpr 里的 `unit in 'ide\Xxx.pas'` 路径是相对**当前目录**解析的，而脚本在 `OutDir` 里跑 dcc32 → 找不到源码，就退回去按单元路径找 `.dcu`；
- `Compile-IdeUnits.ps1` 曾在 `source\` 旁留下 218 个 `.dcu`（5:12），比源码新，于是 `-B` 也没用，链接的一直是旧代码；
- 于是"改了源码、EXE 没变"：加了 nil 保护，崩溃地址一字不差。

修法（已改 `Build-Ide.ps1`）：

1. 编译前删掉 `source\` 下的所有 `.dcu`（它们是构建产物，已被 `.gitignore` 忽略）；
2. `dcc32` 在 `$SourceDir` 里运行（`in 'ide\…'` 才能解析），`dcc32.cfg` 屏蔽文件也放在那里，用完删除；
3. 构建结束后自动把运行时依赖拷进输出目录：五个 patched BPL、`designide60.bpl`、`borlndmm.dll`、`Scintilla.dll`、`Lexilla.dll`——漏拷不会报错，只会静默从 `PATH`（本机有 Delphi 7、C++Builder 6、`SysWOW64` 的一整套 60 包）加载别的副本。

**C. DFM 里的 D7 属性让窗体读不出来**

修好重建后，真正的异常露出来了：

```
EReadError: Error reading ToolRow.ParentBackground: Property ParentBackground does not exist
```

正是 11.12 里为 DCU 兼容而从 VCL 删掉的 `ParentBackground`（D7 的）。110 个 `.dfm` 里有 80 个写了它（共 122 行），已全部删除。这是 2b 的入口：主题绘制要用"旁表 + 追加函数"把效果找回来，DFM 里不能再出现这个属性。

**D. 半成品窗体的析构**

`TMainForm` 加 `FSetup: Boolean`：`FormCreate` 最后一行置 `True`；`Destroy` 开头 `if not FSetup then begin inherited Destroy; Exit; end;`。DFM 读失败时不再用次生 AV 盖住 `EReadError`，用户看到的就是真正的原因。

**E. 冒烟结果（`tools/port/Test-IdeStart.ps1`，可截图）**

- 空启动：主窗体 `TMainForm 'D7 Studio'`，停靠视图齐全（Code Explorer、Components、Project Manager、Object Inspector、File Explorer…），菜单/工具栏/状态栏正常，中间是启动图。
- `D6Studio.exe C:\build\idetest\Project1.dpr`：标题 `D7 Studio - Project1`，窗体设计器画出 `TForm1` + `Button1`（虚线网格），Code Explorer 列出 `TForm1`/`Variables/Constants`/`Uses`，Object Inspector 列出属性，底部 Messages 等标签齐全。**2a 基本可用。**

**F. 冒烟暴露的遗留问题**

1. 启动会弹 `TUpdateDlg`「Update D7 Studio」——更新检查指向的是 D7 Studio 的发布渠道，D6 版要改成自己的渠道或关掉。
2. 启动加载 Borland 的设计包时，`dclclxstd60`/`dclclxdb60` 报 `ERegisterActionsException: Invalid action registration`（`visualclx60.bpl` 的 `Qactnlist.RegisterActions`），弹框两次。CLX 与 VCL IDE 无关，考虑不加载 `dclclx*`。
3. 主题（2b）未做：工具栏按钮、面板边框仍是 D6 原样。


### 11.15 启动无弹框、组件面板恢复（414 个组件），2026-12-01

**A. 启动噪音的清零**

1. **更新检查**：`SdTarget.UpdateChannel = ''`（本 Build 没有自己的发布渠道）。`SdUpdate.UpdateRepository` 改为取它，`UpdateCheckDue` 先看 `HasUpdateChannel`，没有渠道就永不联网；`Help | Check for Updates` 给出明确提示而不是“检查失败”。将来有了仓库，只改 `SdTarget` 一处。
2. **CLX 设计包**：`SdDesignHost` 新增 `IsClxPackage`，`LoadInstalledPackages` 跳过 `dclclx*`（`ERegisterActionsException` 来自 `visualclx60.bpl` 的 `Qactnlist.RegisterActions`，VCL 宿主接不住）；用户手工添加时给出对应错误文案。
3. **Borland 自有 IDE 扩展包的 D6 名单**：`SdSettings.SkipPackages` 从 D7 名字（`dclsmpedit70`…）改为 D6 名字，并加入 `dclite`（翻译环境）。`dclite60` 的 `IOTAIDENotifier` 每次文件通知都调 `coreide60.bpl` 的 `Docmodul.FindDocModule`，宿主里必 AV（`error.log` 曾记录 `Iteproject.IsProject`）。
4. **`%DELPHI%`**：`SdDelphiDir` 的 `initialization` 设置进程环境变量 `DELPHI` = `DelphiRoot`。`itecore60` 把注册表里的 `$(DELPHI)\Bin\DFM60.bpl` 展开成 `%DELPHI%\Bin\dfm60.bpl` 再走环境变量，没有它启动就报 “This package is not a valid translator”。
5. 工具：`Build-Ide.ps1` 把 dcc32 的 `2>&1` 逐行转成字符串（`ErrorRecord` 没有 `.Line`，以前错误行会被吞掉、只剩 exit code）；`Test-IdeStart.ps1` 现在会打印它关掉的 `TMessageForm`（以前静默关掉，错误因此看不见）。

结果：空启动与开 `Project1.dpr` 都是**零弹框、无 error.log**。

**B. 组件面板（2a 的关键缺口）**

面板只有 “Frames” 一项。查证方式：临时用 `D6S_PALETTEDEBUG` 让 `TDesignHost` 导出页面/条目/`ClassGroupOf`，条目其实都在（窗口前 180 个、延迟包加载后 415 个），但 `Offered` 全为 False。

根因是 **D6 与 D7 对 `ClassGroupOf` 的语义不同**：D7 返回“组自己的类”，D6 返回“该组里第一个注册的类”（`TRegGroups.GroupedWith` 取 `FClassList[0]`）。按 D7 写的 `G = nil / TPersistent / Controls.TControl` 判断在 D6 上恒假。VCL 有两个组（`TPersistent` 默认组、`Controls.pas` 的 `StartClassGroup(TControl)` 组），CLX 有自己同名但不同的 `TControl` 组。

修法：`ClassInFormGroup` 改为“与 `ClassGroupOf(TPersistent)` 或 `ClassGroupOf(Controls.TControl)` 的返回值相同”，即属于 VCL 那两组、排除 CLX 组。修后 414/415 显示（唯一被隐的是 `TMidasPageProducer`，D6 调色板布局本来就把它标成 Hidden）。

**C. 下一项**

编辑器打字、F9 编译运行冒烟；2b 主题（`ParentBackground` 旁表 + 追加函数）；品牌与文案（标题、`AppTitle`、导入提示里的“Delphi 7”）；安装器 + 干净 VM。

### 11.16 F9 编译并运行（2026-12-01）

**A. 关键 bug：`.cfg` 里写入了 D7 的逐条警告开关**

第一次 F9 只得到 `TCompileDlg`「There are errors. Errors: 1」。用 dcc32 手工复现：

```
Fatal: Invalid compiler directive: 'HRESULT_COMPAT'
```

`SdProject` 把 D7 的 48 个警告标识符写成 `-W+IDENT`。D6 的 dcc32 没有逐条警告开关（`dcc32 -?`：`-H` = 输出提示，`-W` = 输出警告，就这两个），拿到 `-W+HRESULT_COMPAT` 这种一律 Fatal（48 个里只有 6 个 `SYMBOL_*`/`UNIT_*` 恰好能过）。

修法：`SdTarget.CompilerHasWarningSwitches = False`，`SdProject` 的 `.cfg` 写入器据此跳过那段（`.dof` 里仍然保留这些设置，将来 D7 版代码不用改）。

**B. 新工具**

- `tools/port/Import-IdeSettings.ps1`：模拟用户首次启动——回答“导入 Delphi 设置”为 Yes，在 `TImportDelphiDlg` 里按 Import，重启询问回答 No（`-Decline` 则回答 No 做对比）。**注意**：导入的是 D6 的选项/搜索路径，用户的 D6 项目要靠它；只按窗口标题匹配 MessageBox 不行（问题文本在 static 里、按钮标题随系统语言变），改用 `WM_COMMAND` + `IDYES/IDNO`。
- `tools/port/Test-IdeRun.ps1`：开工程 → 等设计器 → 前台按 F9（键盘不在前台时回退到 `Run` 菜单项的 `WM_COMMAND`；菜单是自绘的，取不到文字，Run 菜单位于菜单栏第 6 项、其首项是 Run）→ 报告 `.exe`、`[Running]` 标题、子进程窗口。

**C. 结果**

`Project1.dpr` 编译出 400 KB 的 EXE，IDE 标题变 `D7 Studio - Project1 [Running]`，Event Log 出现 `Process Start: ... Base Address: $00A50000`，状态栏 `Running.`，子进程 `Project1.exe` 的 `TForm1` + `Button1` 显示出来——**2a 的“编辑→编译→运行”闭环通了**。

导入 D6 设置与拒绝导入（全默认）两种情况都能编译运行；导入仍是推荐路径（搜索路径、选项来自用户的 D6）。

**D. 编辑器与错误路径**

- `tools/port/Test-IdeEditor.ps1`：打开源文件 → 找到 `TEditControl`（`SdSciEdit` 的 Scintilla 窗口类名，不是 `Scintilla`）→ `WM_GETTEXT` 读到全文 451 字符 → `WM_CHAR` 打 17 个字符的标记（插入成功）→ `SCI_UNDO`(2176) 还原（回到 451，标记消失）。编辑器输入/撤销双通。
- 错误路径（`C:\build\idetest2`，`BogusCall(1);`）：F9 后 `TCompileDlg` 报 “Errors: 1”；关掉后 **Messages** 列出
  `[Error] Unit1.pas(29): Undeclared identifier: 'BogusCall'` 与
  `[Fatal Error] Project1.dpr(5): Could not compile used unit 'Unit1.pas'`，
  编辑区把第 29 行高亮成红条，状态栏 `Compile failed: 2 errors`、光标 `29:1`。
- 教训：截图要在编译结束后多等几秒——列表是随后填的，早拍会看到空面板。

**E. 下一项**

2b 主题（`ParentBackground` 旁表 + 追加函数；已确认 80 个 DFM 里被删的 122 行全是 `ParentBackground = False`，即 D7 下的默认值，删掉不改外观→2b 不是靠它们）；品牌与文案；安装器 + 干净 VM。

### 11.17 2b 主题：先立“三路对比”的量尺，再动 VCL（2026-12-01）

**A. 差距是可以量出来的**

新增两件工具，把同一份 `tests/uitest/uilook.dpr`（无 DFM，代码建窗体：菜单栏、TPanel、TButton、TCheckBox、TEdit、扁平 TSpeedButton、TTreeView）编三次并截图：

```
.\tools\port\Test-VclLook.ps1 -Name borland -UnitDir 'C:\Program Files (x86)\Borland\Delphi6\Lib'
.\tools\port\Test-VclLook.ps1 -Name patched -UnitDir C:\build\d6all-13\vcl -BplDir C:\build\d6all-13\vcl
.\tools\port\Test-VclLook.ps1 -Name d7 -Dcc32 'C:\Program Files (x86)\Borland\Delphi7\Bin\dcc32.exe'
```

结论（截图 `C:\build\vcllook\uilook-*.png`）：**Borland VCL 与打了补丁的 VCL 现在一模一样（都是 Win2000 风格）；真正的 D7 VCL 是现代外观**（扁平面板/按钮、菜单栏黑字白底）。所以 2b 的目标很明确：把 D7 VCL 的主题绘制分支补回被裁剪的地方。

被裁剪的量（`ThemeServices` 出现次数，ours vs D7）：

| 单元 | ours | D7 |
|---|---|---|
| ComCtrls | 2 | 30 |
| Buttons | 3 | 20 |
| Grids | 0 | 13 |
| StdCtrls | 1 | 11 |
| Controls | 1 | 9 |
| DBCtrls | 0 | 5 |
| ActnMan | 0 | 3 |
| ExtCtrls / Forms / Menus / Tabs | 0 | 2 each |

**B. 第一次尝试（Menus.pas）与它暴露的问题**

把 D7 `Menus.pas` 的 `WinXP` 分支（`clMenuBar` 菜单栏底色、`clMenuHighlight` 选中色、XP 下不再画 3D 边框/复选位图）原样补回，`dcc32` 通过、`vcl` 导出不变（6448 / +109）。

但 `uilook` 上出现回归：**菜单栏只画出第一项**（“File” 在、“Edit” 不在）。排查记录：

- 不是截图太早：把等待从 0.7 s 提到 2.5 s，未改动的 VCL 两个项目都正常（这条教训与 11.16 的 Messages 相同，截图要等）。
- 不是编译问题：`work\src` 恢复后重编，`vcl60.bpl` 回到 1,391,104 字节（与 d6all-09 完全一致），改动后是 1,391,616。
- 真正的 D7 里同样的代码不会跑：普通菜单（无图像、无自绘处理）由 Windows 自己画菜单栏，`TMenuItem.AdvancedDrawItem` 只在 owner-draw 菜单上被调。**我们的补丁 VCL 现在让菜单栏走了 owner-draw**，所以这段代码跑了、并在我们的环境里只画出一项。

下一步的第一件事就是查 `TMenu` 为什么 owner-draw（这同时解释了我们的菜单栏字色/底色与 D7 不同的根因），有了结论再恢复 Menus，而不是硬贴。

**C. 备份/回滚手段（重要）**

`work\` 不入 git，改坏的源文件可从补丁里精确还原：`patch\Update2\Delta\<path>.delta` 是对 **D6 原文件**的 msdelta，用 `ApplyDeltaW(0, 原文件, delta, 目标)` 即可得到当前补丁的源文件，SHA 与 `manifest.txt` 一致。本次据此还原了 `Source\Vcl\Menus.pas`（`f147c8ef…`，109,572 字节）。

**D. 2b 的施工顺序（下一轮开始）**

1. 查清 `TMenu` 的 owner-draw 判定（`IsOwnerDraw`/`UpdateItems`）与 D7 的差异，修好后恢复 `Menus.pas`。
2. `Buttons.pas`（20 处）：`TCustomButton.Paint` 的 `tbPushButton*` 分支、`TSpeedButton.Paint` 的 `ttb*` 分支、`TButtonGlyph` 的偏移。缺的 `FMouseInControl` **不能加字段**（DCU 兼容）→ 用“旁表 + 追加函数”提供 hover 状态（PLAN 11.11 的第二种手段）。
3. `StdCtrls.pas`（11）、`ComCtrls.pas`（30）、`ExtCtrls.pas`（2，`TPanel` 的 `csParentBackground`）、`Grids.pas`（13）、`DBCtrls.pas`（5）、`ActnMan.pas`（3）、`Tabs.pas`（2）。
4. 需要 `ParentBackground`/`csParentBackground` 时：`TControlStyle` 末尾追加枚举成员（集合仍是 3 字节）、`TWinControl.ParentBackground` 用样式位实现（不加字段）、`WM_ERASEBKGND`/`CMINVALIDATE` 用 `ThemeServices.DrawParentBackground`。
5. 每一步都跑 `Build-RtlPackages.ps1`（`ExportOK` 必须全 True）+ `Test-VclLook.ps1` 三路截图对比 + IDE 冒烟（`Test-IdeStart.ps1`），任何导出/外观回退即停。

### 11.18 2b：清单（manifest）才是分水岭；Menus 已移植（2026-12-01）

**A. 之前的“差距”大半是测试程序没有清单**

`vclstate.dpr`（`C:\build\vclstate`）在三种 VCL 下打印 `ThemeServices.ThemesAvailable/ThemesEnabled`：

```
Delphi 7 的 VCL：ThemesAvailable=TRUE  ThemesEnabled=FALSE
打了补丁的 VCL：ThemesAvailable=TRUE  ThemesEnabled=FALSE
```

没有 manifest 时两者都不启用视觉样式，`DrawFrameControl` 画经典外观——所以“补丁 VCL 是 Win2000 风格、D7 VCL 是现代风格”的现象，**根因在于测试程序缺 manifest，而不在 VCL**。PE 资源也证实三个 exe 都只有 DVCLAL/PACKAGEINFO，没有 RT_MANIFEST。

给 `tests/uitest` 加上 `uilook.manifest` + `uilook.rc`（`1 24 "uilook.manifest"`，`Test-VclLook.ps1` 先跑 brcc32 生成 `.res`；Delphi 6 的 dcc32 不会自己调 brcc32）后：**补丁 VCL 与真正的 D7 VCL 画出的窗体逐像素一致**（工具条按钮、面板、按钮、复选框、编辑框、树、页标签、字符串网格、状态栏）。

这也说明 D7 新工程默认带 “Runtime themes” manifest；D6 没有这个选项，而 `SdProject` 本来就会给工程写 manifest（`ManifestOptions`/`LinkedManifest`），D6 用户照样能拿到现代外观。

**B. 菜单栏“只画第一项”是截图时机，不是回归**

带图像列表时菜单栏走 owner-draw（我们在 11.17 里怀疑只画一项）：真正的 D7 构建的同一程序**也只显示 “File”**，而两个补丁构建（改动前/后）的图片 `ImageChops` 差异为 `None`（逐像素相同）。所以 11.17 的结论要修正：**没有回归**，之前的判断是截图在重绘完成前拍的。

**C. 已移植：`Menus.pas` = D7 的（去掉 LINUX 分支）**

`work\src\Source\Vcl\Menus.pas` 现在等于 D7 的 `Menus.pas` 去掉 5 处 `{$IFDEF LINUX}`/`{$IFDEF MSWINDOWS}` 包裹（`C:\build\port_menus.py` 的逐行状态机做法）。`Build-RtlPackages.ps1`（`C:\build\d6all-14`）五包 `ExportOK=True`，`vcl` 导出 6448 / +109 不变；IDE 用新 VCL 重编（`C:\build\ide-22`）启动、开工程都正常。

**D. 2b 剩下的真实缺口（都不影响窗体整体外观）**

- `TPanel.ParentBackground`（面板透明，父控件画背景）——需要 `csParentBackground` + `ParentBackground`，按 11.11 的“样式位 + 追加声明”，不加字段；
- `TSpeedButton` 的 hot 状态（D7 用 `FMouseInControl` 字段，我们不能加 → 旁表/光标位置判断）；
- `TTabControl` 的主题边缘、`TStringGrid` 固定行列的表头细节；
- 菜单栏/弹出菜单的 `clMenuHighlight` 高亮（D7 的 `WinXP` 分支，已随 Menus 移植进来）。

**E. 下一步**

实现 `ParentBackground`（`TControlStyle` 末尾追加 `csParentBackground`，`WM_ERASEBKGND` 用 `ThemeServices.DrawParentBackground`），然后给 `TSpeedButton`/`TMenuItem` 做 hover 旁表，每步跑 `Test-VclLook.ps1`（`p` vs `d7` 逐像素）+ IDE 冒烟。

### 11.19 关键约束：VCL 的**类接口**不能动（designide 会拒绝），2b 要换实现方式（2026-12-01）

**A. 实测**

按 11.11 的设想给 `TWinControl` 加了 `GetParentBackground`/`SetParentBackground` 和 `property ParentBackground`（`TControlStyle` 末尾加 `csParentBackground`/`csNeedsBorderPaint`），`Build-RtlPackages.ps1` 五包仍 `ExportOK=True`，但 IDE 编不过：

```
ide\SdOtaD7.pas(26) Fatal: Never-build package 'designide' must be recompiled
```

`designide60.bpl` 是 Borland 2001 年的二进制，它记录的依赖单元接口与改过的 `Controls.dcu` 不符，dcc32 直接拒绝链接。

进一步确认：
- 只加 `TControlStyle` 成员 + 类方法 + 属性 → 拒绝；
- 去掉类型成员、只留类方法与属性 → 仍拒绝（`d6all-20` → `ide-25` 同样失败）；
- 恢复 `Controls.pas`/`ExtCtrls.pas` 到补丁原样 → 立即恢复（`d6all-22` 全 `ExportOK`，`ide-26` 构建成功）。

**结论**：`designide` 使用的 VCL 单元，其**类声明（成员、属性、类型定义）一个字节都不能变**；“interface 顶层追加”（新单元、单元级函数）才行——`Themes` 单元、Controls 的 DPI 辅助函数都属于这一类，所以之前没暴露。

**B. 那 2b 的 `ParentBackground` 怎么做**

- 状态放“旁表”：`TPanel` 之类要透明时，实例登记在一张 `TList` 里（放 `Controls` 的 **implementation**，或放新单元 `SdVclTheme.pas`），**不加字段、不加属性、不改 `TControlStyle`**；
- 绘制放 implementation：
  - `TWinControl.WMEraseBkgnd`（实现内）查旁表 → `ThemeServices.DrawParentBackground`；
  - `TCustomPanel.Paint`（ExtCtrls 实现内）查旁表 → 不填自己的 `Color`；
- 对外 API 用**单元级函数**（新单元）：`SdVclTheme.SetParentBackground(Control, Boolean)` / `ParentBackground(Control)`；
- DFM 里的 `ParentBackground = True` 无法流式读取（没有属性）→ 只能等以后用 DFM 读取钩子或 IDE 自己的导入处理；IDE 自己的 80 个 DFM 早已删掉这些行，不受影响。

**C. 已验证可用的部分（已回退到安全状态）**

`ParentBackground` 的完整实现（含 `TControlStyle`、属性、`WMEraseBkgnd`、`CMInvalidate`、`TCustomPanel.Paint` 守卫）在 `uilook` 上**确实做到了面板透明**（父窗体天蓝色透出，与真正的 D7 一致），只是它让 IDE 无法链接 designide。实现代码记在本次提交的说明里，下一轮按 B 的旁表方案重做。

**D. 下一步**

`SdVclTheme.pas`（旁表 + 单元级 API）+ Controls/ExtCtrls 的实现内调用；然后 `TSpeedButton` 的 hot 状态同样用旁表；每步 `Test-VclLook.ps1`（`p` vs `d7`）+ `Build-Ide.ps1` 双向验证（后者是本次发现的守门员）。

### 11.20 2b：`ParentBackground` 用旁表实现，IDE 照常链接（2026-12-01）

**A. 做法（遵守 11.19 的约束）**

新单元 `Source\Vcl\SdVclTheme.pas`（vcl 包，`tools/pkg/extra-units.txt` 里登记 `vcl|SdVclTheme`）：

```
procedure SetParentBackground(Control: TWinControl; Value: Boolean);
function  ParentBackground(Control: TWinControl): Boolean;
procedure Forget(Control: TWinControl);      // TWinControl.Destroy 调用
```
控制实例存一张 `TList` 旁表；**不加字段、不加属性、不改 `TControlStyle`**。

接线（都只在 implementation）：
- `Controls.pas`：`WMEraseBkgnd` 查旁表 → `ThemeServices.DrawParentBackground`；`TWinControl.Destroy` 先 `Forget`（表里不会留下悬空指针）；
- `ExtCtrls.pas`：`TCustomPanel.Paint` 查旁表 → 主题开且登记了就不填自己的 `Color`。

**B. 验证**

- `Build-RtlPackages.ps1`（`C:\build\d6all-26`）五包 `ExportOK=True`，`vcl` 导出 6450（+114：新增单元的 5 个导出已进基线）；
- **`Build-Ide.ps1` 成功**（`C:\build\ide-27`）——11.19 的 designide 关卡通过，这条正是上次失败的地方；
- `uilook` 加 `-DSDBUILD`（用 `SdVclTheme.SetParentBackground` 代替 D7 的属性）：面板变透明、父窗体天蓝色透出，与 D7 构建并排基本一致。

**C. 仍然存在的可见差异（下一步的清单）**

同一张图上，补丁 vs D7：
1. ~~`TCheckBox` 自己画白底~~ → 已修（见 D）；
2. `TPageControl`/`TTabSheet` 的底色（我们偏父窗体色，D7 是白）；
3. `TPanel` 的斜边框（D7 主题下是一道细线）→ ExtCtrls 里 bevel 的主题分支。

**D. 复选/单选的透明背景（本轮已修）**

D7 在 `TButtonControl.CNCtlColorStatic`/`WMEraseBkGnd` 里做（主题开时用 `DrawParentBackground` + `NULL_BRUSH`），但 Delphi 6 的 `TButtonControl` **没有这两个消息方法**，而类不能再加成员（11.19）。做法：在**已有的** `TButtonControl.WndProc`（只改实现）里先拦：

```
CN_CTLCOLORSTATIC → ThemeServices.DrawParentBackground(Handle, HDC(wParam), nil, False);
                    Result := GetStockObject(NULL_BRUSH); Exit
WM_ERASEBKGND     → Result := 1; Exit        // 背景已在上面画好
```

结果：`uilook` 里 CheckBox 的背景变成父面板的天蓝色（与 D7 一致）；`d6all-27` 五包 `ExportOK`（vcl 6450/+114）、`ide-28` 构建并开工程正常。

**E. 工具**

`Test-VclLook.ps1` 新增 `-Define`（如 `-Define SDBUILD`）；`uilook.dpr` 用 `{$IFDEF SDBUILD}` 决定用哪个 API，因此同一份源码既能编到 D7 VCL 也能编到补丁 VCL。

### 11.21 2b：页标签与工具条也按 D7 的主题绘制（2026-12-01）

**A. `TTabSheet` / `TPageControl`**

D7 的 `TTabSheet.Create` 给控件加 `csParentBackground`（页面底由页控件画），`TPageControl.WMEraseBkGnd` 再负责填页底。我们没有样式位，也不能加消息方法，于是：

- `TTabSheet.Create`（ComCtrls 实现内）改调 `SdVclTheme.SetParentBackground(Self, True)`；
- 页底的擦除走 `TWinControl.WMEraseBkgnd`（上一轮已接旁表）→ `DrawParentBackground` 让 comctl32 画主题的页体。

**B. `TToolBar`**

D7 的两处（都在实现里）：

- `TToolBar.Create` 末尾 `FTransparent := ThemeServices.ThemesEnabled;`
- `TToolBar.CreateParams` 的 `Style` 里加 `FlatOnXp[ThemeServices.ThemesEnabled]`

补上后工具条在主题下是透明的（父窗体/面板的颜色透出）且扁平。

**C. 验证**

- `uilook`（`-DSDBUILD`）：工具条变透明、页区变白，与 D7 构建一致；
- `d6all-29` 五包 `ExportOK`（vcl 6450 / +114）；
- **IDE 逐像素对比 `ide-28` vs `ide-29`：`diff bbox: None`** —— IDE 用自己的控件，不受这些 VCL 分支影响（这正是要的：补丁让用户程序像 D7，IDE 外观不变）。

**D. 待办：补丁树要重新生成**

`work\` 不入 git，本轮改的 VCL 源（Controls/ExtCtrls/StdCtrls/ComCtrls/Menus + 新增 SdVclTheme）目前只存在于 `work\src` 与 `C:\build\replay6`。要让它们成为交付物，需按链路重跑：

```
Build-RtlPackages.ps1 (d6all-30) → Build-ExtraUnits.ps1 → Build-DebugUnits.ps1
→ Build-PatchResources.ps1 → Build-Patch.ps1（写 patch\Update2）→ patch\patch.ps1 回放校验
```

这是下一轮的第一件事（`patch\` 在 git 里，回放 SHA 必须全对）。

### 11.22 品牌：D7 → D6 全量替换（2026-12-01）

**A. 界面文案（173 处）**

用一个小解析器（区分注释/字符串/DFM 值）只替换**用户可见的字符串**：`'D7 Studio'`→`'D6 Studio'`、`'Delphi 7'`→`'Delphi 6'`。注释保持历史原样。覆盖 IDE、两个专家（AI/Git）、bugreport、`D6StudioRes.rc` 的版本信息。

坑：DFM 里长文本是**跨字面量拼接**的（`'…Borland Del' + 'phi 7, is …'`），整词匹配不到。用一个“把 `+` 连接的字面量拼起来再找”的检查器抓出来，改成 `'phi 6, …'`（About 对话框那句）。

**B. 产品标识（291 处 + 9 个文件）**

- 程序 `D7Studio.exe` → **`D6Studio.exe`**（`source\D6Studio.dpr`，`git mv` 同时改了 `.dof`、`.res`、`.ico`、`.manifest`、`.mnf`、`.default.ini`、`D6StudioGroup.bpg`、`D6StudioRes.rc`）；
- 设置文件 `D6Studio.ini`、注册表 `Software\D6Studio`（专家各自 `Software\D6AiHarness`、`Software\D6GitExpert`）；
- 环境变量 `D6S_*`（`D6S_HOME`/`D6S_DELPHI`/`D6S_DELPHIKEY`/`D6S_DELPHIFILES`/`D6S_GUIDES`/`D6S_POS`/`D6S_STARTSHOT`/`D6S_SPLASHSHOT`）与窗口属性 `D6SCloaked`/`D6SMenuProc`；
- 临时目录、HTTP User-Agent、`D6Studio.dof` 的 `[FileVersion] Version=6.0`；
- **版本信息**：`D6Studio.res` 里的 VERSIONINFO 是 UTF-16，`'D7 Studio'`→`'D6 Studio'`、`'D7Studio'`→`'D6Studio'` 等长替换（字节数不变，资源布局安全）——EXE 属性现在是 `D6 Studio` / `D6Studio.exe`；
- About 里的仓库链接改成 `github.com/iznoguuud/d6studio`（如仓库名不同，改 `SdAboutDlg.dfm` 与 `SdSysInfo.RepositoryUrl` 两处）。

`SdOtaD7.pas` **不改名**：它存放的是 Delphi 7 的 Open Tools API 声明，名字说的是 API 版本。

**C. 验证（`C:\build\ide-34`）**

- 标题 `D6 Studio` / `D6 Studio - Project1`；设置文件 `D6Studio.ini`；
- About：`D6 Studio / for Delphi 6 / for Borland Delphi 6 …` + 新仓库链接；
- 首次启动对话框：`Import the settings of Delphi 6 that D6 Studio keeps apart …`；
- F9 编译运行 `Project1` 正常；`Test-IdeStart/Test-IdeRun/Import-IdeSettings/Test-IdeEditor` 全部改用 `D6Studio.exe` 与 `D6S_*`。

### 11.22 2b：主题边框、页控件的底、WM_PRINTCLIENT（2026-12-01）

**A. 页控件：页签右侧/页体的底**

D7 的 `TPageControl.WMEraseBkGnd` 在主题下对 `tsTabs` 直接不填（comctl32 自己画）；我们不能加消息方法，于是在 `TPageControl.Create` 里把控件登记进 `SdVclTheme` 的 parent-background 表（`WMEraseBkgnd` 让父窗体画底）。`TCustomTabControl.SetStyle` 里按 `Style = tsTabs` 维护这张表：`tsButtons`/`tsFlatButtons` 仍填自己的刷子（与 D7 相同）。

结果：页签右侧的条和页体都露出窗体的天蓝色，和 D7 一致（之前是 clBtnFace 灰白）。

**B. csNeedsBorderPaint：主题边框**

D7 的 `TWinControl.WMNCPaint` 在 `csNeedsBorderPaint` 时调 `ThemeServices.PaintBorder`。新增旁表 + 在 `TWinControl.WMNCPaint` 实现末尾调用；登记处：

- `TScrollingWinControl.Create`（Forms）——窗体、滚动框；
- `TCustomGrid.Create`（Grids）——字符串表格外框从 3D 灰边变成 D7 的主题边；
- `TCustomRichEdit.Create`（ComCtrls）、`TDBImage.Create` / `TDBLookupControl.Create`（DBCtrls）。

**C. WM_PRINTCLIENT**

D7 有 `TWinControl.WMPrintClient`（消息方法），D6 没有。消息方法是类接口的一部分，不能加；改在现有 `TWinControl.WndProc` 的 `case` 里实现：可见时 `PaintHandler`，否则交给 `DefWindowProc`。这同时解释了 `PrintWindow` 截图里页签右侧的灰块——uxtheme 的 `DrawThemeParentBackground` 会走 `WM_PRINTCLIENT`，没有处理时 `DefWindowProc` 用窗口类刷子抹成灰色。

**D. 验证**

- `d6all-32` 五包 `ExportOK`（vcl 6455，+116）；`export-baseline\vcl.txt` 加入 `BorderPaint`/`SetBorderPaint`。
- `uilook`（用**补丁应用后的** D6 的 `Lib` 与 BPL 编译）：与 D7 构建逐像素一致（`diff bbox: None`）；带按钮焦点框的抖动重跑即消失。
- 补丁链路：`Build-Patch`（186 文件）→ `-Check` → 旧安装副本上应用（186 个文件 SHA 全对）→ `-Restore`（4657 个文件逐字节还原、无残留）→ 对真实安装 `patch.ps1 -Check` 通过。
- IDE `ide-36`：designide 关卡通过，启动/F9 正常；屏幕截图与 `ide-31` 只差工具条的重绘（菜单、工具栏布局未变）。

**E. 坑**

- `Test-VclLook` / `Test-IdeStart` 用 `PrintWindow`；补上 `WM_PRINTCLIENT` 后，`PrintWindow` 与屏幕可能有差异（菜单栏底色、非客户区）。判断外观以屏幕截图为准，`PrintWindow` 仍适合比较控件客户区。
- 按钮焦点框、标题栏活动色会随运行状态抖动，逐像素比较前先重跑一次。

### 11.23 2b：边框标志的细节、量尺扩展（2026-12-01）

**A. TScrollBox / TFrame / TForm 的边框标志会丢**

Delphi 7 的 `TScrollBox.Create`、`TCustomFrame.Create`、`TCustomForm.CreateNew` 都**整体替换** `ControlStyle`，于是 `TScrollingWinControl.Create` 加的 `csNeedsBorderPaint` 被丢掉。旁表不会自动跟着丢，所以这三处构造里补 `SdVclTheme.SetBorderPaint(Self, False)`。

之前 `uilook` 里 `TScrollBox`（`bsSingle`）的边框是主题的浅色边，D7 是 Windows 自己的 3D 边；清掉后一致。

**B. `uilook` 扩展**

新增 `TRichEdit`（主题边框）与 `TScrollBox`（边框标志被清掉的对照），窗口改为 720x420；末尾 `ActiveControl := nil`，去掉按钮焦点框在两次运行间的抖动。现在补丁构建与 D7 构建逐像素一致，仅剩：

- 状态栏顶边 2px 的浅色差（D7 `(205,212,220)/(235,235,235)`，补丁 `(225,232,240)/(240,240,240)`）——comctl32 状态栏的边，未找到 VCL 侧差异；
- 偶发的标题栏/焦点框噪声（重跑即消失）。

**C. 已知缺口：`tsButtons` / `tsFlatButtons` 的页底**

D7 的 `TPageControl.WMEraseBkGnd` 在非 `tsTabs` 样式下用控件自己的刷子填页底（父色），补丁里是主题的白色页体。消息方法不能加（PLAN 11.19），在 `TWinControl` 里分不清页面样式，所以暂时保留差异。`uilook` 里没有放这个用例（它会污染逐像素比较），此处记录。常见应用（`tsTabs`）不受影响。

**D. 验证**

- `d6all-32` 五包 `ExportOK`（vcl 6455，+116）；`uilook` 与 D7 逐像素一致（除上述噪声）。
- 补丁 186 文件：`-Check`、应用（186 个 SHA 全对）、回滚（4657 个文件逐字节一致）都通过；`patch.ps1 -Check` 对真实安装通过。
- IDE `ide-37`：designide 关卡通过、启动、F9 运行 `Project1`；PrintWindow 截图与 `ide-36` 仅差标题栏 1x9 px（噪声）。

### 11.24 文档从 D7 口径改写为 D6（2026-12-01）

**A. 范围**

用户要求“文档从 D7 → D6”。改写了全部面向用户的文档：

- `README.md`（顶层）、`source/README.md`、`source/FEATURES.md`、`RELEASE-NOTES.md`；
- `patch/README.md`（按**当前 D6 构建链**重写，不再是 d7studio 的 `build.ps1`/双变体流程）、`patch/MODERNIZATION.md`（`source/MODERNIZATION.md` 同步为同一份）、`patch/PATCH-AUDIT.md`；
- `components/W11/README.md`、`components/W11/demo/README.md`、`demos/modern/README.md`；
- `source/experts/{aiharness,git,kit}/README.md`、`source/THIRD-PARTY-NOTICES.md`、`LICENSE.txt`。

替换口径：产品名 `D7 Studio`→`D6 Studio`；宿主 `Delphi 7 (Update 1)`→`Delphi 6 (Update 2, build 6.240)`；包名 `rtl70/vcl70/...`→`rtl60/vcl60/...`；单一变体 `Update2`；仓库链接 `d7studio`→`d6studio`；帮助文件 `d7.hlp`/`d7vcl.hlp`→`delphi6.hlp`/`del6vcl.hlp`；注册表键 `Delphi\7.0`→`Delphi\6.0`。

**B. 保留的 D7 提法（有意）**

- `patch/MODERNIZATION.md` 一句：“a panel that should take its parent's background, **as Delphi 7's VCL makes it**, calls `SdVclTheme.SetParentBackground(Panel, True)`”——D6 没有 `ParentBackground` 属性，不能照 D7 那句写“设 `ParentBackground = False`”；这是补丁提供的替代调用。
- `patch/PATCH-AUDIT.md` 末尾的审计报告是 **D7 版审计的原文**，前面加了一段说明：D6 的运行时文件用同样的源码、开关和 delta 方法构建，但没有单独审计；上面给出了在 D6 上复跑的提示词。
- 内部文档（`PLAN.md`、`tools/merge/README.md`、`tools/pkg/extra-units.txt`、`tests/spikes/*`）保留 D7 提法，因为讲的是 D7 源码/工具本身。

**C. 同时修正的 D7 残留（功能相关）**

- `source/D6Studio.dof`：`[D7 Studio]` 段改 `[D6 Studio]`（代码里的 `ThemeSection` 已改成 `'D6 Studio'`，否则 IDE 打开自己的工程读不到 DPI/UTF-8/Manifest 选项）；`Packages` 去掉 D6 没有的 `vclactnband`；版本信息键 `FileDescription/ProductName` 改 `D6 Studio`。
- `source/D6Studio.manifest` 的 `<description>` 改 `D6 Studio`。
- `source/D6Studio.default.ini` 的说明文字改 D6。
- 主题文件扩展 `*.d7theme`→`*.d6theme`（`SdEditorThemes.pas`/`SdSciEdit.pas`），宏文件 `*.d7macros`→`*.d6macros`（`SdMacros.pas`/`SdMacrosView.pas`）。
- UTF-8 shim 的环境变量 `D7_UTF8_SHIMS`→`D6_UTF8_SHIMS`（`Utf8Mode.pas`）。
- 删除 `patch/Update1b/`（d7studio 的 D7 变体，181 个文件，在 D6 仓库里是残留；`patch.ps1` 与构建链只用 `Update2`）。

**D. 验证**

- `D6Studio.dof` 的段名与 `SdProject.ThemeSection` 一致（`'D6 Studio'`）。
- 构建与冒烟：`d6all-32` 的 rtl 重编（`ExportOK`）→ `debug-34` → `Build-Patch`（186 文件）/`-Check` → 在 D6 副本上应用（186 SHA 全对）/回滚（4657 文件逐字节一致）；IDE `ide-38` 能构建并启动（改 `.dof`/manifest 后再出 `ide-39` 复核）。
- 文档自检：相对链接全部存在、代码围栏成对；面向用户的文档中除上述有意保留外，不再有 `Delphi 7`/`D7 Studio`/`d7theme`/`d7macros`。

**E. 待确认**

- `components/W11` 与 `demos/modern` 在 D6 补丁上的实际编译/运行尚未验证（文档已按 D6 写）。
- Setup 及其文档描述的行为随 Phase 5 落地。

### 11.25 D6 专家、W11 组件与 Setup（2026-12-01）

**A. 专家在 D6 ToolsAPI 下编译**

- `AiCompile.pas`：D6 的 `IOTAMessageServices` 没有消息分组（`GetGroup`/`AddMessageGroup`/`ClearMessageGroup`），改用 `ClearToolMessages`、`AddTitleMessage`、`AddToolMessage(File, Kind + ': ' + Text, 'AI', Line, 1)`（`TCompileTool.Report`）。
- `AiSelfTest.pas`：D6 的 `CheckSynchronize` 没有超时参数，`CheckSynchronize(10)` → `CheckSynchronize`。
- `AiIde.pas`/`AiOptionTools.pas`：D6 没有 `GetRootDirectory`/`GetBinDirectory`，改用 `SdTarget.DelphiKeyPath` 的 `RootDir`（回退 EXE 的文件夹）。
- `tools\pkg\Build-RtlPackages.ps1`：加 `-Z`（D6 的 dcc32 默认写 “Never-build package requires always-build package” 的依赖；`-Z` 让它按 D6 IDE 的默认方式标记包）。
- 产物：`AiHarness.bpl`（380416 字节）、`GitExpert.bpl`（278528），均用 `dcc32 -LUrtl;vcl;designide` 编过，D6 Studio 加载后 `View | AI Assistant`/`Git` 可用（模块检查）。

**B. Windows 11 组件**

- `W11Components.dpk`/`dclW11Components.dpk` 在 D6（补丁的 rtl/vcl）上编译通过；`.bpl`/`.dcp`/48 个单元 `.dcu`。
- 去掉 D6 没有的 `TFormatSettings`/`GetLocaleFormatSettings`：`W11Charts.pas` 与 `W11PropertyGrid.pas` 改用本地的 “以 `.` 为小数点的文本” 转换。
- `W11Demo` 用 D6 构建并启动（`Windows 11 Components` 窗口，PrintWindow 截图正常）。

**C. bugreport**

- `source\bugreport.dpr` 用 D6 构建（`C:\build\bugreport\bugreport.exe`，69120 字节），在无崩溃日志的文件夹运行得到 “no errors logged”，退出码 0。

**D. Setup（Phase 5）**

新增：

- `installer\D6Studio.iss`（Inno Setup 6）：把 D6 Studio 装进 Delphi 6 的 `Bin`，专家与 W11 包进 `Projects\Bpl`（写 Delphi 6 的 `Known Packages`），W11 单元进 `Components\W11`（追加 `Library\Search Path`），三个 demo 进 `Demos`，文档进 `Bin`；`dcc32u8.exe` 用硬链接（失败则复制）从 `dcc32.exe` 生成；同时安装 Microsoft 的 WinHelp 查看器（`installer\redist\winhelp`）。
- 补丁在 `PrepareToInstall` 里先 `patch.ps1 -Check` 再应用；`ssPostInstall` 里装 UTF-8 编译器、WinHelp、库路径、去掉本次未选组件；安装失败时 `DeinitializeSetup` 用 `patch.ps1 -Restore` 回滚；卸载时 `-Restore -Setup`（`patch.ps1` 新增 `-Setup`，允许卸载器在自身文件还在时回滚）。
- `installer\inuse.ps1`：用 Restart Manager 列出占用五个运行时包的进程（安装/卸载前要求关闭；静默模式不循环）。
- `installer\winhelp.ps1`：Windows Resource Protection 拦住 `winhlp32.exe` 时取得所有权、复制、再把所有者设回 TrustedInstaller；卸载时同样恢复备份。
- `installer\static\dcc32u8.exe.manifest`、`installer\redist\winhelp`（Microsoft KB917607 的文件，52 个）。
- `tools\release\Make-Installer.ps1`：从 `ide-39`、`bugreport`、专家、W11、demos、patch 组装 `installer\payload`，生成 `payload-files.iss`（每个文件带备份），再调用 `ISCC.exe`；`dist\D6Studio-1.1.0.2-setup.exe`。

**E. 验证**

在 `C:\build\d6-applied`（未打补丁的 D6 副本）+ `C:\build\sys-applied`（SysWOW64 副本）上，用 `/Delphi=`、`/SystemFolder=`、`/WinHelp=no` 静默安装/卸载：

- 安装：`-Check` 通过、186 文件补丁应用、文件/注册表/库路径/专家包写入；D6 Studio 启动（标题 `D6 Studio`），加载 `AiHarness`、`GitExpert`、`W11Components`、`dclW11Components`。
- 覆盖安装：保留 `D6Studio.ini`，未选的 AI 组件被移除，其余保留。
- 卸载：186 文件回滚（`Utf8Mode.pas` 消失、`sys-applied` 包恢复原大小），`Bin`/`Projects\Bpl`/`Components\W11`/`Demos` 文件删除，`Known Packages` 与 `Search Path` 条目删除，`D6Studio` 文件夹清空删除。
- 安装前已存在的 `Bin\README.md` 在卸载后恢复原内容（`Backup\Replaced`）。
- WinHelp：在有 Resource Protection 的 `winhlp32.exe` 上，`winhelp.ps1` 成功取得所有权并复制；卸载删除本次新增的 MUI，保留原有文件。

**F. 待办**

- 在干净 Windows 10/11 VM（无 D7 Studio 装过的 WinHelp 查看器）上完整试装，确认 `winhlp32.exe` 的替换/回滚与 Delphi 6 的帮助；
- Setup 的“另一个 D6 Studio”分支（用它的卸载器移除后继续）尚未在真实旧版安装上跑过。

### 11.26 首次真实安装（2026-12-01）

用户在真实机器上运行 `D6Studio-1.1.0.2-setup.exe` 完成安装并做了测试，暂未发现问题。此前在副本上的安装/覆盖安装/卸载验证仍然有效；WinHelp 的 Resource Protection 路径已在真实 `%WINDIR%` 上被 `winhelp.ps1` 走过。

发布产物（`tools\release\Make-Release.ps1`）：

- `dist\D6Studio-1.1.0.2-setup.exe`（SHA-256 `6fd10313…e382d`）与 `.sha256`；
- `dist\D6Studio-1.1.0.2.zip`（git HEAD 的树，`d6studio-1.1.0.2\` 前缀，894 项）与 `.sha256`。

**仍未验证**：干净 VM（无任何 D7/D6 Studio 安装过的 WinHelp 查看器）上的 WinHelp 替换/回滚；“另一个 D6 Studio”分支。

## 12. 下一步（RTL/VCL 完成之后）

- 用正式编译开关重编 VCL/RTL（断言关、release 无调试信息）并生成 `Lib\*.dcu` 的 delta；
- 包命名核对（已确认）：D6 的编译期包文件是 `Lib\rtl.dcp`、`Lib\vcl.dcp`（无 `60` 后缀），运行期才是 `SysWOW64\rtl60.bpl`；构建输出已与之一致，`d7studio` 的补丁同样打 `Lib\rtl.dcp`/`Lib\vcl.dcp`；
- 补丁构建器把 `patch\Update1\manifest.txt` 按新树重算（含 `WindowsXP.res`、Themes/XPMan 的 `new|` 条目）；
- 安装器与干净 VM 测试。
