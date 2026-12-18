# Changelog

Newest entries at the top.

## 2026-12-17
- (later, new session) Viewer display-scaling fix committed (`53d7999`); Python bindings built as wheel
  `k4a-0.0.2` and tested on the device: smoke test PASS, 35/35 unit tests
- Found the package and the Python wheel bundled Microsoft's `depthengine_2_0.dll`. Removed it from both;
  Python bindings now find it in the official SDK install or `K4A_DEPTHENGINE_DIR` (commit `9afd6d3`,
  also fixes serial number shown as `b'...'`). Smoke test re-run without it: PASS
- Finished packaging `modern-sdk/`: binaries (no depth engine, no firmware tool), headers, import libs,
  wheel, patch, licenses, MODERNIZATION.md. Added `get-depthengine.ps1` (copies the DLL from your own SDK
  install, checks Microsoft signature) and `make-share-zip.ps1` (builds `dist/azure-kinect-modern-sdk.zip`,
  refuses if a depth engine is inside). Verified: exports 65/40 match original, ASLR/DEP on, no VC++ runtime
- Ran the Python functional device tests: 2 problems, both identical with the original k4a.dll
  (scene too close for one calibration test; a segfault in the unfinished upstream test/bindings)
- Fixed a typo in the upstream Python API test file (9 tests used a class name that doesn't exist; commit
  `69a8fcf`). High-level API tests: 53 of 63 passed before the fix; the remaining failures are points with
  no valid depth (scene closer than 0.5 m) and happen with the original DLL too
- Fixed `use-modern-sdk.ps1`: it swallowed recorder options like `-d` as PowerShell's `-Debug`. Packaged
  recorder then recorded 3 s (185 MB) with the depth engine copied by `get-depthengine.ps1`
- Wrote `docs/MODERNIZATION.md`; added a full fix-status table (§9) to `docs/AUDIT.md`
- Downloaded Azure Kinect SDK 1.4.2 from download.microsoft.com (signature valid, Microsoft) and installed it
- Ran the firmware tool: the SDK can talk to the device. Depth firmware 1.6.79 is one version behind the
  bundled 1.6.80; everything else is current
- **Updated firmware**: depth camera 1.6.79 → 1.6.80 (tool reported SUCCESS, re-check confirmed)
- Recorded a 5 s test clip (1080p color + NFOV unbinned depth @30 fps + IMU) to
  `recordings/test_2026-12-17_nfov_1080p.mkv` (302.6 MB). Every sensor streams.
- Checked SPECS.md against Microsoft's official hardware, depth camera and coordinate-system pages;
  corrected and expanded it (sensor parts, accuracy conditions, depth timing, invalidation, geometry, LED, power)
- Wrote `code/measure_data_rates.ps1` and measured the data rate of all 13 depth/color modes
  (results in SPECS.md and `recordings/data_rates_2026-12-17.csv`)
- Read the mic array format from Windows: 7 ch, 48 kHz, 32-bit
- Read the SDK source code (v1.4.2) and wrote `docs/PROTOCOL.md`: USB command protocol, depth raw-frame
  streaming, IMU packet format, timestamps, sync config, calibration
- Corrected SPECS.md data rates: the depth camera sends up to ~152 MB/s over USB (raw frames), far more
  than the recorded rate. Worst case on the cable is ~210 MB/s, not ~120
- Wrote `code/read_imu.ps1` (reads live IMU samples via k4a.dll). First attempts failed because
  Azure Kinect Viewer had the device open
- Ran `code/read_imu.ps1` after the Viewer was closed: IMU delivers 1,658 samples/s, accel range ±16 g,
  gyro range ±1000 °/s, noise measured. Samples saved to `recordings/imu_2026-12-17.csv`.
  Improved the script so it reports the ranges itself
- Checked the IMU sensitivity table against ST's LSM6DSM datasheet (DocID028165 Rev 7): values confirmed
- Wrote `code/dump_calibration.ps1` and saved the device's factory calibration to
  `docs/factory_calibration.json` (color camera 32 mm from depth, tilted 5.1°)
- Added sync port specs to SPECS.md from Microsoft's multi-camera sync page
- Wrote **REPORT.md**, the summary report
- **Software audit**: wrote `docs/AUDIT.md` (drivers, abandoned project, outdated libraries and their CVEs,
  build failures, binary hardening, performance). Wrote `code/benchmark_sdk.ps1` and `code/verify_recording.ps1`
- **Modernization started** in `C:\Users\darsh\k4a-work` (original source in `sdk-original`, new version in
  `sdk-modern`; the installed SDK in Program Files is untouched). Set up a no-admin toolchain
  (CMake 4.5, Ninja, Zig/Clang 22). First working build: k4a.dll, k4arecord.dll, recorder, viewer and
  firmware tool compile with 9 libraries updated; verified on the device (full frame rate, recordings
  readable by both old and new versions)
- Created project folder on the Desktop with README, SETUP, SPECS, NOTES, CHANGELOG
- Checked that Windows detects the Azure Kinect (all sensors OK on USB 3); SDK not installed yet
- Wrote a starter spec sheet (SPECS.md) from Microsoft's hardware spec, still to be verified
- Set up CLAUDE.md so Claude updates this changelog and NOTES.md automatically

## 2026-12-16
- Got an Azure Kinect DK; set the research goals (see NOTES.md)
