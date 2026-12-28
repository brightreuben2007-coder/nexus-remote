import asyncio
import json
import time
import tkinter as tk

import qrcode

BG, PANEL, INK, ORANGE = "#161513", "#22211E", "#E6DCC8", "#FF6A00"
MONO = ("IBM Plex Mono", 11)
LABEL = ("Barlow Condensed", 15, "bold")


class PairingWindow:
    def __init__(self, root, agent):
        self.agent = agent
        self.registry = agent.registry
        self.running = True
        self.endpoint = None
        self.last_devices = None
        self.displayed = None
        root.title("NEXUS Remote")
        root.configure(bg=BG, padx=24, pady=20)
        root.protocol("WM_DELETE_WINDOW", self.stop)
        tk.Label(
            root,
            text="NEXUS    /    PAIR YOUR PHONE",
            bg=BG,
            fg=INK,
            font=("Barlow Condensed", 24, "bold"),
        ).pack(anchor="w")
        self.status = tk.Label(root, bg=BG, fg=ORANGE, font=MONO)
        self.status.pack(anchor="w", pady=10)
        body = tk.Frame(root, bg=BG)
        body.pack(fill="both", expand=True)
        self.qr = tk.Canvas(body, width=320, height=320, bg=PANEL, highlightthickness=0)
        self.qr.pack(side="left", padx=(0, 24))
        info = tk.Frame(body, bg=BG)
        info.pack(side="right", fill="both", expand=True)
        self.details = tk.Label(
            info, bg=BG, fg=INK, justify="left", width=39, anchor="w", font=MONO
        )
        self.details.pack(fill="x")
        self.refresh = self.button(info, "NEW PAIRING CODE", self.registry.refresh)
        tk.Label(info, text="PAIRED DEVICES", bg=BG, fg=INK, font=LABEL).pack(
            anchor="w"
        )
        self.listbox = tk.Listbox(
            info,
            bg=PANEL,
            fg=INK,
            selectbackground="#B94700",
            height=4,
            font=MONO,
            exportselection=False,
        )
        self.listbox.pack(fill="x")
        self.button(info, "REVOKE SELECTED", self.revoke)
        self.offline("Checking private network...")

    def button(self, parent, title, action):
        button = tk.Button(
            parent,
            text=title,
            command=action,
            bg=PANEL,
            fg=INK,
            activebackground="#B94700",
            activeforeground=INK,
            font=LABEL,
        )
        button.pack(fill="x", pady=8)
        return button

    def stop(self):
        self.running = False

    def revoke(self):
        if selected := self.listbox.curselection():
            asyncio.create_task(self.agent.revoke(self.listbox.get(selected[0])))

    def offline(self, message):
        self.endpoint = None
        self.registry.code = None
        self.refresh.configure(state="disabled")
        self.status.configure(text=message)
        self.details.configure(text="SERVER OFFLINE")
        self.qr.delete("all")

    def online(self, addresses, port, pin):
        self.endpoint = {"ips": addresses, "port": port, "pin": pin}
        self.registry.refresh()
        self.refresh.configure(state="normal")

    def tick(self):
        devices = list(self.registry.devices.values())
        if devices != self.last_devices:
            self.listbox.delete(0, "end")
            for device in devices:
                self.listbox.insert("end", device)
            self.last_devices = devices
        if not self.endpoint:
            return
        left = max(0, int(self.registry.expires - time.monotonic() + 0.999))
        code = self.registry.code if left else None
        status = (
            f"SCAN TO PAIR   /   {left}s"
            if code
            else "CODE INACTIVE   /   REQUEST A NEW CODE"
        )
        self.status.configure(text=status)
        if code == self.displayed:
            return
        self.displayed = code
        self.qr.delete("all")
        pin = self.endpoint["pin"]
        self.details.configure(
            text=(
                f"{self.endpoint['ips'][0]} : {self.endpoint['port']}\n"
                f"SHA-256\n{pin[:32]}\n{pin[32:]}\nCODE   {code or '--'}"
            )
        )
        if not code:
            return
        qr = qrcode.QRCode(border=4)
        qr.add_data(json.dumps({**self.endpoint, "code": code}, separators=(",", ":")))
        matrix = qr.get_matrix()
        scale = 320 // len(matrix)
        offset = (320 - scale * len(matrix)) // 2
        self.qr.create_rectangle(0, 0, 320, 320, fill="white", outline="")
        for y, row in enumerate(matrix):
            for x, black in enumerate(row):
                if black:
                    a, b = offset + x * scale, offset + y * scale
                    self.qr.create_rectangle(
                        a, b, a + scale, b + scale, fill="black", outline=""
                    )
