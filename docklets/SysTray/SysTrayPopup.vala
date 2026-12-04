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
  public class SysTrayPopup : Gtk.Window {
    private Gtk.Box items_box;
    private int natural_height = 0;

    public SysTrayPopup () {
      this.title = _("System Tray");
      this.border_width = 10;
      this.set_default_size (220, -1);
      this.set_position (Gtk.WindowPosition.MOUSE);
      this.set_skip_taskbar_hint (true);
      this.set_keep_above (true);
      this.set_role ("systray-popup");
      Gtk.Window.set_default_icon_name ("view-grid-symbolic");

      var vbox = new Gtk.Box (Gtk.Orientation.VERTICAL, 8);
      this.add (vbox);

      var header = new Gtk.Label (_("System Tray"));
      header.halign = Gtk.Align.START;
      vbox.pack_start (header, false, false, 0);

      vbox.pack_start (new Gtk.Separator (Gtk.Orientation.HORIZONTAL), false, false, 0);

      items_box = new Gtk.Box (Gtk.Orientation.VERTICAL, 4);
      vbox.pack_start (items_box, true, true, 0);

      populate_items ();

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

      Gtk.Requisition min_size, nat_size;
      vbox.get_preferred_size (out min_size, out nat_size);
      natural_height = nat_size.height;
    }

    public int get_natural_height () {
      return natural_height + ((int) border_width * 2);
    }

    private void populate_items () {
      int count = 0;
      try {
        var conn = Bus.get_sync (BusType.SESSION);
        var res = conn.call_sync (
          "org.kde.StatusNotifierWatcher",
          "/StatusNotifierWatcher",
          "org.freedesktop.DBus.Properties",
          "Get",
          new Variant ("(ss)", "org.kde.StatusNotifierWatcher", "RegisteredStatusNotifierItems"),
          new VariantType ("(v)"),
          DBusCallFlags.NONE,
          1000
        );
        Variant inner;
        res.get ("(v)", out inner);
        var iter = inner.iterator ();
        string item;
        while (iter.next ("s", out item)) {
          count++;
          var btn = new Gtk.Button.with_label (item);
          btn.relief = Gtk.ReliefStyle.NONE;
          btn.halign = Gtk.Align.FILL;
          string captured = item;
          btn.clicked.connect (() => {
            activate_sni_item (captured);
            this.destroy ();
          });
          items_box.pack_start (btn, false, false, 0);
        }
      } catch (Error e) {
        // StatusNotifierWatcher not running or unavailable
      }

      if (count == 0) {
        var empty_label = new Gtk.Label (_("No tray items"));
        empty_label.get_style_context ().add_class ("dim-label");
        items_box.pack_start (empty_label, false, false, 4);
      }
    }

    private static void activate_sni_item (string service_and_path) {
      var parts = service_and_path.split ("/", 2);
      string bus_name = parts[0];
      string obj_path = parts.length > 1 ? "/" + parts[1] : "/StatusNotifierItem";
      try {
        var conn = Bus.get_sync (BusType.SESSION);
        conn.call_sync (
          bus_name,
          obj_path,
          "org.kde.StatusNotifierItem",
          "Activate",
          new Variant ("(ii)", 0, 0),
          null,
          DBusCallFlags.NONE,
          1000
        );
      } catch (Error e) {
        warning ("Failed to activate tray item %s: %s", service_and_path, e.message);
      }
    }
  }
}
