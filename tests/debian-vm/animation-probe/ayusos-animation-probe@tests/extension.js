/* Native diagnostic extension for a disposable VM, never packaged. */
import Clutter from 'gi://Clutter';
import Gio from 'gi://Gio';
import GLib from 'gi://GLib';
import St from 'gi://St';
import { Extension } from 'resource:///org/gnome/shell/extensions/extension.js';
import { adjustAnimationTime } from 'resource:///org/gnome/shell/misc/animationUtils.js';
import * as Main from 'resource:///org/gnome/shell/ui/main.js';

export default class Probe extends Extension {
    enable() {
        const settings = St.Settings.get();
        const interfaceSettings = new Gio.Settings({schema_id: 'org.gnome.desktop.interface'});
        const forceMarker = GLib.build_filenamev([GLib.get_user_runtime_dir(), 'ayusos-animation-probe-force']);
        this.previousForce = global.force_animations;
        // GNOME's own test tool uses --force-animations to bypass software
        // rendering inhibition. Here only the disposable probe owns the flag,
        // never the production extension. The GSettings accessibility
        // preference remains authoritative.
        const requestedForce = GLib.file_test(forceMarker, GLib.FileTest.IS_REGULAR);
        if (requestedForce)
            global.force_animations = true;
        const hardwareAccelerated = global.backend.is_rendering_hardware_accelerated();
        this.actor = new St.Widget({width: 2, height: 2, opacity: 1, reactive: false});
        Main.uiGroup.add_child(this.actor);
        this.actor.set_position(1, 1);
        const start = GLib.get_monotonic_time();
        const result = {factor: settings.slow_down_factor, enabled: settings.enable_animations,
            adjusted: adjustAnimationTime(1000), session: GLib.getenv('XDG_SESSION_TYPE'),
            settingEnabled: interfaceSettings.get_boolean('enable-animations'),
            hardwareAccelerated, previousForce: this.previousForce, force: global.force_animations};
        this.actor.ease({opacity: 254, duration: 1000, mode: Clutter.AnimationMode.LINEAR,
            onComplete: () => {
                result.elapsed = (GLib.get_monotonic_time() - start) / 1000;
                const target = Gio.File.new_for_path(GLib.build_filenamev([GLib.get_user_runtime_dir(), 'ayusos-animation-probe.json']));
                target.replace_contents(JSON.stringify(result), null, false, Gio.FileCreateFlags.PRIVATE, null);
            },
        });
    }
    disable() {
        this.actor?.destroy();
        this.actor = null;
        if (this.previousForce !== undefined) {
            global.force_animations = this.previousForce;
            this.previousForce = undefined;
        }
    }
}
