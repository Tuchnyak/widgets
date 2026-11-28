import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasma5support as Plasma5Support
import org.kde.kirigami as Kirigami

PlasmoidItem {
    id: root

    // The badge is shown inline in any panel or on the desktop; no popup.
    preferredRepresentation: fullRepresentation

    // Creates the config on first run, then prints the first ">>>" place.
    // [[:space:]] also strips the "\r" of CRLF files.
    readonly property string configCommand:
        "f=\"$HOME/.config/air-quality-am/config.txt\"; " +
        "[ -e \"$f\" ] || { mkdir -p \"${f%/*}\" && printf '%s\\n' " +
        "'- yerevan' '>>> arabkir' '- kentron' '- avan' '- ajapnyak' '- davtashen' " +
        "'- kanaker-zeytun' '- malatia-sebastia' '- nor-nork' '- nork-marash' " +
        "'- shengavit' '- erebuni' > \"$f\"; }; " +
        "sed -n 's/^[[:space:]]*>>>[[:space:]]*//p' \"$f\" | head -n 1 | sed 's/[[:space:]]*$//'"

    // slug is validated in applyConfig, so it is safe inside a shell command;
    // the trailing comment makes a new command, which runs at once
    function fetchCommand(slug) {
        return "curl -sS --max-time 15 -A 'air-quality-am-plasmoid/0.1' -w '\\n%{http_code}' " +
               "https://airquality.am/ru/air-quality-app/v1/region/" + slug + ".json # " + generation
    }

    // US AQI categories, names as on airquality.am; ink is the readable digit color
    readonly property var levels: [
        { max: 50, color: "#2ea44f", ink: "black", name: "Чистый воздух" },
        { max: 100, color: "#e6c200", ink: "black", name: "Небольшое загрязнение" },
        { max: 150, color: "#f57c00", ink: "black", name: "Опасный для чувствительных людей" },
        { max: 200, color: "#d32f2f", ink: "white", name: "Вредный воздух" },
        { max: 300, color: "#8e44ad", ink: "white", name: "Очень вредный воздух" },
        { max: Infinity, color: "#795548", ink: "white", name: "Чрезвычайно опасное загрязнение" }
    ]

    property string slug: ""
    property int generation: 0
    property string configError: ""
    // null or {title, aqi, pm25, pm10, measured}
    property var reading: null
    property bool failed: false
    property date now: new Date()

    // a stale green badge must not suggest opening a window into smog
    readonly property bool stale: reading !== null && now - reading.measured > 3600000
    readonly property var level: reading ? levels.find(l => reading.aqi <= l.max) : null
    readonly property bool gray: configError !== "" || failed || stale || !level
    // gray is translucent theme color, so it never looks like a category
    readonly property color badgeColor: gray || !level ? Qt.alpha(Kirigami.Theme.textColor, 0.2) : level.color
    readonly property color inkColor: gray || !level ? Kirigami.Theme.textColor : level.ink
    readonly property string label: reading ? reading.aqi : "–"

    // e.g. after suspend: do not wait for the timer; fires once, not while it stays stale
    onStaleChanged: if (stale) generation++

    function applyConfig(name) {
        let next = ""
        let error = ""
        if (!name) error = "В конфиге не выбрано место (отметьте строку знаками >>>)"
        else if (!/^[a-z0-9-]+$/.test(name)) error = "Недопустимое название места в конфиге (только a-z, 0-9, -)"
        else next = name
        configError = error ? error + "\n~/.config/air-quality-am/config.txt" : ""
        if (next !== slug) {
            // never show one place's numbers under another
            reading = null
            failed = false
            slug = next
        }
    }

    function parseReading(out) {
        const nl = out.lastIndexOf("\n")
        if (nl < 0 || out.slice(nl + 1).trim() !== "200") return null
        try {
            const j = JSON.parse(out.slice(0, nl))
            if (typeof j.aqi !== "number" || j.aqi < 0 || typeof j.measurement_time !== "string") return null
            const measured = new Date(j.measurement_time)
            if (isNaN(measured.getTime())) return null
            return { title: j.title || slug, aqi: Math.round(j.aqi),
                     pm25: j["pm2.5"], pm10: j.pm10, measured: measured }
        } catch (e) {
            return null
        }
    }

    function particles(value) {
        return typeof value === "number" ? value + " мкг/м³" : "–"
    }

    toolTipMainText: reading ? reading.title + ": AQI " + reading.aqi : "Качество воздуха"
    toolTipSubText: {
        if (configError) return configError
        if (!reading) return failed ? "Не удалось получить данные" : "Загрузка…"
        let text = level.name +
            "\nPM2.5: " + particles(reading.pm25) +
            "\nPM10: " + particles(reading.pm10) +
            "\nЗамер в " + Qt.formatTime(reading.measured, "HH:mm")
        if (failed || stale) text += "\nДанные устарели"
        return text
    }

    // re-read the config every minute; each run also advances "now" for the stale check
    Plasma5Support.DataSource {
        engine: "executable"
        connectedSources: [root.configCommand]
        interval: 60000 // 1 minute
        onNewData: (source, data) => {
            root.now = new Date()
            root.applyConfig((data["stdout"] || "").replace(/\n$/, ""))
        }
    }

    // changing the place changes the command, which also fetches at once
    Plasma5Support.DataSource {
        engine: "executable"
        connectedSources: root.slug ? [root.fetchCommand(root.slug)] : []
        interval: root.failed ? 60000 : 600000 // retry in 1 minute, otherwise every 10
        onNewData: (source, data) => {
            // a late reply for the previous place is ignored
            if (source !== root.fetchCommand(root.slug)) return
            const next = root.parseReading(data["stdout"] || "")
            root.now = new Date()
            if (next) root.reading = next
            root.failed = !next
        }
    }

    fullRepresentation: Item {
        // Panel thickness comes from the panel (root size), not from this
        // item's own size, otherwise it gets stuck at the minimum.
        readonly property bool inVerticalPanel: Plasmoid.formFactor === PlasmaCore.Types.Vertical
        readonly property real aspect: 1.45 // width / height, fits three digits
        readonly property real side: inVerticalPanel ? root.width : root.height
        readonly property real minSide: Kirigami.Units.iconSizes.small

        Layout.fillWidth: inVerticalPanel
        Layout.fillHeight: !inVerticalPanel
        Layout.minimumWidth: inVerticalPanel ? minSide : minSide * aspect
        Layout.minimumHeight: inVerticalPanel ? minSide / aspect : minSide
        Layout.preferredWidth: inVerticalPanel ? side : side * aspect
        Layout.preferredHeight: inVerticalPanel ? side / aspect : side

        Rectangle {
            id: badge
            anchors.centerIn: parent
            height: Math.min(parent.height, parent.width / parent.aspect)
            width: height * parent.aspect
            radius: height * 0.27
            color: root.badgeColor

            Text {
                // the explicit height keeps shrunk text vertically centred
                anchors.fill: parent
                anchors.leftMargin: badge.height * 0.08
                anchors.rightMargin: badge.height * 0.08
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                text: root.label
                color: root.inkColor
                font.family: Kirigami.Theme.defaultFont.family
                font.pixelSize: badge.height * 0.6
                font.weight: Font.Bold
                fontSizeMode: Text.Fit
                minimumPixelSize: 6
            }
        }

        // refresh the stale check before the tooltip is shown
        HoverHandler {
            onHoveredChanged: if (hovered) root.now = new Date()
        }
    }
}
