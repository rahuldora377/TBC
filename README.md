
<h1 align="center">ThinkPad Battery Control</h1>

<p align="center">
  <img
    src="https://github.com/user-attachments/assets/297eb4ef-2dd7-444d-a88d-5552005db021"
    alt="ThinkPad Battery Control Logo"
    width="250"
  />
</p>

**A lightweight terminal-based battery management utility for Lenovo ThinkPads running Linux.**

Manage battery charging thresholds, configure charging profiles, monitor battery health, and automatically restore your preferred charging limits at boot using systemd.

![Platform](https://img.shields.io/badge/Platform-Linux-blue?style=flat-square)
![Language](https://img.shields.io/badge/Language-Bash-green?style=flat-square)
![Systemd](https://img.shields.io/badge/Systemd-Supported-success?style=flat-square)
![Version](https://img.shields.io/badge/Version-3.0.0-orange?style=flat-square)
![License](https://img.shields.io/badge/License-MIT-lightgrey?style=flat-square)

---

## Overview

ThinkPad Battery Control is a lightweight TUI (Terminal User Interface) designed to make Lenovo ThinkPad battery management easier on Linux.

Instead of manually writing values into system files, you can use an interactive terminal dashboard to configure charging thresholds and manage battery settings.

It also includes systemd integration to automatically restore your preferred charging configuration after reboot.

## Features

- **Terminal Dashboard:** Clean terminal interface with ANSI styling.
- **Battery Monitoring:** View battery percentage and charging status.
- **Battery Health:** Estimate battery health using full-charge and design capacity.
- **Charging Profiles:** Choose predefined charging configurations.
- **Custom Thresholds:** Set your own charging start and stop percentages.
- **Battery Detection:** Automatically detect supported battery devices.
- **Multiple Battery Selection:** Select between detected compatible batteries.
- **Systemd Integration:** Restore saved thresholds automatically at boot.
- **Persistent Configuration:** Store charging preferences in `/etc/thinkpad-battery.conf`.
- **Lightweight:** Written entirely in Bash with no Python or external TUI framework.

## Charging Profiles

| Profile | Start Charging | Stop Charging | Purpose |
|---|---:|---:|---|
| Maximum Preservation | 55% | 60% | Long-term plugged-in usage |
| Balanced | 75% | 80% | Everyday usage |
| Extended Usage | 80% | 85% | More available capacity |
| Full Charge | 95% | 100% | Maximum battery runtime |
| Custom | User-defined | User-defined | Personal configuration |

**Recommended:** The Balanced profile (75–80%) is a reasonable everyday setting for a laptop that stays connected to AC power frequently.

## Requirements

- Lenovo ThinkPad with supported battery charge threshold controls.
- Linux operating system.
- Bash.
- systemd.
- sudo privileges.

The utility requires these sysfs interfaces:

```text
/sys/class/power_supply/BAT0/charge_control_start_threshold
/sys/class/power_supply/BAT0/charge_control_end_threshold
```

Check compatibility:

```bash
ls -l /sys/class/power_supply/BAT*/charge_control_*
```

Both threshold files must exist and support writing.

## Installation

### 1. Clone the repository

```bash
git clone https://github.com/rahuldora377/TBC.git
cd TBC
```

### 2. Make the script executable

```bash
chmod +x thinkpad-battery.sh
```

### 3. Launch

```bash
sudo ./thinkpad-battery.sh
```

The application requires administrator privileges to modify battery charging thresholds and manage systemd services.

## Usage

After launching, the application displays the battery dashboard.

### Dashboard

The dashboard provides:

- Battery percentage
- Battery device name
- Battery model
- Charging status
- Estimated battery health
- Current charging thresholds
- Systemd persistence status

### Available Controls

| Option | Action |
|---|---|
| 1 | Charging profiles |
| 2 | Custom configuration |
| 3 | Battery diagnostics |
| 4 | Select battery device |
| 5 | Refresh dashboard |
| 6 | Enable boot persistence |
| 7 | Disable boot persistence |
| 8 | Exit |

## Automatic Startup with systemd

ThinkPad Battery Control supports automatic restoration of charging thresholds during system startup.

### Enable persistence

1. Launch the application.
2. Select your preferred charging profile.
3. Return to the main dashboard.
4. Select **Enable boot persistence**.

The application creates the following files:

| File | Purpose |
|---|---|
| `/etc/thinkpad-battery.conf` | Stores charging thresholds |
| `/usr/local/sbin/thinkpad-battery-apply` | Applies saved thresholds |
| `/etc/systemd/system/thinkpad-battery.service` | Boot service |

### Example configuration

```ini
START_THRESHOLD=75
STOP_THRESHOLD=80
BATTERY=BAT0
```

### Check service status

```bash
systemctl status thinkpad-battery.service
```

### View boot logs

```bash
journalctl -u thinkpad-battery.service -b
```

### Disable persistence

Use option **7** inside the application.

This disables the boot service and removes its associated configuration files. It does not reset your current battery thresholds.

## Manual Configuration

You can also configure thresholds directly through sysfs.

Example: Set charging to resume at 75% and stop at 80%.

```bash
echo 75 | sudo tee /sys/class/power_supply/BAT0/charge_control_start_threshold
echo 80 | sudo tee /sys/class/power_supply/BAT0/charge_control_end_threshold
```

Verify:

```bash
cat /sys/class/power_supply/BAT0/charge_control_start_threshold
cat /sys/class/power_supply/BAT0/charge_control_end_threshold
```

Expected output:

```text
75
80
```

## Troubleshooting

### Battery not detected

Check available battery devices:

```bash
ls /sys/class/power_supply/
```

Check threshold interfaces:

```bash
find /sys/class/power_supply/ -name 'charge_control_*'
```

### Permission denied

Run the application with sudo:

```bash
sudo ./thinkpad-battery.sh
```

### systemd service failed

Check service logs:

```bash
journalctl -u thinkpad-battery.service -b
```

Check whether the battery device is available:

```bash
ls /sys/class/power_supply/BAT0/
```

### Charging thresholds are not restored

Verify the saved configuration:

```bash
sudo cat /etc/thinkpad-battery.conf
```

Check whether the service is enabled:

```bash
systemctl is-enabled thinkpad-battery.service
```

If the battery interface is unavailable when the service starts, the service may need a startup delay or retry mechanism.


## Compatibility

Compatibility depends on the laptop firmware, kernel and exposed battery threshold interfaces.

Tested configuration:

| Component | Environment |
|---|---|
| Laptop | Lenovo ThinkPad T14 Gen 1 |
| Operating System | Ubuntu / Kubuntu |
| Shell | Bash |
| Battery Interface | ThinkPad charge control sysfs |
| Init System | systemd |

Other ThinkPad models may work if they expose compatible writable charging threshold interfaces.

## Contributing

Contributions, bug reports, feature requests, and improvements are welcome.

1. Fork the repository.
2. Create a feature branch.
3. Commit your changes.
4. Open a Pull Request.

## Disclaimer

This software modifies battery charging thresholds through Linux sysfs interfaces.

Use it at your own discretion. Compatibility and behavior depend on the device firmware and kernel implementation.

Always verify that your battery exposes supported threshold controls before using the application.

## License

This project is licensed under the MIT License.

See [LICENSE](LICENSE) for details.

---

**ThinkPad Battery Control**

*Simple. Lightweight. Hardware-focused.*
