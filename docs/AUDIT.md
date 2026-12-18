# Audit: Azure Kinect software and drivers on modern Windows

**Date:** 2026-12-17 · **PC:** Windows 11 Home 26H2 (build 26300), AMD Ryzen 5 240, Radeon 760M +
NVIDIA RTX 5050 Laptop, 23 GB RAM · **Device:** Azure Kinect DK, serial 000549301312
**Software audited:** Azure Kinect Sensor SDK 1.4.2 (official installer) and its source code (tag v1.4.2)

How each item was established: **[seen]** observed or measured on this PC, **[source]** read in the
SDK source code, **[public]** from public records (GitHub, CVE database), **[known]** general
knowledge I did not verify here.

## Bottom line
- **The original SDK works correctly on this PC today.** Three heavy 8-second recordings and a
  six-mode benchmark ran at full frame rate with zero warnings or errors in the SDK log.
- **The drivers are not the problem.** The Kinect has no drivers of its own; Windows uses its built-in
  ones, and they are current (December 2026).
- **The software is abandoned and frozen.** Microsoft archived the project; the code inside it dates
  from 2016–2020, includes libraries with published security flaws, and can no longer be built with
  current tools. That is what the modernized version fixes.

## 1. Drivers [seen]
| Kinect part | Driver Windows uses | Version | Verdict |
|---|---|---|---|
| USB hubs (3.1 and 2.0) | usbhub3.inf (Microsoft) | 10.0.26100.10248, dated 2026-12-03 | current |
| Depth camera | winusb.inf (Microsoft) | 10.0.26100.10248 | current |
| Color camera | usbvideo.inf (Microsoft) | 10.0.26100.10248 | current |
| IMU interface | winusb.inf (Microsoft) | 10.0.26100.10248 | current |
| Microphone array | usbaudio2.inf (Microsoft) | 10.0.26100.10248, dated 2026-12-04 | current |
| USB host controllers | xHCI (Microsoft) | 10.0.26100.10248, dated 2026-12-03 | current |

Several drivers show the date 2006-06-20. That is the placeholder date Microsoft puts on all built-in
drivers; the version number is what matters. **No driver needs updating.**
Device firmware is also current (RGB 1.6.110, depth 1.6.80, audio 1.6.14).

D1. *Low, not observed as a problem.* Windows' "USB selective suspend" power setting is enabled on
both battery and mains. It can power down USB devices during long idle periods. No dropouts were seen.

## 2. The project is abandoned [public]
- A1. The GitHub repository is **archived** (read-only). Last code push 2024-07-03.
- A2. **383 issues are still open** and will never be answered.
- A3. Only three releases exist: 1.4.1-rc and 1.4.1 (June 2020) and 1.4.2 (June 2024). 1.4.2 was a
  small maintenance release; the SDK is essentially 2020 software.
- A4. Microsoft discontinued the hardware in August 2024 and moved the documentation to its
  "previous versions" archive. There will be no security fixes.

## 3. Outdated bundled libraries [source] [public]
The SDK compiles 13 third-party libraries into itself, pinned to fixed versions:

| Library | What it does in the SDK | Bundled version (date) | Latest | Age gap |
|---|---|---|---|---|
| libjpeg-turbo | decodes MJPEG color frames | 2.0.1 (2018-11) | 3.2.2 | 8 years |
| libusb | talks to the depth and IMU processors | 1.0.22 (2018-03) | 1.0.30 | 8 years |
| cJSON | parses the calibration JSON | 1.7.8 (2018-09) | 1.7.19 | 7 years |
| libebml | reads and writes .mkv recordings | 1.3.6 (2018-04) | 1.4.7 | 8 years |
| libmatroska | reads and writes .mkv recordings | 1.4.9 (2018-04) | 1.7.2 | 8 years |
| spdlog | logging | 0.17.0 (2018-05) | 1.17.0 | 8 years |
| libyuv | color conversion | r1717 (2018-09) | rolling | 8 years |
| azure-c-shared-utility | threads and locks | 2020-01 | rolling | 7 years |
| GLFW | Viewer window | 3.2.1 (2016-08) | 3.5.1 | 10 years |
| Dear ImGui | Viewer interface | 1.72b (2019-07) | 1.93.1 | 7 years |
| libsoundio | Viewer microphone display | 1.1.0 (2018-08) | 2.0.1-7 | 8 years |
| googletest | tests only | 1.9.0 (2018-08) | n/a | 8 years |

Published security flaws that apply to the bundled versions (from the MITRE CVE database):

| ID | Library | Affects | What it is | Does the SDK use that code? |
|---|---|---|---|---|
| CVE-2021-3405 | libebml | before 1.4.2 | heap overflow reading strings | **Yes**: opening an .mkv file |
| CVE-2023-52339 | libebml | before 1.4.5 | integer overflow leading to buffer overflow | Partly: in-memory I/O class |
| CVE-2019-11834 | cJSON | before 1.7.11 | out-of-bounds read in string handling | Possibly: JSON parsing |
| CVE-2019-11835 | cJSON | before 1.7.11 | out-of-bounds read in comment handling | Only via the minify function |
| CVE-2020-17541 | libjpeg-turbo | "all versions" at the time | stack overflow in the transform code | No: SDK only decodes |
| CVE-2020-13790, CVE-2021-46822 | libjpeg-turbo | 2.0.x | overflows in the PPM file reader | No: not compiled into the SDK |

- L1. *Medium.* The realistic risk is **opening a recording (.mkv) from someone else** with the Viewer
  or the playback API, because libebml/libmatroska parse that file. Data coming from your own Kinect
  is a much smaller risk.
- L2. *Low.* The libjpeg-turbo flaws on record are in parts the SDK doesn't use, but the library is
  still missing eight years of fixes and speed work.
- L3. *Low.* Five more CVEs I checked (CVE-2019-2201, CVE-2019-13615, CVE-2023-50471, CVE-2023-50472,
  CVE-2024-31755) do **not** apply to the bundled versions or to this platform.

## 4. It can no longer be built from source [seen]
I tried to build the unmodified v1.4.2 source with current tools (CMake 4.5.1, Ninja 1.13, Clang 22):

- B1. *High for anyone maintaining it.* **The automatic library download fails**: nested downloads
  exceed Windows' 260-character path limit ("Filename too long").
- B2. **CMake refuses the build files.** The SDK asks for CMake 3.9 and its libraries for 2.8.x;
  CMake 4 removed compatibility with anything older than 3.5.
- B3. GLFW 3.2.1 fails outright: it requests a CMake policy that no longer exists (CMP0042 OLD).
- B4. The architecture check passes an empty `-target ""` argument to Clang and fails.
- B5. libjpeg-turbo silently builds **without its fast SIMD code** when the NASM assembler is missing,
  with only a warning. The result works but decodes several times slower.
- B6. Officially only Visual Studio 2017/2019 is supported. The shipped binaries were built with the
  2019 compiler (linker version 14.29).
- B7. *Low.* The C# examples and extensions target .NET Framework 4.6.1, which is out of support.

## 5. The shipped binaries [seen]
| File | Built | ASLR | DEP | Control Flow Guard | Signed |
|---|---|---|---|---|---|
| k4a.dll, k4arecord.dll, depthengine_2_0.dll | 2024-06-18 | yes | yes | **no** | Microsoft, valid |
| k4aviewer.exe, k4arecorder.exe, AzureKinectFirmwareTool.exe | 2024-06-18 | yes | yes | **no** | Microsoft, valid |

- S1. *Low.* **Control Flow Guard is off** in every binary. It is a standard Windows exploit
  mitigation that Microsoft recommends for native code.
- S2. *Info.* The signing certificate expired on 2024-11-14. The signatures remain valid because they
  were timestamped before that, but nothing new can ever be signed with it.
- S3. *Info.* The binaries need the Visual C++ 2015–2022 runtime (msvcp140.dll, vcruntime140.dll)
  installed separately.
- S4. *High, cannot be fixed.* `depthengine_2_0.dll`, which turns raw sensor data into depth, is
  **closed source**. Nobody outside Microsoft can update or fix it, and any rebuilt SDK must keep
  using Microsoft's copy.

## 6. Behaviour on this PC [seen]
Benchmark of the original SDK, 8 seconds per mode (`code/benchmark_sdk.ps1`):

| Mode | Depth FPS | Color FPS | Dropped frames | CPU (% of one core) |
|---|---|---|---|---|
| Depth NFOV unbinned @30 | 30.1 | n/a | 0 | 6 |
| Depth WFOV unbinned @15 | 15.1 | n/a | 0 | 7 |
| NFOV + color 1080p MJPEG @30 | 30.3 | 30.1 | 0 | 9 |
| NFOV + color 2160p MJPEG @30 | 30.4 | 30.1 | 0 | 8 |
| NFOV + color 1080p BGRA @30 | 30.3 | 30.1 | 0 | 55 |
| NFOV + color 2160p BGRA @30 | 30.5 | 30.1 | 1 | **140** |

- P1. *Medium.* **Getting 4K color as BGRA costs 1.4 CPU cores** and dropped one frame in 8 seconds.
  On Windows the SDK hands MJPEG decoding to Windows' own decoder instead of the faster
  libjpeg-turbo it already bundles (it uses libjpeg-turbo for this on Linux).
- P2. *Info.* **The depth engine runs on the integrated Radeon 760M**, not the RTX 5050. It keeps up
  at full frame rate, so this is not a fault, but on a two-GPU laptop the choice is left to Windows.
- P3. *Low.* Startup takes 0.65–0.75 s to the first frame with color enabled. The log shows 7 depth
  frames and up to 392 IMU samples discarded at every start while timestamps settle.
- P4. *Low.* **Only one program can open the device.** A second one fails with an unhelpful
  "libusb device(s) are all unavailable" message.

## 7. Usability gaps [source] [seen]
- U1. *Medium.* **No Python support ships.** The repository has an unfinished `src/python` folder
  that was never released. Reading the sensor from Python needs third-party packages or hand-written
  bindings (as `code/read_imu.ps1` had to do in PowerShell).
- U2. *Low.* **The Viewer has no high-DPI support**: no DPI manifest and no scaling code, so on a
  high-resolution laptop screen Windows either blurs it or shows tiny text.
- U3. *Low.* The installer does not add the tools to PATH; every command needs the full path
  `C:\Program Files\Azure Kinect SDK v1.4.2\tools\...`.
- U4. *Low.* The Viewer asks for OpenGL 3.2 and the depth engine for OpenGL 4.4, both fixed in code.
- U5. *Info* [known]. The separate Body Tracking SDK depends on old NVIDIA libraries (CUDA 11-era)
  that predate the RTX 50 series. It is not installed here and I did not test it.

## 8. Summary and what can be done
| # | Issue | Severity | Fixable in a new build? |
|---|---|---|---|
| A1–A4 | Project archived, no fixes ever | High | No, but a local build makes us independent of it |
| L1–L2 | 13 libraries 7–10 years old, with known flaws | Medium | **Yes**: update them |
| B1–B5 | Cannot be built with current tools | High | **Yes**: fix the build files |
| S1 | Control Flow Guard off | Low | **Yes**: turn it on |
| S4 | Depth engine closed source | High | No: must reuse Microsoft's DLL |
| P1 | 4K BGRA decode costs 1.4 cores | Medium | **Yes**: decode with libjpeg-turbo |
| P2 | GPU choice left to Windows | Info | Partly: tools can request the fast GPU |
| U1 | No Python support | Medium | **Yes**: add bindings |
| U2 | Viewer not DPI-aware | Low | **Yes**: newer GLFW + scaling |
| U3 | Tools not on PATH | Low | **Yes**: launcher scripts |
| D1 | USB selective suspend on | Low | A Windows setting, not a build fix |

The fixes are tracked in [MODERNIZATION.md](MODERNIZATION.md).

## 9. Fix status (updated 2026-12-17)
Every issue above, plus the ones found while building and testing the modern version (M-numbers).
"Verified" means checked on this PC with the real device. Commits are on branch `modern-win11`.

| # | Issue | Status | How / where |
|---|---|---|---|
| D1 | USB selective suspend on | **Not changed** (Windows setting, no dropouts seen) | Rule: no system changes |
| A1–A4 | Project archived, no upstream fixes | **Worked around** | Own buildable branch + patch in `modern-sdk/source/` |
| L1 | libebml/libmatroska CVEs (opening .mkv) | **Fixed, verified** | libebml 1.4.5, libmatroska 1.7.1 (`cb2b375`); recordings cross-readable old↔new |
| L1 | cJSON CVE-2019-11834/11835 | **Fixed, verified** | cJSON 1.7.19; calibration reads identically |
| L2 | Other old libraries | **Fixed** for libusb, libjpeg-turbo, spdlog, libyuv, GLFW, libsoundio. **Not updated:** Dear ImGui (API changes), azure-c-shared-utility, googletest | `cb2b375` |
| L3 | Other CVEs checked | Not applicable | — |
| B1 | Library download breaks 260-char path limit | **Worked around** | `core.longpaths=true` in the repo's own git config (not system-wide); submodules fetched once by hand, build told not to re-fetch (`-DK4A_TURNED_ON_GIT_SUBMODULES_RECURSE=ON`) |
| B2 | CMake 4 rejects old minimum versions | **Fixed** | `CMAKE_POLICY_VERSION_MINIMUM=3.5` + updated CMake files |
| B3 | GLFW 3.2.1 CMP0042 OLD | **Fixed** | GLFW 3.4 |
| B4 | Empty `-target ""` in arch check | **Fixed** | `cmake/DetermineTargetArch.cmake` |
| B5 | libjpeg-turbo silently built without SIMD | **Made visible, not fixed** | Clear warning + auto-detects `nasm`; NASM not installed (no system installs) |
| B6 | Only VS 2017/2019 supported | **Fixed** | Builds with Clang 22 / mingw-w64; no VC++ runtime needed (verified by import table) |
| B7 | C# examples target .NET 4.6.1 | **Not fixed** | Out of scope (C# not built) |
| S1 | Control Flow Guard off | **Not fixed** | Option `K4A_CONTROL_FLOW_GUARD` exists (`c372f3d`), toolchain can't produce CFG. Needs MSVC/clang-cl |
| S2 | Signing certificate expired | **N/A**; new binaries unsigned | — |
| S3 | Needs VC++ runtime | **Fixed, verified** | Static runtime |
| S4 | Depth engine closed source | **Cannot fix.** Not redistributed: excluded from package, wheel and share zip | `get-depthengine.ps1`, `make-share-zip.ps1` (checks), MODERNIZATION.md §5 |
| P1 | 4K BGRA decode ~1.4 cores | **Not fixed** (still 146% of a core) | Would need libjpeg-turbo on the Windows color path + NASM |
| P2 | GPU choice left to Windows | **Not fixed** | Runs fine on the Radeon 760M |
| P3 | Startup ~0.7 s, frames discarded | **Unchanged** (by design in the SDK) | 647–748 ms first frame, same as original |
| P4 | One program per device, unclear error | **Unchanged** | Documented in NOTES.md |
| U1 | No Python support | **Fixed, verified** | Wheel `k4a-0.0.2`; device smoke test PASS, 35/35 unit tests, 53/63 API tests (rest scene-dependent, see M5) (`9afd6d3`, `69a8fcf`) |
| U2 | Viewer not DPI-aware | **Fixed, built**; visual check pending | GLFW 3.4 content scale (`53d7999`) |
| U3 | Tools not on PATH | **Fixed** | `use-modern-sdk.ps1`, `Viewer.cmd` (per window, nothing system-wide) |
| U4 | Fixed OpenGL versions | **Unchanged** | Works on this PC |
| U5 | Body Tracking SDK on RTX 50 | **Not tested** | — |
| M1 | ImGui wrapper compiled the Viewer against GLFW 3.2 headers while linking 3.4 | **Fixed** | `53d7999` |
| M2 | Binaries tuned to the build PC's CPU by default | **Fixed** | Pinned to x86-64-v3 (AVX2); `K4A_CPU=-mcpu=baseline` for older CPUs |
| M3 | Python: serial number returned as `b'...'` | **Fixed, verified** | `9afd6d3` |
| M4 | Python wheel and package bundled Microsoft's depth engine | **Fixed, verified** | Removed; bindings find it in the SDK install / `K4A_DEPTHENGINE_DIR`; smoke test PASS without it |
| M5 | Python functional test `calibration_color_2d_to_depth_2d` fails 22–24 of 24 subtests | **Not a build bug** | Same with original DLL; scene too close (median depth 0.25–0.34 m < 0.5 m NFOV minimum) so the test point has no depth |
| M6 | Python functional test `transformation_depth_image_to_color_camera_custom` crashes Python (segfault) | **Open, not a build bug** | Same crash with original DLL; in the unfinished upstream bindings/test |
| M7 | Firmware tool built from new source | **Query only**; left out of the package | Never flash with it; use Microsoft's tool |
| M8 | SDK's own C/C++ unit and functional tests | **Not built or run** | Verified with project scripts instead |
| M9 | Toolchain in a temporary folder | **Open** | Recreate per MODERNIZATION.md §2 |
| M10 | Static LGPL libraries (libusb, libebml, libmatroska) in the DLLs | **Handled** | Source patch, build steps and licenses shipped in `modern-sdk/` so users can rebuild/relink |
