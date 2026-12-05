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
    private Gtk.FlowBox items_box;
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

      items_box = new Gtk.FlowBox ();
      items_box.selection_mode = Gtk.SelectionMode.NONE;
      items_box.max_children_per_line = 6;
      items_box.column_spacing = 6;
      items_box.row_spacing = 6;
      items_box.homogeneous = true;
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
          var widget = create_item_widget (conn, item);
          items_box.add (widget);
        }
      } catch (Error e) {
        // StatusNotifierWatcher not running or unavailable
      }

      if (count == 0) {
        var empty_label = new Gtk.Label (_("No tray items"));
        empty_label.get_style_context ().add_class ("dim-label");
        items_box.add (empty_label);
      }
    }

    private Gtk.Widget create_item_widget (DBusConnection conn, string service_and_path) {
      var parts = service_and_path.split ("/", 2);
      string bus_name = parts[0];
      string obj_path = parts.length > 1 ? "/" + parts[1] : "/StatusNotifierItem";

      string tooltip = bus_name;
      Gtk.Image? image = null;

      try {
        var props_res = conn.call_sync (
          bus_name,
          obj_path,
          "org.freedesktop.DBus.Properties",
          "GetAll",
          new Variant ("(s)", "org.kde.StatusNotifierItem"),
          new VariantType ("(a{sv})"),
          DBusCallFlags.NONE,
          1000
        );

        Variant dict;
        props_res.get ("(@a{sv})", out dict);

        var title_v = dict.lookup_value ("Title", VariantType.STRING);
        if (title_v != null && title_v.get_string ().length > 0) {
          tooltip = title_v.get_string ();
        } else {
          var id_v = dict.lookup_value ("Id", VariantType.STRING);
          if (id_v != null && id_v.get_string ().length > 0) {
            tooltip = id_v.get_string ();
          }
        }

        var icon_name_v = dict.lookup_value ("IconName", VariantType.STRING);
        if (icon_name_v != null && icon_name_v.get_string ().length > 0) {
          string icon_name = icon_name_v.get_string ();
          if (FileUtils.test (icon_name, FileTest.EXISTS)) {
            try {
              var pb = new Gdk.Pixbuf.from_file_at_scale (icon_name, 24, 24, true);
              image = new Gtk.Image.from_pixbuf (pb);
            } catch (Error e) {
              // Ignore
            }
          } else {
            image = new Gtk.Image.from_icon_name (icon_name, Gtk.IconSize.LARGE_TOOLBAR);
            image.set_pixel_size (24);
          }
        }

        if (image == null) {
          var pixmap_v = dict.lookup_value ("IconPixmap", new VariantType ("a(iiay)"));
          if (pixmap_v != null) {
            var pb = pixbuf_from_sni_pixmap (pixmap_v);
            if (pb != null) {
              image = new Gtk.Image.from_pixbuf (pb);
            }
          }
        }
      } catch (Error e) {
        // Fallback to generic icon
      }

      if (image == null) {
        image = new Gtk.Image.from_icon_name ("application-x-executable-symbolic", Gtk.IconSize.LARGE_TOOLBAR);
        image.set_pixel_size (24);
      }

      var btn = new Gtk.Button ();
      btn.relief = Gtk.ReliefStyle.NONE;
      btn.set_image (image);
      btn.set_tooltip_text (tooltip);
      btn.set_size_request (36, 36);

      string captured = service_and_path;
      btn.button_press_event.connect ((event) => {
        int rx = (int) event.x_root;
        int ry = (int) event.y_root;
        if (event.button == 1) {
          call_sni_method (captured, "Activate", rx, ry);
          this.destroy ();
          return true;
        } else if (event.button == 3) {
          call_sni_method (captured, "ContextMenu", rx, ry);
          return true;
        }
        return false;
      });

      return btn;
    }

    private static Gdk.Pixbuf? pixbuf_from_sni_pixmap (Variant pixmap_array) {
      int best_w = 0;
      int best_h = 0;
      Variant? best_bytes = null;

      var iter = pixmap_array.iterator ();
      int w, h;
      Variant bytes_v;
      while (iter.next ("(ii@ay)", out w, out h, out bytes_v)) {
        if (w > 0 && h > 0 && w >= best_w) {
          best_w = w;
          best_h = h;
          best_bytes = bytes_v;
        }
      }

      if (best_bytes == null || best_w <= 0 || best_h <= 0) {
        return null;
      }

      unowned uint8[] raw = (uint8[]) best_bytes.get_data ();
      int expected = best_w * best_h * 4;
      if (raw.length < expected) {
        return null;
      }

      // Convert ARGB32 (big-endian) to RGBA (GdkPixbuf)
      var rgba = new uint8[expected];
      for (int i = 0; i < expected; i += 4) {
        rgba[i]     = raw[i + 1]; // R
        rgba[i + 1] = raw[i + 2]; // G
        rgba[i + 2] = raw[i + 3]; // B
        rgba[i + 3] = raw[i];     // A
      }

      var pb = new Gdk.Pixbuf.from_data (
        (owned) rgba,
        Gdk.Colorspace.RGB,
        true,
        8,
        best_w,
        best_h,
        best_w * 4
      );
      return pb.scale_simple (24, 24, Gdk.InterpType.BILINEAR);
    }

    private static void call_sni_method (string service_and_path, string method, int x, int y) {
      var parts = service_and_path.split ("/", 2);
      string bus_name = parts[0];
      string obj_path = parts.length > 1 ? "/" + parts[1] : "/StatusNotifierItem";
      try {
        var conn = Bus.get_sync (BusType.SESSION);
        conn.call_sync (
          bus_name,
          obj_path,
          "org.kde.StatusNotifierItem",
          method,
          new Variant ("(ii)", x, y),
          null,
          DBusCallFlags.NONE,
          1000
        );
      } catch (Error e) {
        warning ("Failed to call %s on tray item %s: %s", method, service_and_path, e.message);
      }
    }
  }
}
