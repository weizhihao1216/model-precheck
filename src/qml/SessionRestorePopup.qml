import QtQuick 2.14
import QtQuick.Controls 2.14
import QtQuick.Layouts 1.14

Popup {
    id: sessionRestorePopup
    property var window: null
    width: Math.min(window.width - 80, 520)
    height: 300
    x: (window.width - width) / 2
    y: Math.max(30, (window.height - window.header.height - height) / 2)
    padding: 0
    modal: true
    focus: true
    closePolicy: Popup.NoAutoClose
    background: Rectangle { radius: 11; color: "white"; border.color: window.line }
    contentItem: ColumnLayout {
        spacing: 0
        PopupHeader {
            title: qsTr("发现上次会话")
            onCloseRequested: {
                appController.skipSessionRestore()
                sessionRestorePopup.close()
            }
        }
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.margins: 22
            spacing: 14
            Text {
                Layout.fillWidth: true
                text: qsTr("上次会话包含 %1 个型号，保存时间为 %2。是否继续上次工作？")
                    .arg(appController.restoreModelCount)
                    .arg(appController.restoreSavedAt)
                color: window.ink
                font.pixelSize: 13
                wrapMode: Text.WordWrap
            }
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 58
                radius: 7
                color: window.tealPale
                border.color: "#9dd9d3"
                Text {
                    anchors.fill: parent
                    anchors.margins: 12
                    text: qsTr("还原后会恢复型号、模型包路径、UserMain、随机变量、编译状态和运行参数。")
                    color: window.tealDark
                    font.pixelSize: 12
                    wrapMode: Text.WordWrap
                    verticalAlignment: Text.AlignVCenter
                }
            }
            Item { Layout.fillHeight: true }
            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                Item { Layout.fillWidth: true }
                AppButton {
                    text: qsTr("暂不还原")
                    implicitWidth: 108
                    implicitHeight: 36
                    onClicked: {
                        appController.skipSessionRestore()
                        sessionRestorePopup.close()
                    }
                    contentItem: Text {
                        text: parent.text
                        color: window.secondaryInk
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                    background: Rectangle {
                        radius: 6
                        color: parent.hovered ? "#f0f3f6" : "white"
                        border.color: window.line
                    }
                }
                AppButton {
                    text: qsTr("还原会话")
                    implicitWidth: 108
                    implicitHeight: 36
                    onClicked: {
                        appController.acceptSessionRestore()
                        sessionRestorePopup.close()
                    }
                    contentItem: Text {
                        text: parent.text
                        color: "white"
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                    background: Rectangle {
                        radius: 6
                        color: parent.hovered ? window.tealDark : window.teal
                        border.color: window.tealDark
                    }
                }
            }
        }
    }
}
