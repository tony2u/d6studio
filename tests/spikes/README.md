# Phase 0 spikes

Reproducible probes used to close the G0 gate. They are not part of the product.

## S2 — designide60 host (`s2\S2Host3.dpr`)

Build with Delphi 6 (runtime packages, so the host and designide share one VCL):

```
dcc32 -Q -LU"rtl;vcl;designide" -E. -N. S2Host3.dpr
```

What it proves (D6 Update 2, 2026-11-30):

| Check | Result |
|---|---|
| `designide60.bpl` statically imported (`-LUdesignide`) | loaded |
| `LoadPackage('dclstd60.bpl')` | loaded |
| `TForm` + `TButton` creation and parenting | ok |
| `Proxies.CreateSubClass` on a component | class becomes `TButton1` |
| `Proxies.ChangeToProxyClass` to a cached proxy class | second instance becomes `TButton1` |
| same for `TFrame` (the d7studio frame path) | `TFrame1` |
| `GetComponentEditor` after `dclstd60` | non-nil |
| `WriteComponent` + `ObjectBinaryToText` | `object Form1: TForm1 ...` |

`S2Host.dpr`/`S2Host2.dpr` are the earlier iterations; `S2Host.dpr` also shows the one
expected failure: passing a plain subclass (not created by `CreateSubClass`) to
`ChangeToProxyClass` raises an AV.

Note: d7studio does not use Borland's `TDesigner`; it implements `IDesigner` itself. The
spike therefore exercises what d7studio actually depends on (proxy classes, design-package
registration, DFM streaming), not `TDesigner`.

## S6 — package metadata (`s6\PkgInfoProbe.dpr`)

Borland ships no `rtl.dpk`/`vcl.dpk`; the package projects must be generated from the metadata
inside the BPLs. This probe dumps it with `GetPackageInfo`.

```
dcc32 -Q -LUrtl -E. -N. PkgInfoProbe.dpr
PkgInfoProbe.exe %WINDIR%\SysWOW64\rtl60.bpl ... > packages.txt
```

Result (D6 Update 2): rtl60 = 76 units, vcl60 = 35 (+ requires rtl60), dbrtl60 = 7,
vcldb60 = 10, vclx60 = 10. `packages.txt` is the unit/requires list the `.dpk` generator
will consume.

