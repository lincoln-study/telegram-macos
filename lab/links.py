"""links.py BINDIR DOCUMENTS RESULT: runs inside a network namespace with the links net1 and net2. The client talks to the test servers, the real desktop portal watches the links, and this script takes them away."""
import os
import pathlib
import re
import socket
import subprocess
import sys
import tempfile
import threading
import time
from datetime import datetime

binary, documents, result = sys.argv[1:4]
SERVER = ("149.154.167.40", 443)


def ip(*words): subprocess.run(["sudo", "ip", *words], check=True)


def link(n, up):
    if not up: return ip("link", "set", f"net{n}", "down")
    ip("link", "set", f"net{n}", "up")
    ip("route", "add", "default", "via", f"10.77.{n}.1", "dev", f"net{n}", "metric", str(100 * n))


def reach():
    while True:
        try:
            socket.create_connection(SERVER, 0.4).close()
            return
        except OSError:
            time.sleep(0.02)


class Walk:
    def __init__(self, mode):
        self.mode, self.lines, self.running = mode, [], []
        self.log = open(f"{result}/network-{mode}-steps.txt", "w", buffering=1)
        self.folder = pathlib.Path(tempfile.mkdtemp())
        bus = self.start(["dbus-daemon", "--session", "--nofork", "--print-address"], {**os.environ, "XDG_DATA_DIRS": str(self.folder)}).stdout.readline().strip()
        self.env = {**os.environ, "DBUS_SESSION_BUS_ADDRESS": bus, "LAB_NETWORK": mode, "XDG_CURRENT_DESKTOP": "GNOME"}
        self.running.append(subprocess.Popen(["/usr/libexec/xdg-desktop-portal", "-r"], env=self.env, stderr=subprocess.DEVNULL))
        time.sleep(2)
        self.client = self.open("client", [])
        threading.Thread(target=self.read, daemon=True).start()

    def start(self, command, env):
        process = subprocess.Popen(command, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        self.running.append(process)
        return process

    def open(self, name, options):
        data = self.folder / name
        data.mkdir()
        return self.start([f"{binary}/ClientApp", "--root", str(data), "--documents", documents, "--size", "640x560", *options], self.env)

    def read(self):
        for line in self.client.stdout:
            if re.match(r"\d\d:\d\d:\d\d\.\d{3} (connection|network): ", line):
                self.lines.append(line.strip())
                self.log.write(line)

    def say(self, text): self.log.write(f"{datetime.now().strftime('%H:%M:%S.%f')[:-3]} -- {text}\n")

    def connections(self):
        own, found = set(), []
        for entry in os.scandir(f"/proc/{self.client.pid}/fd"):
            try: target = os.readlink(entry.path)
            except OSError: continue
            if target.startswith("socket:["): own.add(target[8:-1])
        for line in open("/proc/net/tcp").readlines()[1:]:
            part = line.split()
            if part[9] in own and part[3] == "01": found.append(".".join(str(int(part[1][n:n + 2], 16)) for n in (6, 4, 2, 0)))
        return f"{len(found)} open connections" + (f" from {', '.join(sorted(set(found)))}" if found else "")

    def online(self, after, seconds):
        end = time.time() + seconds
        while time.time() < end:
            for line in self.lines[after:]:
                if "connection: online" in line: return line
            time.sleep(0.01)
        return f"not online after {seconds} s"

    def back(self, after, text):
        reach()
        self.say(text)
        self.say(f"the client: {self.online(after, 120)}")
        time.sleep(5)
        self.say(f"five seconds later: {self.connections()}")

    def picture(self, name): subprocess.run(["import", "-window", "root", f"{result}/network-{name}.png"], check=False)

    def walk(self):
        self.say(f"network service {self.mode}; first state: {self.online(0, 90)}")
        time.sleep(5)
        for turn in range(2):
            count = len(self.lines)
            self.say(f"the only link goes down ({self.connections()})")
            link(1, False)
            time.sleep(5)
            self.say(f"five seconds later: {self.connections()}")
            time.sleep(15)
            link(1, True)
            self.say("the link and its route are up again")
            self.back(count, "a connection of this script to the test server works")
        link(2, True)
        time.sleep(5)
        count = len(self.lines)
        self.say(f"a second link with a longer way is there ({self.connections()}), now the first one goes down")
        link(1, False)
        self.back(count, "a connection of this script over the second link works")
        time.sleep(60)
        self.say(f"a minute later: {self.connections()}")

    def show(self):
        sample = self.open("sample", ["--sample", "tg://user?id=3"])
        threading.Thread(target=lambda: [None for _ in sample.stdout], daemon=True).start()
        time.sleep(15)
        link(1, False)
        time.sleep(3)
        self.picture("gone")
        link(1, True)
        time.sleep(4)
        self.picture("back")

    def close(self):
        for process in reversed(self.running):
            process.terminate()
            try: process.wait(5)
            except subprocess.TimeoutExpired: process.kill()


for mode in ("on", "off"):
    link(1, True)
    walk = Walk(mode)
    try:
        walk.walk()
        link(2, False)
        if mode == "on":
            link(1, True)
            walk.show()
    finally:
        walk.close()
        link(1, False)
