import os

import psutil


def snapshot():
    ram = psutil.virtual_memory()
    drive = os.environ.get("SystemDrive", "C:")
    disk = psutil.disk_usage(drive + "\\")
    try:
        battery = psutil.sensors_battery()
    except (OSError, NotImplementedError):
        battery = None
    return {
        "cpu": round(psutil.cpu_percent(interval=0.1)),
        "ram": round(ram.percent),
        "ram_gb": round(ram.total / 1024**3, 1),
        "drive": drive,
        "disk": round(disk.percent),
        "free_gb": round(disk.free / 1024**3, 1),
        "battery": round(battery.percent) if battery else None,
        "plugged": bool(battery.power_plugged) if battery else None,
    }
