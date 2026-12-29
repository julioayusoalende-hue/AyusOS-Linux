var decorationDefaults = new ConfigFile("/etc/xdg/breezerc");
decorationDefaults.group = "Common";
var decoration = new ConfigFile("breezerc");
decoration.group = "Common";
for (var key of ["ShadowSize", "ShadowStrength", "ShadowColor", "OutlineEnabled"]) {
    var value = decorationDefaults.readEntry(key, "");
    if (value !== "") {
        decoration.writeEntry(key, value);
    }
}

var panel = new Panel;
panel.location = "bottom";
panel.height = 44;
panel.floating = true;

var kickoff = panel.addWidget("org.kde.plasma.kickoff");
kickoff.currentConfigGroup = ["General"];
kickoff.writeConfig("icon", "ayusos-inicio");
kickoff.writeConfig("switchCategoryOnHover", true);

panel.addWidget("org.kde.plasma.pager");
var tasks = panel.addWidget("org.kde.plasma.icontasks");
var panelDefaults = new ConfigFile("/usr/share/ayusos/plasma-panel.ini");
panelDefaults.group = "Panel";
tasks.currentConfigGroup = ["General"];
tasks.writeConfig("launchers", panelDefaults.readEntry("Launchers"));
panel.addWidget("org.kde.plasma.marginsseparator");
panel.addWidget("org.kde.plasma.systemtray");
var clock = panel.addWidget("org.kde.plasma.digitalclock");
clock.currentConfigGroup = ["Appearance"];
clock.writeConfig("dateDisplayFormat", panelDefaults.readEntry("ClockDateDisplayFormat", "BelowTime"));
panel.addWidget("org.kde.plasma.showdesktop");

for (var desktop of desktopsForActivity(currentActivity())) {
    desktop.wallpaperPlugin = "org.kde.image";
    desktop.currentConfigGroup = ["Wallpaper", "org.kde.image", "General"];
    desktop.writeConfig("Image", "file:///usr/local/share/wallpapers/org.ayusos.wallpaper.quietud-de-jade");
}
