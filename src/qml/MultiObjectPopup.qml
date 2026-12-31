import QtQuick 2.14
import QtQuick.Controls 2.14
import QtQuick.Layouts 1.14
import "NumberFormat.js" as NumberFormat

Popup {
    id: multiObjectPopup
    property var window: null
    width: Math.min(window.width - (window.width < 1350 ? 30 : 80), 1260)
    height: Math.min(window.overlayAvailableHeight - (window.overlayAvailableHeight < 700 ? 16 : 40), 820)
    x: Math.round((window.width - width) / 2)
    y: Math.max(8, Math.round((window.overlayAvailableHeight - height) / 2))
    padding: 0
    modal: true
    focus: true
    closePolicy: Popup.CloseOnEscape
    background: Rectangle { radius: 11; color: "#f4f7fa"; border.color: window.line; clip: true }

    contentItem: ColumnLayout {
        spacing: 0

        PopupHeader {
            title: qsTr("单线程多对象")
            subtitle: qsTr("同一线程内交替推进多个对象实例，检查对象间状态干扰与轨迹偏差")
            badge: Component {
                Rectangle {
                    implicitWidth: objectHeaderState.implicitWidth + 26
                    implicitHeight: 28
                    radius: 14
                    color: appController.selectedMultiObjectCompiled
                           ? window.greenPale : window.amberPale
                    Text {
                        id: objectHeaderState
                        anchors.centerIn: parent
                        text: appController.selectedMultiObjectCompiled
                              ? qsTr("已编译") : qsTr("待编译")
                        color: appController.selectedMultiObjectCompiled
                               ? window.green : window.amber
                        font.pixelSize: 12
                        font.weight: Font.Bold
                    }
                }
            }
            onCloseRequested: multiObjectPopup.close()
        }

        Flickable {
            id: multiObjectFlick
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            contentWidth: width
            contentHeight: Math.max(height, multiObjectCardsRow.implicitHeight + (window.height < 750 ? 20 : 28))
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

            RowLayout {
                id: multiObjectCardsRow
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: window.height < 750 ? 10 : 14
                implicitHeight: Math.max(singleObjectCard.implicitHeight, fleetObjectCard.implicitHeight)
                height: Math.max(multiObjectFlick.height - (window.height < 750 ? 20 : 28), implicitHeight)
                spacing: window.height < 750 ? 10 : 14

                // ==================== 左：单型号多对象 ====================
                Rectangle {
                    id: singleObjectCard
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    Layout.fillHeight: true
                    Layout.minimumHeight: singleResultPanel.verdict.length > 0
                                          ? (window.height < 750 ? 360 : 400)
                                          : (window.height < 750 ? 240 : 280)
                    implicitHeight: singleObjectCol.implicitHeight + (window.height < 750 ? 20 : 28)
                    Layout.preferredHeight: implicitHeight
                    radius: 9
                    color: "white"
                    border.color: window.line
                    ColumnLayout {
                        id: singleObjectCol
                        anchors.fill: parent
                        anchors.margins: window.height < 750 ? 10 : 14
                        spacing: window.height < 750 ? 7 : 10

                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            text: qsTr("单型号多对象")
                            color: window.ink
                            font.pixelSize: 15
                            font.weight: Font.Bold
                        }
                        Item { Layout.fillWidth: true }
                        AppButton {
                            text: qsTr("型号与代码")
                            implicitWidth: 100
                            implicitHeight: 32
                            onClicked: {
                                multiObjectPopup.close()
                                window.openConfiguration(appController.selectedModelIndex)
                            }
                        }
                    }
                    Text {
                        Layout.fillWidth: true
                        text: qsTr("代码、步数与步长在“型号与代码”页设置；本页只设置多对象运行参数。")
                        color: window.secondaryInk
                        font.pixelSize: 12
                        elide: Text.ElideRight
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: window.height < 750 ? 46 : 56
                        radius: 7
                        color: "#f8fafc"
                        border.color: window.line
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 10
                            spacing: 10
                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                spacing: 2
                                Text {
                                    Layout.fillWidth: true
                                    text: appController.selectedModelName.length > 0
                                          ? appController.selectedModelName : qsTr("请先添加型号")
                                    color: window.ink
                                    font.pixelSize: 13
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: appController.selectedMultiObjectCompiled
                                          ? qsTr("对象代码已编译")
                                          : qsTr("尚未编译，请先在“型号与代码”页编译")
                                    color: appController.selectedMultiObjectCompiled
                                           ? window.green : window.amber
                                    font.pixelSize: 12
                                }
                            }
                            AppComboBox {
                                id: singleModelBox
                                implicitWidth: 166
                                implicitHeight: 32
                                model: appController.models
                                textRole: "name"
                                onActivated: {
                                    var row = appController.models[currentIndex]
                                    if (row) {
                                        appController.selectModel(row.index)
                                        multiObjectPopup.loadValues()
                                    }
                                }
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10
                        ColumnLayout {
                            spacing: 3
                            Text { text: qsTr("对象数"); color: window.secondaryInk; font.pixelSize: 12 }
                            AppSpinBox {
                                id: multiObjectCountBox
                                from: 2
                                to: 64
                                editable: true
                                implicitWidth: 118
                                implicitHeight: 32
                            }
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 3
                            Text { text: qsTr("判定容差"); color: window.secondaryInk; font.pixelSize: 12 }
                            AppToleranceField {
                                id: multiObjectToleranceField
                                Layout.fillWidth: true
                            }
                        }
                        ColumnLayout {
                            spacing: 3
                            Text { text: qsTr("调度顺序"); color: window.secondaryInk; font.pixelSize: 12 }
                            AppComboBox {
                                id: multiObjectScheduleBox
                                implicitWidth: 166
                                implicitHeight: 32
                                model: [qsTr("正序"), qsTr("逆序"), qsTr("固定种子随机顺序")]
                            }
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        text: qsTr("步数 %1 步 · dt %2（取自“型号与代码”页）")
                              .arg(appController.selectedMultiObjectSteps)
                              .arg(appController.selectedMultiObjectDt)
                        color: window.secondaryInk
                        font.pixelSize: 12
                    }

                    AppButton {
                        Layout.fillWidth: true
                        implicitHeight: window.height < 750 ? 34 : 40
                        text: appController.multiObjectBusy ? qsTr("执行中…") : qsTr("▶  执行单型号测试")
                        enabled: appController.selectedModelIndex >= 0 && !appController.multiObjectBusy
                        onClicked: appController.runSelectedMultiObject(
                            multiObjectCountBox.value,
                            Number(multiObjectToleranceField.value),
                            multiObjectScheduleBox.currentIndex)
                    }

                    Rectangle {
                        id: singleResultRect
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.minimumHeight: singleResultPanel.verdict.length > 0
                                              ? (window.height < 750 ? 180 : 220)
                                              : (window.height < 750 ? 60 : 72)
                        implicitHeight: singleResultPanel.implicitHeight + (window.height < 750 ? 16 : 24)
                        Layout.preferredHeight: implicitHeight
                        radius: 7
                        color: "#f8fafc"
                        border.color: window.line
                        clip: true
                        ObjectResultPanel {
                            id: singleResultPanel
                            compact: window.height < 750
                            anchors.fill: parent
                            anchors.margins: window.height < 750 ? 8 : 12
                            trajectorySeries: appController.multiObjectResultIsFleet
                                              ? [] : appController.multiObjectTrajectories
                            resultItems: appController.multiObjectResultIsFleet
                                         ? [] : appController.multiObjectResultItems
                            verdict: appController.multiObjectResultIsFleet
                                     ? "" : appController.multiObjectVerdict
                            summary: appController.multiObjectResultIsFleet
                                     ? "" : appController.multiObjectSummary
                            maxDeviation: appController.multiObjectResultIsFleet
                                          ? 0 : appController.multiObjectMaxDeviation
                            maxFrameMs: appController.multiObjectResultIsFleet
                                        ? 0 : appController.multiObjectMaxFrameMs
                            memoryDeltaMB: appController.multiObjectResultIsFleet
                                           ? 0 : appController.multiObjectMemoryDeltaMB
                            emptyHint: qsTr("设置参数后点击上方按钮开始测试，结论、轨迹与逐对象明细会显示在这里。")
                        }
                    }
                }
            }

            // ==================== 右：跨型号交错 ====================
            Rectangle {
                id: fleetObjectCard
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.fillHeight: true
                Layout.minimumHeight: fleetResultPanel.verdict.length > 0
                                      ? (window.height < 750 ? 360 : 400)
                                      : (window.height < 750 ? 240 : 280)
                implicitHeight: fleetObjectCol.implicitHeight + (window.height < 750 ? 20 : 28)
                Layout.preferredHeight: implicitHeight
                radius: 9
                color: "white"
                border.color: window.line
                ColumnLayout {
                    id: fleetObjectCol
                    anchors.fill: parent
                    anchors.margins: window.height < 750 ? 10 : 14
                    spacing: window.height < 750 ? 6 : 10
                    Text {
                        text: qsTr("跨型号对象交错")
                        color: window.ink
                        font.pixelSize: 15
                        font.weight: Font.Bold
                    }
                    Text {
                        Layout.fillWidth: true
                        text: qsTr("同一线程中交替推进多个型号的对象，检查跨 DLL 对象级串扰。")
                        color: window.secondaryInk
                        font.pixelSize: 12
                        elide: Text.ElideRight
                    }
                    ListView {
                        id: fleetListView
                        Layout.fillWidth: true
                        Layout.preferredHeight: window.height < 750 ? 100 : 124
                        implicitHeight: Layout.preferredHeight
                        Layout.minimumHeight: 64
                        clip: true
                        spacing: 6
                        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                        model: appController.fleetMultiObjectModels
                        delegate: Rectangle {
                            width: ListView.view.width - (fleetListView.contentHeight > fleetListView.height ? 10 : 0)
                            height: window.height < 750 ? 46 : 56
                                    radius: 6
                                    color: modelData.ready ? "#f8fafc" : "#f4f5f7"
                                    border.color: modelData.selected ? "#79cec7" : window.line
                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 10
                                        spacing: 8
                                        CheckBox {
                                            id: fleetModelCheck
                                            Layout.alignment: Qt.AlignVCenter
                                            checked: modelData.selected
                                            enabled: modelData.ready && !appController.multiObjectBusy
                                            onClicked: appController.updateFleetMultiObjectModel(
                                                modelData.index, checked, fleetObjectCount.value)
                                        }
                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            Layout.minimumWidth: 0
                                            Layout.alignment: Qt.AlignVCenter
                                            spacing: 2
                                            Text {
                                                Layout.fillWidth: true
                                                text: modelData.name
                                                color: modelData.ready ? window.ink : "#8d98a7"
                                                font.pixelSize: 12
                                                font.weight: Font.DemiBold
                                                elide: Text.ElideRight
                                            }
                                            Text {
                                                text: modelData.ready
                                                      ? qsTr("对象代码已编译")
                                                      : qsTr("请先在“型号与代码”页编译")
                                                color: modelData.ready ? window.green : window.amber
                                                font.pixelSize: 12
                                            }
                                        }
                                        Text {
                                            text: qsTr("对象数")
                                            color: window.secondaryInk
                                            font.pixelSize: 12
                                            Layout.alignment: Qt.AlignVCenter
                                        }
                                        AppSpinBox {
                                            id: fleetObjectCount
                                            Layout.alignment: Qt.AlignVCenter
                                            from: 1
                                            to: 32
                                            editable: true
                                            implicitWidth: 108
                                            implicitHeight: 30
                                            value: modelData.objectCount
                                            enabled: modelData.ready && fleetModelCheck.checked
                                            onValueModified: appController.updateFleetMultiObjectModel(
                                                modelData.index, fleetModelCheck.checked, value)
                                        }
                                    }
                                }
                        }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 3
                            Text { text: qsTr("判定容差"); color: window.secondaryInk; font.pixelSize: 12 }
                            AppToleranceField {
                                id: fleetToleranceField
                                Layout.fillWidth: true
                            }
                        }
                        ColumnLayout {
                            spacing: 3
                            Text { text: qsTr("调度顺序"); color: window.secondaryInk; font.pixelSize: 12 }
                            AppComboBox {
                                id: fleetScheduleBox
                                implicitWidth: 166
                                implicitHeight: 32
                                model: [qsTr("正序"), qsTr("逆序"), qsTr("固定种子随机顺序")]
                            }
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        text: qsTr("步数 %1 步 · dt %2（取自当前型号“型号与代码”页）")
                              .arg(appController.selectedMultiObjectSteps)
                              .arg(appController.selectedMultiObjectDt)
                        color: window.secondaryInk
                        font.pixelSize: 12
                    }

                    AppButton {
                        Layout.fillWidth: true
                        implicitHeight: window.height < 750 ? 34 : 40
                        text: appController.multiObjectBusy
                              ? qsTr("正在测试…") : qsTr("▶  开始跨型号测试")
                        enabled: appController.modelCount >= 2 && !appController.multiObjectBusy
                        onClicked: appController.runFleetMultiObject(
                            Number(fleetToleranceField.value),
                            fleetScheduleBox.currentIndex)
                    }

                    Rectangle {
                        id: fleetResultRect
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.minimumHeight: fleetResultPanel.verdict.length > 0
                                              ? (window.height < 750 ? 180 : 220)
                                              : (window.height < 750 ? 60 : 72)
                        implicitHeight: fleetResultPanel.implicitHeight + (window.height < 750 ? 16 : 24)
                        Layout.preferredHeight: implicitHeight
                        radius: 7
                        color: "#f8fafc"
                        border.color: window.line
                        clip: true
                        ObjectResultPanel {
                            id: fleetResultPanel
                            compact: window.height < 750
                            anchors.fill: parent
                            anchors.margins: window.height < 750 ? 8 : 12
                            trajectorySeries: appController.multiObjectResultIsFleet
                                              ? appController.multiObjectTrajectories : []
                            resultItems: appController.multiObjectResultIsFleet
                                         ? appController.multiObjectResultItems : []
                            verdict: appController.multiObjectResultIsFleet
                                     ? appController.multiObjectVerdict : ""
                            summary: appController.multiObjectResultIsFleet
                                     ? appController.multiObjectSummary : ""
                            maxDeviation: appController.multiObjectResultIsFleet
                                          ? appController.multiObjectMaxDeviation : 0
                            maxFrameMs: appController.multiObjectResultIsFleet
                                        ? appController.multiObjectMaxFrameMs : 0
                            memoryDeltaMB: appController.multiObjectResultIsFleet
                                           ? appController.multiObjectMemoryDeltaMB : 0
                            emptyHint: qsTr("勾选至少两个型号并设置各自对象数后开始测试，结论、轨迹与逐对象明细会显示在这里。")
                        }
                    }
                }
            }
        }
    }
    }

    function loadValues() {
        multiObjectCountBox.value = appController.selectedMultiObjectCount
        // 容差未设置（0）时控制器会给默认值，这里只负责显示。
        multiObjectToleranceField.value = appController.selectedMultiObjectTolerance
        multiObjectScheduleBox.currentIndex = appController.selectedMultiObjectSchedule
        fleetToleranceField.value = appController.selectedMultiObjectTolerance
        fleetScheduleBox.currentIndex = appController.selectedMultiObjectSchedule
    }

    onOpened: {
        window.closeOtherPages(multiObjectPopup)
        if (appController.selectedModelIndex < 0 && appController.modelCount > 0)
            appController.selectModel(0)
        appController.initializeFleetMultiObjectSelection()
        if (singleModelBox.count > 0)
            singleModelBox.currentIndex = Math.max(0, appController.selectedModelIndex)
        loadValues()
    }
}
