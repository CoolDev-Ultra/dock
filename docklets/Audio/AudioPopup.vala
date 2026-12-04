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
  public class AudioPopup : Gtk.Window {
    private Gtk.Scale speaker_scale;
    private Gtk.ToggleButton speaker_mute_btn;
    private Gtk.Label speaker_pct_label;
    private Gtk.Image speaker_icon;

    private Gtk.Scale mic_scale;
    private Gtk.ToggleButton mic_mute_btn;
    private Gtk.Label mic_pct_label;
    private Gtk.Image mic_icon;

    private bool updating = false;
    private int natural_height = 0;

    public signal void audio_changed ();

    public AudioPopup () {
      this.title = _("Volume");
      this.border_width = 12;
      this.set_default_size (280, -1);
      this.set_position (Gtk.WindowPosition.MOUSE);
      this.set_skip_taskbar_hint (true);
      this.set_keep_above (true);
      this.set_role ("volume-popup");
      Gtk.Window.set_default_icon_name ("audio-volume-high");

      var vbox = new Gtk.Box (Gtk.Orientation.VERTICAL, 10);
      this.add (vbox);

      // Speaker section
      var speaker_header = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 6);
      speaker_icon = new Gtk.Image.from_icon_name ("audio-volume-high", Gtk.IconSize.MENU);
      var speaker_title = new Gtk.Label (_("Speaker"));
      speaker_title.halign = Gtk.Align.START;
      speaker_pct_label = new Gtk.Label ("0%");
      speaker_pct_label.halign = Gtk.Align.END;
      speaker_header.pack_start (speaker_icon, false, false, 0);
      speaker_header.pack_start (speaker_title, true, true, 0);
      speaker_header.pack_end (speaker_pct_label, false, false, 0);
      vbox.pack_start (speaker_header, false, false, 0);

      var speaker_controls = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 6);
      speaker_scale = new Gtk.Scale.with_range (Gtk.Orientation.HORIZONTAL, 0, 100, 1);
      speaker_scale.set_draw_value (false);
      speaker_scale.set_size_request (180, -1);
      speaker_mute_btn = new Gtk.ToggleButton.with_label (_("Mute"));
      speaker_controls.pack_start (speaker_scale, true, true, 0);
      speaker_controls.pack_end (speaker_mute_btn, false, false, 0);
      vbox.pack_start (speaker_controls, false, false, 0);

      vbox.pack_start (new Gtk.Separator (Gtk.Orientation.HORIZONTAL), false, false, 2);

      // Microphone section
      var mic_header = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 6);
      mic_icon = new Gtk.Image.from_icon_name ("audio-input-microphone", Gtk.IconSize.MENU);
      var mic_title = new Gtk.Label (_("Microphone"));
      mic_title.halign = Gtk.Align.START;
      mic_pct_label = new Gtk.Label ("0%");
      mic_pct_label.halign = Gtk.Align.END;
      mic_header.pack_start (mic_icon, false, false, 0);
      mic_header.pack_start (mic_title, true, true, 0);
      mic_header.pack_end (mic_pct_label, false, false, 0);
      vbox.pack_start (mic_header, false, false, 0);

      var mic_controls = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 6);
      mic_scale = new Gtk.Scale.with_range (Gtk.Orientation.HORIZONTAL, 0, 100, 1);
      mic_scale.set_draw_value (false);
      mic_scale.set_size_request (180, -1);
      mic_mute_btn = new Gtk.ToggleButton.with_label (_("Mute"));
      mic_controls.pack_start (mic_scale, true, true, 0);
      mic_controls.pack_end (mic_mute_btn, false, false, 0);
      vbox.pack_start (mic_controls, false, false, 0);

      speaker_scale.value_changed.connect (() => {
        if (updating) return;
        int val = (int) speaker_scale.get_value ();
        speaker_pct_label.set_text ("%d%%".printf (val));
        run_pactl ("set-sink-volume @DEFAULT_SINK@ %d%%".printf (val));
        audio_changed ();
      });

      speaker_mute_btn.toggled.connect (() => {
        if (updating) return;
        bool muted = speaker_mute_btn.get_active ();
        run_pactl ("set-sink-mute @DEFAULT_SINK@ %s".printf (muted ? "1" : "0"));
        update_speaker_icon ((int) speaker_scale.get_value (), muted);
        audio_changed ();
      });

      mic_scale.value_changed.connect (() => {
        if (updating) return;
        int val = (int) mic_scale.get_value ();
        mic_pct_label.set_text ("%d%%".printf (val));
        run_pactl ("set-source-volume @DEFAULT_SOURCE@ %d%%".printf (val));
        audio_changed ();
      });

      mic_mute_btn.toggled.connect (() => {
        if (updating) return;
        bool muted = mic_mute_btn.get_active ();
        run_pactl ("set-source-mute @DEFAULT_SOURCE@ %s".printf (muted ? "1" : "0"));
        update_mic_icon (muted);
        audio_changed ();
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

      int spk_vol = AudioDockItem.get_volume (true);
      bool spk_mute = AudioDockItem.get_mute (true);
      speaker_scale.set_value (spk_vol);
      speaker_pct_label.set_text ("%d%%".printf (spk_vol));
      speaker_mute_btn.set_active (spk_mute);
      update_speaker_icon (spk_vol, spk_mute);

      int mic_vol = AudioDockItem.get_volume (false);
      bool mic_mute = AudioDockItem.get_mute (false);
      mic_scale.set_value (mic_vol);
      mic_pct_label.set_text ("%d%%".printf (mic_vol));
      mic_mute_btn.set_active (mic_mute);
      update_mic_icon (mic_mute);

      updating = false;
    }

    private void update_speaker_icon (int vol, bool muted) {
      if (muted || vol == 0) {
        speaker_icon.set_from_icon_name ("audio-volume-muted", Gtk.IconSize.MENU);
      } else if (vol < 33) {
        speaker_icon.set_from_icon_name ("audio-volume-low", Gtk.IconSize.MENU);
      } else if (vol < 66) {
        speaker_icon.set_from_icon_name ("audio-volume-medium", Gtk.IconSize.MENU);
      } else {
        speaker_icon.set_from_icon_name ("audio-volume-high", Gtk.IconSize.MENU);
      }
    }

    private void update_mic_icon (bool muted) {
      mic_icon.set_from_icon_name (
        muted ? "microphone-sensitivity-muted" : "audio-input-microphone",
        Gtk.IconSize.MENU
      );
    }

    private static void run_pactl (string args) {
      try {
        Process.spawn_command_line_async ("pactl " + args);
      } catch (Error e) {
        warning ("Failed to run pactl %s: %s", args, e.message);
      }
    }
  }
}
