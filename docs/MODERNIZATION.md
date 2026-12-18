# Modernized Azure Kinect Sensor SDK (Windows 11)

**Date:** 2026-12-17 · **Base:** Azure Kinect Sensor SDK v1.4.2 (tag `v1.4.2`, commit `cd2b3e9`)
**Repository:** this one (branch `main`) · **Prebuilt package:** see Releases (depth engine not included)

The modern build sits next to the official SDK install (`C:\Program Files\Azure Kinect SDK v1.4.2\`)
and changes nothing system-wide. The audit that led to this work is in the companion research repo
([azure-kinect-research](https://github.com/Darshan-Paudel09/azure-kinect-research), `docs/AUDIT.md`).

## 1. What changed vs the original

| Area | Original 1.4.2 | Modern build |
|---|---|---|
| Compiler | MSVC 2019 (14.29), VS 2017/2019 only | Clang 22 (via Zig 0.17.1), mingw-w64 ABI |
| Build system | CMake 3.9 era; fails on CMake 4 | CMake 4.5.1 + Ninja 1.13 |
| CPU baseline | x86-64 (SSE2) | x86-64-v3 (AVX2, FMA, BMI2): any Intel Haswell (2013) / AMD Excavator (2015) or newer |
| Runtime needed | Visual C++ 2015–2022 redistributable | none (C/C++ runtime linked in) |
| Exports | k4a.dll 65, k4arecord.dll 40 | same 65 / 40, same names (drop-in) |
| Recordings | .mkv | same format; old and new read each other's files |
| Hardening | ASLR, DEP, high-entropy ASLR; no CFG | same; still no CFG (see limits) |
| Signed | Microsoft (cert expired 2024-11) | unsigned |
| Viewer scaling | not DPI-aware | follows Windows display scaling (GLFW 3.4 content scale) |
| Python | unfinished `src/python`, never shipped | working wheel `k4a-0.0.2` (ctypes), tested on the device |
| Launchers | full paths only | `use-modern-sdk.ps1`, `Viewer.cmd` |

Bundled libraries:

| Library | Original | Modern | Fixes |
|---|---|---|---|
| libusb | 1.0.22 | 1.0.29 | 7 years of fixes |
| libjpeg-turbo | 2.0.1 | 3.1.3 | (built without SIMD, see limits) |
| cJSON | 1.7.8 | 1.7.19 | CVE-2019-11834, CVE-2019-11835 |
| libebml | 1.3.6 | 1.4.5 | CVE-2021-3405, CVE-2023-52339 |
| libmatroska | 1.4.9 | 1.7.1 | |
| spdlog | 0.17.0 | 1.15.3 | |
| libyuv | r1717 | r1994 | |
| GLFW | 3.2.1 | 3.4 | per-monitor DPI, content scale |
| libsoundio | 1.1.0 | 2.0.0 | |
| Dear ImGui | 1.72b | 1.72b (unchanged) | newer versions change the API the Viewer uses |
| azure-c-shared-utility | 2020-01 | 2020-01 (unchanged); only the parts the SDK uses are built | |
| googletest | 1.9.0 | unchanged (tests not built) | |

Newer releases exist for some (libusb 1.0.30, libjpeg-turbo 3.2.2, libebml 1.4.7, spdlog 1.17.0);
the versions above were chosen because they build cleanly with the SDK and contain all CVE fixes listed.

Source changes, as commits in this repository (on top of the upstream import):
1. `027a74e` Build with CMake 4 / Clang 22 / mingw-w64; update 9 libraries; fix architecture
   detection (empty `-target`), PDB install rules, warning flags, DLL names; WRL compatibility header
   for the color camera reader; pathcch import library for non-MSVC toolchains.
2. `d19600a` `K4A_CONTROL_FLOW_GUARD` option (default OFF); C flags passed through to libjpeg-turbo;
   CPU baseline set by the configure script instead of the build machine.
3. `5803987` Viewer: scale the UI to the display scaling; compile against the GLFW that is actually
   linked (ImGui's wrapper was picking up GLFW 3.2 headers).
4. `859da18` Python bindings: serial number returned as text, not `b'...'`; depth engine found
   outside the package (see §5).

## 2. How to build

Everything is per-user; no admin rights, nothing installed system-wide. Git Bash on Windows 11.

```bash
# 1. Toolchain (one time) - a Python venv holding CMake, Ninja and Zig (Clang)
python -m venv toolchain && toolchain/Scripts/pip install cmake ninja ziglang
#    + copy scripts/modern-build/toolchain-wrap/*.cmd into toolchain/wrap/
export K4A_TOOLCHAIN=$PWD/toolchain

# 2. Source (submodules are pinned to the updated library versions)
git clone https://github.com/Darshan-Paudel09/azure-kinect-sdk-modern sdk-modern
cd sdk-modern && git config core.longpaths true   # repo-only; avoids the 260-char path error
git submodule update --init --recursive && cd ..

# 3. Configure and build
bash sdk-modern/scripts/modern-build/configure.sh sdk-modern build-modern
ninja -C build-modern k4a k4arecord k4arecorder k4aviewer

# 4. Package: bin/ include/ lib/ + scripts/modern-package/*  (never copy the depth engine in)
```

Options: `K4A_CPU=-mcpu=baseline bash .../configure.sh ...` for a plain x86-64 build (old CPUs);
`-DK4A_CONTROL_FLOW_GUARD=ON` exists but does not work with this toolchain; put `nasm.exe` on PATH
before configuring to get libjpeg-turbo SIMD.

Python wheel: copy `build-modern/bin/k4a.dll` to `src/python/k4a/src/k4a/_libs/`, then (in `src/python/k4a`)
`pip wheel . --no-deps -w dist`. Do not put the depth engine in `_libs`.

## 3. How to use the package

```powershell
cd azure-kinect-modern-sdk   # unzipped release
.\get-depthengine.ps1        # once: copies Microsoft's depth engine from YOUR SDK install into bin\
. .\use-modern-sdk.ps1       # puts modern-sdk\bin first on PATH for this window
k4arecorder -l 5 out.mkv
.\Viewer.cmd                 # Viewer
pip install python\k4a-0.0.2-py3-none-any.whl   # finds the depth engine in the SDK install
.\make-share-zip.ps1         # ..\dist\azure-kinect-modern-sdk.zip, depth engine excluded and checked
```

## 4. Benchmarks, old vs new (same PC, same device, same scene)

PC: AMD Ryzen 5 240, Radeon 760M, Windows 11 26H2. Scripts and raw CSVs are in the research repo
(`code/benchmark_sdk.ps1`, 8 s per mode; `code/benchmark_cpu.ps1`, 300 iterations; `recordings/`).

Streaming (`benchmark_original` vs `benchmark_modern-step1`; the CPU-baseline change after step 1
does not touch streaming code paths):

| Mode | Depth FPS old / new | Color FPS old / new | Dropped old / new | CPU % of 1 core old / new |
|---|---|---|---|---|
| NFOV unbinned @30 | 30.1 / 30.2 | – | 0 / 0 | 6 / 7 |
| WFOV unbinned @15 | 15.1 / 15.2 | – | 0 / 0 | 7 / 6 |
| NFOV + 1080p MJPEG @30 | 30.3 / 30.4 | 30.1 / 30.1 | 0 / 0 | 9 / 7 |
| NFOV + 2160p MJPEG @30 | 30.4 / 30.5 | 30.1 / 30.2 | 0 / 0 | 8 / 10 |
| NFOV + 1080p BGRA @30 | 30.3 / 30.6 | 30.1 / 30.1 | 0 / 1 depth | 55 / 45 |
| NFOV + 2160p BGRA @30 | 30.5 / 30.7 | 30.1 / 30.2 | 1 / 1 depth | 140 / 146 |

Time to first frame with color: 647–758 ms old, 647–748 ms new.

CPU transforms (ms per call; lower is better):

| Test | Point cloud old / new (v3) | Depth→color old / new (v3) |
|---|---|---|
| NFOV 640×576 → 1080p | 0.127 / 0.125 | 1.249 / 1.377 |
| NFOV 640×576 → 2160p | 0.125 / 0.115 | 4.142 / 4.209 |
| WFOV 1024×1024 → 1080p | 0.434 / 0.453 | 1.455 / 1.563 |

Same output: centre-pixel XYZ identical (−8, −53, 724 mm and −32, 40, 2756 mm), zero errors.

**Reading:** performance is the same within run-to-run noise (±10%). The modern build is not faster;
the goal was buildable, patched, maintainable code, not speed. Single dropped depth frames appear in
both builds in the BGRA modes, where the CPU is busy decoding.

## 5. The depth engine (not redistributed)

`depthengine_2_0.dll` turns raw sensor frames into depth. It is Microsoft's closed-source binary
(signed by Microsoft, SHA-256 `34e514fa…5989`), shipped only inside the official SDK installer.
It cannot be rebuilt, and we do not have the right to pass it on, so:

- It is **not** in this repository, the release zip or the Python wheel, and `make-share-zip.ps1` refuses to produce
  a zip that contains it (also checks inside the wheel).
- Each user installs the official SDK 1.4.2 from Microsoft. `get-depthengine.ps1` then copies the
  DLL from that install into their own `bin\` (it checks the Microsoft signature first);
  `Viewer.cmd` and `use-modern-sdk.ps1` do this automatically on first use.
- The Python package looks for it in `_libs`, then `%K4A_DEPTHENGINE_DIR%`, then the SDK install.
- Why the tools need a copy in `bin\`: k4a.dll loads the engine with
  `LOAD_LIBRARY_SEARCH_DEFAULT_DIRS | USER_DIRS`, which does not search PATH.

## 6. Known limits

- **Control Flow Guard off.** Zig's mingw runtime and linker cannot produce CFG binaries. Needs
  MSVC or clang-cl with the MSVC libraries.
- **No JPEG SIMD.** NASM was not installed (rule: nothing system-wide). Decoding is slower than it
  could be; doesn't matter for MJPEG pass-through, matters for BGRA.
- **4K BGRA still costs ~1.4 cores.** The original's Windows path decodes MJPEG with Windows Media
  Foundation; switching it to libjpeg-turbo (AUDIT P1) was not done.
- **Depth engine GPU choice** still left to Windows (runs on the Radeon 760M, keeps up).
- **Unsigned binaries.** Windows SmartScreen may warn when they come from a zip.
- **AVX2 required** by default build; older CPUs need a rebuild with `K4A_CPU=-mcpu=baseline`.
- **SDK C/C++ unit and functional tests not built**; verification was done with the project's own
  benchmark, recording and Python tests (see the research repo).
- **Firmware tool** builds and `-q` (query) works, but it is left out of the package and was never
  used to flash. Use Microsoft's original tool for firmware updates.
- **Body Tracking SDK** not tested with this build.
- Dear ImGui and azure-c-shared-utility not updated.
