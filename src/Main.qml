import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

ApplicationWindow {
    id: win
    width: 1180
    height: 760
    minimumWidth: 420
    minimumHeight: 480
    visible: true
    title: "Needful"
    color: "#0e0e10"

    Material.theme: Material.Dark
    Material.accent: theme.accent
    Material.roundedScale: theme.radius

    property bool helpVisible: false
    // A narrow window (half a laptop screen, say) tucks the sidebar into a
    // drawer, and keeps the detail pane beside the list while it fits.
    readonly property bool compact: width < 860
    readonly property bool detailFits: width >= (compact ? 620 : 860)
    property int selectedId: 0
    // In History, the task the picked entry is about, shown in the detail
    // pane; the list's own shortcuts still act on the entry.
    property int historyTaskId: 0
    readonly property var selected: {
        // Re-read whenever the lists change, so the detail pane stays current.
        backend.items
        translator.language
        const id = backend.view === "history" ? historyTaskId : selectedId
        return id ? backend.task(id) : ({})
    }
    readonly property bool shown: selected.id !== undefined
    readonly property bool hasSelection: shown && backend.view !== "history"
    // Single-key shortcuts stand down while a dialog is open.
    readonly property bool dialogOpen: helpVisible || editor.visible || completeDialog.visible
                                       || snoozeDialog.visible || contextDialog.visible || confirm.visible
                                       || logDialog.visible || pairDialog.visible || universeDialog.visible || peopleDialog.visible

    readonly property var views: [
        { key: "today", label: qsTr("Today") },
        { key: "needful", label: qsTr("Needful") },
        { key: "upcoming", label: qsTr("Upcoming") },
        { key: "history", label: qsTr("History") }
    ]

    function viewTitle() {
        for (const v of views)
            if (v.key === backend.view)
                return v.label
        return ""
    }

    function selectIndex(i) {
        const items = backend.items
        if (items.length === 0) {
            list.currentIndex = -1
            selectedId = 0
            return
        }
        i = Math.max(0, Math.min(items.length - 1, i))
        list.currentIndex = i
        selectedId = items[i].kind === "task" ? items[i].id : 0
        historyTaskId = items[i].kind === "log" ? items[i].about || 0 : items[i].kind === "completion" ? items[i].task : 0
        list.positionViewAtIndex(i, ListView.Contain)
    }

    // After any change, keep the same task selected if it's still listed,
    // or the row that took its place.
    Connections {
        target: backend
        function onChanged() {
            const items = backend.items
            for (let i = 0; i < items.length; ++i)
                if (items[i].kind === "task" && items[i].id === win.selectedId) {
                    list.currentIndex = i
                    return
                }
            win.selectIndex(Math.min(list.currentIndex, items.length - 1))
        }
        function onViewChanged() { win.selectIndex(0) }
    }
    Component.onCompleted: selectIndex(0)

    function cycleContext(step) {
        const ids = [0].concat(backend.contexts.map(c => c.id))
        const at = Math.max(0, ids.indexOf(backend.contextFilter))
        backend.contextFilter = ids[(at + step + ids.length) % ids.length]
    }

    function cycleUniverse() {
        const names = backend.universes.map(u => u.name)
        if (names.length < 2)
            return
        const at = Math.max(0, names.indexOf(backend.universe))
        backend.openUniverse(names[(at + 1) % names.length])
    }

    function newTask() { editor.openFor({ context: backend.contextFilter }) }
    function editSelected() { if (hasSelection) editor.openFor(selected) }
    function completeSelected() { if (hasSelection) completeDialog.openFor(selected) }
    function snoozeSelected() { if (hasSelection) snoozeDialog.openFor(selected) }
    function skipSelected() { if (hasSelection) completeDialog.openFor(selected, true) }
    function todaySelected() { if (hasSelection) backend.toggleToday(selectedId) }
    // Shift+Space ticks the next box; A starts typing a step for this time.
    function checkNextStep() {
        if (!hasSelection)
            return
        const next = (selected.steps || []).find(s => !s.checked)
        if (next)
            backend.checkStep(selectedId, next.id, true)
    }
    function addStepSelected() {
        const d = (detailFits || detailDrawer.opened) ? detailLoader.item : null
        if (hasSelection && d) d.addStep()
    }
    // The detail pane is one instance, moved between the slot beside the list
    // and the drawer, so text typed in it survives the layout change.
    function placeDetail() {
        if (detailFits)
            detailLoader.parent = detailSlot
        else if (detailDrawer.contentItem)
            detailLoader.parent = detailDrawer.contentItem
    }
    // A tap on a row picks it, and on a narrow window opens its details.
    function pickRow(i) { selectIndex(i); if (!detailFits && shown) detailDrawer.open() }
    // Shift+L: a note on the selected task's coming time, or in History on
    // the time picked; anything else is a note on the context.
    function noteOnSelected() {
        if (backend.view === "history") {
            const entry = backend.items[list.currentIndex]
            if (entry && entry.kind === "completion")
                logDialog.openOn(entry)
            else
                logDialog.openFor(backend.contextFilter)
        } else if (hasSelection) {
            logDialog.openAbout(selected)
        } else {
            logDialog.openFor(backend.contextFilter)
        }
    }
    function removeNote(id) {
        confirm.ask(qsTr("Remove this note? Its follow-up task, if any, stays."), qsTr("Remove"), () => backend.removeLog(id))
    }
    function deleteSelected() {
        if (backend.view === "history" && list.currentIndex >= 0) {
            const entry = backend.items[list.currentIndex]
            if (entry.kind === "log")
                confirm.ask(qsTr("Remove this note? Its follow-up task, if any, stays."),
                            qsTr("Remove"), () => backend.removeLog(entry.id))
            else
                confirm.ask(qsTr("Remove this entry from the history of “%1”?").arg(entry.title),
                            qsTr("Remove"), () => backend.removeCompletion(entry.id))
        } else if (hasSelection) {
            const id = selectedId
            confirm.ask(qsTr("Delete “%1”? What you've done stays in the history.").arg(selected.title),
                        qsTr("Delete"), () => backend.removeTask(id))
        }
    }

    Shortcut { sequences: ["?", "Shift+?"]; context: Qt.ApplicationShortcut; onActivated: win.helpVisible = !win.helpVisible }
    Shortcut { sequence: "Q"; enabled: !win.dialogOpen; context: Qt.ApplicationShortcut; onActivated: Qt.quit() }
    Shortcut { sequences: [StandardKey.Quit, "Ctrl+Q"]; context: Qt.ApplicationShortcut; onActivated: Qt.quit() }
    Shortcut { sequence: "Space"; enabled: !win.dialogOpen; context: Qt.ApplicationShortcut; onActivated: win.completeSelected() }
    Shortcut { sequence: "Shift+Space"; enabled: !win.dialogOpen; context: Qt.ApplicationShortcut; onActivated: win.checkNextStep() }
    Shortcut { sequence: "A"; enabled: !win.dialogOpen; context: Qt.ApplicationShortcut; onActivated: win.addStepSelected() }
    Shortcut { sequence: "T"; enabled: !win.dialogOpen; context: Qt.ApplicationShortcut; onActivated: win.todaySelected() }
    Shortcut { sequence: "S"; enabled: !win.dialogOpen; context: Qt.ApplicationShortcut; onActivated: win.snoozeSelected() }
    Shortcut { sequence: "Shift+S"; enabled: !win.dialogOpen; context: Qt.ApplicationShortcut; onActivated: win.skipSelected() }
    Shortcut { sequences: ["N", StandardKey.New]; enabled: !win.dialogOpen; context: Qt.ApplicationShortcut; onActivated: win.newTask() }
    Shortcut { sequences: ["E", "Return", "Enter"]; enabled: !win.dialogOpen && !search.activeFocus; context: Qt.ApplicationShortcut; onActivated: win.editSelected() }
    Shortcut { sequences: ["Delete", "X"]; enabled: !win.dialogOpen; context: Qt.ApplicationShortcut; onActivated: win.deleteSelected() }
    Shortcut { sequences: ["J", "Down"]; enabled: !win.dialogOpen; context: Qt.ApplicationShortcut; onActivated: win.selectIndex(list.currentIndex + 1) }
    Shortcut { sequences: ["K", "Up"]; enabled: !win.dialogOpen; context: Qt.ApplicationShortcut; onActivated: win.selectIndex(list.currentIndex - 1) }
    Shortcut { sequence: "1"; enabled: !win.dialogOpen; context: Qt.ApplicationShortcut; onActivated: backend.view = "today" }
    Shortcut { sequence: "2"; enabled: !win.dialogOpen; context: Qt.ApplicationShortcut; onActivated: backend.view = "needful" }
    Shortcut { sequence: "3"; enabled: !win.dialogOpen; context: Qt.ApplicationShortcut; onActivated: backend.view = "upcoming" }
    Shortcut { sequence: "4"; enabled: !win.dialogOpen; context: Qt.ApplicationShortcut; onActivated: backend.view = "history" }
    Shortcut { sequence: "]"; enabled: !win.dialogOpen; context: Qt.ApplicationShortcut; onActivated: win.cycleContext(1) }
    Shortcut { sequence: "["; enabled: !win.dialogOpen; context: Qt.ApplicationShortcut; onActivated: win.cycleContext(-1) }
    Shortcut { sequence: "0"; enabled: !win.dialogOpen; context: Qt.ApplicationShortcut; onActivated: backend.contextFilter = 0 }
    Shortcut { sequence: "U"; enabled: !win.dialogOpen; context: Qt.ApplicationShortcut; onActivated: win.cycleUniverse() }
    Shortcut { sequence: "L"; enabled: !win.dialogOpen; context: Qt.ApplicationShortcut; onActivated: logDialog.openFor(backend.contextFilter) }
    Shortcut { sequence: "Shift+L"; enabled: !win.dialogOpen; context: Qt.ApplicationShortcut; onActivated: win.noteOnSelected() }
    Shortcut { sequence: "C"; enabled: !win.dialogOpen; context: Qt.ApplicationShortcut; onActivated: contextDialog.openForNew(backend.contextFilter) }
    Shortcut { sequence: "Shift+C"; enabled: !win.dialogOpen; context: Qt.ApplicationShortcut; onActivated: contextDialog.openForNew(0) }
    Shortcut { sequences: ["/", StandardKey.Find]; enabled: !win.dialogOpen; context: Qt.ApplicationShortcut; onActivated: search.forceActiveFocus() }
    Shortcut { sequences: [StandardKey.Undo]; enabled: !win.dialogOpen; context: Qt.ApplicationShortcut; onActivated: backend.undo() }
    Shortcut { sequences: [StandardKey.Redo, "Ctrl+Shift+Z"]; enabled: !win.dialogOpen; context: Qt.ApplicationShortcut; onActivated: backend.redo() }
    Shortcut {
        sequence: "Escape"
        // The open detail drawer takes Escape before the search box does, so a
        // narrow window can always close it even while a search term is set.
        enabled: !win.dialogOpen && (detailDrawer.opened || search.activeFocus || backend.search !== "")
        context: Qt.ApplicationShortcut
        onActivated: {
            if (detailDrawer.opened)
                detailDrawer.close()
            else { search.text = ""; list.forceActiveFocus() }
        }
    }

    // One sidebar, shown beside the list or, in a narrow window, in a drawer.
    Component {
        id: sidebarComponent
        Sidebar {
            views: win.views
            onAddContext: parent => contextDialog.openForNew(parent)
            onRenameContext: c => contextDialog.openForRename(c)
            onPairComputer: pairDialog.openPair()
            onJoinComputer: pairDialog.openJoin("join")
            onJoinUniverse: pairDialog.openJoin("joinUniverse")
            onShareUniverse: u => pairDialog.openShare(u)
            onUniversePeople: u => peopleDialog.openFor(u)
            onAddUniverse: universeDialog.openForNew()
            onRemoveUniverse: u => confirm.ask(
                qsTr("Stop listing “%1” on this computer? Its data stays, and your paired computers keep it.").arg(u.label),
                qsTr("Remove"), () => backend.removeUniverse(u.name))
            onUnpairComputer: d => confirm.ask(
                qsTr("Unpair “%1”? It can no longer connect. Its changes stay.").arg(d.name),
                qsTr("Unpair"), () => peers.unpair(d.id))
            onRemoveContext: c => confirm.ask(
                qsTr("Delete the context “%1”? Its tasks and history move up to its parent.").arg(c.name),
                qsTr("Delete"), () => backend.removeContext(c.id))
        }
    }

    // One task-detail pane, shown beside the list or, in a narrow window, in
    // a drawer.
    Component {
        id: detailComponent
        TaskDetail {
            task: win.selected
            // The pane's buttons act on the task it shows, in History too.
            onCompleteRequested: completeDialog.openFor(win.selected)
            onTodayRequested: backend.toggleToday(win.selected.id)
            onSnoozeRequested: snoozeDialog.openFor(win.selected)
            onSkipRequested: completeDialog.openFor(win.selected, true)
            onEditRequested: editor.openFor(win.selected)
            onDeleteRequested: {
                const t = win.selected
                confirm.ask(qsTr("Delete “%1”? What you've done stays in the history.").arg(t.title),
                            qsTr("Delete"), () => backend.removeTask(t.id))
            }
            // Escape from a step or note field: in a narrow window it closes
            // the drawer, and in both layouts the list takes the keys back.
            onStepsLeft: {
                if (!win.detailFits)
                    detailDrawer.close()
                list.forceActiveFocus()
            }
            onRemoveNote: id => win.removeNote(id)
            onNoteOnTime: entry => logDialog.openOn(entry)
            onRemoveCompletion: id => confirm.ask(qsTr("Remove this entry from the history?"),
                                                 qsTr("Remove"), () => backend.removeCompletion(id))
        }
    }

    Drawer {
        id: drawer
        edge: Qt.application.layoutDirection === Qt.RightToLeft ? Qt.RightEdge : Qt.LeftEdge
        width: Math.min(280, win.width - 56)
        height: win.height
        interactive: win.compact
        padding: 0
        Material.roundedScale: Material.NotRounded
        Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, 0.55) }
        Loader {
            anchors.fill: parent
            LayoutMirroring.enabled: Qt.application.layoutDirection === Qt.RightToLeft
            LayoutMirroring.childrenInherit: true
            active: win.compact
            sourceComponent: sidebarComponent
        }
    }
    // Below 620px the detail pane has no room beside the list, so a tap opens
    // it from the right edge as a drawer instead.
    Drawer {
        id: detailDrawer
        edge: Qt.application.layoutDirection === Qt.RightToLeft ? Qt.LeftEdge : Qt.RightEdge
        width: Math.min(360, win.width - 56)
        height: win.height
        interactive: !win.detailFits && win.shown
        focus: true
        padding: 0
        Material.roundedScale: Material.NotRounded
        Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, 0.55) }
    }
    // Picking a list, context, or universe is the drawer's job done, and a
    // dialog it opens shouldn't sit over it.
    Connections {
        target: backend
        function onViewChanged() { drawer.close() }
        function onUniverseChanged() { drawer.close() }
    }
    onDialogOpenChanged: if (dialogOpen) drawer.close()
    onCompactChanged: if (!compact) drawer.close()
    onDetailFitsChanged: {
        if (detailFits)
            detailDrawer.close()
        placeDetail()
    }
    onShownChanged: if (!shown) detailDrawer.close()
    Component.onCompleted: placeDetail()

    // Right-to-left languages mirror the window; the Translator sets the
    // application's layout direction.
    Item {
        anchors.fill: parent
        LayoutMirroring.enabled: Qt.application.layoutDirection === Qt.RightToLeft
        LayoutMirroring.childrenInherit: true

        RowLayout {
            anchors.fill: parent
            spacing: 0

            Loader {
                active: !win.compact
                visible: active
                Layout.preferredWidth: win.width < 1000 ? 200 : 236
                Layout.fillHeight: true
                sourceComponent: sidebarComponent
            }

            Rectangle { Layout.fillHeight: true; width: 1; color: "#222228"; visible: !win.compact }

            // The list.
            ColumnLayout {
                id: listColumn
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 0
                // Too narrow for one header row: search drops below the title.
                readonly property bool narrowHeader: width < 560

                GridLayout {
                    Layout.fillWidth: true
                    Layout.margins: win.compact ? 12 : 20
                    Layout.bottomMargin: 8
                    columns: 5
                    columnSpacing: win.compact ? 8 : 16
                    rowSpacing: 8

                    ToolButton {
                        Layout.row: 0
                        Layout.column: 0
                        Layout.alignment: Qt.AlignVCenter
                        visible: win.compact
                        text: "\u2630"
                        font.pixelSize: 18
                        implicitWidth: 36
                        implicitHeight: 36
                        onClicked: drawer.open()
                        ToolTip.visible: hovered
                        ToolTip.delay: 600
                        ToolTip.text: qsTr("Lists and contexts")
                    }

                    ColumnLayout {
                        Layout.row: 0
                        Layout.column: 1
                        Layout.columnSpan: listColumn.narrowHeader ? 3 : 1
                        spacing: 2
                        Layout.fillWidth: true
                        Layout.minimumWidth: 100
                        Label {
                            text: win.viewTitle()
                            font.pixelSize: win.compact ? 22 : 26
                            font.bold: true
                            color: "#f2f2f4"
                        }
                        Label {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            color: "#8a8a93"
                            text: {
                                const c = backend.contexts.find(c => c.id === backend.contextFilter)
                                const where = c ? c.path : qsTr("Everything")
                                return backend.view === "today" ? backend.todayText + "  ·  " + where : where
                            }
                        }
                    }

                    TextField {
                        id: search
                        Layout.row: listColumn.narrowHeader ? 1 : 0
                        Layout.column: listColumn.narrowHeader ? 0 : 2
                        Layout.columnSpan: listColumn.narrowHeader ? 4 : 1
                        Layout.fillWidth: true
                        Layout.minimumWidth: 110
                        Layout.maximumWidth: listColumn.narrowHeader ? Number.POSITIVE_INFINITY : 260
                        placeholderText: qsTr("Search  /")
                        text: backend.search
                        onTextEdited: backend.search = text
                        Keys.onDownPressed: list.forceActiveFocus()
                        Keys.onReturnPressed: list.forceActiveFocus()
                    }

                    Button {
                        Layout.row: listColumn.narrowHeader ? 1 : 0
                        Layout.column: listColumn.narrowHeader ? 4 : 3
                        Layout.preferredWidth: listColumn.narrowHeader ? newTaskButton.implicitWidth : -1
                        text: qsTr("Log")
                        flat: true
                        onClicked: logDialog.openFor(backend.contextFilter)
                        ToolTip.visible: hovered
                        ToolTip.delay: 600
                        ToolTip.text: qsTr("Note something on a context (L)")
                    }

                    Button {
                        id: newTaskButton
                        Layout.row: 0
                        Layout.column: 4
                        text: qsTr("New task")
                        highlighted: true
                        onClicked: win.newTask()
                    }
                }

                ListView {
                    id: list
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    focus: true
                    model: backend.items
                    spacing: 2
                    boundsBehavior: Flickable.StopAtBounds
                    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                    topMargin: 4
                    bottomMargin: 20
                    highlightFollowsCurrentItem: false

                    delegate: Item {
                        id: row
                        required property var modelData
                        required property int index
                        width: list.width
                        height: loader.height

                        Loader {
                            id: loader
                            x: 12
                            width: parent.width - 24
                            sourceComponent: row.modelData.kind === "task" ? taskRow
                                           : row.modelData.kind === "log" ? logRow : completionRow
                            Component {
                                id: taskRow
                                TaskRow {
                                    task: row.modelData
                                    current: row.index === list.currentIndex
                                    onPicked: win.pickRow(row.index)
                                    onCompleteRequested: { win.selectIndex(row.index); win.completeSelected() }
                                    onTodayRequested: backend.toggleToday(row.modelData.id)
                                    onSnoozeRequested: { win.selectIndex(row.index); win.snoozeSelected() }
                                    onEditRequested: { win.selectIndex(row.index); win.editSelected() }
                                }
                            }
                            Component {
                                id: logRow
                                LogRow {
                                    entry: row.modelData
                                    current: row.index === list.currentIndex
                                    onPicked: win.pickRow(row.index)
                                }
                            }
                            Component {
                                id: completionRow
                                CompletionRow {
                                    entry: row.modelData
                                    current: row.index === list.currentIndex
                                    onPicked: win.pickRow(row.index)
                                }
                            }
                        }
                    }

                    // Today's list ends with what's already done, so a clean
                    // list reads as finished rather than empty.
                    footer: Item {
                        width: list.width
                        height: backend.view === "today" && backend.doneToday.length > 0 ? doneColumn.height + 24 : 0
                        visible: height > 0
                        Column {
                            id: doneColumn
                            x: 12
                            y: 20
                            width: parent.width - 24
                            spacing: 2
                            Label {
                                text: qsTr("Done today")
                                color: "#8a8a93"
                                font.bold: true
                                bottomPadding: 6
                                leftPadding: 12
                            }
                            Repeater {
                                model: backend.view === "today" ? backend.doneToday : []
                                CompletionRow {
                                    required property var modelData
                                    width: doneColumn.width
                                    entry: modelData
                                    compact: true
                                }
                            }
                        }
                    }

                    Label {
                        anchors.centerIn: parent
                        width: Math.min(parent.width - 48, 420)
                        visible: backend.items.length === 0
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.WordWrap
                        color: "#6e6e78"
                        font.pixelSize: 15
                        text: backend.search !== "" ? qsTr("Nothing matches “%1”.").arg(backend.search)
                            : backend.view === "today" ? (backend.counts.doneToday > 0
                                ? "" : qsTr("Nothing pulled into today yet. Pick from Needful with T."))
                            : backend.view === "needful" ? qsTr("Nothing needs doing. Enjoy it.")
                            : backend.view === "upcoming" ? qsTr("Nothing coming up. Add a task with N.")
                            : qsTr("Nothing done here yet. What you finish shows up here, notes and all.")
                    }
                }
            }

            Rectangle { Layout.fillHeight: true; width: 1; color: "#222228"; visible: win.shown && win.detailFits }

            Item {
                id: detailSlot
                Layout.preferredWidth: win.compact ? 280 : win.width < 1100 ? 300 : 360
                Layout.fillHeight: true
                visible: win.shown && win.detailFits

                Loader {
                    id: detailLoader
                    anchors.fill: parent
                    LayoutMirroring.enabled: Qt.application.layoutDirection === Qt.RightToLeft
                    LayoutMirroring.childrenInherit: true
                    active: true
                    visible: detailFits ? win.shown : true
                    sourceComponent: detailComponent
                }
            }
        }

        // Saving failed, or the data file can't be read: say so, in the window.
        Rectangle {
            anchors.bottom: parent.bottom
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottomMargin: 20
            visible: backend.error !== ""
            width: Math.min(parent.width - 40, errorRow.implicitWidth + 32)
            height: errorRow.implicitHeight + 20
            radius: theme.radius
            color: "#3a1418"
            border.color: "#7a2a31"
            RowLayout {
                id: errorRow
                anchors.centerIn: parent
                width: parent.width - 32
                Label { text: backend.error; color: "#ffd9dc"; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                Button { text: qsTr("Dismiss"); flat: true; onClicked: backend.dismissError() }
            }
        }

        HelpOverlay {
            anchors.fill: parent
            visible: win.helpVisible
            onDismissed: win.helpVisible = false
        }
    }

    TaskEditor { id: editor }
    CompleteDialog { id: completeDialog }
    LogDialog { id: logDialog }
    PairDialog { id: pairDialog }
    PeopleDialog {
        id: peopleDialog
        onShareAsked: pairDialog.openShare({ name: peopleDialog.universe, label: peopleDialog.label })
        onRemoveAsked: m => confirm.ask(
            qsTr("Remove “%1” from “%2”? It stops getting changes, and keeps what it already has.").arg(m.name).arg(peopleDialog.label),
            qsTr("Remove"), () => peopleDialog.remove(m))
    }
    // A universe joined from the window opens, as one just added does.
    Connections {
        target: peers
        function onJoinedUniverse(name) { backend.openUniverse(name) }
    }
    SnoozeDialog { id: snoozeDialog }
    ContextDialog { id: contextDialog }
    UniverseDialog { id: universeDialog }

    Dialog {
        id: confirm
        property var action: null
        property alias message: confirmText.text
        anchors.centerIn: parent
        modal: true
        width: Math.min(win.width - 48, 440)
        Material.roundedScale: theme.radius
        function ask(text, verb, then) {
            message = text
            acceptButton.text = verb
            action = then
            open()
            acceptButton.forceActiveFocus()
        }
        Label { id: confirmText; width: parent.width; wrapMode: Text.WordWrap }
        footer: DialogButtonBox {
            Button { text: qsTr("Cancel"); flat: true; DialogButtonBox.buttonRole: DialogButtonBox.RejectRole }
            Button { id: acceptButton; highlighted: true; DialogButtonBox.buttonRole: DialogButtonBox.AcceptRole }
        }
        onAccepted: { if (action) action(); action = null }
    }
}
