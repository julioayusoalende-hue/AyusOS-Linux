/* SPDX-License-Identifier: GPL-3.0-or-later */
import Adw from 'gi://Adw';
import Gio from 'gi://Gio';
import Gtk from 'gi://Gtk';
import { ExtensionPreferences } from 'resource:///org/gnome/Shell/Extensions/js/extensions/prefs.js';

export default class AyusOSAnimationPreferences extends ExtensionPreferences {
    fillPreferencesWindow(window) {
        const settings = this.getSettings();
        const page = new Adw.PreferencesPage({ title: 'Animaciones', icon_name: 'preferences-desktop-accessibility-symbolic' });
        const group = new Adw.PreferencesGroup({
            title: 'Duración de las animaciones de GNOME',
            description: '0,50 = mitad de duración; 1,00 = duración habitual de GNOME. No cambia la opción de accesibilidad para desactivar las animaciones.',
        });
        const duration = new Adw.ActionRow({ title: 'Factor de duración' });
        const adjustment = new Gtk.Adjustment({ lower: 0.25, upper: 2.0, step_increment: 0.05, page_increment: 0.25 });
        const spin = new Gtk.SpinButton({ adjustment, digits: 2, numeric: true, valign: Gtk.Align.CENTER });
        settings.bind('duration-factor', spin, 'value', Gio.SettingsBindFlags.DEFAULT);
        duration.add_suffix(spin);
        duration.activatable_widget = spin;
        group.add(duration);
        const resetRow = new Adw.ActionRow({ title: 'Valor predeterminado de AyusOS (0,50)' });
        const reset = new Gtk.Button({ label: 'Restablecer', valign: Gtk.Align.CENTER });
        reset.connect('clicked', () => settings.reset('duration-factor'));
        resetRow.add_suffix(reset);
        resetRow.activatable_widget = reset;
        group.add(resetRow);
        const notice = new Adw.ActionRow({
            title: 'Preferencias existentes',
            subtitle: 'Si otra extensión o una configuración previa controla la velocidad, AyusOS no la sustituye. Puedes desactivar esta extensión en Extensiones.',
        });
        group.add(notice);
        page.add(group);
        window.add(page);
    }
}
