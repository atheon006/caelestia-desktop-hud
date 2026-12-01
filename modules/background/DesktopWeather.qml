pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Caelestia.Config
import qs.components
import qs.services
import qs.utils

Item {
    id: root

    width: 380
    implicitHeight: col.implicitHeight
    property bool resourceSaving: false

    readonly property string cachePath: `${Paths.cache}/weather.json`
    property string tempNow: "--°"
    property string descNow: "Chargement..."
    property string subNow: "Ressenti --° · Humidité -- %"
    property var forecast: [
        { day: "Ven", temp: "--°" },
        { day: "Sam", temp: "--°" },
        { day: "Dim", temp: "--°" },
        { day: "Lun", temp: "--°" }
    ]

    function dayShort(dateStr: string): string {
        const d = new Date(dateStr + "T12:00:00");
        const names = ["Dim", "Lun", "Mar", "Mer", "Jeu", "Ven", "Sam"];
        return isNaN(d.getDay()) ? "" : names[d.getDay()];
    }

    function parseWeather(rawText: string): void {
        try {
            const j = JSON.parse(rawText);
            const cur = j.current_condition[0];
            root.tempNow = `${cur.temp_C}°`;
            const frDesc = cur.lang_fr && cur.lang_fr.length > 0 ? cur.lang_fr[0].value : cur.weatherDesc[0].value;
            root.descNow = frDesc;
            root.subNow = `Ressenti ${cur.FeelsLikeC}° · Humidité ${cur.humidity} %`;

            const days = j.weather || [];
            const arr = [];
            for (let i = 0; i < Math.min(4, days.length); i++) {
                arr.push({
                    day: root.dayShort(days[i].date),
                    temp: `${days[i].maxtempC}°`
                });
            }
            if (arr.length > 0) root.forecast = arr;
        } catch (e) {}
    }

    FileView {
        id: weatherCache
        path: root.cachePath
        printErrors: false
        onLoaded: root.parseWeather(text())
    }

    Process {
        id: fetchWeather
        command: [
            "bash", "-c",
            `mkdir -p '${Paths.cache}' && data=$(curl -sf --max-time 15 'https://wttr.in/?format=j1&lang=fr') && [ -n "$data" ] && printf '%s' "$data" > '${root.cachePath}.tmp' && mv '${root.cachePath}.tmp' '${root.cachePath}'`
        ]
        onExited: code => {
            if (code === 0) weatherCache.reload();
        }
    }

    onResourceSavingChanged: {
        if (root.resourceSaving)
            fetchWeather.running = false;
    }

    Timer {
        interval: 1800000 // 30 min
        repeat: true
        running: !root.resourceSaving
        triggeredOnStart: true
        onTriggered: {
            if (!fetchWeather.running) fetchWeather.running = true;
        }
    }

    layer.enabled: true
    layer.effect: MultiEffect {
        shadowEnabled: true
        shadowColor: Qt.rgba(0, 0, 0, 0.65)
        shadowVerticalOffset: 1
        shadowBlur: 0.45
    }

    ColumnLayout {
        id: col
        width: parent.width
        spacing: 0

        DesktopSectionHeader {
            Layout.fillWidth: true
            title: "MÉTÉO"
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 14

            Text {
                text: root.tempNow
                color: Colours.palette.m3primary
                font.family: "Rubik"
                font.pixelSize: 76
                font.weight: Font.Bold
                renderType: Text.NativeRendering
                Behavior on color { CAnim {} }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 4

                Text {
                    Layout.fillWidth: true
                    text: root.descNow
                    color: Colours.palette.m3onSurface
                    font.family: "Rubik"
                    font.pixelSize: 19
                    elide: Text.ElideRight
                    renderType: Text.NativeRendering
                    Behavior on color { CAnim {} }
                }

                Text {
                    Layout.fillWidth: true
                    text: root.subNow
                    color: Colours.palette.m3onSurfaceVariant
                    font.family: "Rubik"
                    font.pixelSize: 14
                    elide: Text.ElideRight
                    renderType: Text.NativeRendering
                    Behavior on color { CAnim {} }
                }
            }

            AnimatedImage {
                Layout.preferredWidth: 64
                Layout.preferredHeight: 64
                Layout.alignment: Qt.AlignVCenter

                playing: visible
                asynchronous: true
                speed: Config.general.sessionGifSpeed
                source: Paths.absolutePath(Config.paths.sessionGif)
                fillMode: AnimatedImage.PreserveAspectFit
            }
        }

        Row {
            Layout.topMargin: 12
            spacing: 34

            Repeater {
                model: root.forecast

                delegate: Column {
                    required property var modelData
                    spacing: 4

                    Text {
                        text: modelData.day
                        color: Colours.palette.m3onSurfaceVariant
                        font.family: "Rubik"
                        font.pixelSize: 13
                        renderType: Text.NativeRendering
                        Behavior on color { CAnim {} }
                    }

                    Text {
                        text: modelData.temp
                        color: Colours.palette.m3onSurface
                        font.family: "Rubik"
                        font.pixelSize: 16
                        font.weight: Font.Bold
                        renderType: Text.NativeRendering
                        Behavior on color { CAnim {} }
                    }
                }
            }
        }
    }
}
