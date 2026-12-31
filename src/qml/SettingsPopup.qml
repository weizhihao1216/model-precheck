import QtQuick 2.14
import QtQuick.Controls 2.14
import QtQuick.Layouts 1.14

Popup {
    id: settingsPopup
    property var window: null
    x: window.navSidebarWidth
    y: 0
    width: window.width - x
    height: window.height - window.header.height
    padding: 0
    modal: false
    focus: true
    closePolicy: Popup.NoAutoClose
    property string notice: ""

    background: Rectangle { color: "#f4f7fa" }

    contentItem: ColumnLayout {
        spacing: 0

        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: false
            Layout.minimumHeight: 70
            Layout.preferredHeight: 70
            Layout.maximumHeight: 70
            color: "white"
            border.color: window.line
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 24
                anchors.rightMargin: 24
                spacing: 14
                AppButton {
                    text: qsTr("‹  返回工作台")
                    implicitWidth: 118
                    implicitHeight: 36
                    onClicked: settingsPopup.close()
                    contentItem: Text {
                        text: parent.text
                        color: window.tealDark
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                    background: Rectangle {
                        radius: 6
                        color: parent.hovered ? window.tealPale : "white"
                        border.color: "#86cec8"
                    }
                }
                Column {
                    spacing: 2
                    Text {
                        text: qsTr("运行设置")
                        color: window.ink
                        font.pixelSize: 21
                        font.weight: Font.Bold
                    }
                    Text {
                        text: qsTr("可设置一键预检所用默认值")
                        color: window.secondaryInk
                        font.pixelSize: 12
                    }
                }
                Item { Layout.fillWidth: true }
                Rectangle {
                    implicitWidth: environmentText.implicitWidth + 26
                    implicitHeight: 30
                    radius: 15
                    color: appController.toolchainReady ? window.greenPale : window.amberPale
                    Text {
                        id: environmentText
                        anchors.centerIn: parent
                        text: appController.toolchainReady ? qsTr("● 编译环境可用") : qsTr("● 未找到编译环境")
                        color: appController.toolchainReady ? window.green : window.amber
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                    }
                }
            }
        }

        Flickable {
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: width
            contentHeight: settingsColumn.implicitHeight + 48
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar { }

            ColumnLayout {
                id: settingsColumn
                width: Math.min(parent.width - 48, 920)
                x: (parent.width - width) / 2
                y: 24
                spacing: 16

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: runtimeSettings.implicitHeight + 42
                    radius: 10
                    color: "white"
                    border.color: window.line

                    ColumnLayout {
                        id: runtimeSettings
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 20
                        spacing: 15

                        Text {
                            text: qsTr("一键预检默认值")
                            color: window.ink
                            font.pixelSize: 17
                            font.weight: Font.DemiBold
                        }
                        Text {
                            Layout.fillWidth: true
                            text: qsTr("一键预检按以下默认值执行；专项测试中可单独调整当次参数。")
                            color: window.secondaryInk
                            font.pixelSize: 12
                            wrapMode: Text.WordWrap
                        }

                        GridLayout {
                            Layout.fillWidth: true
                            columns: settingsPopup.width < 850 ? 1 : 2
                            columnSpacing: 14
                            rowSpacing: 12

                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: 82
                                radius: 7
                                color: "#f8fafc"
                                border.color: window.line
                                RowLayout {
                                    anchors.fill: parent
                                    anchors.margins: 14
                                    spacing: 16
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 3
                                        Text { text: qsTr("压测次数"); color: window.ink; font.pixelSize: 13; font.weight: Font.DemiBold }
                                        Text { text: qsTr("专项压测次数；一键预检默认抽样最多 100 次"); color: window.secondaryInk; font.pixelSize: 11 }
                                    }
                                    AppSpinBox {
                                        id: perfStepsBox
                                        from: 1
                                        to: 1000000
                                        stepSize: 1000
                                        editable: true
                                        implicitWidth: 142
                                        Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                                        value: appController.perfSteps
                                    }
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: 82
                                radius: 7
                                color: "#f8fafc"
                                border.color: window.line
                                RowLayout {
                                    anchors.fill: parent
                                    anchors.margins: 14
                                    spacing: 16
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 3
                                        Text { text: qsTr("目标频率"); color: window.ink; font.pixelSize: 13; font.weight: Font.DemiBold }
                                        Text { text: qsTr("性能测试的目标调用频率"); color: window.secondaryInk; font.pixelSize: 11 }
                                    }
                                    AppComboBox {
                                        id: perfHzBox
                                        implicitWidth: 142
                                        Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                                        model: ["20 Hz", "50 Hz", "100 Hz", "200 Hz"]
                                    }
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: 82
                                radius: 7
                                color: "#f8fafc"
                                border.color: window.line
                                RowLayout {
                                    anchors.fill: parent
                                    anchors.margins: 14
                                    spacing: 16
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 3
                                        Text { text: qsTr("内存增长上限"); color: window.ink; font.pixelSize: 13; font.weight: Font.DemiBold }
                                        Text { text: qsTr("超过上限时停止压测，0 表示不限制"); color: window.secondaryInk; font.pixelSize: 11 }
                                    }
                                    AppSpinBox {
                                        id: memoryCapBox
                                        from: 0
                                        to: 65536
                                        stepSize: 64
                                        editable: true
                                        implicitWidth: 142
                                        Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                                        value: appController.perfMemCapMB
                                    }
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: 82
                                radius: 7
                                color: "#f8fafc"
                                border.color: window.line
                                RowLayout {
                                    anchors.fill: parent
                                    anchors.margins: 14
                                    spacing: 16
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 3
                                        Text { text: qsTr("并发线程数"); color: window.ink; font.pixelSize: 13; font.weight: Font.DemiBold }
                                        Text { text: qsTr("多线程稳定性检查使用的线程数"); color: window.secondaryInk; font.pixelSize: 11 }
                                    }
                                    AppSpinBox {
                                        id: threadCountBox
                                        from: 1
                                        to: 64
                                        editable: true
                                        implicitWidth: 142
                                        Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                                        value: appController.threadCount
                                    }
                                }
                            }
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: environmentColumn.implicitHeight + 40
                    radius: 10
                    color: "white"
                    border.color: window.line
                    ColumnLayout {
                        id: environmentColumn
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 20
                        spacing: 9
                        Text { text: qsTr("本机环境"); color: window.ink; font.pixelSize: 17; font.weight: Font.DemiBold }
                        Text {
                            Layout.fillWidth: true
                            text: appController.toolchainReady
                                  ? qsTr("已找到 C++ 编译环境，一键预检可以正常编译 UserMain。")
                                  : qsTr("未找到兼容的 C++ 编译环境，编译 UserMain 时将无法继续。")
                            color: appController.toolchainReady ? window.green : window.amber
                            font.pixelSize: 12
                            wrapMode: Text.WordWrap
                        }
                        Text {
                            Layout.fillWidth: true
                            visible: appController.toolchainReady
                            text: appController.toolchainPath
                            color: window.secondaryInk
                            font.pixelSize: 11
                            elide: Text.ElideMiddle
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    Text {
                        Layout.fillWidth: true
                        text: settingsPopup.notice
                        color: window.green
                        font.pixelSize: 12
                    }
                    AppButton {
                        text: qsTr("恢复推荐值")
                        implicitWidth: 116
                        implicitHeight: 38
                        onClicked: {
                            appController.resetRuntimeSettings()
                            settingsPopup.loadValues()
                            settingsPopup.notice = qsTr("已恢复推荐值")
                        }
                    }
                    AppButton {
                        text: qsTr("保存设置")
                        implicitWidth: 108
                        implicitHeight: 38
                        onClicked: {
                            var rates = [20, 50, 100, 200]
                            appController.saveRuntimeSettings(perfStepsBox.value,
                                                              rates[perfHzBox.currentIndex],
                                                              memoryCapBox.value,
                                                              threadCountBox.value)
                            settingsPopup.notice = qsTr("设置已保存，将在下一次预检中生效")
                        }
                        contentItem: Text {
                            text: parent.text
                            color: "white"
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                        }
                        background: Rectangle {
                            radius: 6
                            color: parent.pressed ? window.tealDark : window.teal
                        }
                    }
                }
            }
        }
    }

    function loadValues() {
        perfStepsBox.value = appController.perfSteps
        memoryCapBox.value = appController.perfMemCapMB
        threadCountBox.value = appController.threadCount
        var rates = [20, 50, 100, 200]
        var closest = 0
        var distance = Math.abs(rates[0] - appController.perfHz)
        for (var i = 1; i < rates.length; ++i) {
            var nextDistance = Math.abs(rates[i] - appController.perfHz)
            if (nextDistance < distance) {
                closest = i
                distance = nextDistance
            }
        }
        perfHzBox.currentIndex = closest
    }

    onOpened: {
        window.closeOtherPages(settingsPopup)
        notice = ""
        loadValues()
    }
}
