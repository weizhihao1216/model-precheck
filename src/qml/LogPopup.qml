import QtQuick 2.14
import QtQuick.Controls 2.14
import QtQuick.Layouts 1.14

Popup {
    id: logPopup
    property var window: null
    x: window.navSidebarWidth
    y: window.height - window.header.height - height
    width: window.width - x
    height: Math.min(460, (window.height - window.header.height) * 0.58)
    padding: 0
    modal: false
    focus: true
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    background: Rectangle {
        radius: 11
        color: "#f4f7fa"
        border.color: window.line
    }
    contentItem: ColumnLayout {
        spacing: 0
        PopupHeader {
            title: qsTr("编译与运行日志")
            subtitle: qsTr("记录编译、加载与各项测试的执行过程")
            badge: Component {
                RowLayout {
                    spacing: 8
                    Text {
                        text: qsTr("%1 条").arg(appController.logCount)
                        color: window.secondaryInk
                        font.pixelSize: 11
                        Layout.alignment: Qt.AlignVCenter
                    }
                    AppButton {
                        text: qsTr("导出")
                        implicitWidth: 66
                        implicitHeight: 30
                        enabled: appController.logCount > 0
                        onClicked: appController.exportLogs()
                    }
                    AppButton {
                        text: qsTr("清空")
                        implicitWidth: 66
                        implicitHeight: 30
                        enabled: appController.logCount > 0 && !appController.precheckRunning
                        onClicked: appController.clearLogs()
                    }
                }
            }
            onCloseRequested: logPopup.close()
        }
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.margins: 14
            radius: 8
            color: "white"
            border.color: window.line
            ListView {
                id: logList
                anchors.fill: parent
                anchors.margins: 10
                clip: true
                model: appController.logLines
                spacing: 3
                ScrollBar.vertical: ScrollBar { }
                onCountChanged: if (count > 0) positionViewAtEnd()
                delegate: Text {
                    // 预留滚动条宽度，避免每行末尾被滚动条遮挡导致显示不全。
                    width: logList.width - 26
                    text: modelData
                    color: window.logLineColor(modelData)
                    font.family: "Consolas"
                    font.pixelSize: 11
                    wrapMode: Text.WrapAnywhere
                }
            }
            Text {
                anchors.centerIn: parent
                visible: appController.logCount === 0
                text: qsTr("暂无运行日志")
                color: window.secondaryInk
                font.pixelSize: 13
            }
        }
    }
}

