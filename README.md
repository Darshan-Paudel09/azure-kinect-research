# Azure Kinect DK research

Undergraduate research at Lehigh University: characterizing every sensor on the
**Azure Kinect DK** and bringing its discontinued software up to date for Windows 11.

- **Sensors:** what each one measures, its modes, range, frame rates, data rates, and how the data
  travels and is encoded over USB, checked against the device where possible.
- **Software audit:** what is broken or outdated in the archived Sensor SDK 1.4.2 (toolchain, libraries
  with known CVEs, packaging, usability), with the fix status of every issue.
- **Modern SDK:** a rebuild with CMake 4 / Clang 22, 9 updated libraries, a DPI-aware Viewer and a working
  Python package, benchmarked against the original on the same device.
  Code: **[azure-kinect-sdk-modern](https://github.com/Darshan-Paudel09/azure-kinect-sdk-modern)**.

## Contents
| File | What it is |
|---|---|
| [REPORT.md](REPORT.md) | Summary report: start here |
| [SPECS.md](SPECS.md) | Sensor specs and settings, measured vs documented |
| [docs/PROTOCOL.md](docs/PROTOCOL.md) | USB devices, endpoints and data encoding |
| [docs/AUDIT.md](docs/AUDIT.md) | Audit of the original SDK and fix status of each issue |
| [docs/MODERNIZATION.md](docs/MODERNIZATION.md) | What the modern build changes, how to build it, benchmarks, limits |
| [docs/factory_calibration.json](docs/factory_calibration.json) | Factory calibration read from the device |
| [SETUP.md](SETUP.md) | Getting the device running |
| [NOTES.md](NOTES.md) / [CHANGELOG.md](CHANGELOG.md) | Lab notebook and dated log |
| `code/` | PowerShell scripts: benchmarks, data rates, IMU logging, calibration dump, recording checks |
| `recordings/` | Benchmark, data-rate and IMU CSVs (video recordings not included: too large) |

## Notes
- Not affiliated with Microsoft. Azure Kinect is a Microsoft product; the SDK is MIT-licensed.
- Microsoft's closed-source depth engine (`depthengine_2_0.dll`) and firmware are not included anywhere;
  they come from the official SDK installer.
