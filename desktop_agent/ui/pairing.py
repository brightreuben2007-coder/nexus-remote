import asyncio
import json
import time
import tkinter as tk
import winreg
from tkinter import messagebox

import qrcode

BG, PANEL, INK, ORANGE = "#161513", "#22211E", "#E6DCC8", "#FF6A00"
MONO = ("IBM Plex Mono", -15)
LABEL = ("Barlow Condensed", -20, "bold")
MUTED, EDGE, WELL = "#9A9386", "#56524A", "#0F0E0D"
LIGHT = {
    BG: "#F4F1EB",
    PANEL: "#FFFDF8",
    INK: "#231F1A",
    ORANGE: "#A33D00",
    MUTED: "#605B53",
    EDGE: "#878177",
    WELL: "#E9E5DD",
    "#B94700": "#FFCDAB",
}


def system_light():
    try:
        with winreg.OpenKey(
            winreg.HKEY_CURRENT_USER,
            r"Software\Microsoft\Windows\CurrentVersion\Themes\Personalize",
        ) as key:
            return bool(winreg.QueryValueEx(key, "AppsUseLightTheme")[0])
    except OSError:
        return False


class PairingWindow:
    def __init__(self, root, agent):
        self.agent = agent
        self.registry = agent.registry
        self.root = root
        self.mode_file = self.registry.path.with_name("appearance.txt")
        try:
            mode = self.mode_file.read_text(encoding="utf-8").strip()
        except OSError:
            mode = "system"
        self.mode = mode if mode in ("light", "dark", "system") else "system"
        self.light = False
        self.next_check = 0
        self.running = True
        self.endpoint = None
        self.last_devices = None
        self.displayed = None
        root.title("NEXUS Remote")
        root.configure(bg=BG)
        root.minsize(380, 360)
        self.viewport = tk.Canvas(root, bg=BG, highlightthickness=0)
        bar = tk.Scrollbar(root, command=self.viewport.yview, width=10)
        self.viewport.configure(yscrollcommand=bar.set)
        self.bar = bar
        self.viewport.pack(fill="both", expand=True)
        root.bind(
            "<MouseWheel>",
            lambda e: self.viewport.yview_scroll(-int(e.delta / 120), "units"),
        )
        panel = tk.Frame(self.viewport, bg=BG, padx=20, pady=16)
        item = self.viewport.create_window(0, 0, anchor="nw", window=panel)
        panel.bind("<Configure>", self.scroll_bounds)
        root.geometry(
            f"{min(940, root.winfo_screenwidth() - 64)}x{min(650, root.winfo_screenheight() - 100)}"
        )
        root = panel
        root.winfo_toplevel().protocol("WM_DELETE_WINDOW", self.stop)
        header = tk.Frame(root, bg=BG)
        header.pack(fill="x")
        tk.Label(
            header,
            text="NEXUS",
            bg=BG,
            fg=INK,
            font=("Barlow Condensed", -38, "bold"),
        ).pack(side="left")
        tk.Frame(header, bg=EDGE, height=2).pack(
            side="left", fill="x", expand=True, padx=16
        )
        tk.Label(header, text="REMOTE", bg=BG, fg=MUTED, font=MONO).pack(side="right")
        tk.Frame(root, bg=ORANGE, height=3, width=56).pack(anchor="w", pady=(2, 12))
        self.activity = tk.Label(
            root, bg=BG, fg=INK, font=LABEL, justify="left", anchor="w"
        )
        self.activity.pack(fill="x")
        options = tk.Frame(root, bg=BG)
        options.pack(fill="x", pady=(8, 0))
        self.themes = {}
        for name in ("light", "dark", "system"):
            button = tk.Button(
                options,
                text=name.upper(),
                relief="flat",
                font=MONO,
                command=lambda name=name: self.choose_mode(name),
                pady=5,
                cursor="hand2",
            )
            button.pack(side="left", expand=True, fill="x", padx=2)
            self.themes[name] = button
        body = tk.Frame(root, bg=BG)
        body.pack(fill="both", expand=True, pady=(16, 0))
        scan = tk.Frame(body, bg=BG)
        scan.grid(row=0, column=0, sticky="n")
        tk.Label(scan, text="SCAN WITH YOUR PHONE", bg=BG, fg=INK, font=LABEL).pack(
            anchor="w", pady=(0, 10)
        )
        self.qr = tk.Canvas(scan, width=320, height=320, bg=PANEL, highlightthickness=0)
        self.qr.pack()
        self.status = tk.Label(
            scan, bg=BG, fg=ORANGE, font=MONO, wraplength=315, justify="left"
        )
        self.status.pack(anchor="w", pady=10)
        info = tk.Frame(body, bg=BG)
        info.grid(row=0, column=1, sticky="nsew")
        body.columnconfigure(0, weight=1)
        self.body, self.info, self.item = body, info, item
        self.viewport.bind("<Configure>", self.resize)
        tk.Label(info, text="MANUAL PAIRING", bg=BG, fg=INK, font=LABEL).pack(
            anchor="w", pady=(0, 10)
        )
        self.details = tk.Label(
            info,
            bg=WELL,
            fg=INK,
            justify="left",
            width=1,
            anchor="w",
            font=MONO,
            padx=12,
            pady=12,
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
            height=3,
            highlightthickness=1,
            highlightbackground=EDGE,
            highlightcolor=ORANGE,
            relief="flat",
            borderwidth=0,
            font=MONO,
            exportselection=False,
        )
        self.listbox.pack(fill="x")
        self.remove = self.button(info, "REVOKE SELECTED", self.revoke)
        self.remove.configure(state="disabled")
        self.listbox.bind(
            "<<ListboxSelect>>",
            lambda _: self.remove.configure(
                state="normal" if self.listbox.curselection() else "disabled"
            ),
        )
        tk.Label(scan, text="APP LAUNCHER", bg=BG, fg=INK, font=LABEL).pack(
            anchor="w", pady=(8, 4)
        )
        self.app_list = tk.Listbox(
            scan,
            bg=PANEL,
            fg=INK,
            selectbackground="#B94700",
            height=4,
            width=1,
            highlightthickness=1,
            highlightbackground=EDGE,
            relief="flat",
            font=MONO,
            exportselection=False,
        )
        self.app_list.pack(fill="x")
        actions = tk.Frame(scan, bg=BG)
        actions.pack(fill="x")
        for title, command in (("ADD", self.choose_app), ("REMOVE", self.remove_app)):
            cell = tk.Frame(actions, bg=BG)
            cell.pack(side="left", expand=True, fill="x", padx=2)
            self.button(cell, title, command)
        self.refresh_apps()
        self.offline("Checking private network...")
        self.apply_mode()

    def refresh_apps(self):
        self.app_list.delete(0, "end")
        for name in self.agent.launcher.allowed.values():
            self.app_list.insert("end", name)

    def choose_app(self):
        launcher = self.agent.launcher
        menu = tk.Menu(
            self.root, tearoff=False, bg=self.color(PANEL), fg=self.color(INK)
        )
        for name in launcher.catalog:
            if name not in launcher.allowed.values():
                menu.add_command(
                    label=name, command=lambda n=name: self.edit_apps(launcher.add, n)
                )
        if menu.index("end") is None:
            menu.add_command(label="No more supported apps", state="disabled")
        menu.tk_popup(self.root.winfo_pointerx(), self.root.winfo_pointery())

    def edit_apps(self, operation, value):
        try:
            operation(value)
            self.refresh_apps()
        except OSError:
            messagebox.showerror(
                "App launcher",
                "Could not save changes. Your list is unchanged.",
                parent=self.root,
            )

    def remove_app(self):
        selection = self.app_list.curselection()
        if selection:
            launcher = self.agent.launcher
            self.edit_apps(launcher.remove, list(launcher.allowed)[selection[0]])

    def choose_mode(self, mode):
        self.mode = mode
        self.apply_mode()
        try:
            self.mode_file.write_text(mode, encoding="utf-8")
        except OSError:
            self.activity.configure(text="Could not save appearance")

    def color(self, value):
        return LIGHT.get(value, value) if self.light else value

    def apply_mode(self):
        light = self.mode == "light" or (self.mode == "system" and system_light())
        if self.light != light:
            self.light = light
            colors = LIGHT if light else {v: k for k, v in LIGHT.items()}
            todo = [self.root]
            while todo:
                widget = todo.pop()
                todo.extend(widget.winfo_children())
                options = set(widget.keys())
                for option in (
                    "background",
                    "foreground",
                    "activebackground",
                    "activeforeground",
                    "disabledforeground",
                    "highlightcolor",
                    "highlightbackground",
                    "selectbackground",
                ):
                    if option in options:
                        value = str(widget.cget(option)).upper()
                        if value in colors:
                            widget.configure(**{option: colors[value]})
            self.listbox.configure(selectforeground=self.color(INK))
            self.displayed = None if self.registry.code else ""
        for name, button in self.themes.items():
            button.configure(
                bg=self.color(ORANGE if self.mode == name else PANEL),
                fg=self.color(BG if self.mode == name else INK),
                activeforeground=self.color(INK),
                activebackground=self.color("#B94700"),
            )

    def scroll_bounds(self, event):
        self.viewport.configure(scrollregion=self.viewport.bbox("all"))
        bounds = self.viewport.bbox("all")
        if bounds and bounds[3] > self.viewport.winfo_height():
            if not self.bar.winfo_manager():
                self.bar.pack(side="right", fill="y", before=self.viewport)
        else:
            self.bar.pack_forget()

    def resize(self, event):
        width = event.width
        self.viewport.itemconfigure(self.item, width=width)
        wide = width >= 820
        self.info.grid_configure(
            row=0 if wide else 1, column=1 if wide else 0, padx=(20 if wide else 0, 0)
        )
        self.body.columnconfigure(
            1, weight=2 if wide else 0, minsize=425 if wide else 0
        )
        self.details.configure(
            wraplength=max(200, min(380, width - (430 if wide else 72)))
        )
        self.activity.configure(wraplength=max(200, width - 48))
        self.scroll_bounds(event)

    def button(self, parent, title, action):
        button = tk.Button(
            parent,
            text=title,
            command=action,
            bg=PANEL,
            fg=INK,
            activebackground="#B94700",
            disabledforeground=MUTED,
            activeforeground=INK,
            relief="flat",
            cursor="hand2",
            pady=6,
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
        if self.mode == "system" and time.monotonic() >= self.next_check:
            self.next_check = time.monotonic() + 2
            if self.light != system_light():
                self.apply_mode()
        controller = self.agent.controller
        connected = len(self.agent.clients)
        pad = (
            "DRIVER ERROR"
            if controller.failed
            else ("X360 READY" if controller.connected else "PAD STANDBY")
        )
        activity = f"{connected} CONNECTED    /    {pad}"
        if self.activity.cget("text") != activity:
            self.activity.configure(
                text=activity, fg=self.color(ORANGE if connected else MUTED)
            )
        devices = list(self.registry.devices.values())
        if devices != self.last_devices:
            self.remove.configure(state="disabled")
            self.listbox.delete(0, "end")
            for device in devices:
                self.listbox.insert("end", device)
            self.last_devices = devices
        if not self.endpoint:
            return
        left = max(0, int(self.registry.expires - time.monotonic() + 0.999))
        code = self.registry.code if left else None
        status = (
            f"CODE EXPIRES    {left // 60:02d}:{left % 60:02d}"
            if code
            else "CODE INACTIVE"
        )
        if self.status.cget("text") != status:
            self.status.configure(text=status)
        if code == self.displayed:
            return
        self.displayed = code
        self.qr.delete("all")
        pin = self.endpoint["pin"]
        self.details.configure(
            text=(
                f"IP    {self.endpoint['ips'][0]}\nPORT  {self.endpoint['port']}\n"
                f"\nSHA-256\n{pin[:32]}\n{pin[32:]}\n\nCODE  {code or '--'}"
            )
        )
        if not code:
            self.qr.create_text(
                160,
                142,
                text="NEXUS",
                font=("Barlow Condensed", 30, "bold"),
                fill=self.color(INK),
            )
            self.qr.create_text(
                160, 186, text="NEW CODE TO PAIR", font=MONO, fill=self.color(ORANGE)
            )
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
