import QtQuick 2.14
import QtQuick.Controls 2.14
import QtQuick.Layouts 1.14

Popup {
    id: specialtyPopup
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
            Layout.minimumHeight: 70
            Layout.preferredHeight: 70
            Layout.maximumHeight: 70
            color: "white"
            border.color: window.line
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 22
                anchors.rightMargin: 22
                spacing: 14
                AppButton {
                    text: qsTr("‹  返回工作台")
                    implicitWidth: 118
                    implicitHeight: 36
                    onClicked: specialtyPopup.close()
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
                    Text { text: qsTr("专项测试"); color: window.ink; font.pixelSize: 21; font.weight: Font.Bold }
                    Text {
                        text: qsTr("针对当前型号单独执行性能、轨迹和多线程稳定性测试")
                        color: window.secondaryInk
                        font.pixelSize: 11
                    }
                }
                Item { Layout.fillWidth: true }
                Rectangle {
                    implicitWidth: specialtyStatus.implicitWidth + 24
                    implicitHeight: 30
                    radius: 15
                    color: appController.specialtyBusy ? window.amberPale : window.greenPale
                    Text {
                        id: specialtyStatus
                        anchors.centerIn: parent
                        text: appController.specialtyBusy ? qsTr("● 测试执行中") : qsTr("● 可以开始")
                        color: appController.specialtyBusy ? window.amber : window.green
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.margins: 16
            spacing: 12


            Flickable {
                Layout.fillWidth: true
                Layout.fillHeight: true
                contentWidth: width
                contentHeight: specialtyContent.implicitHeight + 8
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar { }
                ColumnLayout {
                    id: specialtyContent
                    width: parent.width
                    spacing: 10



                    GridLayout {
                        Layout.fillWidth: true
                        columns: specialtyPopup.width < 1050 ? 1 : 2
                        rowSpacing: 10
                        columnSpacing: 10
                        Repeater {
                            model: [
                                { title: qsTr("模型包检查"), detail: qsTr("检查头文件规范与冲突、LIB 架构和符号、DLL 依赖/导出及 Release 加载能力。"), button: qsTr("执行模型包检查"), action: 4 },
                                { title: qsTr("性能与内存"), detail: qsTr("按设置中的次数和目标频率连续执行 UserMain，统计耗时、抖动与内存增长。"), button: qsTr("执行性能压测"), action: 0 },
                                { title: qsTr("运行轨迹"), detail: qsTr("单次试跑并读取 RecordTrajectoryPoint 记录的经纬度轨迹。"), button: qsTr("采集运行轨迹"), action: 1 },
                                { title: qsTr("多线程稳定性"), detail: qsTr("按设置的线程数同时运行当前型号，检查返回码及硬件异常。"), button: qsTr("执行多线程测试"), action: 2 },
                                { title: qsTr("多型号并行"), detail: qsTr("将全部已编译型号按各自实例数同时运行，检查跨 DLL 并行时的异常和干扰。"), button: qsTr("执行多型号并行"), action: 3 },
                                { title: qsTr("单线程多对象"), detail: qsTr("在同一线程内交替推进多个对象实例，检查对象间状态干扰与轨迹偏差，并支持跨型号交错。"), button: qsTr("设置并测试"), action: 5 },
                                { title: qsTr("倍速调度稳定性"), detail: qsTr("按 1× / 5× / 10× / 20× / 50× 放大仿真步长 dt，检测加速推演下的数值发散、越界与硬件异常。"), button: qsTr("执行倍速测试"), action: 6 }
                            ]
                            delegate: Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 146
                                radius: 8
                                color: "white"
                                border.color: window.line
                                ColumnLayout {
                                    anchors.fill: parent
                                    anchors.margins: 12
                                    spacing: 6
                                    Text { text: modelData.title; color: window.ink; font.pixelSize: 14; font.weight: Font.Bold }
                                    Text {
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        text: modelData.detail
                                        color: window.secondaryInk
                                        font.pixelSize: 12
                                        wrapMode: Text.WordWrap
                                    }
                                    AppButton {
                                        Layout.fillWidth: true
                                        implicitHeight: 34
                                        text: qsTr("测试")
                                        enabled: !appController.specialtyBusy
                                        onClicked: {
                                            if (modelData.action === 5) {
                                                window.openMultiObject()
                                            } else {
                                                specialtyTestDialog.testType = modelData.action
                                                specialtyTestDialog.prepareSelection()
                                                specialtyTestDialog.open()
                                            }
                                        }
                                        contentItem: Text {
                                            text: parent.text
                                            color: "white"
                                            opacity: parent.enabled ? 1.0 : 0.7
                                            font.pixelSize: 13
                                            font.weight: Font.Bold
                                            horizontalAlignment: Text.AlignHCenter
                                            verticalAlignment: Text.AlignVCenter
                                        }
                                        background: Rectangle {
                                            radius: 6
                                            color: parent.enabled
                                                   ? (parent.pressed ? window.tealDark
                                                                     : (parent.hovered ? "#10a89b" : window.teal))
                                                   : "#c5ccd4"
                                        }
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
        window.closeOtherPages(specialtyPopup)
        if (appController.selectedModelIndex < 0 && appController.modelCount > 0)
            appController.selectModel(0)
    }

    Popup {
        id: specialtyTestDialog
        parent: Overlay.overlay
        property int testType: 0
        property var selectedIndexes: []
        property bool runStarted: false
        readonly property bool multiSelection: testType === 3
        readonly property string testTitle: testType === 0 ? qsTr("性能与内存")
                                                   : (testType === 1 ? qsTr("运行轨迹")
                                                      : (testType === 2 ? qsTr("多线程稳定性")
                                                         : (testType === 3 ? qsTr("多型号并行")
                                                            : (testType === 6 ? qsTr("倍速调度稳定性")
                                                               : qsTr("模型包检查")))))
        function prepareSelection() {
            runStarted = false
            var choices = []
            var rows = appController.models
            for (var i = 0; i < rows.length; ++i) {
                if (multiSelection && rows[i].compiled)
                    choices.push(rows[i].index)
            }
            selectedIndexes = choices
            if (!multiSelection && appController.selectedModelIndex < 0 && rows.length > 0)
                appController.selectModel(rows[0].index)
            dialogPerfStepsBox.value = appController.perfSteps
            var hzOptions = [20, 50, 100, 200]
            var bestHzIdx = 0
            var bestDiff = Math.abs(hzOptions[0] - appController.perfHz)
            for (var h = 1; h < hzOptions.length; ++h) {
                var diff = Math.abs(hzOptions[h] - appController.perfHz)
                if (diff < bestDiff) {
                    bestDiff = diff
                    bestHzIdx = h
                }
            }
            dialogPerfHzBox.currentIndex = bestHzIdx
            dialogMemCapBox.value = appController.perfMemCapMB
            dialogThreadsBox.value = appController.threadCount
        }
        function toggleModel(modelIndex, checked) {
            var next = selectedIndexes.slice(0)
            var pos = next.indexOf(modelIndex)
            if (checked && pos < 0) next.push(modelIndex)
            if (!checked && pos >= 0) next.splice(pos, 1)
            selectedIndexes = next
        }
        width: Math.min(window.width - (window.width < 1350 ? 40 : 100), 960)
        height: Math.min(window.overlayAvailableHeight - (window.overlayAvailableHeight < 700 ? 20 : 50), 720)
        x: Math.round((window.width - width) / 2)
        y: Math.max(8, Math.round((window.overlayAvailableHeight - height) / 2))
        padding: 0
        modal: true
        focus: true
        closePolicy: Popup.CloseOnEscape
        background: Rectangle { radius: 11; color: "#f4f7fa"; border.color: window.line }

        contentItem: ColumnLayout {
            spacing: 0
            PopupHeader {
                title: specialtyTestDialog.testTitle
                subtitle: specialtyTestDialog.multiSelection
                          ? qsTr("勾选至少两个型号并设置各自实例数，然后执行并行测试。")
                          : qsTr("先选择一个型号，再执行当前专项测试。")
                badge: Component {
                    Rectangle {
                        implicitWidth: stateText.implicitWidth + 22
                        implicitHeight: 28
                        radius: 14
                        color: appController.specialtyBusy ? window.amberPale : window.greenPale
                        Text {
                            id: stateText
                            anchors.centerIn: parent
                            text: appController.specialtyBusy ? qsTr("执行中") : qsTr("已完成")
                            color: appController.specialtyBusy ? window.amber : window.green
                            font.pixelSize: 12
                            font.weight: Font.Bold
                        }
                    }
                }
                badgeVisible: specialtyTestDialog.runStarted
                onCloseRequested: specialtyTestDialog.close()
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.margins: 14
                spacing: 12
                Rectangle {
                    Layout.preferredWidth: 280
                    Layout.fillHeight: true
                    radius: 8
                    color: "white"
                    border.color: window.line
                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 11
                        spacing: 7
                        Text {
                            text: specialtyTestDialog.multiSelection ? qsTr("选择参与并行的型号") : qsTr("选择测试型号")
                            color: window.ink
                            font.pixelSize: 13
                            font.weight: Font.Bold
                        }
                        Text {
                            Layout.fillWidth: true
                            visible: !specialtyTestDialog.multiSelection
                            text: qsTr("灰色型号尚未满足当前测试条件。")
                            color: window.secondaryInk
                            font.pixelSize: 12
                            wrapMode: Text.WordWrap
                        }
                        ListView {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            spacing: 6
                            clip: true
                            model: appController.models
                            delegate: Rectangle {
                                width: ListView.view.width
                                height: 62
                                radius: 6
                                color: (!specialtyTestDialog.multiSelection
                                        && appController.selectedModelIndex === modelData.index)
                                       || (specialtyTestDialog.multiSelection
                                           && specialtyTestDialog.selectedIndexes.indexOf(modelData.index) >= 0)
                                       ? window.tealPale : "#f8fafc"
                                border.color: window.line
                                readonly property bool canUse: specialtyTestDialog.testType === 4
                                                               ? modelData.packageReady : modelData.compiled
                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 8
                                    anchors.rightMargin: 8
                                    spacing: 6
                                    CheckBox {
                                        visible: specialtyTestDialog.multiSelection
                                        checked: specialtyTestDialog.selectedIndexes.indexOf(modelData.index) >= 0
                                        enabled: parent.parent.canUse && !appController.specialtyBusy
                                        onClicked: specialtyTestDialog.toggleModel(modelData.index, checked)
                                    }
                                    RadioButton {
                                        visible: !specialtyTestDialog.multiSelection
                                        checked: appController.selectedModelIndex === modelData.index
                                        enabled: parent.parent.canUse && !appController.specialtyBusy
                                        onClicked: appController.selectModel(modelData.index)
                                    }
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 2
                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.name
                                            color: parent.parent.parent.canUse ? window.ink : "#9aa6b5"
                                            font.pixelSize: 11
                                            font.weight: Font.DemiBold
                                            elide: Text.ElideRight
                                        }
                                        Text {
                                            text: modelData.compiled ? qsTr("已编译")
                                                  : (modelData.packageReady ? qsTr("模型包已选择") : qsTr("未就绪"))
                                            color: modelData.compiled ? window.green : window.secondaryInk
                                            font.pixelSize: 8
                                        }
                                    }
                                    AppSpinBox {
                                        visible: specialtyTestDialog.multiSelection
                                        from: 1
                                        to: 64
                                        value: Number(modelData.instanceCount || 1)
                                        editable: true
                                        enabled: parent.parent.canUse && !appController.specialtyBusy
                                        implicitWidth: 104
                                        implicitHeight: 32
                                        onValueModified: appController.updateModelInstanceCount(modelData.index, value)
                                        ToolTip.visible: hovered
                                        ToolTip.text: qsTr("并行实例数")
                                    }
                                }
                            }
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 8
                    color: "white"
                    border.color: window.line
                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 14
                        spacing: 10
                        Text { text: qsTr("测试说明与结果"); color: window.ink; font.pixelSize: 14; font.weight: Font.Bold }
                        Text {
                            Layout.fillWidth: true
                            text: specialtyTestDialog.testType === 0
                                  ? qsTr("连续运行 UserMain，输出耗时曲线、实时性判定和内存增长。")
                                  : (specialtyTestDialog.testType === 1
                                     ? qsTr("试跑一次 UserMain，显示经纬度轨迹，并检查无效值、跳变、越界和坐标单位。")
                                     : (specialtyTestDialog.testType === 2
                                        ? qsTr("对所选型号同时启动多个线程，检查返回码和硬件异常。")
                                        : (specialtyTestDialog.testType === 3
                                           ? qsTr("仅对左侧勾选的型号执行并行测试，各型号实例数可分别设置。")
                                           : (specialtyTestDialog.testType === 6
                                              ? qsTr("固定初始种子，按指定倍速依次放大步长 dt（步数与基准 dt 取自「型号与代码」页），检查数值发散、越界、跳变和硬件异常。")
                                              : qsTr("检查所选型号的头文件、LIB、DLL 依赖、导出和 Release 加载能力。")) ) ) )
                            color: window.secondaryInk
                            font.pixelSize: 12
                            wrapMode: Text.WordWrap
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            Layout.fillHeight: false
                            visible: specialtyTestDialog.testType === 6
                            spacing: 10
                            Text { text: qsTr("倍速列表"); color: window.secondaryInk; font.pixelSize: 12 }
                            AppTextField {
                                id: dialogMultipliersField
                                Layout.fillWidth: true
                                text: "1, 5, 10, 20, 50"
                                placeholderText: qsTr("例如：1, 5, 10, 20, 50")
                            }
                        }
                        // 本测试项的运行参数（默认值来自「设置 · 一键预检默认值」，此处可为当次测试调整）
                        RowLayout {
                            Layout.fillWidth: true
                            Layout.fillHeight: false
                            visible: specialtyTestDialog.testType === 0
                                    || specialtyTestDialog.testType === 2
                            spacing: 10
                            ColumnLayout {
                                visible: specialtyTestDialog.testType === 0
                                spacing: 3
                                Text { text: qsTr("压测次数"); color: window.secondaryInk; font.pixelSize: 12 }
                                AppSpinBox {
                                    id: dialogPerfStepsBox
                                    from: 1
                                    to: 1000000
                                    stepSize: 1000
                                    editable: true
                                    implicitWidth: 122
                                    implicitHeight: 32
                                }
                            }
                            ColumnLayout {
                                visible: specialtyTestDialog.testType === 0
                                spacing: 3
                                Text { text: qsTr("目标频率"); color: window.secondaryInk; font.pixelSize: 12 }
                                AppComboBox {
                                    id: dialogPerfHzBox
                                    implicitWidth: 118
                                    implicitHeight: 32
                                    model: ["20 Hz", "50 Hz", "100 Hz", "200 Hz"]
                                }
                            }
                            ColumnLayout {
                                visible: specialtyTestDialog.testType === 0
                                spacing: 3
                                Text { text: qsTr("内存上限 MB"); color: window.secondaryInk; font.pixelSize: 12 }
                                AppSpinBox {
                                    id: dialogMemCapBox
                                    from: 0
                                    to: 65536
                                    stepSize: 64
                                    editable: true
                                    implicitWidth: 122
                                    implicitHeight: 32
                                }
                            }
                            ColumnLayout {
                                visible: specialtyTestDialog.testType === 2
                                spacing: 3
                                Text { text: qsTr("并发线程数"); color: window.secondaryInk; font.pixelSize: 12 }
                                AppSpinBox {
                                    id: dialogThreadsBox
                                    from: 1
                                    to: 64
                                    editable: true
                                    implicitWidth: 122
                                    implicitHeight: 32
                                }
                            }
                            Item { Layout.fillWidth: true }
                            AppButton {
                                text: qsTr("应用参数")
                                implicitWidth: 92
                                implicitHeight: 32
                                Layout.alignment: Qt.AlignBottom
                                onClicked: appController.saveRuntimeSettings(
                                    dialogPerfStepsBox.value,
                                    [20, 50, 100, 200][dialogPerfHzBox.currentIndex],
                                    dialogMemCapBox.value,
                                    dialogThreadsBox.value)
                            }
                        }
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.fillHeight: false
                            Layout.minimumHeight: 70
                            Layout.preferredHeight: 70
                            Layout.maximumHeight: 70
                            radius: 6
                            color: appController.specialtyBusy ? "#fff8eb" : "#f7fafc"
                            border.color: appController.specialtyBusy ? "#ead19a" : window.line
                            RowLayout {
                                anchors.fill: parent
                                anchors.margins: 10
                                BusyIndicator { running: appController.specialtyBusy; visible: running; implicitWidth: 26; implicitHeight: 26 }
                                Text {
                                    Layout.fillWidth: true
                                    text: specialtyTestDialog.runStarted
                                          ? appController.specialtyMessage
                                          : qsTr("选择型号后点击下方按钮开始测试。")
                                    color: window.ink
                                    font.pixelSize: 12
                                    wrapMode: Text.WordWrap
                                }
                            }
                        }
                        Item { Layout.fillHeight: true }

                        ColumnLayout {
                            visible: specialtyTestDialog.runStarted && !appController.specialtyBusy
                            Layout.fillWidth: true
                            spacing: 8
                            Text {
                                visible: specialtyTestDialog.testType === 0
                                         && Object.keys(appController.specialtyPerformance).length > 0
                                text: qsTr("%1 · 平均 %2 ms · 最大 %3 ms · 抖动 %4 ms")
                                    .arg(appController.specialtyPerformance.perfVerdict || "N/A")
                                    .arg(Number(appController.specialtyPerformance.perfAverageMs || 0).toFixed(4))
                                    .arg(Number(appController.specialtyPerformance.perfMaximumMs || 0).toFixed(4))
                                    .arg(Number(appController.specialtyPerformance.perfJitterMs || 0).toFixed(4))
                                color: window.ink
                                font.pixelSize: 11
                            }
                            Text {
                                visible: specialtyTestDialog.testType === 1
                                text: qsTr("已采集 %1 个轨迹点").arg(appController.specialtyTrajectory.length)
                                color: window.ink
                                font.pixelSize: 11
                            }
                            Text {
                                visible: (specialtyTestDialog.testType === 2 || specialtyTestDialog.testType === 3)
                                         && Object.keys(appController.specialtyConcurrency).length > 0
                                Layout.fillWidth: true
                                text: appController.specialtyConcurrency.summary || ""
                                color: window.ink
                                font.pixelSize: 11
                                wrapMode: Text.WordWrap
                            }
                            Text {
                                visible: specialtyTestDialog.testType === 4
                                         && Object.keys(appController.specialtyStaticReport).length > 0
                                text: qsTr("头文件 %1/%2 · LIB %3/%4 · DLL %5/%6")
                                    .arg(appController.specialtyStaticReport.headerPassed || 0)
                                    .arg((appController.specialtyStaticReport.headers || []).length)
                                    .arg(appController.specialtyStaticReport.libraryPassed || 0)
                                    .arg((appController.specialtyStaticReport.libraries || []).length)
                                    .arg(appController.specialtyStaticReport.dllPassed || 0)
                                    .arg((appController.specialtyStaticReport.dlls || []).length)
                                color: window.ink
                                font.pixelSize: 11
                            }
                            Text {
                                visible: specialtyTestDialog.testType === 6
                                         && Object.keys(appController.specialtyTimeScale).length > 0
                                Layout.fillWidth: true
                                text: (appController.specialtyTimeScale.summary || "")
                                color: window.ink
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                                wrapMode: Text.WordWrap
                            }
                            ListView {
                                visible: specialtyTestDialog.testType === 6
                                         && ((appController.specialtyTimeScale.items || []).length > 0)
                                Layout.fillWidth: true
                                Layout.preferredHeight: Math.min(200, ((appController.specialtyTimeScale.items || []).length) * 40 + 6)
                                clip: true
                                spacing: 4
                                model: appController.specialtyTimeScale.items || []
                                ScrollBar.vertical: ScrollBar { }
                                delegate: Rectangle {
                                    width: ListView.view.width
                                    height: 36
                                    radius: 5
                                    color: "#f8fafc"
                                    border.color: window.line
                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 10
                                        spacing: 8
                                        Text {
                                            Layout.preferredWidth: 52
                                            text: modelData.multiplier + "×"
                                            color: window.ink
                                            font.pixelSize: 12
                                            font.weight: Font.Bold
                                        }
                                        Text {
                                            Layout.preferredWidth: 86
                                            text: "dt=" + Number(modelData.effectiveDt).toFixed(3) + "s"
                                            color: window.secondaryInk
                                            font.pixelSize: 11
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            text: qsTr("rc=%1 · 点=%2 · NaN=%3 · %4")
                                                .arg(modelData.returnCode)
                                                .arg(modelData.pointCount)
                                                .arg(modelData.nanOrInfCount)
                                                .arg(modelData.detail || "")
                                            color: window.secondaryInk
                                            font.pixelSize: 11
                                            elide: Text.ElideRight
                                        }
                                        Rectangle {
                                            Layout.preferredWidth: 64
                                            Layout.preferredHeight: 22
                                            radius: 11
                                            color: modelData.verdict === "PASS" ? window.greenPale
                                                   : (modelData.verdict === "WARNING" ? window.amberPale : window.redPale)
                                            Text {
                                                anchors.centerIn: parent
                                                text: modelData.verdict
                                                color: modelData.verdict === "PASS" ? window.green
                                                       : (modelData.verdict === "WARNING" ? window.amber : window.red)
                                                font.pixelSize: 10
                                                font.weight: Font.Bold
                                            }
                                        }
                                    }
                                }
                            }
                            AppButton {
                                visible: specialtyTestDialog.testType === 0
                                         && Object.keys(appController.specialtyPerformance).length > 0
                                text: qsTr("查看性能图")
                                onClicked: {
                                    var detail = appController.specialtyPerformance
                                        detail.trajectory = []
                                        window.openPerformanceDetail(appController.selectedModelName, detail, "performance")
                                }
                            }
                            AppButton {
                                visible: specialtyTestDialog.testType === 0
                                         && Object.keys(appController.specialtyPerformance).length > 0
                                text: qsTr("查看内存曲线")
                                onClicked: {
                                    var memoryDetail = appController.specialtyPerformance
                                        memoryDetail.trajectory = []
                                        window.openPerformanceDetail(appController.selectedModelName, memoryDetail, "memory")
                                }
                            }
                            AppButton {
                                visible: specialtyTestDialog.testType === 1
                                         && appController.specialtyTrajectory.length > 0
                                text: qsTr("查看轨迹图与质量指标")
                                onClicked: window.openPerformanceDetail(
                                        appController.selectedModelName,
                                        appController.specialtyTrajectoryReport,
                                        "trajectory")
                            }
                            AppButton {
                                visible: (specialtyTestDialog.testType === 2 || specialtyTestDialog.testType === 3)
                                         && Object.keys(appController.specialtyConcurrency).length > 0
                                text: qsTr("查看执行明细")
                                onClicked: {
                                    window.openConcurrencyDetail(appController.specialtyConcurrency)
                                }
                            }
                            AppButton {
                                visible: specialtyTestDialog.testType === 4
                                         && Object.keys(appController.specialtyStaticReport).length > 0
                                text: qsTr("查看文件明细")
                                onClicked: window.openStaticCheck()
                            }
                        }

                        AppButton {
                            Layout.fillWidth: true
                            implicitHeight: 40
                            text: appController.specialtyBusy ? qsTr("正在执行…") : qsTr("开始") + specialtyTestDialog.testTitle
                            enabled: !appController.specialtyBusy
                                     && (specialtyTestDialog.multiSelection
                                         ? specialtyTestDialog.selectedIndexes.length >= 2
                                         : appController.selectedModelIndex >= 0)
                            onClicked: {
                                if (specialtyTestDialog.testType === 0 || specialtyTestDialog.testType === 2) {
                                    appController.saveRuntimeSettings(
                                        dialogPerfStepsBox.value,
                                        [20, 50, 100, 200][dialogPerfHzBox.currentIndex],
                                        dialogMemCapBox.value,
                                        dialogThreadsBox.value)
                                }
                                specialtyTestDialog.runStarted = true
                                if (specialtyTestDialog.testType === 0) appController.runSelectedPerformanceTest()
                                else if (specialtyTestDialog.testType === 1) appController.runSelectedTrajectoryTest()
                                else if (specialtyTestDialog.testType === 2) appController.runSelectedMultiThreadTest()
                                else if (specialtyTestDialog.testType === 3) appController.runMultiModelParallelTest(specialtyTestDialog.selectedIndexes)
                                else if (specialtyTestDialog.testType === 6) appController.runSelectedTimeScaleTest(dialogMultipliersField.text)
                                else appController.runSelectedStaticChecks()
                            }
                        }
                    }
                }
            }
        }
    }
}
