/* SPDX-License-Identifier: GPL-3.0-or-later */
// One small owner of St.Settings.slow_down_factor. Do not patch any GNOME
// animation functions, override accessibility, or compete with other writers.
const same = (left, right) => typeof left === 'number' && typeof right === 'number'
    && Number.isFinite(left) && Number.isFinite(right) && Math.abs(left - right) < 1e-6;

export class DurationController {
    constructor(shell) {
        this._shell = shell;
        this._signal = 0;
        this._owns = false;
        this._writing = false;
        this._original = null;
        this._applied = null;
    }

    start(customEnvironment = false) {
        if (this._owns || this._signal)
            return false;
        const initial = this._shell.slow_down_factor;
        // A non-stock value or explicit environment setting belongs to the
        // user/another extension. Leave it untouched, including a custom 1.0.
        if (customEnvironment || !same(initial, 1.0))
            return false;
        this._signal = this._shell.connect('notify::slow-down-factor', () => {
            if (!this._writing && this._applied !== null
                && !same(this._shell.slow_down_factor, this._applied))
                this._owns = false;
        });
        this._original = initial;
        this._owns = true;
        return true;
    }

    setFactor(factor) {
        if (!this._owns || !Number.isFinite(factor) || factor < 0.25 || factor > 2.0)
            return false;
        const current = this._shell.slow_down_factor;
        if (!same(current, this._applied === null ? this._original : this._applied)) {
            this._owns = false;
            return false;
        }
        this._writing = true;
        try {
            this._shell.slow_down_factor = factor;
            this._applied = this._shell.slow_down_factor;
            if (!same(this._applied, factor)) {
                this._owns = false;
                return false;
            }
            return true;
        } finally {
            this._writing = false;
        }
    }

    stop() {
        if (this._signal) {
            this._shell.disconnect(this._signal);
            this._signal = 0;
        }
        try {
            // Do not restore an outdated value after another writer took over.
            if (this._owns && this._applied !== null
                && same(this._shell.slow_down_factor, this._applied))
                this._shell.slow_down_factor = this._original;
        } finally {
            this._owns = false;
            this._original = null;
            this._applied = null;
        }
    }
}
