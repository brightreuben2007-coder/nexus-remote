"""Local-only Windows file dialogs and transfer progress."""

import asyncio
import ctypes as ct
import tkinter as tk
from ctypes import wintypes as wt
from pathlib import Path
from tkinter import ttk

from handlers.transfers import load_file


class OpenFileName(ct.Structure):
    _fields_ = [
        ("size", wt.DWORD),
        ("owner", wt.HWND),
        ("instance", wt.HINSTANCE),
        ("filters", wt.LPCWSTR),
        ("custom", wt.LPWSTR),
        ("custom_size", wt.DWORD),
        ("filter_index", wt.DWORD),
        ("file", wt.LPWSTR),
        ("capacity", wt.DWORD),
        ("file_title", wt.LPWSTR),
        ("title_size", wt.DWORD),
        ("directory", wt.LPCWSTR),
        ("title", wt.LPCWSTR),
        ("flags", wt.DWORD),
        ("offset", wt.WORD),
        ("extension", wt.WORD),
        ("default_ext", wt.LPCWSTR),
        ("data", wt.LPARAM),
        ("hook", ct.c_void_p),
        ("template", wt.LPCWSTR),
        ("reserved", ct.c_void_p),
        ("reserved_size", wt.DWORD),
        ("flags_ex", wt.DWORD),
    ]


def choose(name=None):
    # Native common dialogs run outside the asyncio/Tk event thread.
    buffer = ct.create_unicode_buffer(name or "", 32768)
    args = OpenFileName()
    args.size = ct.sizeof(args)
    args.file = ct.cast(buffer, wt.LPWSTR)
    args.capacity = len(buffer)
    args.title = (
        "NEXUS / Save as a new file" if name else "NEXUS / Send one file (16 MiB max)"
    )
    args.flags = 0x80000 | 0x800 | 0x08 | 0x04 | (0 if name else 0x1000)
    dialog = (
        ct.windll.comdlg32.GetSaveFileNameW
        if name
        else ct.windll.comdlg32.GetOpenFileNameW
    )
    if dialog(ct.byref(args)):
        return Path(buffer.value)
    return None


class FilePanel:
    def __init__(self, dashboard, parent):
        self.dashboard = dashboard
        self.agent = dashboard.agent
        self.manager = self.agent.transfers
        self.current = self.box = None
        self.picking = False
        self.warning = None
        self.button = dashboard.button(parent, "SEND FILE", self.send)
        self.button.configure(state="disabled")

    def selected(self):
        box = self.dashboard.listbox
        if box.curselection():
            name = box.get(box.curselection()[0])
            matches = [
                ws
                for ws in self.agent.file_clients
                if self.agent.clients.get(ws) == name
            ]
            if len(matches) == 1:
                return matches[0]
        return None

    def send(self):
        ws = self.selected()
        if ws and not self.picking and not self.manager.job:
            asyncio.create_task(self.pick(ws))

    async def pick(self, ws, job=None):
        if self.picking:
            return
        self.picking = True
        try:
            path = await asyncio.to_thread(choose, job.name if job else None)
            if (
                not path
                or ws not in self.agent.file_clients
                or (job and job is not self.manager.job)
            ):
                return
            if job:
                if path.exists():
                    self.warning = job.id
                    return
                self.manager.accept(job, path)
            else:
                content = await asyncio.to_thread(load_file, path)
                if ws in self.agent.file_clients and self.selected() is ws:
                    self.manager.offer(ws, self.agent.clients[ws], path.name, content)
        except (OSError, ValueError):
            if self.manager.job:
                return
            self.show_notice(
                "Choose a readable file up to 16 MiB with a standard filename."
            )
        finally:
            self.picking = False

    def show_notice(self, text):
        if self.box and self.box.winfo_exists():
            self.box.destroy()
        self.box = tk.Toplevel(self.dashboard.root)
        self.box.title("NEXUS / Files")
        tk.Label(self.box, text=text, padx=24, pady=20).pack()
        self.box.after(5000, self.box.destroy)

    def display(self, job):
        if self.box and self.box.winfo_exists():
            self.box.destroy()
        self.current = job
        color = self.dashboard.color
        bg, fg = color("#161513"), color("#E6DCC8")
        box = self.box = tk.Toplevel(self.dashboard.root, bg=bg, padx=20, pady=16)
        box.title("NEXUS / Files")
        box.minsize(380, 180)
        title = "FROM" if job.incoming else "TO"
        tk.Label(
            box, text=f"{title}  /  {job.device}", bg=bg, fg=color("#FF6A00")
        ).pack(anchor="w")
        tk.Label(
            box,
            text=job.name,
            bg=bg,
            fg=fg,
            wraplength=345,
            justify="left",
            font=("Segoe UI", 12, "bold"),
        ).pack(anchor="w", pady=8)
        self.status = tk.Label(box, bg=bg, fg=fg)
        self.status.pack(anchor="w")
        self.progress = ttk.Progressbar(box, maximum=max(job.size, 1))
        self.progress.pack(fill="x", pady=8)
        if job.incoming:
            self.approve = self.dashboard.button(
                box,
                "ACCEPT AND SAVE AS",
                lambda: asyncio.create_task(self.pick(job.owner, job)),
            )

        def cancel():
            if self.manager.job is job:
                self.manager.cancel(job.owner)

        box.protocol("WM_DELETE_WINDOW", cancel)
        self.cancel = self.dashboard.button(box, "CANCEL", cancel)

    def tick(self):
        self.manager.expire()
        job = self.manager.job
        enabled = not job and not self.picking and self.selected() is not None
        self.button.configure(state="normal" if enabled else "disabled")
        if job is not self.current:
            if not job:
                self.current = None
                self.show_notice(self.manager.notice)
                return
            self.display(job)
        if not job:
            return
        if job.incoming:
            self.approve.configure(
                state="normal"
                if job.state == "offered" and not self.picking
                else "disabled"
            )
        self.cancel.configure(state="disabled" if job.state == "saving" else "normal")
        status = "Choose a new location" if job.incoming else "Open FILES on the phone"
        if self.warning == job.id:
            status = "File exists. Choose another name."
        if job.state != "offered":
            status = (
                "Saving"
                if job.state == "saving"
                else f"{100 * job.offset // max(job.size, 1)}%"
            )
        self.status.configure(text=f"{job.size:,} bytes   /   {status}")
        self.progress.configure(value=job.offset)
