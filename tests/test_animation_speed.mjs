import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
const file = new URL('../remaster/release/usr/share/gnome-shell/extensions/animation-speed@ayusos-linux/speed.js', import.meta.url);
const source = await readFile(fileURLToPath(file));
const { DurationController } = await import('data:text/javascript;base64,' + source.toString('base64'));

class Shell {
    constructor(factor = 1.0, accessibility = true) {
        this._factor = factor;
        this.enable_animations = accessibility;
        this._signals = new Map();
        this._next = 1;
        this.writes = [];
    }
    get slow_down_factor() { return this._factor; }
    set slow_down_factor(value) {
        if (this._factor === value) return;
        this._factor = value;
        this.writes.push(value);
        for (const callback of this._signals.values()) callback();
    }
    connect(signal, callback) {
        assert.equal(signal, 'notify::slow-down-factor');
        const id = this._next++;
        this._signals.set(id, callback);
        return id;
    }
    disconnect(id) { assert.ok(this._signals.delete(id)); }
}

// Stock -> half duration -> normal -> half duration -> disable/restore.
{
    const shell = new Shell();
    const controller = new DurationController(shell);
    assert.ok(controller.start());
    assert.ok(controller.setFactor(0.5));
    assert.equal(shell.slow_down_factor, 0.5);
    assert.ok(controller.setFactor(1.0));
    assert.ok(controller.setFactor(0.5));
    controller.stop();
    assert.equal(shell.slow_down_factor, 1.0);
    assert.equal(shell._signals.size, 0);
    controller.stop();
    assert.equal(shell.slow_down_factor, 1.0);
}
// Do not change accessibility or intentionally custom factors/environment.
{
    const shell = new Shell(1.0, false);
    const controller = new DurationController(shell);
    assert.ok(controller.start());
    assert.ok(controller.setFactor(0.5));
    assert.equal(shell.enable_animations, false);
    controller.stop();
    assert.equal(shell.enable_animations, false);
    for (const [factor, explicit] of [[0.75, false], [1.0, true], [undefined, true], [NaN, false]]) {
        const other = new Shell(factor);
        const owner = new DurationController(other);
        assert.equal(owner.start(explicit), false);
        assert.equal(owner.setFactor(0.5), false);
        owner.stop();
        assert.equal(other.writes.length, 0);
    }
}
// Another extension changed the speed: never fight or restore over it.
{
    const shell = new Shell();
    const controller = new DurationController(shell);
    assert.ok(controller.start());
    assert.ok(controller.setFactor(0.5));
    shell.slow_down_factor = 0.75;
    assert.equal(controller.setFactor(1.0), false);
    // Even if the other extension returns to the previous value, ownership
    // was relinquished and the disable path must not write again.
    shell.slow_down_factor = 0.5;
    controller.stop();
    assert.equal(shell.slow_down_factor, 0.5);
    assert.equal(shell._signals.size, 0);
}
// Invalid preferences never reach the shell property.
{
    const shell = new Shell();
    const controller = new DurationController(shell);
    assert.ok(controller.start());
    for (const invalid of [0, -1, 0.24, 2.01, Infinity, NaN, '0.5'])
        assert.equal(controller.setFactor(invalid), false);
    assert.equal(shell.writes.length, 0);
    controller.stop();
}
// Race inside another notify handler: the changed value belongs to it.
{
    const shell = new Shell();
    shell.connect('notify::slow-down-factor', () => {
        if (shell.slow_down_factor === 0.5) shell.slow_down_factor = 0.8;
    });
    const controller = new DurationController(shell);
    assert.ok(controller.start());
    assert.equal(controller.setFactor(0.5), false);
    controller.stop();
    assert.equal(shell.slow_down_factor, 0.8);
}
console.log('AYUSOS_ANIMATION_CONTROLLER_PASS:5 scenarios');
