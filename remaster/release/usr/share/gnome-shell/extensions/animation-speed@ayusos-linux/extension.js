/* SPDX-License-Identifier: GPL-3.0-or-later */
import GLib from 'gi://GLib';
import St from 'gi://St';
import { Extension } from 'resource:///org/gnome/shell/extensions/extension.js';
import { DurationController } from './speed.js';

export default class AyusOSAnimationSpeed extends Extension {
    enable() {
        this._prefs = null;
        this._prefSignal = 0;
        this._controller = null;
        try {
            const shell = St.Settings.get();
            this._controller = new DurationController(shell);
            if (!this._controller.start(GLib.getenv('GNOME_SHELL_SLOWDOWN_FACTOR') !== null))
                return;
            this._prefs = this.getSettings();
            const apply = () => this._controller.setFactor(this._prefs.get_double('duration-factor'));
            this._prefSignal = this._prefs.connect('changed::duration-factor', apply);
            apply();
        } catch (error) {
            // Extension errors must not make the desktop/login unusable.
            this.disable();
            console.warn(`AyusOS animaciones: no se pudo aplicar la preferencia: ${error.message}`);
        }
    }

    disable() {
        try {
            if (this._prefSignal && this._prefs)
                this._prefs.disconnect(this._prefSignal);
        } finally {
            this._prefSignal = 0;
            this._prefs = null;
            try {
                this._controller?.stop();
            } finally {
                this._controller = null;
            }
        }
    }
}
