# A settings portal for the check: light first, dark after the given seconds
import sys

import dbus
import dbus.mainloop.glib
import dbus.service
from gi.repository import GLib

SETTINGS = "org.freedesktop.portal.Settings"
APPEARANCE = "org.freedesktop.appearance"


class Portal(dbus.service.Object):
    scheme = 2

    @dbus.service.method(SETTINGS, in_signature="as", out_signature="a{sa{sv}}")
    def ReadAll(self, namespaces):
        return {APPEARANCE: {"color-scheme": dbus.UInt32(self.scheme, variant_level=1)}}

    @dbus.service.signal(SETTINGS, signature="ssv")
    def SettingChanged(self, namespace, key, value):
        pass

    def darken(self):
        self.scheme = 1
        self.SettingChanged(APPEARANCE, "color-scheme", dbus.UInt32(1, variant_level=1))
        print("the system is dark now", flush=True)
        return False


dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)
bus = dbus.SessionBus()
name = dbus.service.BusName("org.freedesktop.portal.Desktop", bus)
portal = Portal(bus, "/org/freedesktop/portal/desktop")
print("portal ready", flush=True)
GLib.timeout_add(int(float(sys.argv[1]) * 1000), portal.darken)
GLib.MainLoop().run()
