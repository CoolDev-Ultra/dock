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
  public class SysTrayDockItem : DockletItem {
    private SysTrayPopup? popup = null;

    public SysTrayDockItem.with_dockitem_file (GLib.File file) {
      GLib.Object (Prefs: new DockItemPreferences.with_file (file));
    }

    construct {
      Icon = "view-grid-symbolic";
      Text = _("System Tray");
    }

    ~SysTrayDockItem () {
      if (popup != null) {
        popup.destroy ();
        popup = null;
      }
    }

    protected override AnimationType on_clicked (PopupButton button, Gdk.ModifierType mod, uint32 event_time) {
      if (button != PopupButton.LEFT) {
        return AnimationType.NONE;
      }

      if (popup == null) {
        int x, y;
        popup = new SysTrayPopup ();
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
  }
}
