# VRAM Texture Pool Size Tuning Guide

All presets set `r.Streaming.LimitPoolSizeToVRAM=1` so Unreal Engine 4 respects your GPU's available VRAM budget. To prevent texture pop-in on high-VRAM GPUs or DXGI out-of-memory crashes on 6–8 GB cards, set `r.Streaming.PoolSize` in `Engine.ini` (under `[SystemSettings]`) according to your GPU VRAM:

| GPU VRAM | Rasterized (RT Off) | Ray Tracing On (`rt_optimized`) |
| --- | --- | --- |
| **6 GB** (RTX 2060 / GTX 1660) | `2560` | Not recommended (`2048` max) |
| **8 GB** (RTX 3070 / 4060 / RX 6600) | `3584` – `4096` | `3072` |
| **10–12 GB** (RTX 3080 / 4070 / RX 6700 XT) | `5120` – `6144` | `4096` – `4608` |
| **16 GB+** (RTX 4080 / 4090 / RX 7900) | `7168` – `8192` | `6144` – `7168` |

> **Tip:** The PowerShell installer (`installer\Install-GWTPerfMod.ps1`) can automatically detect your GPU VRAM and set the optimal `r.Streaming.PoolSize` for your selected preset.
