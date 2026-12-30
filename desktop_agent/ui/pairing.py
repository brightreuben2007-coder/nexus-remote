import asyncio
import json
import time
import tkinter as tk
import winreg
from tkinter import messagebox

import qrcode

from .visuals import Panorama, mix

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
        self.palette = {}
        self.applied = None
        self.next_accent = 0
        self.diagnostics = None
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
        panel = tk.Frame(self.viewport, bg=BG, padx=12, pady=12)
        item = self.viewport.create_window(0, 0, anchor="nw", window=panel)
        panel.bind("<Configure>", self.scroll_bounds)
        root.geometry(
            f"{min(1340, root.winfo_screenwidth() - 64)}x{min(830, root.winfo_screenheight() - 100)}"
        )
        root = panel
        root.winfo_toplevel().protocol("WM_DELETE_WINDOW", self.stop)
        self.header = header = tk.Frame(root, bg=BG)
        header.pack(fill="x", pady=(0, 12))
        self.brand = tk.Frame(header, bg=BG)
        self.brand.grid(row=0, column=0, sticky="w")
        header.columnconfigure(0, weight=1)
        tk.Frame(self.brand, bg=ORANGE, width=5, height=28).pack(
            side="left", padx=(0, 10)
        )
        tk.Label(
            self.brand,
            text="NEXUS",
            bg=BG,
            fg=INK,
            font=("Barlow Condensed", -34, "bold"),
        ).pack(side="left")
        tk.Label(self.brand, text=" / REMOTE", bg=BG, fg=MUTED, font=MONO).pack(
            side="left"
        )
        self.options = options = tk.Frame(header, bg=BG)
        options.grid(row=0, column=1, sticky="e")
        self.motion = tk.Button(
            options,
            text="PAUSE",
            command=self.toggle,
            relief="flat",
            bg=WELL,
            fg=INK,
            font=("IBM Plex Mono", -13),
            cursor="hand2",
            pady=5,
        )
        self.motion.pack(side="left", padx=(0, 10))
        self.scene = Panorama(root)
        self.scene.pack(fill="x")
        self.readout = tk.Frame(self.scene, bg=WELL, padx=14, pady=10)
        tk.Label(
            self.readout,
            text="CONNECTION",
            font=("IBM Plex Mono", -13),
            fg=MUTED,
            bg=WELL,
        ).pack(anchor="w")
        self.activity = tk.Label(
            self.readout,
            bg=WELL,
            fg=INK,
            font=("Barlow Condensed", -26, "bold"),
            anchor="w",
        )
        self.activity.pack(anchor="w")
        tk.Frame(self.readout, height=2, width=46, bg=ORANGE).pack(
            anchor="w", pady=(6, 0)
        )
        self.pad_box = tk.Frame(self.scene, bg=WELL, padx=14, pady=10)
        tk.Label(
            self.pad_box,
            text="CONTROLLER",
            font=("IBM Plex Mono", -13),
            fg=MUTED,
            bg=WELL,
        ).pack(anchor="w")
        self.pad_status = tk.Label(
            self.pad_box,
            bg=WELL,
            fg=INK,
            font=("Barlow Condensed", -26, "bold"),
            anchor="w",
        )
        self.pad_status.pack(anchor="w")
        tk.Frame(self.pad_box, height=2, width=46, bg=ORANGE).pack(
            anchor="w", pady=(6, 0)
        )
        self.themes = {}
        for name in ("light", "dark", "system"):
            button = tk.Button(
                options,
                text=name.upper(),
                relief="flat",
                font=("IBM Plex Mono", -13),
                command=lambda name=name: self.choose_mode(name),
                pady=5,
                cursor="hand2",
            )
            button.pack(side="left", expand=True, fill="x", padx=2)
            self.themes[name] = button
        body = tk.Frame(root, bg=BG)
        body.pack(fill="both", expand=True, pady=(16, 0))

        def card(number, title):
            box = tk.Frame(
                body,
                bg=PANEL,
                padx=10,
                pady=10,
                highlightthickness=1,
                highlightbackground=EDGE,
            )
            row = tk.Frame(box, bg=PANEL)
            row.pack(fill="x", pady=(0, 10))
            tk.Label(row, text=number, bg=PANEL, fg=ORANGE, font=MONO).pack(
                side="left", padx=(4, 10)
            )
            tk.Label(row, text=title, bg=PANEL, fg=INK, font=LABEL).pack(side="left")
            tk.Frame(row, height=1, bg=EDGE).pack(
                side="left", padx=10, fill="x", expand=True
            )
            return box

        self.scan = scan = card("01", "SCAN WITH YOUR PHONE")
        self.devices = devices = card("03", "PAIRED DEVICES")
        self.apps = apps = card("04", "APP LAUNCHER")
        self.qr = tk.Canvas(scan, width=320, height=320, bg=WELL, highlightthickness=0)
        self.qr.pack(expand=True)
        self.status = tk.Label(
            scan, bg=PANEL, fg=ORANGE, font=MONO, wraplength=315, justify="left"
        )
        self.status.pack(pady=(6, 0))
        info = card("02", "MANUAL PAIRING")
        self.body, self.info, self.item = body, info, item
        self.viewport.bind("<Configure>", self.resize)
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
        self.details.pack(fill="both", expand=True)
        self.refresh = self.button(info, "NEW PAIRING CODE", self.registry.refresh)
        self.refresh.configure(bg=ORANGE, fg=BG)
        self.listbox = tk.Listbox(
            devices,
            bg=WELL,
            fg=INK,
            selectbackground="#B94700",
            height=4,
            highlightthickness=1,
            highlightbackground=EDGE,
            highlightcolor=ORANGE,
            relief="flat",
            borderwidth=0,
            font=MONO,
            exportselection=False,
        )
        self.listbox.pack(fill="both", expand=True)
        self.remove = self.button(devices, "REVOKE SELECTED", self.revoke)
        self.remove.configure(state="disabled")
        self.banner = None
        self.agent.sharing.indicate = self.indicate
        self.permission = self.button(
            devices, "ALLOW SCREEN SHARING", self.toggle_screen
        )
        self.permission.configure(state="disabled")
        self.listbox.bind(
            "<<ListboxSelect>>",
            self.update_permission,
        )
        self.app_list = tk.Listbox(
            apps,
            bg=WELL,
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
        self.app_list.pack(fill="both", expand=True)
        actions = tk.Frame(apps, bg=PANEL)
        actions.pack(fill="x")
        for title, command in (("ADD", self.choose_app), ("REMOVE", self.remove_app)):
            cell = tk.Frame(actions, bg=PANEL)
            cell.pack(side="left", expand=True, fill="x", padx=2)
            self.button(cell, title, command)
        self.refresh_apps()
        self.offline("Checking private network...")
        self.apply_mode()

    def toggle(self):
        self.scene.paused = not self.scene.paused
        self.motion.configure(text="RESUME" if self.scene.paused else "PAUSE")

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
        return self.palette.get(value, value)

    def apply_mode(self):
        light = self.mode == "light" or (self.mode == "system" and system_light())
        if self.light != light or self.agent.accent != self.applied:
            self.light = light
            self.applied = self.agent.accent
            palette = LIGHT.copy() if light else {}
            if self.applied and self.applied != ORANGE:
                rgb = self.applied

                def luminance(color):
                    channels = [int(color[i : i + 2], 16) / 255 for i in (1, 3, 5)]
                    return sum(
                        weight
                        * (v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4)
                        for weight, v in zip((0.2126, 0.7152, 0.0722), channels)
                    )

                while luminance(rgb) > 0.145 if light else luminance(rgb) < 0.24:
                    rgb = mix(rgb, "#000000" if light else "#ffffff", 0.06)
                palette[ORANGE] = rgb.upper()
                palette["#B94700"] = mix(
                    rgb, "#ffffff" if light else "#000000", 0.68 if light else 0.46
                ).upper()
            colors = {self.color(key): palette.get(key, key) for key in LIGHT}
            self.palette = palette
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
        self.scene.theme(self.color(WELL), self.color(INK), self.color(ORANGE))
        self.app_list.configure(selectforeground=self.color(INK))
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
        wide = width >= 800
        full = width >= 1180
        self.options.grid_configure(
            row=0 if wide else 1, column=int(wide), sticky="e" if wide else "w"
        )
        self.scene.configure(
            height=240
            if not wide
            else max(160, min(300, self.viewport.winfo_height() - 570, width // 4))
        )
        if wide:
            self.readout.place(relx=0.034, rely=0.5, anchor="w")
        else:
            self.readout.place(relx=0, rely=1, anchor="sw")
        self.pad_box.place(
            relx=0.966 if wide else 1,
            rely=0.5 if wide else 1,
            anchor="e" if wide else "se",
        )
        for i in range(3):
            self.body.columnconfigure(
                i,
                weight=int(i == 0 or (i == 1 and wide) or (i == 2 and full)),
                minsize=0,
                uniform="cards"
                if i == 0 or (i == 1 and wide) or (i == 2 and full)
                else "",
            )

        def position(box, row, col, span=1):
            box.grid(
                row=row,
                column=col,
                rowspan=span,
                sticky="nsew",
                padx=(12 if col else 0, 0),
                pady=(12 if row else 0, 0),
            )

        position(self.scan, 0, 0, 2 if full else 1)
        position(self.info, 0 if wide else 1, int(wide), 2 if full else 1)
        position(
            self.devices, 0 if full else 1 if wide else 2, 2 if full else int(wide)
        )
        position(self.apps, 1 if wide else 3, 2 if full else 0)
        self.details.configure(
            wraplength=max(240, (width - 24) // (3 if full else 2 if wide else 1) - 68)
        )
        self.scroll_bounds(event)

    def button(self, parent, title, action):
        button = tk.Button(
            parent,
            text=title,
            command=action,
            bg=BG,
            fg=INK,
            activebackground="#B94700",
            disabledforeground=MUTED,
            activeforeground=INK,
            relief="flat",
            cursor="hand2",
            pady=3,
            font=LABEL,
        )
        button.pack(fill="x", pady=(8, 0))
        return button

    def show_diagnostics(self):
        if self.diagnostics and self.diagnostics.winfo_exists():
            self.diagnostics.lift()
            return
        box = self.diagnostics = tk.Toplevel(self.root, bg=self.color(BG))
        box.title("NEXUS Remote / Diagnostics")
        box.transient(self.root)
        self.report = tk.Label(
            box,
            justify="left",
            padx=24,
            pady=20,
            font=MONO,
            bg=self.color(BG),
            fg=self.color(INK),
        )
        self.report.pack()
        self.update_report()

    def update_report(self):
        if self.diagnostics and self.diagnostics.winfo_exists():
            state = "Listening" if self.endpoint else "Offline"
            backend = type(self.agent.controller.backend).__name__
            lines = [
                "NEXUS REMOTE   /   0.1.0",
                "",
                f"Network     {state}",
                f"Connected   {len(self.agent.clients)}",
                f"Backend     {backend}",
                f"Controller  {self.pad_status.cget('text')}",
            ]
            text = chr(10).join(lines)
            if self.report.cget("text") != text:
                self.report.configure(text=text)

    def stop(self):
        self.running = False

    def update_permission(self, event=None):
        selection = self.listbox.curselection()
        enabled = bool(selection)
        state = "normal" if enabled else "disabled"
        self.remove.configure(state=state)
        allowed = (
            enabled and self.listbox.get(selection[0]) in self.agent.sharing.allowed
        )
        self.permission.configure(
            state=state,
            text="DISABLE SCREEN SHARING" if allowed else "ALLOW SCREEN SHARING",
        )

    def toggle_screen(self):
        selected = self.listbox.curselection()
        if selected:
            label = self.listbox.get(selected[0])
            sharing = self.agent.sharing
            if list(self.registry.devices.values()).count(label) == 1:
                self.agent.permit_screen(label, label not in sharing.allowed)
            self.update_permission()

    def stop_sharing(self):
        sharing = self.agent.sharing
        if sharing.label:
            self.agent.permit_screen(sharing.label, False)
            self.update_permission()

    def indicate(self, label):
        if self.banner:
            old, self.banner = self.banner, None
            old.destroy()
        if label:
            bar = self.banner = tk.Toplevel(self.root)
            bar.title("NEXUS Remote / Sharing")
            bar.attributes("-topmost", True)
            bar.resizable(False, False)
            bar.geometry("+20+20")
            bar.protocol("WM_DELETE_WINDOW", self.stop_sharing)
            bar.bind(
                "<Unmap>",
                lambda _: self.stop_sharing() if self.banner is bar else None,
            )
            self.share_button = tk.Button(
                bar,
                text=f"SHARING   /   {label}      STOP SHARING",
                font=LABEL,
                command=self.stop_sharing,
                bg="#B42318",
                fg="white",
                padx=18,
                pady=8,
                cursor="hand2",
            )
            self.share_button.pack()
            bar.update_idletasks()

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
        self.agent.sharing.check()
        if self.banner:
            sharing = self.agent.sharing
            mode = (
                "SCREEN + PC AUDIO"
                if sharing.audio and sharing.audio.enabled
                else "SCREEN"
            )
            text = f"SHARING {mode}   /   {sharing.label}      STOP SHARING"
            if self.share_button.cget("text") != text:
                self.share_button.configure(text=text)
        if self.agent.accent != self.applied and time.monotonic() >= self.next_accent:
            self.next_accent = time.monotonic() + 0.4
            self.apply_mode()
        if self.mode == "system" and time.monotonic() >= self.next_check:
            self.next_check = time.monotonic() + 2
            if self.light != system_light():
                self.apply_mode()
        controller = self.agent.controller
        self.scene.advance(controller.connected)
        connected = len(self.agent.clients)
        pad = (
            "DRIVER ERROR"
            if controller.failed
            else ("X360 READY" if controller.connected else "PAD STANDBY")
        )
        activity = f"{connected} CONNECTED"
        if self.pad_status.cget("text") != pad:
            self.pad_status.configure(
                text=pad,
                fg=self.color(
                    ORANGE if controller.connected or controller.failed else INK
                ),
            )
        if self.activity.cget("text") != activity:
            self.activity.configure(
                text=activity, fg=self.color(ORANGE if connected else MUTED)
            )
        self.update_report()
        devices = list(self.registry.devices.values())
        if devices != self.last_devices:
            self.remove.configure(state="disabled")
            self.listbox.delete(0, "end")
            for device in devices:
                self.listbox.insert("end", device)
            self.last_devices = devices
            self.update_permission()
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
        ips = self.endpoint["ips"]
        lan = next((ip for ip in ips if not ip.startswith("100.")), None)
        tail = next((ip for ip in ips if ip.startswith("100.")), None)
        routes = (f"IP    {lan}\n" if lan else "") + (
            f"TAILSCALE  {tail}\n" if tail else ""
        )
        pin = self.endpoint["pin"]
        self.details.configure(
            text=(
                f"{routes}PORT  {self.endpoint['port']}\n"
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
