import QtQuick 2.14
import QtQuick.Controls 2.14
import QtQuick.Layouts 1.14

Popup {
    id: reportCenterPopup
    property var window: null
    x: window.navSidebarWidth
    y: 0
    width: window.width - x
    height: window.height - window.header.height
    padding: 0
    modal: false
    focus: true
    closePolicy: Popup.NoAutoClose
    background: Rectangle { color: "#f4f7fa" }

    contentItem: ColumnLayout {
        spacing: 0
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: false
            Layout.minimumHeight: window.width < 1350 ? 56 : 70
            Layout.preferredHeight: window.width < 1350 ? 56 : 70
            Layout.maximumHeight: window.width < 1350 ? 56 : 70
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
                    onClicked: reportCenterPopup.close()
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
                    Text { text: qsTr("报告中心"); color: window.ink; font.pixelSize: 21; font.weight: Font.Bold }
                    Text {
                        text: qsTr("保存并管理每次一键预检生成的完整 HTML 报告")
                        color: window.secondaryInk
                        font.pixelSize: 12
                    }
                }
                Item { Layout.fillWidth: true }
                AppButton {
                    text: qsTr("打开报告目录")
                    implicitWidth: 124
                    implicitHeight: 36
                    onClicked: appController.openReportsFolder()
                }
            }
        }

        Flickable {
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: width
            contentHeight: reportHistoryColumn.implicitHeight + 48
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar { }

            ColumnLayout {
                id: reportHistoryColumn
                width: Math.min(parent.width - 48, 1040)
                x: (parent.width - width) / 2
                y: 24
                spacing: 14

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 96
                    implicitHeight: 96
                    height: 96
                    radius: 10
                    color: "white"
                    border.color: window.line
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 20
                        anchors.rightMargin: 20
                        spacing: 18
                        Rectangle {
                            width: 48
                            height: 48
                            radius: 10
                            color: window.tealPale
                            AppIcon { name: "report"; size: 24; color: window.teal; anchors.centerIn: parent }
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 4
                            Text {
                                text: appController.reportHistoryCount > 0
                                      ? qsTr("已保存 %1 份预检报告").arg(appController.reportHistoryCount)
                                      : qsTr("还没有保存的预检报告")
                                color: window.ink
                                font.pixelSize: 18
                                font.weight: Font.Bold
                            }
                            Text {
                                text: appController.reportHistoryCount > 0
                                      ? qsTr("每次一键预检完成后会自动归档，可随时打开或另存。")
                                      : qsTr("完成一次一键预检后，报告会自动出现在这里。")
                                color: window.secondaryInk
                                font.pixelSize: 11
                            }
                        }
                        AppButton {
                            text: qsTr("查看检查结果")
                            implicitWidth: 118
                            implicitHeight: 36
                            onClicked: window.openResults()
                        }
                    }
                }

                Text {
                    visible: appController.reportHistoryCount > 0
                    text: qsTr("历史报告")
                    color: window.ink
                    font.pixelSize: 17
                    font.weight: Font.DemiBold
                }

                Repeater {
                    model: appController.reportHistory
                    delegate: Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 92
                        implicitHeight: 92
                        height: 92
                        radius: 9
                        color: "white"
                        border.color: window.line
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 18
                            anchors.rightMargin: 14
                            spacing: 14
                            Rectangle {
                                width: 42
                                height: 42
                                radius: 21
                                color: modelData.overallPass ? window.greenPale : window.amberPale
                                AppIcon {
                                    visible: modelData.overallPass
                                    name: "check"
                                    size: 20
                                    color: window.green
                                    anchors.centerIn: parent
                                }
                                AppIcon {
                                    visible: !modelData.overallPass
                                    name: "alert"
                                    size: 20
                                    color: window.amber
                                    anchors.centerIn: parent
                                }
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 4
                                Text {
                                    text: modelData.timestamp.length > 0
                                          ? modelData.timestamp : qsTr("预检报告")
                                    color: window.ink
                                    font.pixelSize: 14
                                    font.weight: Font.DemiBold
                                }
                                Text {
                                    text: qsTr("通过 %1 · 警告 %2 · 未通过 %3 · 未测/跳过 %4")
                                          .arg(modelData.passCount).arg(modelData.warnCount)
                                          .arg(modelData.failCount).arg(modelData.pendingCount)
                                    color: window.secondaryInk
                                    font.pixelSize: 11
                                }
                            }
                            RowLayout {
                                spacing: 10
                                Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                                Rectangle {
                                    Layout.preferredWidth: 62
                                    Layout.preferredHeight: 34
                                    Layout.alignment: Qt.AlignVCenter
                                    radius: 17
                                    color: modelData.overallPass ? window.greenPale : window.amberPale
                                    Text {
                                        anchors.centerIn: parent
                                        text: modelData.overallPass ? qsTr("通过") : qsTr("需处理")
                                        color: modelData.overallPass ? window.green : window.amber
                                        font.pixelSize: 11
                                        font.weight: Font.DemiBold
                                    }
                                }
                                AppButton {
                                    text: qsTr("打开")
                                    implicitWidth: 72
                                    implicitHeight: 34
                                    Layout.alignment: Qt.AlignVCenter
                                    onClicked: appController.openReportAt(index)
                                    contentItem: Text {
                                        text: parent.text
                                        color: window.tealDark
                                        font.pixelSize: 12
                                        font.weight: Font.DemiBold
                                        horizontalAlignment: Text.AlignHCenter
                                        verticalAlignment: Text.AlignVCenter
                                    }
                                    background: Rectangle {
                                        radius: 6
                                        color: parent.hovered ? window.tealPale : "white"
                                        border.color: "#75c8c1"
                                    }
                                }
                                AppButton {
                                    text: qsTr("另存为")
                                    implicitWidth: 78
                                    implicitHeight: 34
                                    Layout.alignment: Qt.AlignVCenter
                                    onClicked: appController.exportReportAt(index)
                                    contentItem: Text {
                                        text: parent.text
                                        color: window.tealDark
                                        font.pixelSize: 12
                                        font.weight: Font.DemiBold
                                        horizontalAlignment: Text.AlignHCenter
                                        verticalAlignment: Text.AlignVCenter
                                    }
                                    background: Rectangle {
                                        radius: 6
                                        color: parent.hovered ? window.tealPale : "white"
                                        border.color: "#75c8c1"
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    onOpened: {
        window.closeOtherPages(reportCenterPopup)
    }
}
