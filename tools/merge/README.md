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

## 合并完必须过的门

```powershell
.\tools\pkg\Build-RtlPackages.ps1 -OutDir C:\build\d6rtl `
  -SourceRoot .\work\src\Source `
  -ResourceDirs 'C:\Program Files (x86)\Borland\Delphi6\Lib'
.\tests\compat\Run-LoadGate.ps1 -RebuiltDir C:\build\d6rtl -OutDir C:\build\gate
```

判据：导出表“缺 0、多 ⊆ 白名单”，加载门 `0 regression`。
