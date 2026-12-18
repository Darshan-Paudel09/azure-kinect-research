# Setup Guide

Status key: [x] done · [ ] to do

## 1. Hardware connection
- [x] Power: barrel-jack power adapter plugged in (or a USB-C cable that can carry power)
- [x] Data: USB-C to a **USB 3.0** port (blue / "SS" port). USB 2 won't run the cameras.
- [x] Windows detects it (checked 2026-12-17): Depth Camera, 4K Camera, Microphone Array,
      and HID device all show **OK** in Device Manager on a SuperSpeed hub.

> Windows uses its built-in drivers for the Kinect. There's no separate driver to install.
> "Updating drivers" in practice means **(a)** installing the latest SDK and
> **(b)** updating the device **firmware** (step 4).

## 2. Install the Azure Kinect Sensor SDK
- [x] Download **Azure Kinect SDK 1.4.2** (the latest; Microsoft retired the product in Aug 2024,
      but the installer is still available). Download link is in
      https://github.com/microsoft/Azure-Kinect-Sensor-SDK/blob/develop/docs/usage.md
      (installer saved to `Downloads\AzureKinectSDK\`)
- [x] Run the installer. It installs to `C:\Program Files\Azure Kinect SDK v1.4.2\` (done 2026-12-17)
- Tools you get, in `C:\Program Files\Azure Kinect SDK v1.4.2\tools\`:
  - `k4aviewer.exe`: GUI viewer for every sensor and setting
  - `k4arecorder.exe`: records sensor streams to .mkv
  - `AzureKinectFirmwareTool.exe`: checks and updates firmware

## 3. First test: Azure Kinect Viewer
- [ ] Open **Azure Kinect Viewer** from the Start menu
- [ ] Click **Open Device**, then **Start**
- [ ] Confirm you see: depth, IR, color, IMU graphs, and microphone levels
- [ ] Try the settings in the left panel (depth mode, color resolution, FPS, exposure, etc.)

## 4. Firmware update
In a terminal, from the SDK `tools` folder above:
```powershell
.\AzureKinectFirmwareTool.exe -q            # show current firmware versions
.\AzureKinectFirmwareTool.exe -u ".\firmware\AzureKinectDK_Fw_1.6.110_80_14_6109.07_5006.27.bin"
```
- [x] Record the current firmware versions in NOTES.md **before** updating (depth is 1.6.79, needs 1.6.80)
- [x] Update, then run `-q` again to confirm (done 2026-12-17: depth now 1.6.80; the tool resets the device itself)
- [x] Headless streaming test with `k4arecorder` (5 s clip in `recordings/`, all sensors OK)
- Don't unplug during the update.

## 5. Optional: Body Tracking SDK
- [ ] Azure Kinect Body Tracking SDK (needs a decent GPU). Only if the project needs skeletons.
