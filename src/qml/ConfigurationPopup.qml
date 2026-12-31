import QtQuick 2.14
import QtQuick.Controls 2.14
import QtQuick.Layouts 1.14
import "NumberFormat.js" as NumberFormat

Popup {
    id: configurationPopup
    property var window: null
    property int lastSyncedModelRevision: -1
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
                    onClicked: configurationPopup.close()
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
                        text: qsTr("型号与代码")
                        color: window.ink
                        font.pixelSize: 21
                        font.weight: Font.Bold
                    }
                    Text {
                        text: qsTr("选择模型包、编辑对象代码并完成编译")
                        color: window.secondaryInk
                        font.pixelSize: 12
                    }
                }
                Item { Layout.fillWidth: true }
                AppButton {
                    text: appController.compileBusy ? qsTr("正在编译…") : qsTr("编译全部型号")
                    implicitWidth: 118
                    implicitHeight: 36
                    enabled: appController.modelCount > 0 && !appController.compileBusy
                    onClicked: appController.compileAllModelsInQml(codeEditor.text)
                    contentItem: Text {
                        text: parent.text
                        color: window.tealDark
                        opacity: parent.enabled ? 1 : 0.6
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
            id: configurationBody
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.margins: window.width < 1350 ? 12 : 18
            spacing: window.width < 1350 ? 10 : 16

            Rectangle {
                // 逻辑宽度不足设计基准(1920)时按比例收窄，把宽度让给中间的代码框，
                // 保证代码框右侧仍有留白、长行不出现横向滚动条。
                Layout.preferredWidth: window.width < 1350
                                       ? 172
                                       : (window.width < 1500 ? 196 : Math.min(238, Math.max(200, window.width * 0.13)))
                Layout.fillHeight: true
                radius: 9
                color: "white"
                border.color: window.line

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 14
                    spacing: 8
                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            text: qsTr("型号列表")
                            color: window.ink
                            font.pixelSize: 16
                            font.weight: Font.Bold
                        }
                        Item { Layout.fillWidth: true }
                        Text {
                            text: appController.modelCount
                            color: window.secondaryInk
                            font.pixelSize: 12
                        }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 7
                        AppButton {
                            Layout.fillWidth: true
                            implicitHeight: 38
                            text: qsTr("＋ 添加型号")
                            onClicked: appController.addModelInQml()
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
                                color: parent.pressed ? window.tealDark
                                                      : (parent.hovered ? "#10a89b" : window.teal)
                            }
                        }
                        AppButton {
                            implicitWidth: 38
                            implicitHeight: 38
                            text: "×"
                            enabled: appController.selectedModelIndex >= 0
                            onClicked: removeModelDialog.open()
                            ToolTip.visible: hovered
                            ToolTip.text: qsTr("删除当前型号")
                            contentItem: Text {
                                text: parent.text
                                color: window.red
                                opacity: parent.enabled ? 1 : 0.4
                                font.pixelSize: 20
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                            }
                            background: Rectangle {
                                radius: 6
                                color: parent.hovered ? "#fff0f1" : "white"
                                border.color: "#efc4c8"
                            }
                        }
                    }
                    Text {
                        visible: appController.modelCount === 0
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        text: qsTr("暂无型号")
                        color: window.secondaryInk
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                    Repeater {
                        model: appController.models
                        delegate: Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 58
                            implicitHeight: 58
                            height: 58
                            radius: 7
                            color: appController.selectedModelIndex === modelData.index
                                   ? window.tealPale
                                   : (configModelMouse.containsMouse ? "#f6f8fa" : "white")
                            border.color: appController.selectedModelIndex === modelData.index
                                          ? "#74cdc5" : window.line
                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 10
                                spacing: 9
                                Rectangle {
                                    width: 10
                                    height: 10
                                    radius: 5
                                    color: modelData.compiled ? window.green : window.amber
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 1
                                    Text {
                                        Layout.fillWidth: true
                                        text: modelData.name
                                        elide: Text.ElideRight
                                        color: window.ink
                                        font.pixelSize: 13
                                        font.weight: Font.DemiBold
                                    }
                                    Text {
                                        text: modelData.compiled ? qsTr("编译成功") : qsTr("需要配置或编译")
                                        color: modelData.compiled ? window.green : window.amber
                                        font.pixelSize: 11
                                    }
                                }
                                Text {
                                    text: "›"
                                    color: window.secondaryInk
                                    font.pixelSize: 20
                                }
                            }
                            MouseArea {
                                id: configModelMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    codeEditor.focus = false
                                    appController.selectModel(modelData.index)
                                }
                            }
                        }
                    }
                    Item { Layout.fillHeight: true }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 12

                Rectangle {
                    Layout.fillWidth: true
                    height: window.width < 1350 ? 72 : 88
                    radius: 9
                    color: "white"
                    border.color: window.line
                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: window.width < 1350 ? 12 : 16
                        spacing: window.width < 1350 ? 10 : 14
                        Rectangle {
                            width: window.width < 1350 ? 36 : 42
                            height: width
                            radius: width / 2
                            color: window.tealPale
                            Text {
                                anchors.centerIn: parent
                                text: "◇"
                                color: window.teal
                                font.pixelSize: window.width < 1350 ? 17 : 20
                                font.weight: Font.Bold
                            }
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2
                            Text {
                                text: appController.selectedModelName.length > 0
                                      ? appController.selectedModelName : qsTr("请选择型号")
                                color: window.ink
                                font.pixelSize: window.width < 1350 ? 15 : 17
                                font.weight: Font.Bold
                            }
                            Text {
                                Layout.fillWidth: true
                                text: appController.selectedPackageDir.length > 0
                                      ? appController.selectedPackageDir
                                      : qsTr("尚未选择模型包路径")
                                color: appController.selectedPackageDir.length > 0
                                       ? window.secondaryInk : window.amber
                                font.pixelSize: 12
                                elide: Text.ElideMiddle
                            }
                        }
                        AppButton {
                            text: qsTr("查看内容")
                            implicitWidth: window.width < 1350 ? 80 : 88
                            implicitHeight: window.width < 1350 ? 32 : 36
                            enabled: appController.selectedPackageDir.length > 0
                            onClicked: packageContentsPopup.open()
                        }
                        AppButton {
                            text: appController.selectedPackageDir.length > 0
                                  ? qsTr("重新选择") : qsTr("选择模型包")
                            implicitWidth: window.width < 1350 ? 98 : 112
                            implicitHeight: window.width < 1350 ? 32 : 36
                            enabled: appController.selectedModelIndex >= 0
                            onClicked: appController.browseSelectedPackage()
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

                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.minimumHeight: 350
                    radius: 9
                    color: "white"
                    border.color: window.line
                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 14
                        spacing: 10
                        RowLayout {
                            Layout.fillWidth: true
                            Text {
                                text: qsTr("对象生命周期代码")
                                color: window.ink
                                font.pixelSize: window.width < 1350 ? 15 : 16
                                font.weight: Font.Bold
                            }
                            Text {
                                // 提示文案必须可省略、且不参与最小宽度：
                                // 它不可换行时会给整列定下 500+ 的最小宽度，窗口一旦
                                // 装不下，整列（含代码卡片）就被撑宽、盖掉右侧 16px 间距。
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                elide: Text.ElideRight
                                text: qsTr("MoCreate / MoInit / MoStep / MoDestroy · 所有测试项共用")
                                color: window.secondaryInk
                                font.pixelSize: 11
                            }
                            Item { Layout.fillWidth: true }
                            AppButton {
                                text: qsTr("保存代码")
                                implicitWidth: window.width < 1350 ? 76 : 88
                                implicitHeight: window.width < 1350 ? 28 : 32
                                enabled: appController.selectedModelIndex >= 0
                                onClicked: appController.saveSelectedUserMain(codeEditor.text)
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
                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: window.width < 1350 ? 40 : 44
                            radius: 6
                            color: "#f8fafc"
                            border.color: window.line
                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 12
                                spacing: 8

                                Row {
                                    Layout.alignment: Qt.AlignVCenter
                                    spacing: 6
                                    Text {
                                        text: qsTr("步进参数")
                                        color: window.ink
                                        font.pixelSize: 12
                                        font.weight: Font.DemiBold
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                    Text {
                                        text: qsTr("(多项测试共用)")
                                        color: window.secondaryInk
                                        font.pixelSize: 11
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: window.width >= 1350
                                    }
                                }

                                Item { Layout.fillWidth: true }

                                Row {
                                    Layout.alignment: Qt.AlignVCenter
                                    spacing: 6

                                    Text {
                                        text: qsTr("步数")
                                        color: window.ink
                                        font.pixelSize: 12
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                    AppSpinBox {
                                        id: runtimeStepsBox
                                        from: 1
                                        to: 100000
                                        stepSize: 1
                                        editable: true
                                        implicitWidth: 92
                                        implicitHeight: 28
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                    Text {
                                        text: qsTr("步长 dt")
                                        color: window.ink
                                        font.pixelSize: 12
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                    AppTextField {
                                        id: runtimeDtField
                                        implicitWidth: 68
                                        implicitHeight: 28
                                        font.pixelSize: 12
                                        validator: DoubleValidator { bottom: 0.000001; top: 60.0 }
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                    AppButton {
                                        text: qsTr("应用")
                                        implicitWidth: 54
                                        implicitHeight: 28
                                        enabled: appController.selectedModelIndex >= 0
                                        anchors.verticalCenter: parent.verticalCenter
                                        onClicked: appController.saveStepSettings(
                                            runtimeStepsBox.value, Number(runtimeDtField.text))
                                    }
                                }
                            }
                        }
                        Rectangle {
                            id: codeEditorFrame
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            // 代码行较长时编辑器会有几百像素的隐式最小宽度，
                            // 若不加限制，窄窗口下它会溢出到中间列之外、被右侧
                            // 「随机变量」卡片盖住（右边框、滚动条、右侧留白都看不见）。
                            // 这里放开最小宽度，让它老实收在中间列内、由横向滚动条
                            // 承接超宽内容，小窗与满屏的观感保持一致。
                            Layout.minimumWidth: 0
                            radius: 6
                            color: "#111d27"
                            border.color: codeEditor.activeFocus ? window.teal : "#2f4658"
                            clip: true

                            // ---------- 代码补全：头文件符号 / 关键字 / 文档内标识符 ----------
                            property int completionIndex: 0
                            property string completionPrefix: ""
                            readonly property var completionKeywords: [
                                "MoCreate", "MoInit", "MoStep", "MoDestroy",
                                "double", "int", "float", "bool", "char", "void", "auto", "const",
                                "struct", "class", "enum", "union", "typedef", "namespace", "return",
                                "static", "inline", "extern", "template", "typename", "sizeof",
                                "if", "else", "for", "while", "switch", "case", "break", "continue",
                                "true", "false", "nullptr", "new", "delete", "public", "private",
                                "protected", "virtual", "override", "constexpr", "std", "vector",
                                "string", "size_t", "uint32_t", "int32_t", "uint64_t", "int64_t"
                            ]

                            function wordBeforeCursor() {
                                var head = codeEditor.text.substring(0, codeEditor.cursorPosition)
                                var matched = head.match(/[A-Za-z_][A-Za-z0-9_]*$/)
                                return matched ? matched[0] : ""
                            }
                            function refreshCompletion() {
                                if (!codeEditor.activeFocus) {
                                    completionModel.clear()
                                    return
                                }
                                var prefix = wordBeforeCursor()
                                completionPrefix = prefix
                                if (prefix.length < 2 || prefix.length > 40) {
                                    completionModel.clear()
                                    return
                                }
                                var picked = []
                                var seen = {}
                                function offer(word) {
                                    if (!word || word.length <= prefix.length || seen[word]) return
                                    if (word.indexOf(prefix) !== 0) return
                                    seen[word] = true
                                    picked.push(word)
                                }
                                var symbols = appController.selectedHeaderSymbols()
                                for (var i = 0; i < symbols.length; ++i)
                                    offer(symbols[i])
                                if (picked.length < 40) {
                                    for (var k = 0; k < completionKeywords.length; ++k)
                                        offer(completionKeywords[k])
                                }
                                var words = codeEditor.text.match(/[A-Za-z_][A-Za-z0-9_]*/g) || []
                                for (var w = 0; w < words.length && picked.length < 80; ++w)
                                    offer(words[w])
                                picked.sort()
                                completionModel.clear()
                                for (var p = 0; p < picked.length && p < 60; ++p)
                                    completionModel.append({ "word": picked[p] })
                                completionIndex = 0
                            }
                            function moveCompletion(step) {
                                if (completionModel.count === 0) return
                                completionIndex = (completionIndex + step + completionModel.count)
                                                  % completionModel.count
                            }
                            function acceptCompletion() {
                                if (completionModel.count === 0) return
                                var word = completionModel.get(completionIndex).word
                                if (completionPrefix.length > 0) {
                                    codeEditor.remove(codeEditor.cursorPosition - completionPrefix.length,
                                                      codeEditor.cursorPosition)
                                }
                                codeEditor.insert(codeEditor.cursorPosition, word)
                                completionModel.clear()
                            }

                            ListModel { id: completionModel }

                            Timer {
                                id: completionDebounceTimer
                                interval: 100
                                repeat: false
                                onTriggered: codeEditorFrame.refreshCompletion()
                            }

                            RowLayout {
                                anchors.fill: parent
                                spacing: 0
                                Rectangle {
                                    Layout.preferredWidth: 46
                                    Layout.fillHeight: true
                                    color: "#0d1720"
                                    clip: true
                                    border.color: "#263946"
                                    Text {
                                        x: 0
                                        y: 12 - (codeScroll.contentItem ? codeScroll.contentItem.contentY : 0)
                                        width: parent.width - 8
                                        text: {
                                            var rows = []
                                            for (var line = 1; line <= codeEditor.lineCount; ++line)
                                                rows.push(line)
                                            return rows.join("\n")
                                        }
                                        color: "#64788a"
                                        font.family: "Consolas"
                                        font.pixelSize: 13
                                        horizontalAlignment: Text.AlignRight
                                    }
                                }
                                ScrollView {
                                    id: codeScroll
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    // 同上：不再沿用文本内容撑出的最小宽度。
                                    Layout.minimumWidth: 0
                                    clip: true
                                    ScrollBar.horizontal.policy: ScrollBar.AsNeeded
                                    ScrollBar.vertical.policy: ScrollBar.AsNeeded
                                    TextArea {
                                        id: codeEditor
                                        enabled: appController.selectedModelIndex >= 0
                                        selectByMouse: true
                                        persistentSelection: true
                                        hoverEnabled: true
                                        wrapMode: TextEdit.NoWrap
                                        color: "#d9e7f5"
                                        selectionColor: "#2d647a"
                                        selectedTextColor: "white"
                                        font.family: "Consolas"
                                        font.pixelSize: 13
                                        leftPadding: 12
                                        rightPadding: 14
                                        topPadding: 12
                                        bottomPadding: 12
                                        Keys.onPressed: {
                                            if (completionModel.count > 0) {
                                                if (event.key === Qt.Key_Down) {
                                                    codeEditorFrame.moveCompletion(1)
                                                    event.accepted = true
                                                    return
                                                }
                                                if (event.key === Qt.Key_Up) {
                                                    codeEditorFrame.moveCompletion(-1)
                                                    event.accepted = true
                                                    return
                                                }
                                                if (event.key === Qt.Key_Tab
                                                        || event.key === Qt.Key_Return
                                                        || event.key === Qt.Key_Enter) {
                                                    codeEditorFrame.acceptCompletion()
                                                    event.accepted = true
                                                    return
                                                }
                                                if (event.key === Qt.Key_Escape) {
                                                    completionModel.clear()
                                                    event.accepted = true
                                                    return
                                                }
                                            }
                                            if (event.key === Qt.Key_Tab) {
                                                codeEditor.insert(codeEditor.cursorPosition, "    ")
                                                event.accepted = true
                                            }
                                        }
                                        onCursorPositionChanged: completionDebounceTimer.restart()
                                        onTextChanged: completionDebounceTimer.restart()
                                        onActiveFocusChanged: {
                                            if (!activeFocus) {
                                                completionDebounceTimer.stop()
                                                completionModel.clear()
                                            }
                                        }
                                        Component.onCompleted:
                                            appController.attachCppHighlighter(codeEditor.textDocument)
                                        background: Rectangle {
                                            color: "#14202b"
                                            Rectangle {
                                                x: 0
                                                y: codeEditor.cursorRectangle.y
                                                width: parent.width
                                                height: Math.max(18, codeEditor.cursorRectangle.height)
                                                color: "#192c39"
                                                visible: codeEditor.activeFocus
                                            }
                                        }
                                    }
                                }
                            }

                            Rectangle {
                                id: completionBox
                                z: 40
                                visible: completionModel.count > 0
                                readonly property point caretPos: codeEditor.mapToItem(
                                    codeEditorFrame,
                                    codeEditor.cursorRectangle.x,
                                    codeEditor.cursorRectangle.y + codeEditor.cursorRectangle.height)
                                width: 300
                                height: Math.min(completionList.contentHeight + 8, 180)
                                x: Math.max(6, Math.min(caretPos.x, codeEditorFrame.width - width - 6))
                                y: Math.max(6, Math.min(caretPos.y + 2,
                                                       codeEditorFrame.height - height - 6))
                                radius: 6
                                color: "#16232e"
                                border.color: "#3d5c72"
                                clip: true
                                ListView {
                                    id: completionList
                                    anchors.fill: parent
                                    anchors.margins: 4
                                    clip: true
                                    model: completionModel
                                    currentIndex: codeEditorFrame.completionIndex
                                    highlightMoveDuration: 0
                                    onCurrentIndexChanged: if (currentIndex >= 0)
                                                               positionViewAtIndex(currentIndex, ListView.Contain)
                                    delegate: Rectangle {
                                        width: ListView.view.width
                                        height: 24
                                        radius: 4
                                        color: index === codeEditorFrame.completionIndex
                                               ? "#1d4a55" : "transparent"
                                        Text {
                                            anchors.left: parent.left
                                            anchors.leftMargin: 8
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: model.word
                                            color: index === codeEditorFrame.completionIndex
                                                   ? "#7fe3d6" : "#c3d3e2"
                                            font.family: "Consolas"
                                            font.pixelSize: 12
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: window.width < 1350 ? 48 : 58
                    radius: 8
                    color: appController.configurationMessage.indexOf(qsTr("失败")) >= 0
                           ? "#fff0f1" : "#eef8fb"
                    border.color: appController.configurationMessage.indexOf(qsTr("失败")) >= 0
                                  ? "#f1c2c6" : "#cfe5ed"
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 12
                        spacing: 10
                        Text {
                            Layout.fillWidth: true
                            text: appController.configurationMessage.length > 0
                                  ? appController.configurationMessage
                                  : qsTr("保存代码并完成编译后，即可返回工作台执行一键预检。")
                            color: window.secondaryInk
                            elide: Text.ElideRight
                            font.pixelSize: 12
                        }
                        AppButton {
                            text: appController.compileBusy ? qsTr("正在编译…") : qsTr("保存并编译")
                            implicitWidth: window.width < 1350 ? 116 : 132
                            implicitHeight: window.width < 1350 ? 34 : 40
                            enabled: appController.selectedModelIndex >= 0 && !appController.compileBusy
                            onClicked: appController.compileSelectedModel(codeEditor.text)
                            contentItem: Text {
                                text: parent.text
                                color: "white"
                                opacity: parent.enabled ? 1 : 0.7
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
            }

            ColumnLayout {
                id: configurationRightColumn
                // 右侧区域：明确关闭 fillWidth，锁定宽度，避免挤占中间代码编辑区
                Layout.fillWidth: false
                Layout.preferredWidth: window.width < 1350
                                       ? 350
                                       : (window.width < 1500 ? 380 : Math.min(460, Math.max(380, window.width * 0.25)))
                Layout.maximumWidth: 460
                Layout.fillHeight: true
                spacing: window.width < 1350 ? 10 : 14

                // 卡片 1：随机变量配置表
                Rectangle {
                    id: randomVariablesCard
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.min(320, Math.max(190, (appController.selectedRandomVars ? appController.selectedRandomVars.length : 0) * 38 + 140))
                    radius: 9
                    color: "white"
                    border.color: window.line

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 12
                        spacing: 8

                        RowLayout {
                            Layout.fillWidth: true
                            RowLayout {
                                spacing: 6
                                Text {
                                    text: qsTr("随机变量")
                                    color: window.ink
                                    font.pixelSize: 15
                                    font.weight: Font.Bold
                                }
                                Rectangle {
                                    radius: 8
                                    height: 18
                                    implicitWidth: varCountText.implicitWidth + 10
                                    color: "#f1f5f9"
                                    Text {
                                        id: varCountText
                                        anchors.centerIn: parent
                                        text: (appController.selectedRandomVars ? appController.selectedRandomVars.length : 0) + qsTr(" 项")
                                        color: "#64748b"
                                        font.pixelSize: 10
                                        font.weight: Font.Medium
                                    }
                                }
                            }
                            Item { Layout.fillWidth: true }
                            AppButton {
                                text: qsTr("＋ 添加")
                                implicitWidth: 72
                                implicitHeight: 28
                                enabled: appController.selectedModelIndex >= 0
                                onClicked: appController.addRandomVariable()
                                contentItem: Text {
                                    text: parent.text
                                    color: window.tealDark
                                    font.pixelSize: 11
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
                            Layout.fillWidth: true
                            text: qsTr("每次运行自动在范围间取值；在 UserMain 中通过 R.变量名 使用。")
                            color: window.secondaryInk
                            wrapMode: Text.WordWrap
                            font.pixelSize: 11
                        }

                        // 统一表头背景条：确保与下方数据行左右外边距、列宽、间距完全一致，像素级对齐
                        Rectangle {
                            Layout.fillWidth: true
                            height: 28
                            radius: 4
                            color: "#f1f5f9"
                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 6
                                anchors.rightMargin: 6
                                spacing: 4
                                Text {
                                    Layout.preferredWidth: window.width < 1350 ? 24 : 28
                                    text: qsTr("启用")
                                    color: "#475569"
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                    horizontalAlignment: Text.AlignHCenter
                                }
                                Text {
                                    Layout.fillWidth: true
                                    Layout.minimumWidth: window.width < 1350 ? 68 : 80
                                    leftPadding: 4
                                    text: qsTr("变量名")
                                    color: "#475569"
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                }
                                Text {
                                    Layout.preferredWidth: window.width < 1350 ? 66 : 76
                                    text: qsTr("类型")
                                    color: "#475569"
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                    horizontalAlignment: Text.AlignHCenter
                                }
                                Text {
                                    Layout.preferredWidth: window.width < 1350 ? 48 : 54
                                    text: qsTr("最小值")
                                    color: "#475569"
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                    horizontalAlignment: Text.AlignHCenter
                                }
                                Text {
                                    Layout.preferredWidth: window.width < 1350 ? 48 : 54
                                    text: qsTr("最大值")
                                    color: "#475569"
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                    horizontalAlignment: Text.AlignHCenter
                                }
                                Text {
                                    Layout.preferredWidth: window.width < 1350 ? 24 : 26
                                    text: qsTr("操作")
                                    color: "#475569"
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                    horizontalAlignment: Text.AlignHCenter
                                }
                            }
                        }

                        ScrollView {
                            id: randomVarsScroll
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            clip: true
                            ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                            ScrollBar.vertical.policy: ScrollBar.AsNeeded
                            ColumnLayout {
                                width: randomVarsScroll.availableWidth
                                spacing: 4
                                Repeater {
                                    model: appController.selectedRandomVars
                                    delegate: Rectangle {
                                        id: randomVariableRow
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 34
                                        radius: 4
                                        color: "#f8fafc"
                                        border.color: "#e2e8f0"

                                        function saveVariable() {
                                            appController.updateRandomVariable(
                                                index,
                                                enabledCheck.checked,
                                                nameField.text,
                                                typeField.currentText,
                                                Number(minField.text),
                                                Number(maxField.text))
                                        }

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 6
                                            anchors.rightMargin: 6
                                            spacing: 4

                                            Item {
                                                Layout.preferredWidth: window.width < 1350 ? 24 : 28
                                                Layout.preferredHeight: 24
                                                CheckBox {
                                                    id: enabledCheck
                                                    text: ""
                                                    checked: modelData.enabled
                                                    anchors.centerIn: parent
                                                    implicitWidth: 18
                                                    implicitHeight: 18
                                                    indicator: Rectangle {
                                                        implicitWidth: 18
                                                        implicitHeight: 18
                                                        radius: 4
                                                        color: enabledCheck.checked ? window.teal : "white"
                                                        border.color: enabledCheck.checked ? window.teal : "#94a3b8"
                                                        AppIcon {
                                                            visible: enabledCheck.checked
                                                            name: "check"
                                                            size: 11
                                                            color: "white"
                                                            anchors.centerIn: parent
                                                        }
                                                    }
                                                    ToolTip.visible: hovered
                                                    ToolTip.text: qsTr("是否在运行时生成该随机变量")
                                                    onClicked: randomVariableRow.saveVariable()
                                                }
                                            }

                                            TextField {
                                                id: nameField
                                                Layout.fillWidth: true
                                                Layout.minimumWidth: window.width < 1350 ? 68 : 80
                                                implicitHeight: 26
                                                text: modelData.name
                                                placeholderText: qsTr("变量名")
                                                selectByMouse: true
                                                color: window.ink
                                                selectionColor: window.tealPale
                                                selectedTextColor: window.ink
                                                font.pixelSize: 11
                                                leftPadding: 6
                                                rightPadding: 6
                                                background: Rectangle {
                                                    radius: 4
                                                    color: "white"
                                                    border.color: nameField.activeFocus ? window.teal : "#cbd5e1"
                                                }
                                                ToolTip.visible: hovered && text.length > 0
                                                ToolTip.text: qsTr("代码中使用：R.%1").arg(text)
                                                onEditingFinished: randomVariableRow.saveVariable()
                                            }

                                            AppComboBox {
                                                id: typeField
                                                Layout.preferredWidth: window.width < 1350 ? 66 : 76
                                                implicitHeight: 26
                                                model: ["double", "int"]
                                                currentIndex: modelData.type === "int" ? 1 : 0
                                                font.pixelSize: 11
                                                contentItem: Text {
                                                    leftPadding: 6
                                                    rightPadding: 16
                                                    text: typeField.currentText
                                                    color: window.ink
                                                    font.pixelSize: 11
                                                    verticalAlignment: Text.AlignVCenter
                                                    elide: Text.ElideRight
                                                }
                                                indicator: Text {
                                                    x: typeField.width - width - 4
                                                    y: (typeField.height - height) / 2
                                                    text: "▾"
                                                    color: "#64748b"
                                                    font.pixelSize: 10
                                                }
                                                delegate: ItemDelegate {
                                                    width: typeField.width
                                                    height: 28
                                                    highlighted: typeField.highlightedIndex === index
                                                    contentItem: Text {
                                                        text: modelData
                                                        color: window.ink
                                                        font.pixelSize: 11
                                                        leftPadding: 6
                                                        verticalAlignment: Text.AlignVCenter
                                                    }
                                                    background: Rectangle {
                                                        color: parent.highlighted ? window.tealPale : "white"
                                                    }
                                                }
                                                popup: Popup {
                                                    y: typeField.height + 1
                                                    width: typeField.width
                                                    implicitHeight: contentItem.implicitHeight + 2
                                                    padding: 1
                                                    contentItem: ListView {
                                                        clip: true
                                                        implicitHeight: contentHeight
                                                        model: typeField.popup.visible ? typeField.delegateModel : null
                                                        currentIndex: typeField.highlightedIndex
                                                    }
                                                    background: Rectangle {
                                                        radius: 4
                                                        color: "white"
                                                        border.color: window.teal
                                                    }
                                                }
                                                background: Rectangle {
                                                    radius: 4
                                                    color: "white"
                                                    border.color: typeField.activeFocus ? window.teal : "#cbd5e1"
                                                }
                                                onActivated: randomVariableRow.saveVariable()
                                            }

                                            TextField {
                                                id: minField
                                                Layout.preferredWidth: window.width < 1350 ? 48 : 54
                                                implicitHeight: 26
                                                text: modelData.minimum
                                                selectByMouse: true
                                                validator: DoubleValidator { }
                                                color: window.ink
                                                horizontalAlignment: Text.AlignHCenter
                                                font.pixelSize: 11
                                                background: Rectangle {
                                                    radius: 4
                                                    color: "white"
                                                    border.color: minField.activeFocus ? window.teal : "#cbd5e1"
                                                }
                                                ToolTip.visible: hovered
                                                ToolTip.text: qsTr("随机范围最小值")
                                                onEditingFinished: randomVariableRow.saveVariable()
                                            }

                                            TextField {
                                                id: maxField
                                                Layout.preferredWidth: window.width < 1350 ? 48 : 54
                                                implicitHeight: 26
                                                text: modelData.maximum
                                                selectByMouse: true
                                                validator: DoubleValidator { }
                                                color: window.ink
                                                horizontalAlignment: Text.AlignHCenter
                                                font.pixelSize: 11
                                                background: Rectangle {
                                                    radius: 4
                                                    color: "white"
                                                    border.color: maxField.activeFocus ? window.teal : "#cbd5e1"
                                                }
                                                ToolTip.visible: hovered
                                                ToolTip.text: qsTr("随机范围最大值")
                                                onEditingFinished: randomVariableRow.saveVariable()
                                            }

                                            AppButton {
                                                Layout.preferredWidth: window.width < 1350 ? 24 : 26
                                                Layout.preferredHeight: 24
                                                text: "×"
                                                onClicked: appController.removeRandomVariable(index)
                                                ToolTip.visible: hovered
                                                ToolTip.text: qsTr("删除该变量")
                                                contentItem: Text {
                                                    text: parent.text
                                                    color: parent.hovered ? window.red : "#94a3b8"
                                                    font.pixelSize: 16
                                                    font.weight: Font.Bold
                                                    horizontalAlignment: Text.AlignHCenter
                                                    verticalAlignment: Text.AlignVCenter
                                                }
                                                background: Rectangle {
                                                    radius: 4
                                                    color: parent.hovered ? window.redPale : "transparent"
                                                    border.color: parent.hovered ? "#fca5a5" : "transparent"
                                                }
                                            }
                                        }
                                    }
                                }
                                Text {
                                    visible: !appController.selectedRandomVars || appController.selectedRandomVars.length === 0
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 72
                                    text: qsTr("暂无随机变量\n点击上方“＋ 添加”创建变量")
                                    color: window.secondaryInk
                                    horizontalAlignment: Text.AlignHCenter
                                    verticalAlignment: Text.AlignVCenter
                                    font.pixelSize: 11
                                    lineHeight: 1.3
                                }
                            }
                        }
                    }
                }

                // 卡片 2：编译与构建终端日志（自适应填充全部剩余高度，绝不留下空白深渊）
                Rectangle {
                    id: compileLogCard
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.minimumHeight: 180
                    radius: 9
                    color: "white"
                    border.color: window.line

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 12
                        spacing: 8

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            AppIcon {
                                name: "report"
                                size: 15
                                color: window.teal
                            }

                            Text {
                                text: qsTr("编译与构建日志")
                                color: window.ink
                                font.pixelSize: 14
                                font.weight: Font.Bold
                            }

                            Rectangle {
                                radius: 10
                                height: 20
                                implicitWidth: compileBadgeText.implicitWidth + 14
                                color: appController.compileBusy
                                       ? "#fef3c7"
                                       : (appController.configurationMessage.indexOf(qsTr("失败")) >= 0
                                          ? "#fee2e2"
                                          : (appController.compileLog.length > 0 ? "#e6f7f5" : "#f1f5f9"))
                                border.color: appController.compileBusy
                                              ? "#fcd34d"
                                              : (appController.configurationMessage.indexOf(qsTr("失败")) >= 0
                                                 ? "#fca5a5"
                                                 : (appController.compileLog.length > 0 ? "#78cfc7" : "#cbd5e1"))
                                Text {
                                    id: compileBadgeText
                                    anchors.centerIn: parent
                                    text: appController.compileBusy
                                          ? qsTr("构建中…")
                                          : (appController.configurationMessage.indexOf(qsTr("失败")) >= 0
                                             ? qsTr("编译失败")
                                             : (appController.compileLog.length > 0 ? qsTr("已编译") : qsTr("待编译")))
                                    color: appController.compileBusy
                                           ? "#b45309"
                                           : (appController.configurationMessage.indexOf(qsTr("失败")) >= 0
                                              ? "#b91c1c"
                                              : (appController.compileLog.length > 0 ? window.tealDark : "#64748b"))
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                }
                            }

                            Item { Layout.fillWidth: true }

                            AppButton {
                                visible: appController.compileLog.length > 0
                                implicitWidth: 64
                                implicitHeight: 22
                                text: qsTr("复制日志")
                                onClicked: {
                                    compileLogArea.selectAll()
                                    compileLogArea.copy()
                                    compileLogArea.deselect()
                                }
                                contentItem: Text {
                                    text: parent.text
                                    color: window.tealDark
                                    font.pixelSize: 11
                                    horizontalAlignment: Text.AlignHCenter
                                    verticalAlignment: Text.AlignVCenter
                                }
                                background: Rectangle {
                                    radius: 4
                                    color: parent.hovered ? window.tealPale : "#f1f5f9"
                                    border.color: "#cbd5e1"
                                }
                            }

                            Text {
                                visible: appController.compileLog.length === 0
                                text: qsTr("可选中复制")
                                color: window.secondaryInk
                                font.pixelSize: 11
                            }
                        }

                        // 终端暗黑代码风格控制台，高对比度且专业护眼
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: 6
                            color: "#0f172a"
                            border.color: "#1e293b"
                            clip: true

                            ScrollView {
                                id: compileLogScroll
                                anchors.fill: parent
                                anchors.margins: 8
                                ScrollBar.horizontal.policy: ScrollBar.AsNeeded
                                ScrollBar.vertical.policy: ScrollBar.AsNeeded

                                TextArea {
                                    id: compileLogArea
                                    width: compileLogScroll.availableWidth
                                    readOnly: true
                                    selectByMouse: true
                                    text: appController.compileLog.length > 0
                                          ? appController.compileLog
                                          : qsTr("// 编译控制台就绪\n// 点击中间区域下方【保存并编译】按钮开始构建模型\n// 此处将实时输出 MSVC 编译细节与依赖项复制状态。")
                                    wrapMode: TextArea.Wrap
                                    color: appController.compileLog.length > 0 ? "#e2e8f0" : "#64748b"
                                    font.family: "Consolas"
                                    font.pixelSize: 11
                                    background: Rectangle { color: "#0f172a" }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    onOpened: {
        window.closeOtherPages(configurationPopup)
        if (appController.selectedModelIndex < 0 && appController.modelCount > 0)
            appController.selectModel(0)
        codeEditor.text = appController.selectedUserMain
        configurationPopup.lastSyncedModelRevision = appController.modelSyncRevision
        runtimeStepsBox.value = appController.selectedMultiObjectSteps
        runtimeDtField.text = String(appController.selectedMultiObjectDt)
    }

    Connections {
        target: appController
        onModelDetailsChanged: {
            if (appController.modelSyncRevision !== configurationPopup.lastSyncedModelRevision) {
                if (codeScroll && codeScroll.contentItem) {
                    codeScroll.contentItem.contentY = 0
                    codeScroll.contentItem.contentX = 0
                }
            }
        }
    }

    Popup {
        id: packageContentsPopup
        parent: Overlay.overlay
        property string fileFilter: qsTr("全部")
        width: Math.min(window.width - (window.width < 1350 ? 40 : 100), 860)
        height: Math.min(window.overlayAvailableHeight - (window.overlayAvailableHeight < 700 ? 20 : 50), 720)
        x: Math.round((window.width - width) / 2)
        y: Math.max(8, Math.round((window.overlayAvailableHeight - height) / 2))
        padding: 0
        modal: true
        focus: true
        closePolicy: Popup.CloseOnEscape
        background: Rectangle {
            radius: 11
            color: "white"
            border.color: window.line
        }

        contentItem: ColumnLayout {
            spacing: 0
            PopupHeader {
                title: qsTr("模型包内容")
                subtitle: appController.selectedPackageDir
                badge: Component {
                    Rectangle {
                        implicitWidth: packageLayoutText.implicitWidth + 24
                        implicitHeight: 28
                        radius: 14
                        color: appController.selectedPackageLayoutValid ? window.greenPale : window.amberPale
                        Text {
                            id: packageLayoutText
                            anchors.centerIn: parent
                            text: appController.selectedPackageLayoutValid ? qsTr("结构有效") : qsTr("结构不完整")
                            color: appController.selectedPackageLayoutValid ? window.green : window.amber
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                        }
                    }
                }
                onCloseRequested: packageContentsPopup.close()
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: false
                Layout.minimumHeight: 52
                Layout.preferredHeight: 52
                Layout.maximumHeight: 52
                Layout.margins: 14
                radius: 7
                color: "#f8fafc"
                border.color: window.line
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    Text {
                        Layout.fillWidth: true
                        text: appController.selectedPackageSummary
                        color: window.secondaryInk
                        font.pixelSize: 11
                        elide: Text.ElideRight
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: false
                Layout.minimumHeight: 34
                Layout.preferredHeight: 34
                Layout.maximumHeight: 34
                Layout.leftMargin: 14
                Layout.rightMargin: 14
                spacing: 7
                Repeater {
                    model: [qsTr("全部"), qsTr("头文件"), "LIB", "DLL"]
                    delegate: AppButton {
                        text: modelData
                        implicitWidth: 76
                        implicitHeight: 32
                        onClicked: packageContentsPopup.fileFilter = modelData
                        contentItem: Text {
                            text: parent.text
                            color: packageContentsPopup.fileFilter === parent.text ? "white" : window.secondaryInk
                            font.pixelSize: 11
                            font.weight: packageContentsPopup.fileFilter === parent.text ? Font.DemiBold : Font.Normal
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                        }
                        background: Rectangle {
                            radius: 16
                            color: packageContentsPopup.fileFilter === parent.text ? window.teal : "white"
                            border.color: packageContentsPopup.fileFilter === parent.text ? window.teal : window.line
                        }
                    }
                }
                Item { Layout.fillWidth: true }
                AppButton {
                    text: qsTr("取消全部头文件")
                    implicitWidth: 140
                    implicitHeight: 32
                    onClicked: appController.selectAllPackageHeaders(false)
                }
                AppButton {
                    text: qsTr("选择全部头文件")
                    implicitWidth: 140
                    implicitHeight: 32
                    onClicked: appController.selectAllPackageHeaders(true)
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.margins: 14
                radius: 8
                color: "#f8fafc"
                border.color: window.line
                ListView {
                    id: packageListView
                    anchors.fill: parent
                    anchors.margins: 8
                    clip: true
                    spacing: 6
                    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                            model: {
                                var all = appController.selectedPackageContents
                                if (packageContentsPopup.fileFilter === qsTr("全部")) return all
                                var filtered = []
                                for (var i = 0; i < all.length; ++i)
                                    if (all[i].kind === packageContentsPopup.fileFilter) filtered.push(all[i])
                                return filtered
                            }
                    delegate: Rectangle {
                        width: ListView.view.width - (packageListView.contentHeight > packageListView.height ? 10 : 0)
                        height: 56
                                radius: 6
                                color: "white"
                                border.color: window.line
                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 12
                                    spacing: 10
                                    Rectangle {
                                        Layout.preferredWidth: 42
                                        Layout.preferredHeight: 24
                                        Layout.alignment: Qt.AlignVCenter
                                        radius: 12
                                        color: modelData.kind === qsTr("头文件") ? window.tealPale
                                               : (modelData.kind === "LIB" ? "#eef2ff" : window.amberPale)
                                        Text {
                                            anchors.centerIn: parent
                                            text: modelData.kind
                                            color: modelData.kind === qsTr("头文件") ? window.tealDark
                                                   : (modelData.kind === "LIB" ? "#5264b0" : window.amber)
                                            font.pixelSize: 12
                                            font.weight: Font.DemiBold
                                        }
                                    }
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        Layout.minimumWidth: 0
                                        Layout.alignment: Qt.AlignVCenter
                                        spacing: 2
                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.name
                                            color: window.ink
                                            font.pixelSize: 12
                                            font.weight: Font.DemiBold
                                            elide: Text.ElideRight
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.path
                                            color: window.secondaryInk
                                            font.pixelSize: 12
                                            elide: Text.ElideMiddle
                                        }
                                    }
                                    Rectangle {
                                        visible: modelData.configuration.length > 0
                                        Layout.preferredWidth: 62
                                        Layout.preferredHeight: 24
                                        Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                                        radius: 12
                                        color: modelData.configuration === "Debug" ? "#fff0f1" : window.greenPale
                                        Text {
                                            anchors.centerIn: parent
                                            text: modelData.configuration
                                            color: modelData.configuration === "Debug" ? window.red : window.green
                                            font.pixelSize: 12
                                            font.weight: Font.DemiBold
                                        }
                                    }
                                    CheckBox {
                                        visible: modelData.kind === qsTr("头文件")
                                        checked: modelData.selected
                                        Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                                        onClicked: appController.setHeaderSelected(modelData.path, checked)
                                    }
                                }
                            }
                }
                Text {
                    anchors.centerIn: parent
                    visible: appController.selectedPackageContents.length === 0
                    text: qsTr("没有扫描到可显示的文件")
                    color: window.secondaryInk
                    font.pixelSize: 12
                }
            }
        }
    }

    Dialog {
        id: removeModelDialog
        parent: Overlay.overlay
        modal: true
        x: parent ? Math.round((parent.width - width) / 2) : 0
        y: parent ? Math.round((parent.height - height) / 2) : 0
        title: qsTr("删除型号")
        standardButtons: Dialog.Yes | Dialog.No
        closePolicy: Popup.CloseOnEscape
        onAccepted: appController.removeSelectedModel()
        contentItem: Text {
            text: qsTr("确定删除型号“%1”吗？\n该操作不会删除模型包中的源文件。").arg(
                      appController.selectedModelName)
            color: window.ink
            font.pixelSize: 13
            wrapMode: Text.WordWrap
            padding: 18
        }
    }

    Connections {
        target: appController
        onModelDetailsChanged: {
            if (appController.modelSyncRevision !== configurationPopup.lastSyncedModelRevision) {
                codeEditor.text = appController.selectedUserMain
                configurationPopup.lastSyncedModelRevision = appController.modelSyncRevision
            } else if (!codeEditor.activeFocus && codeEditor.text.length === 0
                       && appController.selectedUserMain.length > 0) {
                codeEditor.text = appController.selectedUserMain
            }
            if (!runtimeDtField.activeFocus)
                runtimeDtField.text = String(appController.selectedMultiObjectDt)
            runtimeStepsBox.value = appController.selectedMultiObjectSteps
        }
    }
}
