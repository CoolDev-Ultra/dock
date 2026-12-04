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
  public class AudioDockItem : DockletItem {
    private AudioPopup? popup = null;
    private uint timer_id = 0;

    public AudioDockItem.with_dockitem_file (GLib.File file) {
      GLib.Object (Prefs: new DockItemPreferences.with_file (file));
    }

    construct {
      Icon = "audio-volume-high";
      update_state ();
      timer_id = Timeout.add_seconds (2, () => {
        update_state ();
        return Source.CONTINUE;
      });
    }

    ~AudioDockItem () {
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
      int spk_vol = get_volume (true);
      bool spk_mute = get_mute (true);
      int mic_vol = get_volume (false);
      bool mic_mute = get_mute (false);

      if (spk_mute || spk_vol == 0) {
        Icon = "audio-volume-muted";
      } else if (spk_vol < 33) {
        Icon = "audio-volume-low";
      } else if (spk_vol < 66) {
        Icon = "audio-volume-medium";
      } else {
        Icon = "audio-volume-high";
      }

      string spk_str = spk_mute ? _("Muted") : "%d%%".printf (spk_vol);
      string mic_str = mic_mute ? _("Muted") : "%d%%".printf (mic_vol);
      Text = _("Speaker: %s | Mic: %s").printf (spk_str, mic_str);
    }

    protected override AnimationType on_clicked (PopupButton button, Gdk.ModifierType mod, uint32 event_time) {
      if (button != PopupButton.LEFT) {
        return AnimationType.NONE;
      }

      if (popup == null) {
        int x, y;
        popup = new AudioPopup ();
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

        popup.audio_changed.connect (() => {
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

    public static int get_volume (bool is_speaker) {
      string cmd = is_speaker
        ? "pactl get-sink-volume @DEFAULT_SINK@"
        : "pactl get-source-volume @DEFAULT_SOURCE@";
      string stdout_str;
      try {
        if (Process.spawn_command_line_sync (cmd, out stdout_str)) {
          MatchInfo match;
          var regex = new Regex ("(\\d+)%");
          if (regex.match (stdout_str, 0, out match)) {
            int vol = int.parse (match.fetch (1));
            return vol.clamp (0, 100);
          }
        }
      } catch (Error e) {
        warning ("Failed to get volume: %s", e.message);
      }
      return 0;
    }

    public static bool get_mute (bool is_speaker) {
      string cmd = is_speaker
        ? "pactl get-sink-mute @DEFAULT_SINK@"
        : "pactl get-source-mute @DEFAULT_SOURCE@";
      string stdout_str;
      try {
        if (Process.spawn_command_line_sync (cmd, out stdout_str)) {
          return stdout_str.down ().contains ("yes");
        }
      } catch (Error e) {
        warning ("Failed to get mute state: %s", e.message);
      }
      return false;
    }
  }
}
