import QtQuick 2.14
import QtQuick.Window 2.14
import QtQuick.Controls 2.14
import QtQuick.Layouts 1.14
import QtCharts 2.3
import "NumberFormat.js" as NumberFormat

ApplicationWindow {
    id: window
    visible: true
    width: 1600
    height: 900
    minimumWidth: 1080
    minimumHeight: 600
    // 启动即铺满可用桌面：设计基准（逻辑可用区 ≥1920x1040）下代码框才能完整显示
    // 对象代码模板并保留右侧/下方留白；窄逻辑宽度下会被缩放策略自动收窄。
    visibility: Window.Maximized
    title: qsTr("第三方武器模型集成预检")
    color: "#f4f7fa"

    // 弹出层可用高度（排除窗口顶部 Header 高度，避免弹窗在小屏/缩放下底部溢出屏幕）
    readonly property real overlayAvailableHeight: height - (header ? header.height : 0)

    onClosing: {
        if (appController.precheckRunning || appController.compileBusy
                || appController.specialtyBusy || appController.multiObjectBusy)
            close.accepted = false
    }

    readonly property color ink: "#14213d"
    readonly property color secondaryInk: "#60708a"
    readonly property color teal: "#0d9488"
    readonly property color tealDark: "#0f766e"
    readonly property color tealPale: "#e6f7f5"
    readonly property color green: "#169b62"
    readonly property color greenPale: "#eaf8f1"
    readonly property color amber: "#e39a16"
    readonly property color amberPale: "#fff7e6"
    readonly property color red: "#d94b55"
    readonly property color redPale: "#fff0f1"
    readonly property color line: "#dce4ec"
    readonly property color panel: "#ffffff"

    // 导航侧边栏自适应宽度：在有效逻辑宽度受限时紧凑化，把空间让给中央工作区
    readonly property int navSidebarWidth: window.width < 1350 ? 160 : (window.width < 1500 ? 185 : 210)

    // 日志着色：失败/异常 → 红，警告 → 黄，成功/通过 → 绿，其余为常规深灰。
    // 先剔除“失败=0 / 异常=0 / 错误=0”这类计数为 0 的表述，否则会被误判成失败。
    function logLineColor(line) {
        var text = String(line)
        var stripped = text.replace(/(失败|异常|错误)\s*[=:：]?\s*0(?![\dA-Za-z])/g, "")
        if (stripped.indexOf("ERROR") >= 0 || stripped.indexOf("FAIL") >= 0
                || stripped.indexOf("错误") >= 0 || stripped.indexOf("失败") >= 0
                || stripped.indexOf("异常") >= 0 || stripped.indexOf("未通过") >= 0
                || stripped.indexOf("不通过") >= 0)
            return red
        if (text.indexOf("WARN") >= 0 || text.indexOf("警告") >= 0
                || text.indexOf("疑似") >= 0)
            return "#b8791a"
        if (text.indexOf("SUCCESS") >= 0 || text.indexOf("PASS") >= 0
                || text.indexOf("成功") >= 0 || text.indexOf("通过") >= 0
                || text.indexOf("已加载") >= 0)
            return green
        return "#3d4d60"
    }

    function openPrimaryAction() {
        if (appController.modelCount === 0) {
            appController.addModelInQml()
            configurationPopup.open()
        } else if (appController.pendingCount > 0) {
            var rows = appController.models
            for (var i = 0; i < rows.length; ++i) {
                if (!rows[i].compiled) {
                    appController.selectModel(rows[i].index)
                    break
                }
            }
            configurationPopup.open()
        } else {
            appController.runPrecheck()
        }
    }


    function allPages() {
        return [settingsPopup, specialtyPopup, configurationPopup,
                multiObjectPopup, resultsPopup, reportCenterPopup]
    }
    function closeOtherPages(keep) {
        var pages = allPages()
        for (var i = 0; i < pages.length; ++i) {
            if (pages[i] !== keep) pages[i].close()
        }
    }
    function openSpecialty() { specialtyPopup.open() }
    function openResults() { resultsPopup.open() }
    function openReportCenter() { reportCenterPopup.open() }
    function openSettings() { settingsPopup.open() }
    function openMultiObject() { multiObjectPopup.open() }
    function openLog() { logPopup.open() }
    function openStaticCheck() { resultsPopup.openStaticCheck() }
    function openPerformanceDetail(modelName, detail, mode) {
        resultsPopup.openPerformanceDetail(modelName, detail, mode)
    }
    function openConcurrencyDetail(detail) {
        resultsPopup.openConcurrencyDetail(detail)
    }

    function openConfiguration(modelIndex) {
        appController.selectModel(modelIndex)
        configurationPopup.open()
    }

    header: Rectangle {
        height: window.width < 1350 ? 54 : 64
        color: "#ffffff"
        border.color: window.line
        border.width: 1

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 22
            anchors.rightMargin: 22
            spacing: 12

            Rectangle {
                width: 36
                height: 36
                radius: 10
                gradient: Gradient {
                    GradientStop { position: 0.0; color: "#14a89a" }
                    GradientStop { position: 1.0; color: "#0b7f75" }
                }
                Text {
                    anchors.centerIn: parent
                    text: "◆"
                    color: "white"
                    font.pixelSize: 18
                }
            }
            ColumnLayout {
                spacing: 1
                Text {
                    text: qsTr("第三方武器模型集成预检")
                    color: window.ink
                    font.family: "Microsoft YaHei UI"
                    font.pixelSize: 20
                    font.weight: Font.Bold
                    font.letterSpacing: 0.6
                }
                Text {
                    text: qsTr("DLL 集成预检 · 性能 · 并发 · 多对象")
                    color: window.secondaryInk
                    font.pixelSize: 11
                }
            }
            Text {
                text: "v1.0.0"
                color: window.secondaryInk
                font.pixelSize: 12
                Layout.alignment: Qt.AlignVCenter
            }
            Item { Layout.fillWidth: true }
            Text {
                text: qsTr("会话：") + appController.sessionLabel
                color: window.secondaryInk
                font.pixelSize: 13
            }
            Rectangle { width: 1; height: 26; color: window.line }
            AppButton {
                text: qsTr("导出报告")
                implicitWidth: 112
                implicitHeight: 38
                onClicked: appController.exportReport()
                contentItem: Text {
                    text: parent.text
                    color: window.ink
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
                background: Rectangle {
                    radius: 6
                    color: parent.hovered ? "#f6f9fb" : "white"
                    border.color: "#bdcad7"
                }
            }
            AppButton {
                text: qsTr("▶  一键预检")
                implicitWidth: 132
                implicitHeight: 40
                enabled: appController.modelCount > 0
                         && !appController.precheckRunning
                         && !appController.compileBusy
                         && !appController.specialtyBusy
                         && !appController.multiObjectBusy
                onClicked: appController.runPrecheck()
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
                           : "#9bbab7"
                }
            }
        }
    }

    RowLayout {
        anchors.fill: parent
        spacing: 0

        Rectangle {
            Layout.preferredWidth: window.navSidebarWidth
            Layout.fillHeight: true
            color: "#ffffff"
            border.color: window.line

            ColumnLayout {
                anchors.fill: parent
                anchors.topMargin: 24
                anchors.bottomMargin: 18
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                spacing: 8

                Repeater {
                    model: [
                        { label: qsTr("开始预检"), icon: "home",
                          active: !configurationPopup.opened
                                  && !resultsPopup.opened && !reportCenterPopup.opened
                                  && !settingsPopup.opened && !specialtyPopup.opened, action: 0 },
                        { label: qsTr("型号与代码"), icon: "code", active: configurationPopup.opened, action: 1 },
                        { label: qsTr("专项测试"), icon: "flash", active: specialtyPopup.opened, action: 5 },
                        { label: qsTr("检查结果"), icon: "check", active: resultsPopup.opened, action: 2 },
                        { label: qsTr("报告中心"), icon: "report", active: reportCenterPopup.opened, action: 3 }
                    ]
                    delegate: Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 52
                        implicitHeight: 52
                        height: 52
                        radius: 7
                        color: modelData.active ? window.tealPale
                                                : (navMouse.containsMouse ? "#f4f7fa" : "transparent")

                        Rectangle {
                            visible: modelData.active
                            width: 3
                            height: parent.height - 12
                            radius: 2
                            color: window.teal
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Row {
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.left: parent.left
                            anchors.leftMargin: 16
                            spacing: 14

                            AppIcon {
                                name: modelData.icon
                                size: 20
                                color: modelData.active ? window.teal : window.secondaryInk
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: modelData.label
                                color: modelData.active ? window.tealDark : window.ink
                                font.pixelSize: 14
                                font.weight: modelData.active ? Font.DemiBold : Font.Normal
                            }
                        }
                        MouseArea {
                            id: navMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (modelData.action === 0) {
                                    configurationPopup.close()
                                    resultsPopup.close()
                                    reportCenterPopup.close()
                                    settingsPopup.close()
                                    specialtyPopup.close()
                                } else if (modelData.action === 1) configurationPopup.open()
                                else if (modelData.action === 2) resultsPopup.open()
                                else if (modelData.action === 3) reportCenterPopup.open()
                                else if (modelData.action === 5) specialtyPopup.open()
                            }
                        }
                    }
                }

                Item { Layout.fillHeight: true }

                Rectangle {
                    Layout.fillWidth: true
                    height: 48
                    radius: 7
                    color: settingsMouse.containsMouse ? "#f4f7fa" : "transparent"

                    Row {
                        anchors.left: parent.left
                        anchors.leftMargin: 16
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 14

                        AppIcon {
                            name: "gear"
                            size: 20
                            color: window.secondaryInk
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: qsTr("设置")
                            color: window.ink
                            font.pixelSize: 14
                        }
                    }
                    MouseArea {
                        id: settingsMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: settingsPopup.open()
                    }
                }
            }
        }

        Flickable {
            id: mainFlick
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            contentWidth: width
            contentHeight: contentColumn.implicitHeight + 48
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar { }

            ColumnLayout {
                id: contentColumn
                // 响应式内容宽度：在 2K/4K/宽屏上约束在 1460px 黄金阅读视口并居中，防止卡片过度横向拉伸；
                // 在 1080p 及小笔记本视口下自适应撑满，保留自然内边距。
                width: Math.min(1460, Math.max(960, mainFlick.width - (window.width < 1400 ? 36 : 56)))
                x: Math.max(18, (mainFlick.width - width) / 2)
                y: 24
                spacing: 18

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 24
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 3
                        Text {
                            text: qsTr("准备开始预检")
                            color: window.ink
                            font.pixelSize: 27
                            font.weight: Font.Bold
                        }
                        Text {
                            text: appController.pendingCount > 0
                                  ? qsTr("完成 %1 个待办项后，即可检查全部型号").arg(appController.pendingCount)
                                  : (appController.modelCount > 0
                                     ? qsTr("所有型号均已就绪，可以开始一键预检")
                                     : qsTr("添加第一个型号，开始配置预检任务"))
                            color: window.secondaryInk
                            font.pixelSize: 14
                        }
                    }
                    Rectangle {
                        width: 280
                        height: 54
                        radius: 9
                        color: window.greenPale
                        border.color: "#c8ead9"
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16
                            spacing: 12
                            Text {
                                text: qsTr("准备度  %1%").arg(appController.readiness)
                                color: "#23724d"
                                font.pixelSize: 15
                                font.weight: Font.DemiBold
                            }
                            Rectangle {
                                Layout.fillWidth: true
                                height: 10
                                radius: 5
                                color: "#d4e4df"
                                Rectangle {
                                    width: parent.width * appController.readiness / 100
                                    height: parent.height
                                    radius: parent.radius
                                    color: window.green
                                    Behavior on width { NumberAnimation { duration: 280 } }
                                }
                            }
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: 104
                    radius: 9
                    color: window.panel
                    border.color: window.line

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 42
                        anchors.rightMargin: 42
                        spacing: 8

                        Repeater {
                            model: [
                                { title: qsTr("准备型号"), done: appController.modelCount > 0, current: appController.modelCount === 0 },
                                { title: qsTr("配置代码"), done: appController.modelCount > 0 && appController.readiness >= 67, current: appController.modelCount > 0 && appController.readiness < 67 },
                                { title: qsTr("编译确认"), done: appController.modelCount > 0 && appController.pendingCount === 0, current: appController.modelCount > 0 && appController.readiness >= 67 && appController.pendingCount > 0 },
                                { title: qsTr("执行预检"), done: false, current: appController.modelCount > 0 && appController.pendingCount === 0 }
                            ]
                            delegate: RowLayout {
                                Layout.fillWidth: true
                                spacing: 8
                                Rectangle {
                                    width: 43
                                    height: 43
                                    radius: 22
                                    color: modelData.done ? window.green
                                          : (modelData.current ? window.teal : "#edf1f5")
                                    border.color: modelData.current ? "#7dd8d0" : "transparent"
                                    border.width: modelData.current ? 3 : 0

                                    AppIcon {
                                        visible: modelData.done
                                        name: "check"
                                        size: 20
                                        color: "white"
                                        anchors.centerIn: parent
                                    }

                                    Text {
                                        visible: !modelData.done
                                        anchors.centerIn: parent
                                        text: (index + 1).toString()
                                        color: modelData.current ? "white" : "#8390a3"
                                        font.pixelSize: 16
                                        font.weight: Font.Bold
                                    }
                                }
                                Column {
                                    spacing: 2
                                    Text {
                                        text: (index + 1) + ". " + modelData.title
                                        color: window.ink
                                        font.pixelSize: 14
                                        font.weight: Font.DemiBold
                                    }
                                    Text {
                                        text: modelData.done ? qsTr("已完成")
                                             : (modelData.current ? qsTr("进行中") : qsTr("待开始"))
                                        color: modelData.done ? window.green
                                             : (modelData.current ? window.teal : window.secondaryInk)
                                        font.pixelSize: 12
                                    }
                                }
                                Rectangle {
                                    visible: index < 3
                                    Layout.fillWidth: true
                                    height: 2
                                    color: modelData.done ? window.green : window.line
                                }
                            }
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.max(270, modelListColumn.implicitHeight + 54)
                    spacing: 16

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.minimumWidth: 610
                        radius: 9
                        color: window.panel
                        border.color: window.line

                        ColumnLayout {
                            id: modelListColumn
                            anchors.fill: parent
                            anchors.margins: 18
                            spacing: 9

                            RowLayout {
                                Layout.fillWidth: true
                                Text {
                                    text: qsTr("型号准备情况")
                                    color: window.ink
                                    font.pixelSize: 18
                                    font.weight: Font.Bold
                                }
                                Item { Layout.fillWidth: true }
                                AppButton {
                                    text: qsTr("＋ 添加型号")
                                    implicitWidth: 104
                                    implicitHeight: 34
                                    onClicked: {
                                        appController.addModelInQml()
                                        configurationPopup.open()
                                    }
                                    contentItem: Text {
                                        text: parent.text
                                        color: window.tealDark
                                        font.pixelSize: 12
                                        font.weight: Font.DemiBold
                                        horizontalAlignment: Text.AlignHCenter
                                        verticalAlignment: Text.AlignVCenter
                                    }
                                    background: Rectangle {
                                        radius: 5
                                        color: parent.hovered ? window.tealPale : "white"
                                        border.color: "#78cfc7"
                                    }
                                }
                            }
                            Text {
                                text: qsTr("检查各型号的模型包、对象代码和编译状态")
                                color: window.secondaryInk
                                font.pixelSize: 12
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 35
                                implicitHeight: 35
                                height: 35
                                radius: 4
                                color: "#f4f7fa"
                                Row {
                                    anchors.fill: parent
                                    anchors.leftMargin: 14
                                    Text { width: parent.width * 0.24; anchors.verticalCenter: parent.verticalCenter; text: qsTr("型号"); color: window.secondaryInk; font.pixelSize: 12 }
                                    Text { width: parent.width * 0.20; anchors.verticalCenter: parent.verticalCenter; text: qsTr("模型包"); color: window.secondaryInk; font.pixelSize: 12 }
                                    Text { width: parent.width * 0.20; anchors.verticalCenter: parent.verticalCenter; text: qsTr("对象代码"); color: window.secondaryInk; font.pixelSize: 12 }
                                    Text { width: parent.width * 0.20; anchors.verticalCenter: parent.verticalCenter; text: qsTr("编译"); color: window.secondaryInk; font.pixelSize: 12 }
                                    Text { anchors.verticalCenter: parent.verticalCenter; text: qsTr("操作"); color: window.secondaryInk; font.pixelSize: 12 }
                                }
                            }

                            Rectangle {
                                visible: appController.modelCount === 0
                                Layout.fillWidth: true
                                Layout.preferredHeight: 140
                                color: "transparent"
                                ColumnLayout {
                                    anchors.centerIn: parent
                                    spacing: 8
                                    AppIcon {
                                        name: "code"
                                        size: 28
                                        color: "#94a3b8"
                                        Layout.alignment: Qt.AlignHCenter
                                    }
                                    Text {
                                        text: qsTr("尚未添加被测型号")
                                        color: window.ink
                                        font.pixelSize: 15
                                        font.weight: Font.DemiBold
                                        Layout.alignment: Qt.AlignHCenter
                                    }
                                    Text {
                                        text: qsTr("点击右上角“＋ 添加型号”导入模型包，系统将自动校验规范并生成测试工程")
                                        color: window.secondaryInk
                                        font.pixelSize: 13
                                        Layout.alignment: Qt.AlignHCenter
                                    }
                                }
                            }

                            Repeater {
                                model: appController.models
                                delegate: Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 48
                                    implicitHeight: 48
                                    height: 48
                                    radius: 6
                                    color: modelData.compiled ? "#f0faf5" : window.amberPale
                                    border.color: modelData.compiled ? "#d5efe1" : "#f3dfb7"

                                    Row {
                                        anchors.fill: parent
                                        anchors.leftMargin: 14
                                        Text {
                                            width: parent.width * 0.24
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: modelData.name
                                            color: window.ink
                                            font.pixelSize: 13
                                            font.weight: Font.DemiBold
                                            elide: Text.ElideRight
                                        }
                                        Text {
                                            width: parent.width * 0.20
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: (modelData.packageReady ? "●  " : "○  ") + modelData.packageText
                                            color: modelData.packageReady ? window.green : window.amber
                                            font.pixelSize: 12
                                        }
                                        Text {
                                            width: parent.width * 0.20
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: (modelData.userMainReady ? "●  " : "○  ") + modelData.userMainText
                                            color: modelData.userMainReady ? window.green : window.amber
                                            font.pixelSize: 12
                                        }
                                        Text {
                                            width: parent.width * 0.20
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: (modelData.compiled ? "●  " : "!  ") + modelData.compileText
                                            color: modelData.compiled ? window.green : window.amber
                                            font.pixelSize: 12
                                        }
                                        AppButton {
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: 72
                                            height: 30
                                            text: modelData.compiled ? qsTr("查看") : qsTr("打开")
                                            onClicked: window.openConfiguration(modelData.index)
                                            contentItem: Text {
                                                text: parent.text
                                                color: window.tealDark
                                                font.pixelSize: 12
                                                font.weight: Font.DemiBold
                                                horizontalAlignment: Text.AlignHCenter
                                                verticalAlignment: Text.AlignVCenter
                                            }
                                            background: Rectangle {
                                                radius: 5
                                                color: parent.hovered ? window.tealPale : "white"
                                                border.color: "#75c8c1"
                                            }
                                        }
                                    }
                                }
                            }
                            Item { Layout.fillHeight: true }
                        }
                    }

                    Rectangle {
                        Layout.preferredWidth: window.width < 1400 ? 340 : 410
                        Layout.fillHeight: true
                        radius: 9
                        color: window.panel
                        border.color: window.line

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 20
                            spacing: 12
                            Text {
                                text: qsTr("下一步操作")
                                color: window.ink
                                font.pixelSize: 18
                                font.weight: Font.Bold
                            }
                            Rectangle {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                radius: 7
                                color: appController.pendingCount > 0 ? "#f7fbfd" : window.greenPale
                                border.color: appController.pendingCount > 0 ? "#d9e7ef" : "#c8ead9"
                                ColumnLayout {
                                    anchors.fill: parent
                                    anchors.margins: 18
                                    spacing: 10
                                    Text {
                                        Layout.fillWidth: true
                                        text: appController.nextActionTitle
                                        wrapMode: Text.WordWrap
                                        color: window.ink
                                        font.pixelSize: 17
                                        font.weight: Font.Bold
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        text: appController.nextActionDetail
                                        wrapMode: Text.WordWrap
                                        color: window.secondaryInk
                                        font.pixelSize: 13
                                        lineHeight: 1.35
                                    }
                                    Item { Layout.fillHeight: true }
                                    AppButton {
                                        Layout.fillWidth: true
                                        implicitHeight: 48
                                        text: appController.modelCount === 0 ? qsTr("＋ 添加型号")
                                              : (appController.pendingCount > 0 ? qsTr("编译待处理型号")
                                                                                 : qsTr("开始一键预检"))
                                        onClicked: window.openPrimaryAction()
                                        contentItem: Text {
                                            text: parent.text
                                            color: "white"
                                            font.pixelSize: 14
                                            font.weight: Font.Bold
                                            horizontalAlignment: Text.AlignHCenter
                                            verticalAlignment: Text.AlignVCenter
                                        }
                                        background: Rectangle {
                                            radius: 6
                                            color: parent.pressed ? window.tealDark
                                                                  : (parent.hovered ? "#10a89b" : window.teal)
                                        }
                                    }
                                    CheckBox {
                                        id: returnAfterCompileBox
                                        visible: appController.pendingCount > 0
                                        text: qsTr("编译成功后返回此页开始预检")
                                        font.pixelSize: 12
                                    }
                                }
                            }
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: checkItemGrid.implicitHeight + 108
                    radius: 9
                    color: window.panel
                    border.color: window.line

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 18
                        spacing: 10
                        RowLayout {
                            Layout.fillWidth: true
                            Text {
                                text: qsTr("本次将执行 12 项检查")
                                color: window.ink
                                font.pixelSize: 18
                                font.weight: Font.Bold
                            }
                            Item { Layout.fillWidth: true }
                            Text {
                                text: qsTr("◷  预计耗时约 2 分钟")
                                color: window.secondaryInk
                                font.pixelSize: 13
                            }
                        }
                        Text {
                            text: qsTr("对模型的集成完整性、依赖、性能与稳定性进行全面验证")
                            color: window.secondaryInk
                            font.pixelSize: 12
                        }
                        GridLayout {
                            id: checkItemGrid
                            Layout.fillWidth: true
                            columns: window.width < 1400 ? 3 : 4
                            columnSpacing: 9
                            rowSpacing: 9
                            Repeater {
                                model: [qsTr("Release/Debug 产物"), qsTr("头文件规范"), qsTr("跨型号头文件冲突"),
                                        qsTr("LIB 库文件"), qsTr("DLL 依赖"), qsTr("DLL 接口与加载"),
                                        qsTr("UserMain 性能"), qsTr("内存泄漏监测"), qsTr("运行轨迹检查"),
                                        qsTr("多型号并行"), qsTr("多线程稳定性"), qsTr("单线程多对象")]
                                delegate: Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 40
                                    implicitHeight: 40
                                    height: 40
                                    radius: 6
                                    color: "#f4f8fa"
                                    border.color: "#dde8ee"
                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 11
                                        anchors.rightMargin: 10
                                        spacing: 8
                                        Rectangle {
                                            width: 6
                                            height: 6
                                            radius: 3
                                            color: window.teal
                                            Layout.alignment: Qt.AlignVCenter
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData
                                            color: window.ink
                                            font.pixelSize: 12
                                            elide: Text.ElideRight
                                            verticalAlignment: Text.AlignVCenter
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: 50
                    implicitHeight: 50
                    Layout.preferredHeight: 50
                    radius: 8
                    color: window.panel
                    border.color: window.line
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 18
                        anchors.rightMargin: 18
                        spacing: 12
                        AppIcon {
                            name: "report"
                            size: 18
                            color: window.secondaryInk
                            Layout.alignment: Qt.AlignVCenter
                        }
                        Text {
                            text: appController.logCount > 0
                                  ? qsTr("运行日志（共 %1 条记录）").arg(appController.logCount)
                                  : qsTr("运行日志（点击展开控制台）")
                            color: window.ink
                            font.pixelSize: 14
                            font.weight: Font.DemiBold
                            Layout.alignment: Qt.AlignVCenter
                        }
                        Item { Layout.fillWidth: true }
                        Text {
                            text: qsTr("查看实时输出 ↗")
                            color: window.teal
                            font.pixelSize: 13
                            font.weight: Font.Medium
                            Layout.alignment: Qt.AlignVCenter
                        }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: logPopup.open()
                    }
                }
            }
        }
    }

    SettingsPopup { id: settingsPopup; window: window }
    SpecialtyPopup { id: specialtyPopup; window: window }
    ConfigurationPopup { id: configurationPopup; window: window }
    MultiObjectPopup { id: multiObjectPopup; window: window }
    ResultsPopup { id: resultsPopup; window: window }
    ReportCenterPopup { id: reportCenterPopup; window: window }
    SessionRestorePopup { id: sessionRestorePopup; window: window }
    LogPopup { id: logPopup; window: window }

    BusyOverlay {
        id: busyOverlay
        active: appController.precheckRunning || appController.compileBusy
                || appController.specialtyBusy || appController.multiObjectBusy
        title: appController.precheckRunning ? qsTr("正在执行一键预检")
               : (appController.compileBusy ? qsTr("正在编译对象代码")
                  : (appController.multiObjectBusy ? qsTr("正在执行多对象测试")
                     : qsTr("正在执行专项测试")))
        detail: appController.precheckRunning
                ? (appController.precheckProgress.length > 0
                   ? appController.precheckProgress : qsTr("正在准备检查环境…"))
                : (appController.compileBusy
                   ? (appController.configurationMessage.length > 0
                      ? appController.configurationMessage : qsTr("正在调用 MSVC 编译…"))
                   : (appController.multiObjectBusy
                      ? (appController.multiObjectMessage.length > 0
                         ? appController.multiObjectMessage : qsTr("正在准备多对象测试…"))
                      : (appController.specialtyMessage.length > 0
                         ? appController.specialtyMessage : qsTr("正在准备专项测试…"))))
        hint: appController.precheckRunning
              ? qsTr("预检期间请勿关闭程序")
              : qsTr("执行期间请勿关闭程序；若长时间无响应，可能是被测模型内部阻塞")
        logLine: appController.lastLogLine
        progress: appController.compileBusy || appController.precheckRunning
                  ? appController.busyProgress : -1
        cancellable: appController.precheckRunning || appController.compileBusy || appController.specialtyBusy
        cancelling: appController.precheckCancelling
        onCancelRequested: appController.cancelCurrentTask()
    }

    Connections {
        target: appController
        onPrecheckFinished: {
            configurationPopup.close()
            if (appController.precheckError.length > 0)
                logPopup.open()
            else
                resultsPopup.open()
        }
        // 「编译成功后返回此页开始预检」：勾选后编译完成且全部型号就绪时自动回到首页，
        // 并且只生效一次——用完立即取消勾选，需要再控制时重新勾选。
        onCompileStateChanged: {
            if (appController.compileBusy || !returnAfterCompileBox.checked)
                return
            if (appController.pendingCount > 0)
                return
            returnAfterCompileBox.checked = false
            configurationPopup.close()
        }
    }

    Component.onCompleted: {
        if (appController.restorePending)
            Qt.callLater(function() { sessionRestorePopup.open() })
    }
}
