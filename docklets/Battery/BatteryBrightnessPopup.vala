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
  public class BatteryBrightnessPopup : Gtk.Window {
    private Gtk.Scale brightness_scale;
    private Gtk.Label pct_label;
    private bool updating = false;
    private int natural_height = 0;

    public BatteryBrightnessPopup () {
      this.title = _("Brightness");
      this.border_width = 12;
      this.set_default_size (260, -1);
      this.set_position (Gtk.WindowPosition.MOUSE);
      this.set_skip_taskbar_hint (true);
      this.set_keep_above (true);
      this.set_role ("brightness-popup");
      Gtk.Window.set_default_icon_name ("display-brightness-symbolic");

      var vbox = new Gtk.Box (Gtk.Orientation.VERTICAL, 8);
      this.add (vbox);

      var header = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 6);
      var icon = new Gtk.Image.from_icon_name ("display-brightness-symbolic", Gtk.IconSize.MENU);
      var title_label = new Gtk.Label (_("Brightness"));
      title_label.halign = Gtk.Align.START;
      pct_label = new Gtk.Label ("100%");
      pct_label.halign = Gtk.Align.END;
      header.pack_start (icon, false, false, 0);
      header.pack_start (title_label, true, true, 0);
      header.pack_end (pct_label, false, false, 0);
      vbox.pack_start (header, false, false, 0);

      brightness_scale = new Gtk.Scale.with_range (Gtk.Orientation.HORIZONTAL, 1, 100, 1);
      brightness_scale.set_draw_value (false);
      brightness_scale.set_size_request (220, -1);
      vbox.pack_start (brightness_scale, false, false, 0);

      brightness_scale.value_changed.connect (() => {
        if (updating) return;
        int val = (int) brightness_scale.get_value ();
        pct_label.set_text ("%d%%".printf (val));
        set_brightness (val);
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
      int val = get_brightness ();
      brightness_scale.set_value (val);
      pct_label.set_text ("%d%%".printf (val));
      updating = false;
    }

    private static string? find_backlight_dir () {
      try {
        var dir = Dir.open ("/sys/class/backlight", 0);
        string? name = dir.read_name ();
        if (name != null) {
          return Path.build_filename ("/sys/class/backlight", name);
        }
      } catch (Error e) {
        // Ignore if no sysfs backlight
      }
      return null;
    }

    public static int get_brightness () {
      var bl_dir = find_backlight_dir ();
      if (bl_dir != null) {
        try {
          string cur_s, max_s;
          FileUtils.get_contents (Path.build_filename (bl_dir, "brightness"), out cur_s);
          FileUtils.get_contents (Path.build_filename (bl_dir, "max_brightness"), out max_s);
          int cur = int.parse (cur_s.strip ());
          int max = int.parse (max_s.strip ());
          if (max > 0) {
            return ((int) Math.round ((double) cur * 100.0 / (double) max)).clamp (1, 100);
          }
        } catch (Error e) {
          // Fallback below
        }
      }

      string stdout_str;
      try {
        if (Process.spawn_command_line_sync ("brightnessctl -m", out stdout_str)) {
          var parts = stdout_str.split (",");
          if (parts.length >= 4) {
            return int.parse (parts[3].replace ("%", "")).clamp (1, 100);
          }
        }
      } catch (Error e) {
        // Ignore
      }
      return 100;
    }

    public static void set_brightness (int pct) {
      int clamped = pct.clamp (1, 100);
      try {
        Process.spawn_command_line_async ("brightnessctl set %d%%".printf (clamped));
        return;
      } catch (Error e) {
        // Fallback to sysfs
      }

      var bl_dir = find_backlight_dir ();
      if (bl_dir != null) {
        try {
          string max_s;
          FileUtils.get_contents (Path.build_filename (bl_dir, "max_brightness"), out max_s);
          int max = int.parse (max_s.strip ());
          if (max > 0) {
            int target = (int) Math.round ((double) clamped * (double) max / 100.0);
            FileUtils.set_contents (Path.build_filename (bl_dir, "brightness"), target.to_string ());
          }
        } catch (Error e) {
          warning ("Failed to set brightness: %s", e.message);
        }
      }
    }
  }
}
