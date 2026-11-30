# 兼容性测试（RTL/VCL 重建）

两个独立环节：

1. **重建**：`tools/pkg/Build-RtlPackages.ps1` 从 BPL 元数据生成 `.dpk`，编译
   `rtl60/vcl60/dbrtl60/vcldb60/vclx60`，并与 Borland 二进制比对导出表。
2. **加载门**：`tests/compat/Run-LoadGate.ps1` 用同一批 `Bin\*.bpl`，分别对
   "Borland 原版运行时"和"重建运行时"各跑一遍，判据是
   **原版能加载、重建不能 = 回归**。

## 跑一次

```powershell
# 1) 重建（输出到任意临时目录）
.\tools\pkg\Build-RtlPackages.ps1 -OutDir C:\build\d6rtl

# 2) 加载门
.\tests\compat\Run-LoadGate.ps1 -RebuiltDir C:\build\d6rtl -OutDir C:\build\gate
```

`Run-LoadGate.ps1` 退出码：`0` = 无回归，`1` = 有回归。

运行在**工作源树**上时，显式指定源根和资源目录（资源仍是 Borland 的）：

```powershell
.\tools\pkg\Build-RtlPackages.ps1 -OutDir C:\build\d6rtl `
  -SourceRoot .\work\src\Source `
  -ResourceDirs 'C:\Program Files (x86)\Borland\Delphi6\Lib'
```

只重建部分包也能跑加载门：候选目录里缺的运行时包会用 Borland 原版补上，
所以 `-Packages rtl` 的结果也能完整过一遍 68 个包。

新增单元（`UxTheme`、`Utf8Mode` …）写在 `tools/pkg/extra-units.txt`，
格式 `<包>|<单元>`；它们不在 Borland 的包元数据里，必须单独声明。

## LoadPkgs.exe（日志）

`Run-LoadGate.ps1` 会把 `LoadPkgs.dpr` 编译成 `LoadPkgs.exe` 并用它逐包加载。
这个 exe 也可以单独用来排查某个包：

```
LoadPkgs [/log=<file>] <bpl> [<bpl> ...]
```

- 默认日志是 exe 旁边的 `LoadPkgs.log`；`/log=` 可改路径。日志**追加**写入。
- **每一步先写日志并刷盘，再执行**。所以哪怕包在 `DllMain`/finalization 里硬崩，
  日志也能指到最后一个动作（例如停在 `calling LoadPackage ...`）。
- 已调用 `SetErrorMode(SEM_NOGPFAULTERRORBOX)`，不会再弹"runtime error"对话框把进程卡住。
- 加载失败时会额外 dump 已经映射进来的 `*.bpl` 列表（看缺哪个依赖）。
- 退出码：`0` 全部成功，`1` 有失败，`2` 参数错误。

### 单独跑时的前提

`LoadPkgs.exe` 用 `-LUrtl;vcl` 编译，**启动时就要解析 `rtl60.bpl`、`vcl60.bpl`**。
直接双击或在不含这两个文件的目录里运行，会表现为"程序一闪而过/报模块找不到"，
而且此时 `main` 还没执行，所以**不会有日志**。正确做法：

- 把 exe 放在同时含有 `rtl60.bpl` + `vcl60.bpl`（以及待测包依赖）的目录里运行；或
- 直接用 `Run-LoadGate.ps1`，它会自动准备 `baseline` / `rebuilt` 两个目录。

没有日志 + 非零退出码，基本就是"启动前就挂了"（缺运行时 BPL）。

## 已知的 same-fail（与重建无关）

`coreide / dbx / dclbde / dclunidac / delphiclxide / delphihtm / dfm / direct / rc`
以及挂起的 `delphide60`：用 Borland 原版运行时同样失败，多为缺依赖或需要 IDE 上下文。
`delphide60` 会一直不返回（60s 超时），属于预期。
