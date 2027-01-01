// Takes pins to apps that aren't installed off the panel. They'd show as blank pages, for example after coming from Bazzite.
// KDE runs this once for each person. Pins to apps that are installed stay, in the same order, whoever added them.
function installed(pin) {
    const app = pin.replace(/^applications:/, "").replace(/\?.*$/, "");
    if (app !== pin.replace(/\?.*$/, "")) return applicationExists(app);
    if (pin === "preferred://browser") {
        const browser = defaultApplication("browser", true);
        return Boolean(browser) && applicationExists(String(browser));
    }
    return true; // files, folders and anything else this can't be sure about
}
for (const id of panelIds) {
    const panel = panelById(id);
    for (const widget of panel ? panel.widgets() : []) {
        if (!["org.kde.plasma.icontasks", "org.kde.plasma.taskmanager"].includes(widget.type)) continue;
        widget.currentConfigGroup = ["General"];
        const saved = widget.readConfig("launchers", "");
        const pins = (Array.isArray(saved) ? saved : String(saved).split(",")).filter(pin => pin);
        const kept = pins.filter(installed);
        if (kept.length < pins.length) {
            widget.writeConfig("launchers", kept);
            widget.reloadConfig();
        }
    }
}
