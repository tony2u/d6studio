# 把 d7studio 的补丁合并进 D6 源码

D6 的 RTL/VCL 与 D7 差了一代，d7studio 又是在 D7 源码上做的现代化，所以要三方合并：

| 侧 | 路径 | 含义 |
|---|---|---|
| base | `Delphi7\D7Studio\Backup\Source` | d7studio 改动前的 D7 原文件（正好 38 个） |
| ours | `work\src\Source` | D6 的单元，合并结果就地写入 |
| theirs | `Delphi7\Source` | d7studio 现代化之后的 D7 单元 |

`work\orig\Source` 是 D6 原始快照，用来还原单元、生成补丁 δ。

## 三个脚本

```powershell
# 1) 全部重来一遍（会覆盖 work\src 里这些单元）
.\Merge-D7ToD6.ps1
.\Merge-D7ToD6.ps1 -Only System.pas        # 只合一个单元
.\Merge-D7ToD6.ps1 -Restore System.pas     # 从 work\orig 还原

# 2) 看还剩哪些冲突
.\Show-Conflicts.ps1
.\Show-Conflicts.ps1 -Show Rtl\Sys\System.pas -Hunk 2

# 3) 裁掉一个 hunk
.\Resolve-Conflict.ps1 -File Rtl\Sys\System.pas -Hunk 2 -Take D7
.\Resolve-Conflict.ps1 -File Vcl\Menus.pas -Hunk 1 -Take Both -DryRun
```

`Merge-D7ToD6.ps1` 用 `git merge-file --diff3`，退出码就是冲突数；合并结果由 git 直接写盘，
字节和 CRLF 不会被 PowerShell 的文本重定向改掉。

## 裁决 hunk 的规则

1. **从最大编号倒着裁**。裁掉第 1 个 hunk 后，原来的第 2 个会变成第 1 个。
2. `-Take D6`：D6 有 d7studio 没有的东西（例如 LINUX 分支）。
3. `-Take D7`：d7studio 是 D6 实现的超集（例如 `Utf8ToUnicode` 支持代理对）。
4. `-Take Both`：双方各加了一段互不相干的东西（例如 D6 的 LINUX 块 + D7 的 FastMM4 声明）。
5. 整文件被换掉的（`getmem.inc` → FastMM4）：直接 `Copy-Item`，不要走 hunk。

`Resolve-Conflict.ps1` 用 Latin-1 读写，hunk 之外的每个字节（包括 8 位字符和换行符）原样保留。

## 合并之后的 D6 专用修补

三方合并只能把 d7studio 的改动搬到 D6 上，带不过来“D7 有、D6 没有”的东西，也处理不了 D6 独有的编译约束。这些统一由 `D6-Fixups.ps1` 补，**每次合并完都要跑**：

```powershell
.\D6-Fixups.ps1            # 逐项补齐（已有标记就跳过，可重复跑）
.\D6-Fixups.ps1 -Check     # 只检查，有缺口时退出码 1
```

它补四处：

| 文件 | 补什么 | 为什么 |
|---|---|---|
| `Rtl\Win\Windows.pas` | 追加 `CSTR_*`、`SM_CX/CYFOCUSBORDER`、`INT_PTR`..`ULONGLONG` | D7 有、D6 没有；`ULONGLONG = Int64`（D6 无无符号 64 位类型，尺寸/布局相同） |
| `Rtl\Win\Windows.pas` | 追加 `WS_EX_COMPOSITED` | D7 有、D6 没有；`TPageControl` 的 `WMEraseBkGnd` 用它 |
| `Rtl\Win\WindowsEx.pas` | `UInt64` → `Int64` | 同上；这些字段只被赋值或传出，不做算术 |
| `Rtl\Sys\getmem.inc` | 给 `Delphi6` 也定义 `BCB6OrDelphi7AndUp` | 否则 FastMM4 走 D6 老分支，自己定义 `reOutOfMemory`/`reInvalidPtr`，与 `TRuntimeError` 枚举成员撞名（PLAN 11.9） |

脚本对同一份合并结果产物是**逐字节可重现**的（同一段文本、同样的换行符），所以补丁里不会出现“换行符不同”的假改动。

## 合并之后的 VCL 专用修补

VCL 还有一类缺口：D7 的新代码取过来了，但“D7 有、D6 没有”的声明没取过来（三方合并把它当成了 ours 未改）。这类统一由 `VCL-Fixups.ps1` 补，**每次 VCL 合并完都要跑**：

```powershell
.\VCL-Fixups.ps1            # 逐项补齐（已有标记就跳过，可重复跑）
.\VCL-Fixups.ps1 -Check     # 只检查，有缺口时退出码 1
```

现在补五处：`ComCtrls.pas` 的 `ComCtlVersionIE6` 和 `UxTheme`；`StdCtrls.pas` 的 `TCustomStaticText.Transparent`（含 `TStaticText` 的 published 属性）；`Forms.pas` 重复的 `SetLayeredWindowAttributes` 变量；`ImgList.pas` 的 `CopyImages` 保留 D6 签名。每项的来龙去脉见 PLAN 11.10 B。

**未脚本化的部分**：22 处冲突 hunk 的裁决（`Resolve-Conflict.ps1 -Take ...`）和少手工补全的片段（例如 `Buttons.pas` 被截断的 `if Transparent` 分支）目前只记在 PLAN 11.7/11.8，重跑合并时要按记录重做。

## 合并完必须过的门

```powershell
.\tools\pkg\Build-RtlPackages.ps1 -OutDir C:\build\d6rtl `
  -SourceRoot .\work\src\Source `
  -ResourceDirs 'C:\Program Files (x86)\Borland\Delphi6\Lib'
.\tests\compat\Run-LoadGate.ps1 -RebuiltDir C:\build\d6rtl -OutDir C:\build\gate
```

判据：导出表“缺 0、多 ⊆ 白名单”（`tools\pkg\export-baseline\*.txt`，构建脚本的 `ExportOK` 列），加载门 `0 regression`。
