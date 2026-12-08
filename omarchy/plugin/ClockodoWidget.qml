// SPDX-License-Identifier: MPL-2.0
import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

BarWidget {
    id: root
    moduleName: "io.github.lutzleh.clockodo"
    implicitWidth: button.implicitWidth
    implicitHeight: button.implicitHeight

    readonly property string python: (Quickshell.env("XDG_DATA_HOME")
        || Quickshell.env("HOME") + "/.local/share") + "/clockodo-omarchy/venv/bin/python"
    property bool opened: false
    property bool serviceOnline: false
    property bool editingCredentials: false
    property bool voiceMode: false
    property var snapshot: ({})
    property var customers: []
    property var projects: []
    property var services: []
    property var notice: ({})
    readonly property bool connected: serviceOnline && !!snapshot.account
        && snapshot.status !== "auth_failed" && snapshot.status !== "secret_locked"
    readonly property bool tracking: snapshot.status === "running" && !!snapshot.running
    readonly property bool ready: connected && !snapshot.stale
        && (tracking || snapshot.status === "stopped")
    readonly property bool busy: action.running || !!snapshot.action_pending
    readonly property string total: Model.duration(snapshot.today_seconds)

    Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

    function open() {
        if (!bar)
            return;
        opened = true;
        refresh();
        if (connected)
            dispatch("ListContexts", []);
    }

    function close() {
        opened = false;
        editingCredentials = false;
        voiceMode = false;
        if (popup.loadedContent)
            popup.loadedContent.clearCredentials();
    }

    function refresh() {
        if (!status.running)
            status.running = true;
    }

    function decode(text) {
        try {
            const result = JSON.parse(text);
            return result && typeof result === "object" ? result : {transport_error: true};
        } catch (error) {
            return {transport_error: true};
        }
    }

    function dispatch(method, args) {
        if (action.running)
            return;
        notice = {};
        action.method = method;
        action.request = JSON.stringify([method, args]) + "\n";
        action.running = true;
    }

    function receive(method, result) {
        if (method === "CreateTimeEntry" && popup.loadedContent)
            popup.loadedContent.completeBooking(result);
        if (result.transport_error) {
            const stopwatch = ["Start", "Stop", "Switch"].includes(method);
            notice = {key: method === "CreateTimeEntry" ? "voiceBookingUnknown"
                : stopwatch ? "bookingUnknown" : "unavailable"};
        } else if (method === "ListContexts" && result.ok) {
            customers = Model.choices(result.customers, false);
            projects = Model.choices(result.projects, true);
            services = Model.choices(result.services, false);
        } else if (method === "SetCredentials" && result.ok) {
            editingCredentials = false;
            customers = [];
            projects = [];
            services = [];
            if (popup.loadedContent)
                popup.loadedContent.clearCredentials();
        } else if (result.message) {
            notice = {text: Model.boundedText(result.message, 500)};
        }
        refresh();
    }

    Process {
        id: status
        command: [root.python, "-I", "-m", "clockodo_plasma.omarchy_client"]
        stdinEnabled: true
        onStarted: write('["GetState",[]]\n')
        stdout: StdioCollector { id: statusOutput }
        onExited: function(code) {
            const result = root.decode(statusOutput.text);
            const wasConnected = root.connected;
            const account = root.snapshot.account;
            root.serviceOnline = code === 0 && !result.transport_error
                && typeof result.status === "string";
            if (root.serviceOnline)
                root.snapshot = result;
            if (root.opened && root.connected && (!wasConnected || account !== root.snapshot.account)
                && !action.running)
                root.dispatch("ListContexts", []);
        }
    }

    Process {
        id: action
        property string method: ""
        property string request: ""
        command: [root.python, "-I", "-m", "clockodo_plasma.omarchy_client"]
        stdinEnabled: true
        onStarted: {
            write(request);
            request = "";
        }
        stdout: StdioCollector { id: actionOutput }
        onExited: function(code) {
            request = "";
            root.receive(method, code === 0 ? root.decode(actionOutput.text) : {transport_error: true});
        }
    }

    Timer {
        interval: 5000
        repeat: true
        running: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }

    Commons.ShellIpc {
        target: root.moduleName
        function open(): void { root.open(); }
        function openVoice(): void {
            root.open();
            root.voiceMode = root.opened;
        }
        function close(): void { root.close(); }
        function diagnostic(): string {
            return JSON.stringify({
                state: root.serviceOnline ? root.snapshot.status : "unavailable",
                opened: root.opened,
                formLoaded: !!popup.loadedContent,
                voiceOpen: root.opened && root.voiceMode
            });
        }
    }

    WidgetButton {
        id: button
        anchors.fill: parent
        bar: root.bar
        // The text and tooltip only receive local labels or formatted numbers.
        text: root.vertical ? "⏱" : root.ready || (root.connected && root.snapshot.last_sync)
            ? root.total : "⏱"
        active: root.tracking && root.ready
        tooltipText: "Clockodo"
        onPressed: function(mouseButton) {
            if (mouseButton === Qt.LeftButton)
                root.opened ? root.close() : root.open();
        }
    }

    KeyboardPanel {
        id: popup
        anchorItem: button
        bar: root.bar
        owner: root
        open: root.opened
        focusTarget: popup.loadedContent
        contentWidth: popup.fittedContentWidth(Commons.Style.space(390))
        contentHeight: popup.fittedContentHeight(popup.loadedContentHeight)

        content: FocusScope {
            id: form
            anchors.fill: parent
            implicitHeight: column.implicitHeight
            Keys.onEscapePressed: root.close()
            function clearCredentials() {
                email.clear();
                apiKey.clear();
            }
            function completeBooking(result) {
                voiceEntry.bookingResult(result);
            }

            component Copy: Text {
                Layout.fillWidth: true
                textFormat: Text.PlainText
                color: Commons.Color.foreground
                font.family: Commons.Style.font.family
                font.pixelSize: Commons.Style.font.body
                wrapMode: Text.Wrap
            }

            ColumnLayout {
                id: column
                width: parent.width
                spacing: Commons.Style.space(8)

                Copy {
                    text: root.ready ? strings.t("today").arg(root.total) : "Clockodo"
                    font.bold: true
                }
                Copy {
                    visible: text.length > 0
                    text: root.notice.key ? strings.t(root.notice.key) : root.notice.text
                        || (!root.serviceOnline ? strings.t("unavailable")
                        : Model.boundedText(root.snapshot.error, 500))
                }
                Copy {
                    visible: root.tracking && !root.voiceMode
                    text: Model.boundedText(root.snapshot.running?.label, 240)
                }
                Controls.Button {
                    text: strings.t(root.voiceMode ? "voiceBack" : "voiceOpen")
                    onClicked: {
                        root.voiceMode = !root.voiceMode;
                        if (root.voiceMode)
                            form.clearCredentials();
                    }
                }
                VoiceEntry {
                    id: voiceEntry
                    Layout.fillWidth: true
                    active: root.opened && root.voiceMode
                    python: root.python
                    connected: root.connected
                    canBook: root.connected && !root.busy
                    timezone: Model.boundedText(root.snapshot.timezone, 80)
                    customers: root.customers
                    projects: root.projects
                    services: root.services
                    catalog: strings
                    onBookingRequested: draft => root.dispatch("CreateTimeEntry", [draft])
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    visible: !root.voiceMode && root.serviceOnline
                        && (!root.connected || root.editingCredentials)
                    Copy { text: strings.t("credentialsHelp") }
                    Controls.TextField {
                        id: email
                        Layout.fillWidth: true
                        placeholderText: strings.t("email")
                        Accessible.name: placeholderText
                        maximumLength: 254
                        inputMethodHints: Qt.ImhEmailCharactersOnly
                    }
                    Controls.TextField {
                        id: apiKey
                        Layout.fillWidth: true
                        placeholderText: strings.t("apiKey")
                        Accessible.name: placeholderText
                        maximumLength: 512
                        echoMode: TextInput.Password
                        inputMethodHints: Qt.ImhHiddenText | Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
                    }
                    RowLayout {
                        Controls.Button {
                            text: strings.t("connect")
                            enabled: !root.busy && email.text.trim().length > 0 && apiKey.text.trim().length > 0
                            onClicked: {
                                root.dispatch("SetCredentials", [email.text, apiKey.text]);
                                apiKey.clear();
                            }
                        }
                        Controls.Button {
                            visible: root.snapshot.status === "secret_locked"
                            text: strings.t("unlock")
                            enabled: !root.busy
                            onClicked: root.dispatch("Unlock", [])
                        }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    visible: !root.voiceMode && root.connected && !root.editingCredentials

                    ChoiceBox {
                        id: customer
                        Layout.fillWidth: true
                        model: [{id: 0, name: strings.t("customer")}].concat(root.customers)
                        onActivated: project.currentIndex = 0
                        onModelChanged: currentIndex = 0
                    }
                    ChoiceBox {
                        id: project
                        Layout.fillWidth: true
                        model: [{id: 0, name: strings.t("project")}]
                            .concat(root.projects.filter(item => item.customer === customer.currentValue))
                        onModelChanged: currentIndex = 0
                    }
                    ChoiceBox {
                        id: service
                        Layout.fillWidth: true
                        model: [{id: 0, name: strings.t("service")}].concat(root.services)
                        onModelChanged: currentIndex = 0
                    }
                    Controls.TextField {
                        id: description
                        Layout.fillWidth: true
                        placeholderText: strings.t("description")
                        Accessible.name: placeholderText
                        maximumLength: 1000
                    }
                    RowLayout {
                        Controls.Button {
                            text: strings.t(root.tracking ? "switch" : "start")
                            enabled: root.ready && !root.busy && Model.validId(customer.currentValue)
                                && Model.validId(service.currentValue)
                            onClicked: {
                                const context = JSON.stringify({
                                    customers_id: customer.currentValue,
                                    projects_id: project.currentValue || null,
                                    services_id: service.currentValue,
                                    text: description.text.trim() || null
                                });
                                if (root.tracking)
                                    root.dispatch("Switch", [context, root.snapshot.running.entry_id]);
                                else
                                    root.dispatch("Start", [context]);
                            }
                        }
                        Controls.Button {
                            text: strings.t("stop")
                            enabled: root.ready && root.tracking && !root.busy
                            onClicked: root.dispatch("Stop", [root.snapshot.running.entry_id])
                        }
                        Controls.Button {
                            text: strings.t("refresh")
                            enabled: !root.busy
                            onClicked: root.dispatch("Refresh", [])
                        }
                    }
                    Controls.Switch {
                        text: strings.t("polling")
                        enabled: !root.busy
                        checked: root.snapshot.poll_interval > 0
                        onClicked: {
                            const interval = checked ? 60 : 0;
                            checked = Qt.binding(() => root.snapshot.poll_interval > 0);
                            root.dispatch("SetSettings", [JSON.stringify({poll_interval: interval})]);
                        }
                    }
                    Controls.Button {
                        visible: !root.customers.length || !root.services.length
                        text: strings.t("loadLists")
                        enabled: !root.busy
                        onClicked: root.dispatch("ListContexts", [])
                    }
                    Controls.Button {
                        text: strings.t("changeCredentials")
                        enabled: !root.busy
                        onClicked: root.editingCredentials = true
                    }
                }
            }
        }
    }
}
