pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Config
import qs.components
import qs.services
import qs.utils

Item {
    id: root

    implicitWidth: icon.implicitWidth + Tokens.padding.extraSmall
    implicitHeight: icon.implicitHeight + Tokens.padding.extraSmall

    property bool resourceSaving: false
    property bool busy: false
    property bool modeLoaded: false
    property color inactiveColour: Colours.palette.m3onSurfaceVariant

    FileView {
        id: modeFile

        path: `${Paths.home}/.local/state/caelestia/resource-saving`
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            root.resourceSaving = text().trim() === "true";
            root.modeLoaded = true;
        }
        onLoadFailed: {
            root.resourceSaving = false;
            root.modeLoaded = true;
        }
    }

    Process {
        id: modeProcess

        command: [
            "python3",
            `${Quickshell.shellDir}/scripts/resource_mode.py`,
            root.resourceSaving ? "normal" : "saving"
        ]
        onExited: exitCode => {
            root.busy = false;
            modeFile.reload();
            if (exitCode !== 0)
                console.warn("Could not change resource-saving mode (exit code", exitCode, ")");
        }
    }

    StateLayer {
        anchors.fill: undefined
        anchors.centerIn: parent
        implicitWidth: implicitHeight
        implicitHeight: icon.implicitHeight + Tokens.padding.small
        radius: Tokens.rounding.full
        enabled: root.modeLoaded && !root.busy
        onClicked: {
            root.busy = true;
            modeProcess.running = true;
        }
    }

    MaterialIcon {
        id: icon

        anchors.centerIn: parent
        text: root.busy ? "pending" : root.resourceSaving ? "eco" : "memory"
        color: root.resourceSaving ? Colours.palette.m3primary : root.inactiveColour
        fontStyle: Tokens.font.icon.small
        fill: root.resourceSaving ? 1 : 0
    }
}
