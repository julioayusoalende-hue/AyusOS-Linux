
#[test]
fn failed_query_is_visible_even_without_cache() {
    use ksni::Tray;
    let dir = env::temp_dir().join(format!("ayus-tray-{}", process::id()));
    fs::create_dir(&dir).unwrap();
    let tray = ArchUpdateTray {
        icon_statefile: dir.join("tray_icon"),
        desktop_file: dir.join("app.desktop"),
        updates_statefile_type: updates_statefiles::UpdatesStateFiles {
            all: dir.join("all"),
            time: dir.join("time"),
            packages: dir.join("packages"),
            aur: dir.join("aur"),
            flatpak: dir.join("flatpak"),
        },
    };
    fs::write(&tray.icon_statefile, "dialog-warning\n").unwrap();
    assert!(matches!(tray.status(), ksni::Status::Active));
    assert!(tray.tool_tip().description.contains("sin confirmar"));
    fs::write(&tray.icon_statefile, "cachy-update-blue\n").unwrap();
    assert!(!tray.tool_tip().description.contains("sin confirmar"));
    fs::remove_file(&tray.icon_statefile).unwrap();
    fs::remove_dir(dir).unwrap();
}
