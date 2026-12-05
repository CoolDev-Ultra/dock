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
  public class NetworkPopup : Gtk.Window {
    private Gtk.Switch wifi_switch;
    private Gtk.Switch airplane_switch;
    private Gtk.Label wifi_status_label;
    private Gtk.Box wifi_list_box;
    private Gtk.ScrolledWindow wifi_scroll;
    private bool updating = false;
    private int natural_height = 0;

    public signal void network_changed ();

    public NetworkPopup () {
      this.title = _("Network");
      this.border_width = 12;
      this.set_default_size (260, -1);
      this.set_position (Gtk.WindowPosition.MOUSE);
      this.set_skip_taskbar_hint (true);
      this.set_keep_above (true);
      this.set_role ("network-popup");
      Gtk.Window.set_default_icon_name ("network-wireless-signal-excellent-symbolic");

      var vbox = new Gtk.Box (Gtk.Orientation.VERTICAL, 10);
      this.add (vbox);

      // Wi-Fi row
      var wifi_row = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 8);
      var wifi_icon = new Gtk.Image.from_icon_name ("network-wireless-signal-excellent-symbolic", Gtk.IconSize.MENU);
      var wifi_label = new Gtk.Label (_("Wi-Fi"));
      wifi_label.halign = Gtk.Align.START;
      wifi_switch = new Gtk.Switch ();
      wifi_switch.valign = Gtk.Align.CENTER;
      wifi_row.pack_start (wifi_icon, false, false, 0);
      wifi_row.pack_start (wifi_label, true, true, 0);
      wifi_row.pack_end (wifi_switch, false, false, 0);
      vbox.pack_start (wifi_row, false, false, 0);

      wifi_status_label = new Gtk.Label ("");
      wifi_status_label.halign = Gtk.Align.START;
      wifi_status_label.get_style_context ().add_class ("dim-label");
      vbox.pack_start (wifi_status_label, false, false, 0);

      vbox.pack_start (new Gtk.Separator (Gtk.Orientation.HORIZONTAL), false, false, 2);

      // Airplane Mode row
      var airplane_row = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 8);
      var airplane_icon = new Gtk.Image.from_icon_name ("airplane-mode-symbolic", Gtk.IconSize.MENU);
      var airplane_label = new Gtk.Label (_("Airplane Mode"));
      airplane_label.halign = Gtk.Align.START;
      airplane_switch = new Gtk.Switch ();
      airplane_switch.valign = Gtk.Align.CENTER;
      airplane_row.pack_start (airplane_icon, false, false, 0);
      airplane_row.pack_start (airplane_label, true, true, 0);
      airplane_row.pack_end (airplane_switch, false, false, 0);
      vbox.pack_start (airplane_row, false, false, 0);

      vbox.pack_start (new Gtk.Separator (Gtk.Orientation.HORIZONTAL), false, false, 2);

      var list_header = new Gtk.Label (_("Available Networks"));
      list_header.halign = Gtk.Align.START;
      vbox.pack_start (list_header, false, false, 0);

      wifi_scroll = new Gtk.ScrolledWindow (null, null);
      wifi_scroll.set_policy (Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC);
      wifi_scroll.set_min_content_height (140);
      wifi_scroll.set_max_content_height (180);

      wifi_list_box = new Gtk.Box (Gtk.Orientation.VERTICAL, 2);
      wifi_scroll.add (wifi_list_box);
      vbox.pack_start (wifi_scroll, true, true, 0);

      wifi_switch.notify["active"].connect (() => {
        if (updating) return;
        bool on = wifi_switch.get_active ();
        run_nmcli ("radio wifi %s".printf (on ? "on" : "off"));
        Timeout.add (400, () => {
          refresh ();
          network_changed ();
          return Source.REMOVE;
        });
      });

      airplane_switch.notify["active"].connect (() => {
        if (updating) return;
        bool on = airplane_switch.get_active ();
        run_nmcli ("radio all %s".printf (on ? "off" : "on"));
        Timeout.add (400, () => {
          refresh ();
          network_changed ();
          return Source.REMOVE;
        });
      });

      this.key_press_event.connect ((event) => {
        if (event.keyval == Gdk.Key.Escape) {
          this.destroy ();
          return true;
        }
        return false;
      });

      this.focus_out_event.connect (() => {
        this.destroy ();
        return false;
      });

      refresh ();

      Gtk.Requisition min_size, nat_size;
      vbox.get_preferred_size (out min_size, out nat_size);
      natural_height = nat_size.height;
    }

    public int get_natural_height () {
      return natural_height + ((int) border_width * 2);
    }

    public void refresh () {
      updating = true;

      bool wifi_on = NetworkDockItem.is_wifi_enabled ();
      bool airplane_on = NetworkDockItem.is_airplane_mode ();
      string? ssid = NetworkDockItem.get_active_ssid ();

      wifi_switch.set_active (wifi_on);
      airplane_switch.set_active (airplane_on);

      if (airplane_on) {
        wifi_status_label.set_text (_("Airplane Mode is on"));
      } else if (!wifi_on) {
        wifi_status_label.set_text (_("Wi-Fi is off"));
      } else if (ssid != null && ssid.length > 0) {
        wifi_status_label.set_text (_("Connected: %s").printf (ssid));
      } else {
        wifi_status_label.set_text (_("Disconnected"));
      }

      populate_wifi_list (wifi_on && !airplane_on);

      updating = false;
    }

    private void populate_wifi_list (bool show_networks) {
      foreach (var child in wifi_list_box.get_children ()) {
        wifi_list_box.remove (child);
      }

      if (!show_networks) {
        var off_label = new Gtk.Label (_("Wi-Fi disabled"));
        off_label.get_style_context ().add_class ("dim-label");
        wifi_list_box.pack_start (off_label, false, false, 6);
        wifi_list_box.show_all ();
        return;
      }

      var seen = new GLib.GenericSet<string> (str_hash, str_equal);
      string stdout_str;
      try {
        if (Process.spawn_command_line_sync ("nmcli -t -f active,ssid,signal,security dev wifi list", out stdout_str)) {
          foreach (var line in stdout_str.split ("\n")) {
            if (line.strip ().length == 0) continue;
            var parts = line.split (":", 4);
            if (parts.length < 3) continue;

            bool is_active = (parts[0] == "yes");
            string net_ssid = parts[1].strip ();
            if (net_ssid.length == 0 || seen.contains (net_ssid)) continue;
            seen.add (net_ssid);

            int signal = int.parse (parts[2]);
            string sec = parts.length >= 4 ? parts[3].strip () : "";
            bool secured = (sec.length > 0 && sec != "--");

            var row_box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 6);
            string sig_icon_name = signal >= 75 ? "network-wireless-signal-excellent-symbolic"
              : signal >= 50 ? "network-wireless-signal-good-symbolic"
              : signal >= 25 ? "network-wireless-signal-ok-symbolic"
              : "network-wireless-signal-weak-symbolic";
            var sig_icon = new Gtk.Image.from_icon_name (sig_icon_name, Gtk.IconSize.MENU);
            row_box.pack_start (sig_icon, false, false, 0);

            var name_label = new Gtk.Label (is_active ? "%s ✓".printf (net_ssid) : net_ssid);
            name_label.halign = Gtk.Align.START;
            name_label.ellipsize = Pango.EllipsizeMode.END;
            row_box.pack_start (name_label, true, true, 0);

            if (secured) {
              var lock_icon = new Gtk.Image.from_icon_name ("network-wireless-encrypted-symbolic", Gtk.IconSize.MENU);
              row_box.pack_end (lock_icon, false, false, 0);
            }

            var btn = new Gtk.Button ();
            btn.relief = Gtk.ReliefStyle.NONE;
            btn.add (row_box);
            string target_ssid = net_ssid;
            btn.clicked.connect (() => {
              run_nmcli ("dev wifi connect \"%s\"".printf (target_ssid.replace ("\"", "\\\"")));
              Timeout.add (1000, () => {
                refresh ();
                network_changed ();
                return Source.REMOVE;
              });
            });

            wifi_list_box.pack_start (btn, false, false, 0);
          }
        }
      } catch (Error e) {
        warning ("Failed to list Wi-Fi networks: %s", e.message);
      }

      if (seen.length == 0) {
        var empty_label = new Gtk.Label (_("No networks found"));
        empty_label.get_style_context ().add_class ("dim-label");
        wifi_list_box.pack_start (empty_label, false, false, 6);
      }

      wifi_list_box.show_all ();
    }

    private static void run_nmcli (string args) {
      try {
        Process.spawn_command_line_async ("nmcli " + args);
      } catch (Error e) {
        warning ("Failed to run nmcli %s: %s", args, e.message);
      }
    }
  }
}
