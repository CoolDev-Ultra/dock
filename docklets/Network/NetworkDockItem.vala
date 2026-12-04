//
// Copyright (C) 2024 Plank Reloaded Developers
//
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.
//
// This program is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
// GNU General Public License for more details.
//
// You should have received a copy of the GNU General Public License
// along with this program.  If not, see <http://www.gnu.org/licenses/>.
//

using Plank;

namespace Docky {
  public class NetworkDockItem : DockletItem {
    private NetworkPopup? popup = null;
    private uint timer_id = 0;

    public NetworkDockItem.with_dockitem_file (GLib.File file) {
      GLib.Object (Prefs: new DockItemPreferences.with_file (file));
    }

    construct {
      Icon = "network-wireless-signal-excellent-symbolic";
      update_state ();
      timer_id = Timeout.add_seconds (5, () => {
        update_state ();
        return Source.CONTINUE;
      });
    }

    ~NetworkDockItem () {
      if (timer_id > 0) {
        Source.remove (timer_id);
        timer_id = 0;
      }
      if (popup != null) {
        popup.destroy ();
        popup = null;
      }
    }

    private void update_state () {
      bool airplane = is_airplane_mode ();
      bool wifi = is_wifi_enabled ();
      string? ssid = get_active_ssid ();

      if (airplane) {
        Icon = "airplane-mode-symbolic";
        Text = _("Airplane Mode");
      } else if (!wifi) {
        Icon = "network-wireless-disabled-symbolic";
        Text = _("Wi-Fi Off");
      } else if (ssid != null && ssid.length > 0) {
        Icon = "network-wireless-signal-excellent-symbolic";
        Text = _("Wi-Fi: %s").printf (ssid);
      } else {
        Icon = "network-wireless-offline-symbolic";
        Text = _("Wi-Fi: Disconnected");
      }
    }

    protected override AnimationType on_clicked (PopupButton button, Gdk.ModifierType mod, uint32 event_time) {
      if (button != PopupButton.LEFT) {
        return AnimationType.NONE;
      }

      if (popup == null) {
        int x, y;
        popup = new NetworkPopup ();
        popup.get_position (out x, out y);

        var controller = get_dock ();
        if (controller != null) {
          var position = controller.prefs.Position;
          var adjustment = controller.prefs.IconSize * 2;

          switch (position) {
          default:
          case Gtk.PositionType.BOTTOM:
            adjustment += popup.get_natural_height ();
            popup.move (x, y - adjustment);
            break;
          case Gtk.PositionType.TOP:
            popup.move (x, y + adjustment);
            break;
          case Gtk.PositionType.LEFT:
            popup.move (x + adjustment, y);
            break;
          case Gtk.PositionType.RIGHT:
            popup.move (x - adjustment, y);
            break;
          }
        } else {
          popup.move (x, y - 150);
        }

        popup.network_changed.connect (() => {
          update_state ();
        });

        popup.destroy.connect (() => {
          popup = null;
        });

        popup.show_all ();
      } else {
        popup.destroy ();
        popup = null;
      }

      return AnimationType.NONE;
    }

    public static bool is_wifi_enabled () {
      string stdout_str;
      try {
        if (Process.spawn_command_line_sync ("nmcli radio wifi", out stdout_str)) {
          return stdout_str.strip ().down () == "enabled";
        }
      } catch (Error e) {
        // Ignore
      }
      return false;
    }

    public static bool is_airplane_mode () {
      string stdout_str;
      try {
        if (Process.spawn_command_line_sync ("nmcli radio all", out stdout_str)) {
          // If both wifi and wwan are disabled, treat as airplane mode
          var lines = stdout_str.strip ().split ("\n");
          if (lines.length >= 2) {
            return !lines[1].down ().contains ("enabled");
          }
        }
      } catch (Error e) {
        // Ignore
      }
      return false;
    }

    public static string? get_active_ssid () {
      string stdout_str;
      try {
        if (Process.spawn_command_line_sync ("nmcli -t -f active,ssid dev wifi", out stdout_str)) {
          foreach (var line in stdout_str.split ("\n")) {
            if (line.has_prefix ("yes:")) {
              return line.substring (4).strip ();
            }
          }
        }
      } catch (Error e) {
        // Ignore
      }
      return null;
    }
  }
}
