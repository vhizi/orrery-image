// Bazzite saves its own start button and pins in each account. After coming from there, what Orrery doesn't have shows as blank
// pages. KDE runs this once for each person. Pins to apps that are installed stay, in the same order, whoever added them, and so
// does a start button someone picked.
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
        if (widget.type === "org.kde.plasma.kickoff") {
            widget.currentConfigGroup = ["General"];
            if (/^(distributor-logo|bazzite)/.test(String(widget.readConfig("icon", "")))) {
                widget.writeConfig("icon", "start-here-kde-symbolic");
                widget.reloadConfig();
            }
        }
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
