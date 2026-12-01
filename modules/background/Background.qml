pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Caelestia.Config
import Caelestia.Services
import qs.components
import qs.components.containers
import qs.services
import qs.utils

Variants {
    model: Screens.screens.filter(s => GlobalConfig.forScreen(s.name).background.enabled)

    StyledWindow {
        id: win

        required property ShellScreen modelData
        property bool resourceSaving: false
        property bool resourceModeReady: false

        screen: modelData
        name: "background"
        WlrLayershell.exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Bottom
        color: contentItem.Config.background.wallpaperEnabled ? "black" : "transparent"
        surfaceFormat.opaque: false

        anchors.top: true
        anchors.bottom: true
        anchors.left: true
        anchors.right: true

        ShellState.ComponentRef {
            screen: win.screen
            slot: "background"
            component: win
        }

        FileView {
            id: resourceSavingFile

            path: `${Paths.home}/.local/state/caelestia/resource-saving`
            watchChanges: true
            printErrors: false
            onFileChanged: reload()
            onLoaded: {
                win.resourceSaving = text().trim() === "true";
                win.resourceModeReady = true;
            }
            onLoadFailed: {
                win.resourceSaving = false;
                win.resourceModeReady = true;
            }
        }

        Item {
            id: behindClock

            anchors.fill: parent

            Loader {
                id: wallpaper

                asynchronous: true

                anchors.fill: parent
                active: Config.background.wallpaperEnabled

                sourceComponent: Wallpaper {}
            }

            Loader {
                anchors.fill: parent
                active: win.resourceModeReady && !win.resourceSaving
                asynchronous: true

                sourceComponent: Visualiser {
                    screen: win.modelData
                    wallpaper: wallpaper
                }
            }

            // Dégradé contraste gauche (520px)
            Rectangle {
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                width: 520
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: Qt.rgba(10 / 255, 6 / 255, 8 / 255, 0.50) }
                    GradientStop { position: 1.0; color: "transparent" }
                }
            }

            // Dégradé contraste droite (640px)
            Rectangle {
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.right: parent.right
                width: 640
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: "transparent" }
                    GradientStop { position: 1.0; color: Qt.rgba(10 / 255, 6 / 255, 8 / 255, 0.62) }
                }
            }
        }

        DepthClock {
            id: depthClock

            anchors.fill: parent
            screen: win.screen
            wallpaperPath: Wallpapers.current
            resourceSaving: !win.resourceModeReady || win.resourceSaving
            resourceModeReady: win.resourceModeReady
        }

        // Colonne gauche (x=110)
        DesktopWeather {
            x: 110
            y: 70
            visible: win.resourceModeReady && !win.resourceSaving
            resourceSaving: !win.resourceModeReady || win.resourceSaving
        }

        DesktopTodo {
            x: 110
            y: 330
            visible: win.resourceModeReady && !win.resourceSaving
        }

        DesktopLyrics {
            id: desktopLyrics
            x: 110
            anchors.bottom: nowPlaying.top
            anchors.bottomMargin: 12
            visible: win.resourceModeReady && !win.resourceSaving && desktopLyrics.lyricsReady && nowPlaying.showLyrics
            resourceSaving: !win.resourceModeReady || win.resourceSaving
        }

        AnimatedImage {
            id: danceMascot
            readonly property var mascots: [
                Qt.resolvedUrl("../../assets/shigurepls.webp"),
                Qt.resolvedUrl("../../assets/konatapls.gif")
            ]
            property int mascotIdx: Math.floor(Math.random() * mascots.length)

            function pickNext(): void {
                if (mascots.length <= 1)
                    return;
                mascotIdx = (mascotIdx + 1 + Math.floor(Math.random() * (mascots.length - 1))) % mascots.length;
            }

            width: 140
            height: 108
            anchors.right: nowPlaying.right
            y: nowPlaying.y + nowPlaying.headerDividerY - height
            visible: win.resourceModeReady && !win.resourceSaving && nowPlaying.hasPlayer && nowPlaying.trackTitle !== "Aucune lecture"
            playing: visible && nowPlaying.isPlaying
            asynchronous: true
            source: mascots[mascotIdx]
            fillMode: AnimatedImage.PreserveAspectFit
            horizontalAlignment: Image.AlignRight
            verticalAlignment: Image.AlignBottom
            z: 2

            Connections {
                target: nowPlaying
                function onTrackKeyChanged(): void {
                    danceMascot.pickNext();
                }
                function onShowLyricsChanged(): void {
                    danceMascot.pickNext();
                }
            }
        }

        DesktopNowPlaying {
            id: nowPlaying
            x: 110
            y: 860
            visible: win.resourceModeReady && !win.resourceSaving
            resourceSaving: !win.resourceModeReady || win.resourceSaving
        }

        // Colonne droite (bord droit à 50px)
        DesktopAgenda {
            anchors.right: parent.right
            anchors.rightMargin: 50
            y: 70
            visible: win.resourceModeReady && !win.resourceSaving
        }

        DesktopSystem {
            anchors.right: parent.right
            anchors.rightMargin: 50
            y: 330
            visible: win.resourceModeReady && !win.resourceSaving
            resourceSaving: !win.resourceModeReady || win.resourceSaving
        }

        Loader {
            id: clockLoader

            asynchronous: true
            active: Config.background.desktopClock.enabled

            anchors.margins: Tokens.padding.extraLargeIncreased
            anchors.leftMargin: Tokens.padding.extraLargeIncreased + Tokens.sizes.bar.innerWidth + Math.max(Tokens.padding.small, Config.border.thickness)

            state: Config.background.desktopClock.position
            states: [
                State {
                    name: "top-left"

                    AnchorChanges {
                        target: clockLoader
                        anchors.top: parent.top
                        anchors.left: parent.left
                    }
                },
                State {
                    name: "top-center"

                    AnchorChanges {
                        target: clockLoader
                        anchors.top: parent.top
                        anchors.horizontalCenter: parent.horizontalCenter
                    }
                },
                State {
                    name: "top-right"

                    AnchorChanges {
                        target: clockLoader
                        anchors.top: parent.top
                        anchors.right: parent.right
                    }
                },
                State {
                    name: "middle-left"

                    AnchorChanges {
                        target: clockLoader
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                    }
                },
                State {
                    name: "middle-center"

                    AnchorChanges {
                        target: clockLoader
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.horizontalCenter: parent.horizontalCenter
                    }
                },
                State {
                    name: "middle-right"

                    AnchorChanges {
                        target: clockLoader
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.right: parent.right
                    }
                },
                State {
                    name: "bottom-left"

                    AnchorChanges {
                        target: clockLoader
                        anchors.bottom: parent.bottom
                        anchors.left: parent.left
                    }
                },
                State {
                    name: "bottom-center"

                    AnchorChanges {
                        target: clockLoader
                        anchors.bottom: parent.bottom
                        anchors.horizontalCenter: parent.horizontalCenter
                    }
                },
                State {
                    name: "bottom-right"

                    AnchorChanges {
                        target: clockLoader
                        anchors.bottom: parent.bottom
                        anchors.right: parent.right
                    }
                }
            ]

            transitions: Transition {
                AnchorAnim {}
            }

            sourceComponent: DesktopClock {
                wallpaper: behindClock
                absX: clockLoader.x
                absY: clockLoader.y
            }
        }

        GithubActivity {
            id: githubActivity

            anchors.right: parent.right
            anchors.rightMargin: 50
            y: 640
            visible: win.resourceModeReady && !win.resourceSaving
            resourceSaving: !win.resourceModeReady || win.resourceSaving
        }
    }
}
