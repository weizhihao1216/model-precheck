import QtQuick 2.14
import QtQuick.Controls 2.14
import QtQuick.Layouts 1.14
import QtCharts 2.3
import "NumberFormat.js" as NumberFormat

Popup {
    id: resultsPopup
    property var window: null
    function openStaticCheck() { staticCheckPopup.open() }
    function openPerformanceDetail(modelName, detail, mode) {
        performanceDetailPopup.modelName = modelName
        performanceDetailPopup.detail = detail
        performanceDetailPopup.mode = mode
        performanceDetailPopup.open()
    }
    function openConcurrencyDetail(detail) {
        concurrencyDetailPopup.detail = detail
        concurrencyDetailPopup.open()
    }
    property string resultFilter: qsTr("全部")
    // 当前展开的检查项目名称（手风琴：同时只展开一项）
    property string expandedResultName: ""
    // 展开区按条目类型分发：报告类条目只看自己的报告，其余条目看型号级明细。
    function isReportItem(name) {
        return showsHeaderConflict(name) || showsConcurrency(name) || showsMultiObject(name)
    }
    function showsHeaderConflict(name) {
        return name === qsTr("跨型号头文件冲突")
    }
    function showsConcurrency(name) {
        return name === qsTr("多型号并行") || name === qsTr("多线程稳定性")
    }
    function showsMultiObject(name) {
        return name === qsTr("单线程多对象")
    }
    function concurrencyReportsFor(name) {
        var all = appController.resultConcurrency
        var out = []
        var wantMultiModel = (name === qsTr("多型号并行"))
        for (var i = 0; i < all.length; ++i) {
            var title = String(all[i].title || "")
            var isMultiModel = title.indexOf(qsTr("多型号")) >= 0
            if (isMultiModel === wantMultiModel)
                out.push(all[i])
        }
        return out
    }
    function filteredResultItems() {
        if (!appController.hasResult)
            return []
        if (resultFilter === qsTr("全部"))
            return appController.resultItems
        var filtered = []
        for (var i = 0; i < appController.resultItems.length; ++i) {
            var item = appController.resultItems[i]
            if (resultFilter === qsTr("未测/跳过")) {
                if (item.state !== qsTr("通过") && item.state !== qsTr("警告")
                        && item.state !== qsTr("未通过"))
                    filtered.push(item)
            } else if (item.state === resultFilter) {
                filtered.push(item)
            }
        }
        return filtered
    }
    x: window.navSidebarWidth
    y: 0
    width: window.width - x
    height: window.height - window.header.height
    padding: 0
    modal: false
    focus: true
    closePolicy: Popup.NoAutoClose
    background: Rectangle { color: "#f4f7fa" }
    onOpened: {
        window.closeOtherPages(resultsPopup)
    }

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
                    onClicked: resultsPopup.close()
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
                        text: qsTr("检查结果")
                        color: window.ink
                        font.pixelSize: 21
                        font.weight: Font.Bold
                    }
                    Text {
                        text: appController.hasResult
                              ? qsTr("最近一次预检：%1").arg(appController.resultTimestamp)
                              : qsTr("尚未执行一键预检")
                        color: window.secondaryInk
                        font.pixelSize: 12
                    }
                }
                Item { Layout.fillWidth: true }
                AppButton {
                    text: qsTr("报告中心")
                    implicitWidth: 118
                    implicitHeight: 36
                    enabled: appController.hasResult
                    onClicked: window.openReportCenter()
                    contentItem: Text {
                        text: parent.text
                        color: window.tealDark
                        opacity: parent.enabled ? 1 : 0.5
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                    background: Rectangle {
                        radius: 6
                        color: parent.hovered ? window.tealPale : "white"
                        border.color: "#78cfc7"
                    }
                }
            }
        }

        Flickable {
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: width
            contentHeight: resultContent.implicitHeight + 42
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar { }

            ColumnLayout {
                id: resultContent
                width: parent.width - 32
                x: 16
                y: 14
                spacing: 10

                Rectangle {
                    visible: !appController.hasResult
                    Layout.fillWidth: true
                    Layout.preferredHeight: 360
                    radius: 10
                    color: "white"
                    border.color: window.line
                    ColumnLayout {
                        anchors.centerIn: parent
                        width: Math.min(460, parent.width - 60)
                        spacing: 14
                        Rectangle {
                            Layout.alignment: Qt.AlignHCenter
                            width: 70
                            height: 70
                            radius: 35
                            color: window.tealPale
                            AppIcon {
                                name: "check"
                                size: 36
                                color: window.teal
                                anchors.centerIn: parent
                            }
                        }
                        Text {
                            Layout.fillWidth: true
                            text: qsTr("还没有预检结果")
                            color: window.ink
                            font.pixelSize: 22
                            font.weight: Font.Bold
                            horizontalAlignment: Text.AlignHCenter
                        }
                        Text {
                            Layout.fillWidth: true
                            text: appController.pendingCount === 0 && appController.modelCount > 0
                                  ? qsTr("所有型号均已完成编译，可以立即执行一键预检。")
                                  : qsTr("请先完成型号配置和编译，再执行一键预检。")
                            color: window.secondaryInk
                            font.pixelSize: 13
                            wrapMode: Text.WordWrap
                            horizontalAlignment: Text.AlignHCenter
                        }
                        AppButton {
                            Layout.alignment: Qt.AlignHCenter
                            implicitWidth: 170
                            implicitHeight: 44
                            text: appController.pendingCount === 0 && appController.modelCount > 0
                                  ? qsTr("▶  开始一键预检") : qsTr("前往型号配置")
                            onClicked: {
                                if (appController.pendingCount === 0 && appController.modelCount > 0)
                                    appController.runPrecheck()
                                else {
                                    resultsPopup.close()
                                    window.openConfiguration(appController.selectedModelIndex)
                                }
                            }
                            contentItem: Text {
                                text: parent.text
                                color: "white"
                                font.pixelSize: 13
                                font.weight: Font.Bold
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

                Rectangle {
                    visible: appController.hasResult
                    Layout.fillWidth: true
                    Layout.preferredHeight: 88
                    radius: 10
                    color: appController.resultOverallPass ? window.greenPale : "#fff8eb"
                    border.color: appController.resultOverallPass ? "#bee7d2" : "#f0d79f"
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 16
                        anchors.rightMargin: 16
                        spacing: 14
                        Rectangle {
                            width: 44
                            height: 44
                            radius: 22
                            color: appController.resultOverallPass ? window.green : window.amber
                            AppIcon {
                                visible: appController.resultOverallPass
                                name: "check"
                                size: 22
                                color: "white"
                                anchors.centerIn: parent
                            }
                            AppIcon {
                                visible: !appController.resultOverallPass
                                name: "alert"
                                size: 20
                                color: "white"
                                anchors.centerIn: parent
                            }
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 4
                            Text {
                                text: appController.resultOverallPass
                                      ? qsTr("预检通过，可以进入集成流程")
                                      : qsTr("预检完成，存在需要处理的项目")
                                color: window.ink
                                font.pixelSize: 17
                                font.weight: Font.Bold
                            }
                            Text {
                                text: qsTr("共检查 %1 项；通过 %2 项，警告 %3 项，未通过 %4 项。")
                                      .arg(appController.resultItems.length)
                                      .arg(appController.resultPassCount)
                                      .arg(appController.resultWarnCount)
                                      .arg(appController.resultFailCount)
                                color: window.secondaryInk
                                font.pixelSize: 11
                            }
                        }
                        AppButton {
                            text: qsTr("再次预检")
                            implicitWidth: 110
                            implicitHeight: 38
                            enabled: appController.pendingCount === 0
                            Layout.alignment: Qt.AlignVCenter | Qt.AlignRight
                            onClicked: appController.runPrecheck()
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
                                border.color: "#78cfc7"
                            }
                        }
                    }
                }

                RowLayout {
                    visible: appController.hasResult
                    Layout.fillWidth: true
                    Layout.fillHeight: false
                    Layout.minimumHeight: 58
                    Layout.preferredHeight: 58
                    Layout.maximumHeight: 58
                    spacing: 12
                    Repeater {
                        model: [
                            { label: qsTr("通过"), count: appController.resultPassCount, color: window.green, pale: window.greenPale },
                            { label: qsTr("警告"), count: appController.resultWarnCount, color: window.amber, pale: window.amberPale },
                            { label: qsTr("未通过"), count: appController.resultFailCount, color: window.red, pale: "#fff0f1" },
                            { label: qsTr("未测/跳过"), count: appController.resultPendingCount, color: "#78879b", pale: "#f0f3f6" }
                        ]
                        delegate: Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 58
                            radius: 8
                            color: modelData.pale
                            border.color: Qt.lighter(modelData.color, 1.55)
                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 14
                                anchors.rightMargin: 14
                                Text {
                                    text: modelData.count
                                    color: modelData.color
                                    font.pixelSize: 22
                                    font.weight: Font.Bold
                                }
                                Item { Layout.fillWidth: true }
                                Text {
                                    text: modelData.label
                                    color: window.secondaryInk
                                    font.pixelSize: 11
                                }
                            }
                        }
                    }
                }

                Text {
                    visible: appController.hasResult
                    text: qsTr("检查项目")
                    color: window.ink
                    font.pixelSize: 18
                    font.weight: Font.Bold
                }

                RowLayout {
                    visible: appController.hasResult
                    Layout.fillWidth: true
                    Layout.fillHeight: false
                    Layout.minimumHeight: 32
                    Layout.preferredHeight: 32
                    Layout.maximumHeight: 32
                    spacing: 7
                    Repeater {
                        model: [qsTr("全部"), qsTr("未通过"), qsTr("警告"), qsTr("通过"), qsTr("未测/跳过")]
                        delegate: AppButton {
                            text: modelData
                            implicitWidth: Math.max(66, compactFilterLabel.implicitWidth + 24)
                            implicitHeight: 30
                            onClicked: resultsPopup.resultFilter = modelData
                            contentItem: Text {
                                id: compactFilterLabel
                                text: parent.text
                                color: resultsPopup.resultFilter === parent.text ? "white" : window.secondaryInk
                                font.pixelSize: 12
                                font.weight: resultsPopup.resultFilter === parent.text ? Font.DemiBold : Font.Normal
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                            }
                            background: Rectangle {
                                radius: 15
                                color: resultsPopup.resultFilter === parent.text ? window.teal : "white"
                                border.color: resultsPopup.resultFilter === parent.text ? window.teal : window.line
                            }
                        }
                    }
                    Item { Layout.fillWidth: true }
                }

                Repeater {
                    model: resultsPopup.filteredResultItems()
                    delegate: Rectangle {
                        id: compactResultItemCard
                        readonly property bool expanded: resultsPopup.expandedResultName === modelData.name
                        readonly property color stateColor: modelData.state === "通过" ? window.green
                                                           : (modelData.state === "警告" ? window.amber
                                                              : (modelData.state === "未通过" ? window.red : "#78879b"))
                        Layout.fillWidth: true
                        Layout.preferredHeight: compactResultCardColumn.implicitHeight + 20
                        radius: 8
                        color: "white"
                        border.color: compactResultItemCard.expanded ? window.teal : window.line

                        ColumnLayout {
                            id: compactResultCardColumn
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 10
                            spacing: 8

                            RowLayout {
                                id: compactResultItemHeader
                                Layout.fillWidth: true
                                spacing: 10
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    Layout.alignment: Qt.AlignVCenter
                                    spacing: 4
                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 8
                                        Text {
                                            text: compactResultItemCard.expanded ? "▾" : "▸"
                                            color: compactResultItemCard.expanded
                                                   ? window.teal : window.secondaryInk
                                            font.pixelSize: 11
                                            Layout.alignment: Qt.AlignVCenter
                                        }
                                        Rectangle {
                                            width: 10
                                            height: 10
                                            radius: 5
                                            Layout.alignment: Qt.AlignVCenter
                                            color: compactResultItemCard.stateColor
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.name
                                            color: window.ink
                                            font.pixelSize: 14
                                            font.weight: Font.DemiBold
                                            elide: Text.ElideRight
                                        }
                                    }
                                    Text {
                                        Layout.leftMargin: 29
                                        Layout.fillWidth: true
                                        text: modelData.reason.length > 0 ? modelData.reason : qsTr("暂无详细说明")
                                        color: window.secondaryInk
                                        font.pixelSize: 12
                                        wrapMode: Text.WordWrap
                                    }
                                    Text {
                                        visible: modelData.state !== "通过"
                                        Layout.leftMargin: 29
                                        Layout.fillWidth: true
                                        text: qsTr("建议：") + modelData.suggestion
                                        color: window.tealDark
                                        font.pixelSize: 12
                                        wrapMode: Text.WordWrap
                                    }
                                }
                                Rectangle {
                                    implicitWidth: compactResultState.implicitWidth + 30
                                    implicitHeight: 36
                                    Layout.preferredWidth: implicitWidth
                                    Layout.preferredHeight: 36
                                    width: implicitWidth
                                    height: 36
                                    radius: 18
                                    color: Qt.lighter(compactResultItemCard.stateColor, 1.85)
                                    border.color: compactResultItemCard.stateColor
                                    Layout.alignment: Qt.AlignVCenter
                                    Text {
                                        id: compactResultState
                                        anchors.centerIn: parent
                                        text: modelData.state
                                        color: compactResultItemCard.stateColor
                                        font.pixelSize: 13
                                        font.weight: Font.Bold
                                    }
                                }
                            }

                            Loader {
                                id: compactModelDetailLoader
                                Layout.fillWidth: true
                                Layout.preferredHeight: active && item ? item.implicitHeight : 0
                                active: compactResultItemCard.expanded
                                visible: active
                                sourceComponent: resultsPopup.isReportItem(modelData.name)
                                                 ? reportDetailSection : modelDetailSection
                            }
                        }

                        MouseArea {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            height: compactResultItemHeader.height + 12
                            cursorShape: Qt.PointingHandCursor
                            onClicked: resultsPopup.expandedResultName =
                                compactResultItemCard.expanded ? "" : modelData.name
                        }
                    }
                }

                // 型号级详情：作为可复用组件，由「检查项目」条目展开时实例化。
                Component {
                    id: modelDetailSection
                    ColumnLayout {
                        spacing: 8
                Repeater {
                    model: appController.resultModels
                    delegate: Rectangle {
                        id: modelResultCard
                        property bool expanded: true
                        property string resultModelName: modelData.name
                        // 当前展开条目：只显示与该条目相关的数据
                        readonly property string itemName: resultsPopup.expandedResultName
                        readonly property bool headerItem: itemName.indexOf(qsTr("头文件规范")) >= 0
                        readonly property bool libItem: itemName.indexOf(qsTr("LIB")) >= 0
                        readonly property bool dllDepItem: itemName.indexOf(qsTr("DLL 文件")) >= 0
                        readonly property bool dllIfaceItem: itemName.indexOf(qsTr("DLL 接口")) >= 0
                        readonly property bool buildItem: itemName.indexOf(qsTr("Release")) >= 0
                        readonly property bool perfItem: itemName.indexOf(qsTr("性能")) >= 0
                        readonly property bool memoryItem: itemName.indexOf(qsTr("内存")) >= 0
                        readonly property bool trajectoryItem: itemName.indexOf(qsTr("轨迹")) >= 0
                        readonly property bool staticItem: headerItem || libItem
                                                           || dllDepItem || dllIfaceItem || buildItem
                        // 头文件 / LIB 条目下逐文件列出明细
                        readonly property var fileList: headerItem ? (modelData.headers || [])
                                                                  : (libItem ? (modelData.libraries || []) : [])
                        // 按 Release / Debug 分组
                        function filesWith(config) {
                            var out = []
                            for (var i = 0; i < fileList.length; ++i) {
                                if (String(fileList[i].configuration || "Release") === config)
                                    out.push(fileList[i])
                            }
                            return out
                        }
                        function dllsWith(config) {
                            var all = modelData.dlls || []
                            var out = []
                            for (var i = 0; i < all.length; ++i) {
                                if (String(all[i].configuration || "Release") === config)
                                    out.push(all[i])
                            }
                            return out
                        }
                        // 同一构建配置只在首行显示分组标题（Release / Debug）
                        function dllGroupLabel(idx) {
                            var all = modelData.dlls || []
                            if (idx < 0 || idx >= all.length)
                                return ""
                            var config = String(all[idx].configuration || "Release")
                            if (idx === 0 || String(all[idx - 1].configuration || "Release") !== config)
                                return config
                            return ""
                        }
                        Layout.fillWidth: true
                        Layout.preferredHeight: modelResultColumn.implicitHeight + 16
                        radius: 9
                        color: "white"
                        border.color: window.line
                        ColumnLayout {
                            id: modelResultColumn
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 8
                            spacing: 6
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 10
                                Rectangle {
                                    width: 30
                                    height: 30
                                    radius: 15
                                    color: modelData.overallPass ? window.greenPale : window.amberPale
                                    AppIcon {
                                        visible: modelData.overallPass
                                        name: "check"
                                        size: 16
                                        color: window.green
                                        anchors.centerIn: parent
                                    }
                                    AppIcon {
                                        visible: !modelData.overallPass
                                        name: "alert"
                                        size: 16
                                        color: window.amber
                                        anchors.centerIn: parent
                                    }
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 2
                                    Text {
                                        text: modelData.name
                                        color: window.ink
                                        font.pixelSize: 14
                                        font.weight: Font.DemiBold
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        text: modelData.packageDir
                                        color: window.secondaryInk
                                        font.pixelSize: 12
                                        elide: Text.ElideMiddle
                                    }
                                }
                                AppButton {
                                    text: qsTr("静态明细")
                                    implicitWidth: 78
                                    implicitHeight: 30
                                    visible: modelResultCard.headerItem || modelResultCard.libItem
                                             || modelResultCard.buildItem
                                    enabled: (modelData.headers && modelData.headers.length > 0)
                                             || (modelData.libraries && modelData.libraries.length > 0)
                                    onClicked: {
                                        staticModelDetailPopup.detail = modelData
                                        staticModelDetailPopup.open()
                                    }
                                }
                                AppButton {
                                    text: modelResultCard.expanded ? qsTr("收起") : qsTr("展开详情")
                                    implicitWidth: 82
                                    implicitHeight: 30
                                    onClicked: modelResultCard.expanded = !modelResultCard.expanded
                                }
                            }

                            Flow {
                                Layout.fillWidth: true
                                visible: modelResultCard.headerItem || modelResultCard.libItem
                                         || modelResultCard.dllDepItem || modelResultCard.dllIfaceItem
                                spacing: 7
                                Repeater {
                                    model: modelResultCard.headerItem
                                           ? [{ label: qsTr("头文件"), passed: modelData.passedHeaderCount, total: modelData.headerCount }]
                                           : (modelResultCard.libItem
                                              ? [{ label: "LIB", passed: modelData.passedLibCount, total: modelData.libCount }]
                                              : [{ label: "DLL", passed: modelData.passedDllCount, total: modelData.dllCount }])
                                    delegate: Rectangle {
                                        width: resultCountText.implicitWidth + 20
                                        height: 26
                                        radius: 13
                                        color: modelData.passed === modelData.total ? window.greenPale : window.amberPale
                                        Text {
                                            id: resultCountText
                                            anchors.centerIn: parent
                                            text: modelData.label + "  " + modelData.passed + "/" + modelData.total
                                            color: modelData.passed === modelData.total ? window.green : window.amber
                                            font.pixelSize: 12
                                            font.weight: Font.DemiBold
                                        }
                                    }
                                }
                            }

                            // 包内文件明细行（头文件 / LIB 共用）
                            Component {
                                id: packageFileRow
                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 34
                                    radius: 5
                                    color: "#f8fafc"
                                    border.color: window.line
                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 10
                                        spacing: 8
                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.name
                                            color: window.ink
                                            font.pixelSize: 11
                                            elide: Text.ElideMiddle
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            text: (modelData.messages && modelData.messages.length > 0)
                                                  ? modelData.messages.join("；") : ""
                                            color: window.secondaryInk
                                            font.pixelSize: 12
                                            elide: Text.ElideRight
                                        }
                                        Rectangle {
                                            visible: modelData.configuration !== undefined
                                            implicitWidth: fileConfigText.implicitWidth + 14
                                            implicitHeight: 20
                                            radius: 10
                                            color: String(modelData.configuration) === "Debug"
                                                   ? window.amberPale : window.tealPale
                                            Text {
                                                id: fileConfigText
                                                anchors.centerIn: parent
                                                text: String(modelData.configuration)
                                                color: String(modelData.configuration) === "Debug"
                                                       ? window.amber : window.tealDark
                                                font.pixelSize: 12
                                                font.weight: Font.DemiBold
                                            }
                                        }
                                        Rectangle {
                                            implicitWidth: fileStateText.implicitWidth + 16
                                            implicitHeight: 20
                                            radius: 10
                                            color: modelData.pass ? window.greenPale : window.redPale
                                            Text {
                                                id: fileStateText
                                                anchors.centerIn: parent
                                                text: modelData.pass ? qsTr("通过") : qsTr("未通过")
                                                color: modelData.pass ? window.green : window.red
                                                font.pixelSize: 12
                                                font.weight: Font.DemiBold
                                            }
                                        }
                                    }
                                }
                            }

                            // 头文件条目：逐头文件明细
                            ColumnLayout {
                                Layout.fillWidth: true
                                visible: modelResultCard.expanded && modelResultCard.headerItem
                                         && modelResultCard.fileList.length > 0
                                spacing: 4
                                Repeater {
                                    model: modelResultCard.fileList
                                    delegate: packageFileRow
                                }
                            }

                            // LIB 条目：Release / Debug 分开列出
                            ColumnLayout {
                                Layout.fillWidth: true
                                visible: modelResultCard.expanded && modelResultCard.libItem
                                         && modelResultCard.fileList.length > 0
                                spacing: 4
                                Text {
                                    visible: modelResultCard.filesWith("Release").length > 0
                                    text: qsTr("Release（%1）")
                                          .arg(modelResultCard.filesWith("Release").length)
                                    color: window.ink
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                }
                                Repeater {
                                    model: modelResultCard.filesWith("Release")
                                    delegate: packageFileRow
                                }
                                Text {
                                    visible: modelResultCard.filesWith("Debug").length > 0
                                    text: qsTr("Debug（%1）")
                                          .arg(modelResultCard.filesWith("Debug").length)
                                    color: window.ink
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                }
                                Repeater {
                                    model: modelResultCard.filesWith("Debug")
                                    delegate: packageFileRow
                                }
                            }

                            GridLayout {
                                visible: modelResultCard.expanded && modelResultCard.buildItem
                                Layout.fillWidth: true
                                columns: resultsPopup.width < 1180 ? 1 : 2
                                rowSpacing: 10
                                columnSpacing: 10
                                Rectangle {
                                    Layout.fillWidth: true
                                    implicitHeight: 46
                                    radius: 6
                                    color: modelData.releaseBuildOk ? window.greenPale : window.amberPale
                                    ColumnLayout {
                                        anchors.fill: parent
                                        anchors.margins: 6
                                        spacing: 2
                                        Text {
                                            text: qsTr("Release · ") + (modelData.releaseBuildOk ? qsTr("可集成") : qsTr("需处理"))
                                            color: modelData.releaseBuildOk ? window.green : window.amber
                                            font.pixelSize: 11
                                            font.weight: Font.DemiBold
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.releaseSummary
                                            color: window.secondaryInk
                                            font.pixelSize: 12
                                            elide: Text.ElideRight
                                        }
                                    }
                                }
                                Rectangle {
                                    Layout.fillWidth: true
                                    implicitHeight: 46
                                    radius: 6
                                    color: modelData.debugBuildOk ? window.greenPale : window.amberPale
                                    ColumnLayout {
                                        anchors.fill: parent
                                        anchors.margins: 6
                                        spacing: 2
                                        Text {
                                            text: qsTr("Debug · ") + (modelData.debugBuildOk ? qsTr("可编译") : qsTr("不可用"))
                                            color: modelData.debugBuildOk ? window.green : window.amber
                                            font.pixelSize: 11
                                            font.weight: Font.DemiBold
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.debugSummary
                                            color: window.secondaryInk
                                            font.pixelSize: 12
                                            elide: Text.ElideRight
                                        }
                                    }
                                }
                            }

                            ColumnLayout {
                                visible: modelResultCard.expanded
                                         && (modelResultCard.dllDepItem
                                             || modelResultCard.dllIfaceItem
                                             || modelResultCard.perfItem
                                             || modelResultCard.memoryItem
                                             || modelResultCard.trajectoryItem)
                                Layout.fillWidth: true
                                spacing: 5
                                Text {
                                    visible: modelData.dlls.length > 0
                                    text: qsTr("DLL 检查明细")
                                    color: window.secondaryInk
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                }
                                Repeater {
                                    model: modelData.dlls
                                    delegate: Rectangle {
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: dllGroupTitle.visible ? 86 : 66
                                        radius: 5
                                        color: "#f8fafc"
                                        border.color: window.line
                                        ColumnLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 10
                                            anchors.rightMargin: 10
                                            anchors.topMargin: 6
                                            anchors.bottomMargin: 6
                                            spacing: 3
                                            // Release / Debug 分组标题
                                            Text {
                                                id: dllGroupTitle
                                                Layout.fillWidth: true
                                                visible: text.length > 0
                                                text: modelResultCard.dllGroupLabel(index)
                                                color: text === "Debug" ? window.amber : window.tealDark
                                                font.pixelSize: 12
                                                font.weight: Font.DemiBold
                                            }
                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: 8
                                                Text {
                                                    Layout.fillWidth: true
                                                    text: modelData.name
                                                    color: window.ink
                                                    font.pixelSize: 11
                                                    font.weight: Font.DemiBold
                                                    elide: Text.ElideMiddle
                                                }
                                                Text {
                                                    visible: modelResultCard.dllIfaceItem
                                                             || modelResultCard.perfItem
                                                             || modelResultCard.memoryItem
                                                             || modelResultCard.trajectoryItem
                                                    text: modelData.configuration + " · " + modelData.architecture
                                                    color: window.secondaryInk
                                                    font.pixelSize: 12
                                                }
                                                Rectangle {
                                                    visible: modelResultCard.dllIfaceItem
                                                    implicitWidth: dllPeState.implicitWidth + 16
                                                    implicitHeight: 22
                                                    radius: 11
                                                    color: modelData.pePass ? window.greenPale : window.redPale
                                                    Text {
                                                        id: dllPeState
                                                        anchors.centerIn: parent
                                                        text: modelData.pePass ? qsTr("PE通过") : qsTr("PE失败")
                                                        color: modelData.pePass ? window.green : window.red
                                                        font.pixelSize: 12
                                                        font.weight: Font.DemiBold
                                                    }
                                                }
                                                Rectangle {
                                                    visible: modelResultCard.dllIfaceItem
                                                    implicitWidth: dllLoadState.implicitWidth + 16
                                                    implicitHeight: 22
                                                    radius: 11
                                                    color: modelData.configuration === "Debug" || modelData.loaded
                                                           ? window.greenPale : window.redPale
                                                    Text {
                                                        id: dllLoadState
                                                        anchors.centerIn: parent
                                                        text: modelData.configuration === "Debug"
                                                              ? qsTr("仅静态检查")
                                                              : (modelData.loaded ? qsTr("加载成功") : qsTr("加载失败"))
                                                        color: modelData.configuration === "Debug" || modelData.loaded
                                                               ? window.green : window.red
                                                        font.pixelSize: 12
                                                        font.weight: Font.DemiBold
                                                    }
                                                }
                                            }
                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: 8
                                                Text {
                                                    Layout.fillWidth: true
                                                    text: modelData.crt
                                                    color: window.secondaryInk
                                                    font.pixelSize: 12
                                                    elide: Text.ElideRight
                                                }
                                                AppButton {
                                                    visible: modelResultCard.dllDepItem
                                                             || modelResultCard.dllIfaceItem
                                                    text: qsTr("检查详情")
                                                    implicitWidth: 76
                                                    implicitHeight: 27
                                                    onClicked: {
                                                        dllDetailPopup.modelName = modelResultCard.resultModelName
                                                        dllDetailPopup.detail = modelData
                                                        dllDetailPopup.open()
                                                    }
                                                }
                                                AppButton {
                                                    visible: modelResultCard.perfItem
                                                             || modelResultCard.memoryItem
                                                             || modelResultCard.trajectoryItem
                                                    text: modelResultCard.trajectoryItem
                                                          ? qsTr("轨迹详情")
                                                          : (modelResultCard.memoryItem
                                                             ? qsTr("内存详情") : qsTr("性能详情"))
                                                    implicitWidth: 82
                                                    implicitHeight: 27
                                                    enabled: (modelData.perfSamples
                                                              && modelData.perfSamples.length > 0)
                                                             || (modelData.trajectory
                                                                 && modelData.trajectory.length > 0)
                                                    onClicked: {
                                                        performanceDetailPopup.modelName = modelResultCard.resultModelName
                                                        performanceDetailPopup.detail = modelData
                                                        performanceDetailPopup.mode = modelResultCard.trajectoryItem
                                                                                     ? "trajectory"
                                                                                     : (modelResultCard.memoryItem
                                                                                        ? "memory" : "performance")
                                                        performanceDetailPopup.open()
                                                    }
                                                }
                                                Item { Layout.fillWidth: true }
                                                Text {
                                                    visible: modelResultCard.trajectoryItem
                                                    text: qsTr("轨迹点 %1").arg(modelData.trajectory
                                                                               ? modelData.trajectory.length : 0)
                                                    color: window.secondaryInk
                                                    font.pixelSize: 12
                                                }
                                                Text {
                                                    visible: modelResultCard.perfItem || modelResultCard.memoryItem
                                                    text: qsTr("性能采样 %1").arg(modelData.perfSamples
                                                                                ? modelData.perfSamples.length : 0)
                                                    color: window.secondaryInk
                                                    font.pixelSize: 12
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
                }

                // 报告类条目（冲突 / 并发 / 多对象）的详情，由对应条目展开时实例化。
                Component {
                    id: reportDetailSection
                    ColumnLayout {
                        spacing: 8

                Text {
                    visible: resultsPopup.showsHeaderConflict(resultsPopup.expandedResultName)
                             && appController.resultHeaderConflicts.issues !== undefined
                    text: qsTr("头文件冲突分析")
                    color: window.ink
                    font.pixelSize: 18
                    font.weight: Font.Bold
                }

                Rectangle {
                    visible: resultsPopup.showsHeaderConflict(resultsPopup.expandedResultName)
                             && appController.resultHeaderConflicts.issues !== undefined
                    Layout.fillWidth: true
                    Layout.preferredHeight: 88
                    radius: 8
                    color: "white"
                    border.color: window.line
                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 10
                        spacing: 10
                        Rectangle {
                            width: 36
                            height: 36
                            radius: 18
                            color: appController.resultHeaderConflicts.overallPass
                                   ? window.greenPale : window.redPale
                            AppIcon {
                                visible: appController.resultHeaderConflicts.overallPass
                                name: "check"
                                size: 18
                                color: window.green
                                anchors.centerIn: parent
                            }
                            AppIcon {
                                visible: !appController.resultHeaderConflicts.overallPass
                                name: "alert"
                                size: 18
                                color: window.red
                                anchors.centerIn: parent
                            }
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 6
                            Text {
                                text: appController.resultHeaderConflicts.overallPass
                                      ? qsTr("未发现跨型号头文件冲突")
                                      : qsTr("发现需要处理的头文件冲突")
                                color: window.ink
                                font.pixelSize: 14
                                font.weight: Font.DemiBold
                            }
                            Flow {
                                Layout.fillWidth: true
                                spacing: 7
                                Repeater {
                                    model: [
                                        { label: qsTr("类型重名"), count: Number(appController.resultHeaderConflicts.duplicateTypeCount || 0) },
                                        { label: qsTr("ODR 冲突"), count: Number(appController.resultHeaderConflicts.odrConflictCount || 0) },
                                        { label: qsTr("命名空间风险"), count: Number(appController.resultHeaderConflicts.namespacePollutionCount || 0) }
                                    ]
                                    delegate: Rectangle {
                                        width: headerConflictCount.implicitWidth + 18
                                        height: 25
                                        radius: 12
                                        color: modelData.count === 0 ? window.greenPale : window.amberPale
                                        Text {
                                            id: headerConflictCount
                                            anchors.centerIn: parent
                                            text: modelData.label + "  " + modelData.count
                                            color: modelData.count === 0 ? window.green : window.amber
                                            font.pixelSize: 12
                                            font.weight: Font.DemiBold
                                        }
                                    }
                                }
                            }
                        }
                        AppButton {
                            text: qsTr("查看冲突")
                            implicitWidth: 88
                            implicitHeight: 32
                            enabled: appController.resultHeaderConflicts.issues
                                     && appController.resultHeaderConflicts.issues.length > 0
                            onClicked: headerConflictPopup.open()
                        }
                    }
                }

                Text {
                    visible: resultsPopup.showsConcurrency(resultsPopup.expandedResultName)
                             && appController.resultConcurrency.length > 0
                    text: qsTr("并发与稳定性")
                    color: window.ink
                    font.pixelSize: 18
                    font.weight: Font.Bold
                }

                GridLayout {
                    visible: resultsPopup.showsConcurrency(resultsPopup.expandedResultName)
                             && appController.resultConcurrency.length > 0
                    Layout.fillWidth: true
                    columns: resultsPopup.width < 1180 ? 1 : 2
                    rowSpacing: 10
                    columnSpacing: 10
                    Repeater {
                        model: resultsPopup.concurrencyReportsFor(resultsPopup.expandedResultName)
                        delegate: Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 120
                            radius: 8
                            color: "white"
                            border.color: window.line
                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: 9
                                spacing: 4
                                RowLayout {
                                    Layout.fillWidth: true
                                    Text {
                                        Layout.fillWidth: true
                                        text: modelData.title
                                        color: window.ink
                                        font.pixelSize: 14
                                        font.weight: Font.DemiBold
                                    }
                                    Rectangle {
                                        implicitWidth: concurrencyVerdict.implicitWidth + 18
                                        implicitHeight: 24
                                        radius: 12
                                        color: modelData.verdict === "PASS" ? window.greenPale
                                               : (modelData.verdict === "FAIL" ? window.redPale : window.amberPale)
                                        Text {
                                            id: concurrencyVerdict
                                            anchors.centerIn: parent
                                            text: modelData.verdict.length > 0 ? modelData.verdict : qsTr("未执行")
                                            color: modelData.verdict === "PASS" ? window.green
                                                   : (modelData.verdict === "FAIL" ? window.red : window.amber)
                                            font.pixelSize: 12
                                            font.weight: Font.Bold
                                        }
                                    }
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: modelData.description
                                    color: window.secondaryInk
                                    font.pixelSize: 12
                                    wrapMode: Text.WordWrap
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: modelData.summary.length > 0 ? modelData.summary : qsTr("本次未生成执行结果")
                                    color: window.ink
                                    font.pixelSize: 12
                                    elide: Text.ElideRight
                                }
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 12
                                    Text {
                                        Layout.fillWidth: true
                                        text: Number(modelData.dataRaceCount || 0) > 0
                                              ? qsTr("成功 %1 · 竞态 %2 · 异常 %3 · 返回失败 %4")
                                                    .arg(modelData.successCount)
                                                    .arg(modelData.dataRaceCount)
                                                    .arg(modelData.exceptionCount)
                                                    .arg(modelData.userFailCount)
                                              : qsTr("成功 %1 · 异常 %2 · 返回失败 %3")
                                                    .arg(modelData.successCount)
                                                    .arg(modelData.exceptionCount)
                                                    .arg(modelData.userFailCount)
                                        color: window.secondaryInk
                                        font.pixelSize: 12
                                    }
                                    AppButton {
                                        text: qsTr("线程明细")
                                        implicitWidth: 78
                                        implicitHeight: 28
                                        enabled: modelData.workers && modelData.workers.length > 0
                                        onClicked: {
                                            concurrencyDetailPopup.detail = modelData
                                            concurrencyDetailPopup.open()
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                Text {
                    visible: resultsPopup.showsMultiObject(resultsPopup.expandedResultName)
                             && appController.resultMultiObject.length > 0
                    text: qsTr("单线程多对象")
                    color: window.ink
                    font.pixelSize: 18
                    font.weight: Font.Bold
                }

                GridLayout {
                    visible: resultsPopup.showsMultiObject(resultsPopup.expandedResultName)
                             && appController.resultMultiObject.length > 0
                    Layout.fillWidth: true
                    columns: resultsPopup.width < 1180 ? 1 : 2
                    rowSpacing: 10
                    columnSpacing: 10
                    Repeater {
                        model: appController.resultMultiObject
                        delegate: Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 116
                            radius: 8
                            color: "white"
                            border.color: window.line
                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: 9
                                spacing: 4
                                RowLayout {
                                    Layout.fillWidth: true
                                    Text {
                                        Layout.fillWidth: true
                                        text: modelData.scope === "fleet"
                                              ? modelData.title : qsTr("型号：") + modelData.title
                                        color: window.ink
                                        font.pixelSize: 14
                                        font.weight: Font.DemiBold
                                        elide: Text.ElideRight
                                    }
                                    Rectangle {
                                        implicitWidth: multiObjectVerdict.implicitWidth + 18
                                        implicitHeight: 24
                                        radius: 12
                                        color: modelData.verdict === "PASS" ? window.greenPale
                                               : (modelData.verdict === "FAIL" ? window.redPale : window.amberPale)
                                        Text {
                                            id: multiObjectVerdict
                                            anchors.centerIn: parent
                                            text: modelData.verdict.length > 0 ? modelData.verdict : qsTr("未执行")
                                            color: modelData.verdict === "PASS" ? window.green
                                                   : (modelData.verdict === "FAIL" ? window.red : window.amber)
                                            font.pixelSize: 12
                                            font.weight: Font.Bold
                                        }
                                    }
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: modelData.summary.length > 0 ? modelData.summary
                                          : (!modelData.configured ? qsTr("尚未配置多对象代码")
                                             : qsTr("尚未执行多对象测试"))
                                    color: window.secondaryInk
                                    font.pixelSize: 12
                                    elide: Text.ElideRight
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: qsTr("型号 %1 · 对象 %2 · 完成 %3 · 干扰 %4 · 异常 %5")
                                          .arg(modelData.modelCount)
                                          .arg(modelData.objectCount)
                                          .arg(modelData.completedObjects)
                                          .arg(modelData.interferenceCount)
                                          .arg(modelData.exceptionCount)
                                    color: window.secondaryInk
                                    font.pixelSize: 12
                                }
                                RowLayout {
                                    Layout.fillWidth: true
                                    Text {
                                        Layout.fillWidth: true
                                        text: qsTr("最大偏差 %1 · 最大帧 %2 ms · 内存 %3 MB")
                                              .arg(NumberFormat.toCompact(modelData.maxDeviation || 0, 15))
                                              .arg(Number(modelData.maxFrameMs || 0).toFixed(3))
                                              .arg(Number(modelData.memoryDeltaMB || 0).toFixed(2))
                                        color: window.secondaryInk
                                        font.pixelSize: 12
                                        elide: Text.ElideRight
                                        MouseArea {
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            acceptedButtons: Qt.NoButton
                                            ToolTip.visible: containsMouse
                                            // 完整数值（普通小数）在悬停时显示
                                            ToolTip.text: qsTr("最大偏差 %1")
                                                .arg(NumberFormat.toPlain(modelData.maxDeviation || 0))
                                        }
                                    }
                                    AppButton {
                                        text: qsTr("对象明细")
                                        implicitWidth: 78
                                        implicitHeight: 28
                                        enabled: modelData.objects && modelData.objects.length > 0
                                        onClicked: {
                                            precheckMultiObjectDetailPopup.detail = modelData
                                            precheckMultiObjectDetailPopup.open()
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                    }
                }

                Text {
                    visible: false
                    text: qsTr("检查项目")
                    color: window.ink
                    font.pixelSize: 18
                    font.weight: Font.Bold
                }

                RowLayout {
                    visible: false
                    Layout.fillWidth: true
                    Layout.preferredHeight: 0
                    spacing: 8
                    Repeater {
                        model: [qsTr("全部"), qsTr("未通过"), qsTr("警告"), qsTr("通过"), qsTr("未测/跳过")]
                        delegate: AppButton {
                            text: modelData
                            implicitWidth: Math.max(70, filterLabel.implicitWidth + 26)
                            implicitHeight: 32
                            onClicked: resultsPopup.resultFilter = modelData
                            contentItem: Text {
                                id: filterLabel
                                text: parent.text
                                color: resultsPopup.resultFilter === parent.text ? "white" : window.secondaryInk
                                font.pixelSize: 11
                                font.weight: resultsPopup.resultFilter === parent.text ? Font.DemiBold : Font.Normal
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                            }
                            background: Rectangle {
                                radius: 16
                                color: resultsPopup.resultFilter === parent.text ? window.teal : "white"
                                border.color: resultsPopup.resultFilter === parent.text ? window.teal : window.line
                            }
                        }
                    }
                    Item { Layout.fillWidth: true }
                }

                Repeater {
                    model: []
                    delegate: Rectangle {
                        id: resultItemCard
                        Layout.fillWidth: true
                        Layout.preferredHeight: Math.max(110, resultItemColumn.implicitHeight + 20)
                        radius: 8
                        color: "white"
                        border.color: window.line
                        readonly property color stateColor: modelData.state === "通过" ? window.green
                                                           : (modelData.state === "警告" ? window.amber
                                                              : (modelData.state === "未通过" ? window.red
                                                                 : "#78879b"))
                        ColumnLayout {
                            id: resultItemColumn
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.leftMargin: 16
                            anchors.rightMargin: 16
                            anchors.topMargin: 10
                            anchors.bottomMargin: 10
                            spacing: 6
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 10
                                Rectangle {
                                    width: 10
                                    height: 10
                                    radius: 5
                                    color: resultItemCard.stateColor
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: modelData.name
                                    color: window.ink
                                    font.pixelSize: 14
                                    font.weight: Font.DemiBold
                                    wrapMode: Text.WordWrap
                                }
                                Rectangle {
                                    width: 72
                                    height: 28
                                    radius: 14
                                    color: Qt.lighter(resultItemCard.stateColor, 1.85)
                                    Text {
                                        anchors.centerIn: parent
                                        text: modelData.state
                                        color: resultItemCard.stateColor
                                        font.pixelSize: 11
                                        font.weight: Font.DemiBold
                                    }
                                }
                            }
                            Text {
                                Layout.leftMargin: 20
                                Layout.fillWidth: true
                                text: modelData.category + qsTr(" · 优先级：") + modelData.priority
                                color: window.secondaryInk
                                font.pixelSize: 12
                                wrapMode: Text.WordWrap
                            }
                            ColumnLayout {
                                id: resultDetailColumn
                                Layout.fillWidth: true
                                Layout.leftMargin: 20
                                spacing: 5
                                Text {
                                    id: resultReason
                                    Layout.fillWidth: true
                                    text: modelData.reason.length > 0 ? modelData.reason : qsTr("暂无详细说明")
                                    color: window.secondaryInk
                                    font.pixelSize: 12
                                    wrapMode: Text.WordWrap
                                }
                                Text {
                                    visible: modelData.consequence.length > 0 && modelData.state !== "通过"
                                    Layout.fillWidth: true
                                    text: qsTr("影响：") + modelData.consequence
                                    color: modelData.state === "未通过" ? window.red : window.amber
                                    font.pixelSize: 11
                                    wrapMode: Text.WordWrap
                                }
                                Text {
                                    visible: modelData.state !== "通过"
                                    Layout.fillWidth: true
                                    text: qsTr("建议：") + modelData.suggestion
                                    color: window.tealDark
                                    font.pixelSize: 12
                                    wrapMode: Text.WordWrap
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    Popup {
        id: staticModelDetailPopup
        parent: Overlay.overlay
        property var detail: ({ "headers": [], "libraries": [] })
        width: Math.min(window.width - (window.width < 1350 ? 40 : 100), 1080)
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
            clip: true
            PopupHeader {
                title: qsTr("模型包静态明细 · %1").arg(staticModelDetailPopup.detail.name || "")
                subtitle: staticModelDetailPopup.detail.packageDir || ""
                onCloseRequested: staticModelDetailPopup.close()
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: false
                Layout.minimumHeight: 62
                Layout.preferredHeight: 62
                Layout.maximumHeight: 62
                Layout.margins: 14
                radius: 7
                color: staticModelDetailPopup.detail.consistencyPass ? window.greenPale : window.amberPale
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    spacing: 12
                    Text {
                        text: qsTr("头文件 / DLL 接口一致性")
                        color: window.ink
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                    }
                    Text {
                        text: Number(staticModelDetailPopup.detail.consistencyRatio || 0).toFixed(1) + "%"
                        color: staticModelDetailPopup.detail.consistencyPass ? window.green : window.amber
                        font.pixelSize: 18
                        font.weight: Font.Bold
                    }
                    Item { Layout.fillWidth: true }
                    Text {
                        text: qsTr("仅声明未导出 %1 · 仅导出未声明 %2")
                              .arg((staticModelDetailPopup.detail.declaredOnly || []).length)
                              .arg((staticModelDetailPopup.detail.exportedOnly || []).length)
                        color: window.secondaryInk
                        font.pixelSize: 12
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.leftMargin: 14
                Layout.rightMargin: 14
                Layout.bottomMargin: 14
                spacing: 12
                Repeater {
                    model: [
                        { title: qsTr("头文件规范"), kind: "header" },
                        { title: qsTr("LIB 库检查"), kind: "library" }
                    ]
                    delegate: Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: 8
                        color: "white"
                        border.color: window.line
                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 11
                            spacing: 7
                            RowLayout {
                                Layout.fillWidth: true
                                Text {
                                    Layout.fillWidth: true
                                    text: modelData.title
                                    color: window.ink
                                    font.pixelSize: 14
                                    font.weight: Font.DemiBold
                                }
                                Text {
                                    text: qsTr("共 %1 项").arg(modelData.kind === "header"
                                          ? (staticModelDetailPopup.detail.headers || []).length
                                          : (staticModelDetailPopup.detail.libraries || []).length)
                                    color: window.secondaryInk
                                    font.pixelSize: 12
                                }
                            }
                            Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: window.line }
                            ListView {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                Layout.minimumHeight: 180
                                clip: true
                                spacing: 5
                                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                                model: modelData.kind === "header"
                                       ? (staticModelDetailPopup.detail.headers || [])
                                       : (staticModelDetailPopup.detail.libraries || [])
                                delegate: Rectangle {
                                    width: ListView.view.width
                                    height: 70
                                    radius: 6
                                    color: modelData.pass ? "#f8fafc" : window.redPale
                                    border.color: modelData.pass ? window.line : "#efb6ba"
                                    ColumnLayout {
                                        anchors.fill: parent
                                        anchors.margins: 8
                                        spacing: 4
                                        RowLayout {
                                            Layout.fillWidth: true
                                            Text {
                                                Layout.fillWidth: true
                                                text: modelData.name
                                                color: window.ink
                                                font.pixelSize: 12
                                                font.weight: Font.DemiBold
                                                elide: Text.ElideMiddle
                                                ToolTip.visible: staticFileMouse.containsMouse
                                                ToolTip.text: modelData.path
                                                MouseArea { id: staticFileMouse; anchors.fill: parent; hoverEnabled: true }
                                            }
                                            Text {
                                                text: modelData.pass ? qsTr("通过") : qsTr("需处理")
                                                color: modelData.pass ? window.green : window.red
                                                font.pixelSize: 12
                                                font.weight: Font.DemiBold
                                            }
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.encoding !== undefined
                                                  ? qsTr("编码 %1 · extern C %2 · 导出宏 %3 · 函数 %4")
                                                    .arg(modelData.encoding)
                                                    .arg(modelData.externC ? qsTr("有") : qsTr("无"))
                                                    .arg(modelData.declspec ? qsTr("有") : qsTr("无"))
                                                    .arg((modelData.functions || []).length)
                                                  : qsTr("%1 · %2 · 已识别符号 %3 · 缺失 %4")
                                                    .arg(modelData.architecture)
                                                    .arg(modelData.type)
                                                    .arg((modelData.foundSymbols || []).length)
                                                    .arg((modelData.missingSymbols || []).length)
                                            color: window.secondaryInk
                                            font.pixelSize: 12
                                            elide: Text.ElideRight
                                        }
                                        Text {
                                            visible: modelData.encoding === undefined
                                                     && (modelData.missingSymbols || []).length > 0
                                            Layout.fillWidth: true
                                            text: qsTr("缺失：") + (modelData.missingSymbols || []).join("、")
                                            color: window.red
                                            font.pixelSize: 12
                                            elide: Text.ElideRight
                                        }
                                    }
                                }
                                Text {
                                    anchors.centerIn: parent
                                    visible: (modelData.kind === "header"
                                              ? (staticModelDetailPopup.detail.headers || []).length
                                              : (staticModelDetailPopup.detail.libraries || []).length) === 0
                                    text: modelData.kind === "header" ? qsTr("未发现头文件") : qsTr("未发现 LIB 文件")
                                    color: window.secondaryInk
                                    font.pixelSize: 12
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    Popup {
        id: dllDetailPopup
        parent: Overlay.overlay
        property string modelName: ""
        property var detail: ({ "dependencies": [], "exportedSymbols": [] })
        width: Math.min(window.width - (window.width < 1350 ? 40 : 100), 1080)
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
                title: qsTr("DLL 检查详情 · %1").arg(dllDetailPopup.modelName)
                subtitle: (dllDetailPopup.detail.name || "") + " · "
                          + (dllDetailPopup.detail.configuration || "")
                badge: Component {
                    Rectangle {
                        implicitWidth: dllDetailState.implicitWidth + 22
                        implicitHeight: 28
                        radius: 14
                        color: dllDetailPopup.detail.pePass ? window.greenPale : window.redPale
                        Text {
                            id: dllDetailState
                            anchors.centerIn: parent
                            text: dllDetailPopup.detail.pePass ? qsTr("静态检查通过") : qsTr("需要处理")
                            color: dllDetailPopup.detail.pePass ? window.green : window.red
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                        }
                    }
                }
                onCloseRequested: dllDetailPopup.close()
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: false
                Layout.preferredHeight: 64
                Layout.minimumHeight: 64
                Layout.maximumHeight: 64
                Layout.margins: 14
                spacing: 9
                Repeater {
                    model: [
                        { label: qsTr("目标架构"), value: dllDetailPopup.detail.architecture || qsTr("未知"), ok: dllDetailPopup.detail.architecture === "x64" },
                        { label: qsTr("运行库"), value: dllDetailPopup.detail.crt || qsTr("未知"), ok: true },
                        { label: qsTr("缺失依赖"), value: Number(dllDetailPopup.detail.missingDependencies || 0) + qsTr(" 项"), ok: Number(dllDetailPopup.detail.missingDependencies || 0) === 0 },
                        { label: qsTr("接口绑定"), value: Number(dllDetailPopup.detail.boundSymbols || 0) + qsTr(" 个"), ok: Number(dllDetailPopup.detail.missingSymbols || 0) === 0 }
                    ]
                    delegate: Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: 7
                        color: "white"
                        border.color: modelData.ok ? window.line : window.red
                        Column {
                            anchors.centerIn: parent
                            width: parent.width - 20
                            spacing: 2
                            Text {
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                                text: modelData.value
                                color: modelData.ok ? "#14213d" : window.red
                                font.pixelSize: 18
                                font.weight: Font.Bold
                                elide: Text.ElideRight
                                MouseArea {
                                    id: dllMetricHover
                                    anchors.fill: parent
                                    hoverEnabled: true
                                }
                                ToolTip.visible: dllMetricHover.containsMouse
                                ToolTip.text: modelData.label + "：" + modelData.value
                            }
                            Text {
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                                text: modelData.label
                                color: "#7a8a9a"
                                font.pixelSize: 11
                                elide: Text.ElideRight
                            }
                        }
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.leftMargin: 14
                Layout.rightMargin: 14
                spacing: 12

                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 8
                    color: "white"
                    border.color: window.line
                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 12
                        spacing: 7
                        RowLayout {
                            Layout.fillWidth: true
                            Text { text: qsTr("依赖库"); color: window.ink; font.pixelSize: 14; font.weight: Font.DemiBold }
                            Item { Layout.fillWidth: true }
                            Text {
                                text: qsTr("共 %1 项").arg((dllDetailPopup.detail.dependencies || []).length)
                                color: window.secondaryInk
                                font.pixelSize: 12
                            }
                        }
                        Rectangle { Layout.fillWidth: true; height: 1; color: window.line }
                        ListView {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            clip: true
                            spacing: 4
                            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                            model: dllDetailPopup.detail.dependencies || []
                            delegate: Rectangle {
                                width: ListView.view.width
                                height: 42
                                radius: 5
                                color: modelData.found ? "#f8fafc" : window.redPale
                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 9
                                    anchors.rightMargin: 9
                                    Text {
                                        Layout.fillWidth: true
                                        text: modelData.name
                                        color: window.ink
                                        font.pixelSize: 12
                                        elide: Text.ElideMiddle
                                        ToolTip.visible: dependencyMouse.containsMouse && modelData.path.length > 0
                                        ToolTip.text: modelData.path
                                        MouseArea { id: dependencyMouse; anchors.fill: parent; hoverEnabled: true }
                                    }
                                    Text {
                                        text: modelData.found ? qsTr("已找到") : qsTr("缺失")
                                        color: modelData.found ? window.green : window.red
                                        font.pixelSize: 12
                                        font.weight: Font.DemiBold
                                    }
                                }
                            }
                            Text {
                                anchors.centerIn: parent
                                visible: (dllDetailPopup.detail.dependencies || []).length === 0
                                text: qsTr("未发现导入依赖")
                                color: window.secondaryInk
                                font.pixelSize: 12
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
                        anchors.margins: 12
                        spacing: 7
                        RowLayout {
                            Layout.fillWidth: true
                            Text { text: qsTr("导出接口"); color: window.ink; font.pixelSize: 14; font.weight: Font.DemiBold }
                            Item { Layout.fillWidth: true }
                            Text {
                                text: qsTr("共 %1 项").arg((dllDetailPopup.detail.exportedSymbols || []).length)
                                color: window.secondaryInk
                                font.pixelSize: 12
                            }
                        }
                        Rectangle { Layout.fillWidth: true; height: 1; color: window.line }
                        ListView {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            clip: true
                            spacing: 4
                            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                            model: dllDetailPopup.detail.exportedSymbols || []
                            delegate: Rectangle {
                                width: ListView.view.width
                                height: 36
                                radius: 5
                                color: modelData.required ? window.tealPale : "#f8fafc"
                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 9
                                    anchors.rightMargin: 9
                                    Text {
                                        Layout.fillWidth: true
                                        text: modelData.name
                                        color: window.ink
                                        font.pixelSize: 12
                                        elide: Text.ElideMiddle
                                    }
                                    Text {
                                        visible: modelData.required
                                        text: qsTr("必要接口")
                                        color: window.tealDark
                                        font.pixelSize: 12
                                        font.weight: Font.DemiBold
                                    }
                                    Text {
                                        text: "#" + modelData.ordinal
                                        color: window.secondaryInk
                                        font.pixelSize: 12
                                    }
                                }
                            }
                            Text {
                                anchors.centerIn: parent
                                visible: (dllDetailPopup.detail.exportedSymbols || []).length === 0
                                text: qsTr("未解析到导出接口")
                                color: window.secondaryInk
                                font.pixelSize: 12
                            }
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: dllLoadError.visible ? 66 : 42
                Layout.leftMargin: 14
                Layout.rightMargin: 14
                Layout.topMargin: 10
                Layout.bottomMargin: 14
                radius: 7
                color: dllDetailPopup.detail.loaded || dllDetailPopup.detail.configuration === "Debug"
                       ? "white" : window.redPale
                border.color: window.line
                ColumnLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 2
                    Text {
                        text: dllDetailPopup.detail.configuration === "Debug"
                              ? qsTr("Debug DLL 按安全策略仅做静态检查")
                              : (dllDetailPopup.detail.loaded
                                 ? qsTr("动态加载成功 · %1").arg(dllDetailPopup.detail.apiStyle || qsTr("接口类型未知"))
                                 : qsTr("动态加载失败"))
                        color: dllDetailPopup.detail.loaded || dllDetailPopup.detail.configuration === "Debug"
                               ? window.ink : window.red
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                    }
                    Text {
                        id: dllLoadError
                        visible: (dllDetailPopup.detail.loadError || "").length > 0
                        Layout.fillWidth: true
                        text: dllDetailPopup.detail.loadError || ""
                        color: window.secondaryInk
                        font.pixelSize: 12
                        elide: Text.ElideRight
                        ToolTip.visible: loadErrorMouse.containsMouse && visible
                        ToolTip.text: text
                        MouseArea { id: loadErrorMouse; anchors.fill: parent; hoverEnabled: true }
                    }
                }
            }
        }
    }

    Popup {
        id: staticCheckPopup
        parent: Overlay.overlay
        property string section: "header"
        property var report: appController.specialtyStaticReport
        width: Math.min(window.width - (window.width < 1350 ? 40 : 100), 1080)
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
                title: qsTr("模型包检查明细 · %1").arg(staticCheckPopup.report.modelName || "")
                subtitle: staticCheckPopup.report.packageDir || ""
                badge: Component {
                    Rectangle {
                        implicitWidth: staticVerdict.implicitWidth + 24
                        implicitHeight: 28
                        radius: 14
                        color: staticCheckPopup.report.overallPass ? window.green : window.amber
                        Text {
                            id: staticVerdict
                            anchors.centerIn: parent
                            text: staticCheckPopup.report.overallPass ? qsTr("✓ 通过") : qsTr("! 需处理")
                            color: "white"
                            font.pixelSize: 12
                            font.weight: Font.Bold
                        }
                    }
                }
                onCloseRequested: staticCheckPopup.close()
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: false
                Layout.minimumHeight: 44
                Layout.preferredHeight: 48
                Layout.maximumHeight: 48
                Layout.leftMargin: 14
                Layout.rightMargin: 14
                spacing: 8
                Repeater {
                    model: [
                        { key: "header", text: qsTr("头文件 %1/%2").arg(staticCheckPopup.report.headerPassed || 0).arg((staticCheckPopup.report.headers || []).length) },
                        { key: "lib", text: qsTr("LIB %1/%2").arg(staticCheckPopup.report.libraryPassed || 0).arg((staticCheckPopup.report.libraries || []).length) },
                        { key: "dll", text: qsTr("DLL 与加载 %1/%2").arg(staticCheckPopup.report.dllPassed || 0).arg((staticCheckPopup.report.dlls || []).length) }
                    ]
                    delegate: AppButton {
                        text: modelData.text
                        implicitWidth: 140
                        implicitHeight: 32
                        onClicked: staticCheckPopup.section = modelData.key
                        background: Rectangle {
                            radius: 16
                            color: staticCheckPopup.section === modelData.key ? window.teal : "white"
                            border.color: staticCheckPopup.section === modelData.key ? window.teal : window.line
                        }
                        contentItem: Text {
                            text: parent.text
                            color: staticCheckPopup.section === modelData.key ? "white" : window.secondaryInk
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                        }
                    }
                }
                Item { Layout.fillWidth: true }
                Text {
                    visible: staticCheckPopup.section === "header"
                    text: qsTr("冲突：类型 %1 · ODR %2 · 命名空间 %3")
                        .arg((staticCheckPopup.report.conflicts || {}).duplicateTypes || 0)
                        .arg((staticCheckPopup.report.conflicts || {}).odrConflicts || 0)
                        .arg((staticCheckPopup.report.conflicts || {}).namespaceRisks || 0)
                    color: window.secondaryInk
                    font.pixelSize: 12
                }
            }

            ListView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.minimumHeight: 200
                Layout.leftMargin: 14
                Layout.rightMargin: 14
                Layout.bottomMargin: 14
                clip: true
                spacing: 7
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                model: staticCheckPopup.section === "header" ? (staticCheckPopup.report.headers || [])
                       : (staticCheckPopup.section === "lib" ? (staticCheckPopup.report.libraries || [])
                          : (staticCheckPopup.report.dlls || []))
                delegate: Rectangle {
                    width: ListView.view.width
                    height: staticCheckPopup.section === "dll" ? 118 : 92
                    radius: 7
                    color: "white"
                    border.color: modelData.pass ? window.line : "#edc08a"
                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 10
                        spacing: 5
                        RowLayout {
                            Layout.fillWidth: true
                            Text {
                                Layout.fillWidth: true
                                text: modelData.name
                                color: window.ink
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                                elide: Text.ElideMiddle
                            }
                            Text {
                                visible: staticCheckPopup.section === "dll"
                                text: (modelData.configuration || "") + " · " + (modelData.architecture || "")
                                color: window.secondaryInk
                                font.pixelSize: 12
                            }
                            Rectangle {
                                width: itemState.implicitWidth + 18
                                height: 24
                                radius: 12
                                color: modelData.pass ? window.greenPale : window.amberPale
                                Text {
                                    id: itemState
                                    anchors.centerIn: parent
                                    text: modelData.pass ? qsTr("通过") : qsTr("需处理")
                                    color: modelData.pass ? window.green : window.amber
                                    font.pixelSize: 12
                                    font.weight: Font.Bold
                                }
                            }
                        }
                        Text {
                            Layout.fillWidth: true
                            text: staticCheckPopup.section === "header"
                                  ? qsTr("编码 %1 · extern C %2 · 导出声明 %3 · pack %4 · 函数 %5")
                                    .arg(modelData.encoding || "N/A")
                                    .arg(modelData.externC ? qsTr("有") : qsTr("无"))
                                    .arg(modelData.declspec ? qsTr("有") : qsTr("无"))
                                    .arg(modelData.pack ? qsTr("有") : qsTr("无"))
                                    .arg((modelData.functions || []).length)
                                  : (staticCheckPopup.section === "lib"
                                     ? qsTr("%1 · %2 · 已发现符号 %3 · 缺失 %4")
                                       .arg(modelData.architecture || "N/A")
                                       .arg(modelData.type || "")
                                       .arg((modelData.symbols || []).length)
                                       .arg((modelData.missing || []).length)
                                     : qsTr("PE %1 · %2 · 缺失依赖 %3 · 缺失导出 %4")
                                       .arg(modelData.pePass ? qsTr("通过") : qsTr("失败"))
                                       .arg(modelData.crt || "N/A")
                                       .arg(modelData.missingDependencies || 0)
                                       .arg(modelData.missingExports || 0))
                            color: window.secondaryInk
                            font.pixelSize: 12
                            elide: Text.ElideRight
                        }
                        Text {
                            visible: staticCheckPopup.section === "dll"
                            Layout.fillWidth: true
                            text: qsTr("加载：%1 · 已绑定 %2 · 缺失 %3%4")
                                .arg(modelData.loadState || "N/A")
                                .arg(modelData.boundSymbols || 0)
                                .arg(modelData.missingSymbols || 0)
                                .arg((modelData.loadError || "").length > 0 ? qsTr(" · ") + modelData.loadError : "")
                            color: modelData.loadPass ? window.secondaryInk : window.red
                            font.pixelSize: 12
                            elide: Text.ElideRight
                        }
                        Text {
                            Layout.fillWidth: true
                            text: modelData.path || ""
                            color: "#8491a2"
                            font.pixelSize: 8
                            elide: Text.ElideMiddle
                        }
                    }
                }
                Text {
                    anchors.centerIn: parent
                    visible: (staticCheckPopup.section === "header" ? (staticCheckPopup.report.headers || [])
                              : (staticCheckPopup.section === "lib" ? (staticCheckPopup.report.libraries || [])
                                 : (staticCheckPopup.report.dlls || []))).length === 0
                    text: qsTr("此分类没有可检查的文件")
                    color: window.secondaryInk
                    font.pixelSize: 12
                }
            }
        }
    }

    Popup {
        id: performanceDetailPopup
        parent: Overlay.overlay
        property string modelName: ""
        property string mode: "combined"
        property var detail: ({ "name": "", "configuration": "", "perfVerdict": "", "perfSamples": [], "trajectory": [], "trajectoryMessages": [] })
        property int paintRevision: 0
        // 兼容历史会话中保存的旧文案（角度 / 弧度）
        readonly property string trajectoryUnitLabel: {
            var value = String(detail.trajectoryUnit || "")
            if (value === "角度" || value === "弧度")
                return value === "弧度" ? qsTr("疑似弧度") : qsTr("经纬度（度）")
            return value.length > 0 ? value : qsTr("未知")
        }
        width: Math.min(window.width - (window.width < 1350 ? 40 : 100), 1080)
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
                title: (performanceDetailPopup.mode === "performance"
                        ? qsTr("UserMain 耗时 · %1")
                        : (performanceDetailPopup.mode === "memory"
                           ? qsTr("内存增长 · %1")
                           : (performanceDetailPopup.mode === "trajectory"
                              ? qsTr("运行轨迹 · %1")
                              : qsTr("性能 · 内存 · 轨迹 · %1"))))
                       .arg(performanceDetailPopup.modelName)
                subtitle: (performanceDetailPopup.detail.name || "") + " · "
                          + (performanceDetailPopup.detail.configuration || "")
                badge: Component {
                    Rectangle {
                        implicitWidth: perfVerdictText.implicitWidth + 22
                        implicitHeight: 28
                        radius: 14
                        color: performanceDetailPopup.detail.abortedDueToMemory
                                   ? window.red
                                   : (performanceDetailPopup.detail.perfVerdict === "PASS"
                                      ? window.green : window.amber)
                        Text {
                            id: perfVerdictText
                            anchors.centerIn: parent
                            text: performanceDetailPopup.detail.abortedDueToMemory
                                      ? qsTr("✕  内存超限中止")
                                      : (String(performanceDetailPopup.detail.perfVerdict || "").length > 0
                                  ? (performanceDetailPopup.detail.perfVerdict === "PASS"
                                     ? "✓  PASS" : String(performanceDetailPopup.detail.perfVerdict))
                                  : qsTr("未执行性能测试"))
                            color: "white"
                            font.pixelSize: 11
                            font.weight: Font.Bold
                        }
                    }
                }
                badgeVisible: performanceDetailPopup.mode !== "trajectory"
                onCloseRequested: performanceDetailPopup.close()
            }

            RowLayout {
                visible: performanceDetailPopup.mode !== "trajectory"
                Layout.fillWidth: true
                Layout.fillHeight: false
                Layout.minimumHeight: visible ? 70 : 0
                Layout.preferredHeight: visible ? 70 : 0
                Layout.maximumHeight: visible ? 70 : 0
                Layout.leftMargin: 12
                Layout.rightMargin: 12
                Layout.topMargin: 10
                Layout.bottomMargin: 8
                spacing: 9
                Repeater {
                    model: performanceDetailPopup.mode === "memory"
                           ? [
                               { label: qsTr("初始内存"), value: Number(performanceDetailPopup.detail.initialMemoryMB || 0).toFixed(2) + " MB" },
                               { label: qsTr("最终内存"), value: Number(performanceDetailPopup.detail.finalMemoryMB || 0).toFixed(2) + " MB" },
                               { label: qsTr("内存变化"), value: Number(performanceDetailPopup.detail.memoryDeltaMB || 0).toFixed(2) + " MB" },
                               { label: qsTr("每万次增长"), value: Number(performanceDetailPopup.detail.memoryLeakRate || 0).toFixed(2) + " MB" },
                               { label: qsTr("采样次数"), value: Number((performanceDetailPopup.detail.perfSamples || []).length) }
                             ]
                           : [
                               { label: qsTr("平均耗时"), value: Number(performanceDetailPopup.detail.perfAverageMs || 0).toFixed(4) + " ms" },
                               { label: qsTr("最大耗时"), value: Number(performanceDetailPopup.detail.perfMaximumMs || 0).toFixed(4) + " ms" },
                               { label: qsTr("耗时抖动"), value: Number(performanceDetailPopup.detail.perfJitterMs || 0).toFixed(4) + " ms" },
                               { label: qsTr("内存变化"), value: Number(performanceDetailPopup.detail.memoryDeltaMB || 0).toFixed(2) + " MB" },
                               { label: qsTr("每万次增长"), value: Number(performanceDetailPopup.detail.memoryLeakRate || 0).toFixed(2) + " MB" }
                             ]
                    delegate: Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: 7
                        color: "white"
                        border.color: window.line
                        Column {
                            anchors.centerIn: parent
                            spacing: 3
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: modelData.value
                                color: window.ink
                                font.pixelSize: 14
                                font.weight: Font.Bold
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: modelData.label
                                color: window.secondaryInk
                                font.pixelSize: 12
                            }
                        }
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.minimumHeight: 250
                Layout.preferredHeight: 290
                Layout.maximumHeight: 320
                Layout.leftMargin: 12
                Layout.rightMargin: 12
                Layout.bottomMargin: 8
                spacing: 12
                Repeater {
                    model: performanceDetailPopup.mode === "performance"
                           ? [{ title: qsTr("UserMain 单次耗时"), type: "perf" }]
                           : (performanceDetailPopup.mode === "memory"
                              ? [{ title: qsTr("内存增长"), type: "memory" }]
                              : (performanceDetailPopup.mode === "trajectory"
                                 ? [{ title: qsTr("运行轨迹（经度 / 纬度）"), type: "trajectory" }]
                                 : [
                                     { title: qsTr("UserMain 单次耗时"), type: "perf" },
                                     { title: qsTr("内存增长"), type: "memory" },
                                     { title: qsTr("运行轨迹（经度 / 纬度）"), type: "trajectory" }
                                   ]))
                    delegate: Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        radius: 8
                        color: "white"
                        border.color: window.line
                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 12
                            spacing: 7
                            RowLayout {
                                Layout.fillWidth: true
                                Text { text: modelData.title; color: window.ink; font.pixelSize: 14; font.weight: Font.DemiBold }
                                Item { Layout.fillWidth: true }
                                Text {
                                    text: modelData.type === "perf"
                                          ? qsTr("横轴：执行次数  纵轴：毫秒")
                                          : (modelData.type === "memory"
                                             ? qsTr("横轴：执行次数  纵轴：内存 MB")
                                             : qsTr("横轴：经度  纵轴：纬度"))
                                    color: "#33415c"
                                    font.pixelSize: 12
                                }
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                spacing: 8

                            ChartView {
                                id: detailChartView
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                Layout.minimumHeight: 240
                                antialiasing: true
                                legend.visible: false
                                backgroundColor: "#fbfcfd"
                                plotAreaColor: "#fbfcfd"
                                backgroundRoundness: 4
                                // 缩小图表边距，让坐标轴线更长、刻度间距更舒展。
                                margins { top: 10; bottom: 4; left: 6; right: 14 }
                                property string chartType: modelData.type
                                property var chartDetail: performanceDetailPopup.detail
                                property int popupPaintRevision: performanceDetailPopup.paintRevision
                                function rebuildSeries() {
                                    if (!performanceDetailPopup.opened)
                                        return
                                    detailLineSeries.clear()
                                    var sampled = chartType === "perf" || chartType === "memory"
                                    var raw = sampled ? (chartDetail.perfSamples || [])
                                                      : (chartDetail.trajectory || [])
                                    if (!raw || raw.length === 0)
                                        return
                                    var step = Math.max(1, Math.ceil(raw.length / 1000))
                                    var minX = Number.POSITIVE_INFINITY
                                    var maxX = Number.NEGATIVE_INFINITY
                                    var minY = Number.POSITIVE_INFINITY
                                    var maxY = Number.NEGATIVE_INFINITY
                                    for (var i = 0; i < raw.length; i += step) {
                                        var xValue = Number(sampled ? raw[i].step : raw[i].x)
                                        var yValue = Number(chartType === "memory" ? raw[i].memoryMB
                                                                                   : (sampled ? raw[i].timeMs : raw[i].y))
                                        if (!isFinite(xValue) || !isFinite(yValue))
                                            continue
                                        detailLineSeries.append(xValue, yValue)
                                        minX = Math.min(minX, xValue)
                                        maxX = Math.max(maxX, xValue)
                                        minY = Math.min(minY, yValue)
                                        maxY = Math.max(maxY, yValue)
                                    }
                                    if (step > 1 && (raw.length - 1) % step !== 0) {
                                        var last = raw[raw.length - 1]
                                        var lx = Number(sampled ? last.step : last.x)
                                        var ly = Number(chartType === "memory" ? last.memoryMB
                                                                               : (sampled ? last.timeMs : last.y))
                                        if (isFinite(lx) && isFinite(ly)) {
                                            detailLineSeries.append(lx, ly)
                                            minX = Math.min(minX, lx)
                                            maxX = Math.max(maxX, lx)
                                            minY = Math.min(minY, ly)
                                            maxY = Math.max(maxY, ly)
                                        }
                                    }
                                    if (detailLineSeries.count === 0)
                                        return
                                    var xRange = maxX - minX
                                    var yRange = maxY - minY
                                    if (xRange <= 0) xRange = Math.max(Math.abs(minX) * 0.05, 1.0)
                                    if (yRange <= 0) yRange = Math.max(Math.abs(minY) * 0.05, 0.001)
                                    detailAxisX.min = minX - xRange * 0.04
                                    detailAxisX.max = maxX + xRange * 0.04
                                    detailAxisY.min = minY - yRange * 0.08
                                    detailAxisY.max = maxY + yRange * 0.08
                                }
                                onChartDetailChanged: Qt.callLater(rebuildSeries)
                                onPopupPaintRevisionChanged: Qt.callLater(rebuildSeries)
                                onVisibleChanged: {
                                    if (visible) Qt.callLater(rebuildSeries)
                                }
                                Component.onCompleted: Qt.callLater(rebuildSeries)

                                ValueAxis {
                                    id: detailAxisX
                                    min: 0
                                    max: 1
                                    // 轨迹图用更多刻度、更高的精度，经纬度刻度间距更宽松。
                                    tickCount: detailChartView.chartType === "trajectory" ? 7 : 5
                                    labelFormat: detailChartView.chartType === "trajectory"
                                                 ? "%.5f" : "%.4g"
                                    labelsColor: "#33415c"
                                    labelsFont.pixelSize: 11
                                    color: "#93a4b8"
                                    gridLineColor: "#dde5ec"
                                    lineVisible: true
                                    titleBrush: window.ink
                                    titleFont.pixelSize: 11
                                    titleFont.bold: true
                                    titleText: detailChartView.chartType === "trajectory"
                                               ? qsTr("经度") : qsTr("执行次数")
                                }
                                ValueAxis {
                                    id: detailAxisY
                                    min: 0
                                    max: 1
                                    tickCount: detailChartView.chartType === "trajectory" ? 6 : 5
                                    labelFormat: detailChartView.chartType === "trajectory"
                                                 ? "%.5f" : "%.4g"
                                    labelsColor: "#33415c"
                                    labelsFont.pixelSize: 11
                                    color: "#93a4b8"
                                    gridLineColor: "#dde5ec"
                                    lineVisible: true
                                    titleBrush: window.ink
                                    titleFont.pixelSize: 11
                                    titleFont.bold: true
                                    titleText: detailChartView.chartType === "perf" ? qsTr("耗时（ms）")
                                               : (detailChartView.chartType === "memory"
                                                  ? qsTr("内存（MB）") : qsTr("纬度"))
                                }
                                LineSeries {
                                    id: detailLineSeries
                                    axisX: detailAxisX
                                    axisY: detailAxisY
                                    color: detailChartView.chartType === "perf" ? window.teal
                                           : (detailChartView.chartType === "memory" ? "#e39a16" : "#3b82f6")
                                    width: 2
                                    pointsVisible: detailLineSeries.count <= 120
                                }
                                Text {
                                    anchors.centerIn: parent
                                    visible: detailLineSeries.count === 0
                                    text: detailChartView.chartType === "perf" ? qsTr("没有性能采样数据")
                                          : (detailChartView.chartType === "memory"
                                             ? qsTr("没有内存采样数据") : qsTr("没有轨迹数据"))
                                    color: window.secondaryInk
                                    font.pixelSize: 11
                                }
                            }

                                // 轨迹图右侧：逐点经纬度数据表（合并视图下宽度不足则不显示）
                                TrajectoryTable {
                                    visible: modelData.type === "trajectory"
                                             && performanceDetailPopup.mode === "trajectory"
                                    Layout.preferredWidth: 252
                                    Layout.minimumWidth: 200
                                    Layout.fillHeight: true
                                    singleTrajectory: true
                                    series: visible ? [{ "objectId": 0, "baseline": false,
                                                         "points": performanceDetailPopup.detail.trajectory || [] }] : []
                                }
                            }
                        }
                    }
                }
            }

            Rectangle {
                visible: performanceDetailPopup.mode === "trajectory"
                         || performanceDetailPopup.mode === "combined"
                Layout.fillWidth: true
                Layout.fillHeight: false
                Layout.minimumHeight: visible ? ((performanceDetailPopup.detail.trajectoryMessages || []).length > 0 ? 152 : 132) : 0
                Layout.preferredHeight: visible ? ((performanceDetailPopup.detail.trajectoryMessages || []).length > 0 ? 152 : 132) : 0
                Layout.maximumHeight: visible ? ((performanceDetailPopup.detail.trajectoryMessages || []).length > 0 ? 152 : 132) : 0
                Layout.leftMargin: 12
                Layout.rightMargin: 12
                Layout.topMargin: 6
                Layout.bottomMargin: 10
                radius: 8
                color: "white"
                border.color: window.line
                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 11
                    spacing: 6
                    Text {
                        text: qsTr("轨迹质量指标")
                        color: window.ink
                        font.pixelSize: 14
                        font.weight: Font.Bold
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: false
                        Layout.minimumHeight: 56
                        Layout.preferredHeight: 56
                        Layout.maximumHeight: 56
                        spacing: 8
                        Repeater {
                            model: [
                                { label: qsTr("采样点"), value: Number(performanceDetailPopup.detail.trajectoryPoints || 0), ok: true },
                                { label: "NaN/Inf", value: Number(performanceDetailPopup.detail.trajectoryNanCount || 0), ok: Number(performanceDetailPopup.detail.trajectoryNanCount || 0) === 0 },
                                { label: qsTr("位置跳变"), value: Number(performanceDetailPopup.detail.trajectoryJumpCount || 0), ok: Number(performanceDetailPopup.detail.trajectoryJumpCount || 0) === 0 },
                                { label: qsTr("越界"), value: Number(performanceDetailPopup.detail.trajectoryOutOfBoundsCount || 0), ok: Number(performanceDetailPopup.detail.trajectoryOutOfBoundsCount || 0) === 0 },
                                { label: qsTr("坐标单位"), value: performanceDetailPopup.trajectoryUnitLabel, ok: performanceDetailPopup.trajectoryUnitLabel !== qsTr("疑似弧度") }
                            ]
                            delegate: Rectangle {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                radius: 6
                                color: modelData.ok ? "#f7faf9" : window.amberPale
                                border.color: modelData.ok ? "#e2ecea" : "#ead19a"
                                Column {
                                    anchors.centerIn: parent
                                    spacing: 3
                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: modelData.value
                                        color: modelData.ok ? "#14213d" : window.amber
                                        font.pixelSize: 17
                                        font.weight: Font.Bold
                                    }
                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        text: modelData.label
                                        color: "#7a8a9a"
                                        font.pixelSize: 11
                                    }
                                }
                            }
                        }
                    }
                    Text {
                        Layout.fillWidth: true
                        text: qsTr("判定轨迹是否含无效数值、异常跳变、经纬度越界，或把弧度误当角度使用。")
                        color: window.secondaryInk
                        font.pixelSize: 12
                        elide: Text.ElideRight
                    }
                    Text {
                        visible: (performanceDetailPopup.detail.trajectoryMessages || []).length > 0
                        Layout.fillWidth: true
                        text: (performanceDetailPopup.detail.trajectoryMessages || []).join("；")
                        color: window.amber
                        font.pixelSize: 12
                        elide: Text.ElideRight
                        ToolTip.visible: trajectoryMessageMouse.containsMouse && visible
                        ToolTip.text: text
                        MouseArea { id: trajectoryMessageMouse; anchors.fill: parent; hoverEnabled: true }
                    }
                }
            }
        }

        onOpened: paintRevision += 1
    }

    Popup {
        id: precheckMultiObjectDetailPopup
        parent: Overlay.overlay
        property var detail: ({ "objects": [] })
        readonly property real maxDeviationValue: Number(detail.maxDeviation || 0)
        width: Math.min(window.width - (window.width < 1350 ? 40 : 100), 1020)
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
                title: qsTr("多对象执行明细 · %1").arg(precheckMultiObjectDetailPopup.detail.title || "")
                subtitle: precheckMultiObjectDetailPopup.detail.summary || ""
                onCloseRequested: precheckMultiObjectDetailPopup.close()
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: false
                Layout.minimumHeight: 74
                Layout.preferredHeight: 74
                Layout.maximumHeight: 74
                Layout.leftMargin: 14
                Layout.rightMargin: 14
                Layout.topMargin: 12
                Layout.bottomMargin: 8
                spacing: 8
                Repeater {
                    model: [
                        { label: qsTr("对象数"), value: Number(precheckMultiObjectDetailPopup.detail.objectCount || 0), color: window.ink },
                        { label: qsTr("完成"), value: Number(precheckMultiObjectDetailPopup.detail.completedObjects || 0), color: window.green },
                        { label: qsTr("干扰"), value: Number(precheckMultiObjectDetailPopup.detail.interferenceCount || 0), color: Number(precheckMultiObjectDetailPopup.detail.interferenceCount || 0) === 0 ? window.green : window.red },
                        { label: qsTr("异常"), value: Number(precheckMultiObjectDetailPopup.detail.exceptionCount || 0), color: Number(precheckMultiObjectDetailPopup.detail.exceptionCount || 0) === 0 ? window.green : window.red },
                        // 偏差可能极小，卡片里放不下时简略显示，完整数值鼠标悬停可见。
                        { label: qsTr("最大偏差"), value: NumberFormat.toCompact(precheckMultiObjectDetailPopup.maxDeviationValue, 14), tooltip: NumberFormat.toPlain(precheckMultiObjectDetailPopup.maxDeviationValue), color: window.ink }
                    ]
                    delegate: Rectangle {
                        id: metricCard
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: 7
                        color: "white"
                        border.color: window.line
                        Column {
                            anchors.centerIn: parent
                            spacing: 2
                            Text {
                                id: metricValue
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: Math.min(implicitWidth, metricCard.width - 16)
                                text: modelData.value
                                color: modelData.color
                                font.pixelSize: 15
                                font.weight: Font.Bold
                                elide: Text.ElideRight
                                MouseArea {
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    acceptedButtons: Qt.NoButton
                                    ToolTip.visible: containsMouse && modelData.tooltip !== undefined
                                    ToolTip.text: modelData.tooltip !== undefined ? modelData.tooltip : ""
                                }
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: modelData.label
                                color: window.secondaryInk
                                font.pixelSize: 12
                            }
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: false
                Layout.minimumHeight: 32
                Layout.preferredHeight: 32
                Layout.maximumHeight: 32
                Layout.leftMargin: 14
                Layout.rightMargin: 14
                color: "transparent"
                RowLayout {
                    anchors.fill: parent
                    Text { Layout.preferredWidth: 170; text: qsTr("型号 / 对象"); color: window.secondaryInk; font.pixelSize: 12 }
                    Text { Layout.preferredWidth: 80; text: qsTr("基线返回"); color: window.secondaryInk; font.pixelSize: 12 }
                    Text { Layout.preferredWidth: 80; text: qsTr("交错返回"); color: window.secondaryInk; font.pixelSize: 12 }
                    Text { Layout.preferredWidth: 92; text: qsTr("最大偏差"); color: window.secondaryInk; font.pixelSize: 12 }
                    Text { Layout.preferredWidth: 76; text: qsTr("状态"); color: window.secondaryInk; font.pixelSize: 12 }
                    Text { Layout.fillWidth: true; text: qsTr("说明"); color: window.secondaryInk; font.pixelSize: 12 }
                }
            }

            ListView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.minimumHeight: 200
                Layout.leftMargin: 14
                Layout.rightMargin: 14
                Layout.bottomMargin: 14
                clip: true
                spacing: 6
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                model: precheckMultiObjectDetailPopup.detail.objects || []
                delegate: Rectangle {
                    width: ListView.view.width
                    height: Math.max(50, objectContent.implicitHeight + 16)
                    radius: 6
                    color: modelData.exception || modelData.baselineReturn !== 0
                           || modelData.interleavedReturn !== 0
                           || Number(modelData.deviation) > Number(precheckMultiObjectDetailPopup.detail.tolerance || 0)
                           ? window.redPale : "white"
                    border.color: window.line
                    RowLayout {
                        id: objectContent
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 8
                        Text {
                            Layout.preferredWidth: 162
                            text: (modelData.modelName || qsTr("未命名")) + " / #" + modelData.objectId
                            color: window.ink
                            font.pixelSize: 12
                            elide: Text.ElideMiddle
                        }
                        Text { Layout.preferredWidth: 72; text: modelData.baselineReturn; color: modelData.baselineReturn === 0 ? window.green : window.red; font.pixelSize: 12 }
                        Text { Layout.preferredWidth: 72; text: modelData.interleavedReturn; color: modelData.interleavedReturn === 0 ? window.green : window.red; font.pixelSize: 12 }
                        Text {
                            Layout.preferredWidth: 84
                            text: NumberFormat.toCompact(modelData.deviation || 0, 12)
                            color: window.secondaryInk
                            font.pixelSize: 12
                            elide: Text.ElideRight
                            MouseArea {
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.NoButton
                                ToolTip.visible: containsMouse
                                ToolTip.text: NumberFormat.toPlain(modelData.deviation || 0)
                            }
                        }
                        Text {
                            Layout.preferredWidth: 68
                            text: modelData.exception ? qsTr("SEH 异常")
                                  : (modelData.baselineReturn !== 0 || modelData.interleavedReturn !== 0 ? qsTr("失败") : qsTr("完成"))
                            color: modelData.exception || modelData.baselineReturn !== 0 || modelData.interleavedReturn !== 0 ? window.red : window.green
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                        }
                        Text {
                            Layout.fillWidth: true
                            text: modelData.detail || (modelData.exception
                                  ? qsTr("异常码 %1，故障步 %2").arg(modelData.exceptionCode).arg(modelData.faultStep)
                                  : qsTr("基线与交错执行完成"))
                            color: window.secondaryInk
                            font.pixelSize: 12
                            wrapMode: Text.WordWrap
                        }
                    }
                }
                Text {
                    anchors.centerIn: parent
                    visible: (precheckMultiObjectDetailPopup.detail.objects || []).length === 0
                    text: qsTr("没有对象执行明细")
                    color: window.secondaryInk
                    font.pixelSize: 12
                }
            }
        }
    }

    Popup {
        id: headerConflictPopup
        parent: Overlay.overlay
        width: Math.min(window.width - (window.width < 1350 ? 40 : 100), 1000)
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
                title: qsTr("头文件冲突详情")
                subtitle: qsTr("同包及跨型号扫描结果；失败项可能导致编译错误、符号覆盖或运行时状态串扰")
                onCloseRequested: headerConflictPopup.close()
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: false
                Layout.minimumHeight: 74
                Layout.preferredHeight: 74
                Layout.maximumHeight: 74
                Layout.leftMargin: 14
                Layout.rightMargin: 14
                Layout.topMargin: 12
                Layout.bottomMargin: 8
                spacing: 9
                Repeater {
                    model: [
                        { label: qsTr("类型重名"), value: Number(appController.resultHeaderConflicts.duplicateTypeCount || 0) },
                        { label: qsTr("ODR 冲突"), value: Number(appController.resultHeaderConflicts.odrConflictCount || 0) },
                        { label: qsTr("命名空间风险"), value: Number(appController.resultHeaderConflicts.namespacePollutionCount || 0) }
                    ]
                    delegate: Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: 7
                        color: "white"
                        border.color: modelData.value === 0 ? window.line : window.amber
                        Column {
                            anchors.centerIn: parent
                            spacing: 2
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: modelData.value
                                color: modelData.value === 0 ? window.green : window.amber
                                font.pixelSize: 17
                                font.weight: Font.Bold
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: modelData.label
                                color: window.secondaryInk
                                font.pixelSize: 12
                            }
                        }
                    }
                }
            }

            ListView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.minimumHeight: 200
                Layout.leftMargin: 14
                Layout.rightMargin: 14
                Layout.bottomMargin: 14
                clip: true
                spacing: 8
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                model: appController.resultHeaderConflicts.issues || []
                delegate: Rectangle {
                    width: ListView.view.width
                    height: conflictIssueColumn.implicitHeight + 22
                    radius: 7
                    color: "white"
                    border.color: modelData.severity === "FAIL" ? "#efb6ba" : "#efd39a"
                    ColumnLayout {
                        id: conflictIssueColumn
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 11
                        spacing: 6
                        RowLayout {
                            Layout.fillWidth: true
                            Rectangle {
                                implicitWidth: conflictSeverity.implicitWidth + 16
                                implicitHeight: 23
                                radius: 11
                                color: modelData.severity === "FAIL" ? window.redPale : window.amberPale
                                Text {
                                    id: conflictSeverity
                                    anchors.centerIn: parent
                                    text: modelData.severity
                                    color: modelData.severity === "FAIL" ? window.red : window.amber
                                    font.pixelSize: 12
                                    font.weight: Font.Bold
                                }
                            }
                            Text {
                                text: modelData.category === "DUPLICATE_TYPE" ? qsTr("类型重名")
                                      : (modelData.category === "ODR_CONFLICT" ? qsTr("ODR 冲突")
                                         : qsTr("命名空间污染"))
                                color: window.secondaryInk
                                font.pixelSize: 12
                            }
                            Text {
                                Layout.fillWidth: true
                                text: modelData.symbol
                                color: window.ink
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                                elide: Text.ElideMiddle
                            }
                        }
                        Text {
                            Layout.fillWidth: true
                            text: modelData.detail
                            color: window.secondaryInk
                            font.pixelSize: 12
                            wrapMode: Text.WordWrap
                        }
                        Text {
                            Layout.fillWidth: true
                            text: qsTr("涉及文件：") + (modelData.files || []).join("\n")
                            color: window.tealDark
                            font.pixelSize: 12
                            wrapMode: Text.WrapAnywhere
                        }
                    }
                }
                Text {
                    anchors.centerIn: parent
                    visible: !(appController.resultHeaderConflicts.issues
                               && appController.resultHeaderConflicts.issues.length > 0)
                    text: qsTr("未发现头文件冲突或污染风险")
                    color: window.green
                    font.pixelSize: 12
                }
            }
        }
    }

    Popup {
        id: concurrencyDetailPopup
        parent: Overlay.overlay
        property var detail: ({ "workers": [] })
        width: Math.min(window.width - (window.width < 1350 ? 40 : 100), 980)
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
                title: concurrencyDetailPopup.detail.title || qsTr("并发执行明细")
                subtitle: concurrencyDetailPopup.detail.summary || ""
                onCloseRequested: concurrencyDetailPopup.close()
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: false
                Layout.minimumHeight: 74
                Layout.preferredHeight: 74
                Layout.maximumHeight: 74
                Layout.leftMargin: 14
                Layout.rightMargin: 14
                Layout.topMargin: 12
                Layout.bottomMargin: 8
                spacing: 8
                Repeater {
                    model: [
                        { label: qsTr("工作线程"), value: Number(concurrencyDetailPopup.detail.workerCount || 0), color: window.ink },
                        { label: qsTr("型号数"), value: Number(concurrencyDetailPopup.detail.modelTypeCount || 0), color: window.ink },
                        { label: qsTr("成功"), value: Number(concurrencyDetailPopup.detail.successCount || 0), color: window.green },
                        { label: qsTr("竞态串扰"), value: Number(concurrencyDetailPopup.detail.dataRaceCount || 0), color: Number(concurrencyDetailPopup.detail.dataRaceCount || 0) === 0 ? window.green : window.red },
                        { label: qsTr("异常"), value: Number(concurrencyDetailPopup.detail.exceptionCount || 0), color: Number(concurrencyDetailPopup.detail.exceptionCount || 0) === 0 ? window.green : window.red },
                        { label: qsTr("返回失败"), value: Number(concurrencyDetailPopup.detail.userFailCount || 0), color: Number(concurrencyDetailPopup.detail.userFailCount || 0) === 0 ? window.green : window.red }
                    ]
                    delegate: Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: 7
                        color: "white"
                        border.color: window.line
                        Column {
                            anchors.centerIn: parent
                            spacing: 3
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: modelData.value
                                color: modelData.color
                                font.pixelSize: 18
                                font.weight: Font.Bold
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: modelData.label
                                color: window.secondaryInk
                                font.pixelSize: 12
                            }
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: false
                Layout.minimumHeight: 32
                Layout.preferredHeight: 32
                Layout.maximumHeight: 32
                Layout.leftMargin: 14
                Layout.rightMargin: 14
                color: "transparent"
                RowLayout {
                    anchors.fill: parent
                    Text { Layout.preferredWidth: 56; text: qsTr("线程"); color: window.secondaryInk; font.pixelSize: 12 }
                    Text { Layout.preferredWidth: 160; text: qsTr("型号 / 实例"); color: window.secondaryInk; font.pixelSize: 12 }
                    Text { Layout.preferredWidth: 72; text: qsTr("返回码"); color: window.secondaryInk; font.pixelSize: 12 }
                    Text { Layout.preferredWidth: 80; text: qsTr("状态"); color: window.secondaryInk; font.pixelSize: 12 }
                    Text { Layout.fillWidth: true; text: qsTr("随机变量与错误信息"); color: window.secondaryInk; font.pixelSize: 12 }
                }
            }

            ListView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.minimumHeight: 200
                Layout.leftMargin: 14
                Layout.rightMargin: 14
                Layout.bottomMargin: 14
                clip: true
                spacing: 6
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                model: concurrencyDetailPopup.detail.workers || []
                delegate: Rectangle {
                    width: ListView.view.width
                    height: Math.max(50, workerContent.implicitHeight + 16)
                    radius: 6
                    color: modelData.exception || modelData.dataRace || modelData.userFail || modelData.returnCode !== 0
                           ? window.redPale : "white"
                    border.color: modelData.exception || modelData.dataRace || modelData.userFail || modelData.returnCode !== 0
                                  ? "#efb6ba" : window.line
                    RowLayout {
                        id: workerContent
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 8
                        Text { Layout.preferredWidth: 48; text: "#" + modelData.threadId; color: window.secondaryInk; font.pixelSize: 12 }
                        Text {
                            Layout.preferredWidth: 152
                            text: (modelData.modelName || qsTr("未命名")) + " / " + modelData.instanceId
                            color: window.ink
                            font.pixelSize: 12
                            elide: Text.ElideMiddle
                        }
                        Text { Layout.preferredWidth: 64; text: modelData.returnCode; color: modelData.returnCode === 0 && !modelData.dataRace ? window.green : window.red; font.pixelSize: 12 }
                        Text {
                            Layout.preferredWidth: 72
                            text: modelData.exception ? qsTr("SEH 异常")
                                  : (modelData.dataRace ? qsTr("竞态串扰")
                                  : (modelData.userFail || modelData.returnCode !== 0 ? qsTr("失败") : qsTr("成功")))
                            color: modelData.exception || modelData.dataRace || modelData.userFail || modelData.returnCode !== 0 ? window.red : window.green
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                        }
                        Text {
                            Layout.fillWidth: true
                            text: {
                                var parts = []
                                if (modelData.dataRace || Number(modelData.deviation || 0) > 0)
                                    parts.push(qsTr("静默竞态 (偏差 %1)").arg(Number(modelData.deviation).toPrecision(6)))
                                if ((modelData.randomSummary || "").length > 0) parts.push(modelData.randomSummary)
                                if ((modelData.error || "").length > 0) parts.push(modelData.error)
                                return parts.length > 0 ? parts.join(" · ") : qsTr("执行完成")
                            }
                            color: window.secondaryInk
                            font.pixelSize: 12
                            wrapMode: Text.WordWrap
                        }
                    }
                }
                Text {
                    anchors.centerIn: parent
                    visible: (concurrencyDetailPopup.detail.workers || []).length === 0
                    text: qsTr("没有线程执行明细")
                    color: window.secondaryInk
                    font.pixelSize: 12
                }
            }
        }
    }
}
