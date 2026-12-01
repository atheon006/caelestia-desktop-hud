pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.Services
import qs.components
import qs.services
import qs.utils

Item {
    id: root

    width: 380
    implicitHeight: col.implicitHeight
    property bool resourceSaving: false

    property bool showLyrics: true

    readonly property real headerDividerY: sectionHeader.dividerItem.y
    readonly property var player: Players.active
    readonly property bool hasPlayer: player !== null
    readonly property bool isPlaying: player?.isPlaying ?? false

    readonly property string trackTitle: {
        if (!hasPlayer) return "Aucune lecture";
        const t = (player.trackTitle ?? "").trim();
        return (t && !/^[0.]+$/.test(t)) ? t : "Aucune lecture";
    }
    readonly property string trackArtist: {
        if (!hasPlayer) return "En attente";
        const artist = (player.trackArtist ?? "").trim();
        const album = (player.trackAlbum ?? "").trim();
        if (artist && album) return `${artist} · ${album}`;
        if (artist || album) return artist || album;
        return trackTitle === "Aucune lecture" ? "En attente" : "Inconnu";
    }
    readonly property string trackKey: trackTitle !== "Aucune lecture" ? `${trackTitle}|${trackArtist}` : ""
    readonly property string artUrl: Players.getArtUrl(player)
    readonly property real progress: {
        if (!hasPlayer || !player.length) return 0.0;
        return Math.max(0.0, Math.min(1.0, (player.position % player.length) / player.length));
    }

    ServiceRef {
        service: Audio.beatTracker
    }

    Timer {
        running: root.isPlaying && !root.resourceSaving
        interval: 500
        repeat: true
        triggeredOnStart: true
        onTriggered: Players.active?.positionChanged()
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
            id: sectionHeader
            Layout.fillWidth: true
            title: "EN LECTURE"
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 14

            StyledClippingRect {
                Layout.preferredWidth: 64
                Layout.preferredHeight: 64
                radius: 32

                Rectangle {
                    anchors.fill: parent
                    visible: coverImg.status !== Image.Ready
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: Colours.palette.m3primary }
                        GradientStop { position: 1.0; color: Colours.palette.m3tertiaryContainer }
                    }
                }

                Image {
                    id: coverImg
                    anchors.fill: parent
                    source: root.artUrl
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    visible: status === Image.Ready
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 4

                Text {
                    Layout.fillWidth: true
                    text: root.trackTitle
                    color: Colours.palette.m3onSurface
                    font.family: "Rubik"
                    font.pixelSize: 18
                    font.weight: Font.Bold
                    elide: Text.ElideRight
                    renderType: Text.NativeRendering
                    Behavior on color { CAnim {} }
                }

                Text {
                    Layout.fillWidth: true
                    text: root.trackArtist
                    color: Colours.palette.m3onSurfaceVariant
                    font.family: "Rubik"
                    font.pixelSize: 13
                    elide: Text.ElideRight
                    renderType: Text.NativeRendering
                    Behavior on color { CAnim {} }
                }

                // Barre de progression
                Rectangle {
                    Layout.fillWidth: true
                    Layout.topMargin: 2
                    height: 4
                    radius: 2
                    color: Qt.rgba(Colours.palette.m3onSurface.r, Colours.palette.m3onSurface.g, Colours.palette.m3onSurface.b, 0.18)

                    Rectangle {
                        width: parent.width * root.progress
                        height: parent.height
                        radius: 2
                        color: Colours.palette.m3primary
                        Behavior on color { CAnim {} }
                        Behavior on width { NumberAnimation { duration: 250 } }
                    }
                }

                // Contrôles play/pause/précédent/suivant + paroles
                Row {
                    Layout.topMargin: 4
                    spacing: 14

                    // Précédent
                    MouseArea {
                        width: 24; height: 24
                        cursorShape: Qt.PointingHandCursor
                        enabled: root.player?.canGoPrevious ?? false
                        opacity: enabled ? (containsMouse ? 1.0 : 0.8) : 0.35
                        hoverEnabled: true
                        onClicked: root.player?.previous()
                        MaterialIcon {
                            anchors.centerIn: parent
                            text: "skip_previous"
                            color: Colours.palette.m3onSurface
                            fontStyle: Tokens.font.icon.small
                        }
                    }

                    // Play / Pause
                    MouseArea {
                        width: 26; height: 26
                        cursorShape: Qt.PointingHandCursor
                        enabled: root.player?.canTogglePlaying ?? false
                        opacity: enabled ? (containsMouse ? 1.0 : 0.92) : 0.35
                        hoverEnabled: true
                        onClicked: root.player?.togglePlaying()
                        MaterialIcon {
                            anchors.centerIn: parent
                            text: root.isPlaying ? "pause" : "play_arrow"
                            color: Colours.palette.m3primary
                            fontStyle: Tokens.font.icon.medium
                        }
                    }

                    // Suivant
                    MouseArea {
                        width: 24; height: 24
                        cursorShape: Qt.PointingHandCursor
                        enabled: root.player?.canGoNext ?? false
                        opacity: enabled ? (containsMouse ? 1.0 : 0.8) : 0.35
                        hoverEnabled: true
                        onClicked: root.player?.next()
                        MaterialIcon {
                            anchors.centerIn: parent
                            text: "skip_next"
                            color: Colours.palette.m3onSurface
                            fontStyle: Tokens.font.icon.small
                        }
                    }

                    // Paroles on/off
                    MouseArea {
                        width: 24; height: 24
                        cursorShape: Qt.PointingHandCursor
                        hoverEnabled: true
                        opacity: root.showLyrics ? 1.0 : 0.45
                        onClicked: root.showLyrics = !root.showLyrics
                        MaterialIcon {
                            anchors.centerIn: parent
                            text: "lyrics"
                            color: root.showLyrics ? Colours.palette.m3primary : Colours.palette.m3onSurfaceVariant
                            fontStyle: Tokens.font.icon.small
                        }
                    }
                }
            }

            // Bongo Cat — visible et animé uniquement quand de la musique joue
            AnimatedImage {
                id: bongocat
                Layout.preferredWidth: 74
                Layout.preferredHeight: 58
                Layout.alignment: Qt.AlignBottom
                visible: root.isPlaying && !root.resourceSaving
                playing: root.isPlaying && !root.resourceSaving
                speed: Audio.beatTracker.bpm / Config.general.mediaGifSpeedAdjustment
                source: Paths.absolutePath(Config.paths.mediaGif)
                asynchronous: true
                fillMode: AnimatedImage.PreserveAspectFit
            }
        }
    }
}
