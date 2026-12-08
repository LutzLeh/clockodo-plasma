// SPDX-License-Identifier: MPL-2.0
import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import Quickshell.Io
import qs.Commons as Commons
import "Model.js" as Model

ColumnLayout {
    id: root
    required property string python
    required property bool active
    required property bool connected
    required property bool canBook
    required property string timezone
    required property var customers
    required property var projects
    required property var services
    required property var catalog
    signal bookingRequested(string draft)

    property string stage: ""
    property string feedback: ""
    property bool reviewRequired: false
    property bool draftVisible: false
    property int recordedSeconds: 0
    readonly property bool processing: capture.running

    spacing: Commons.Style.space(12)
    visible: active

    function clearDraft() {
        dateField.clear();
        startField.clear();
        endField.clear();
        description.clear();
        customer.currentIndex = 0;
        project.currentIndex = 0;
        service.currentIndex = 0;
        draftVisible = false;
    }

    function bookingResult(result) {
        if (result.ok)
            clearDraft();
        if (result.transport_error || result.outcome_unknown)
            reviewRequired = true;
    }

    onActiveChanged: {
        if (!active && capture.running)
            capture.running = false;
    }

    function acceptDraft(draft) {
        if (!draft || typeof draft !== "object")
            return;
        draftVisible = true;
        dateField.text = Model.boundedText(draft.date, 10);
        startField.text = Model.boundedText(draft.start, 5);
        endField.text = Model.boundedText(draft.end, 5);
        const transcript = Model.boundedText(draft.description, 1000);
        description.text = transcript;
        const namedCustomer = Model.uniqueMention(transcript, customers);
        const namedProject = Model.uniqueMention(transcript,
            namedCustomer ? projects.filter(item => item.customer === namedCustomer.id) : projects);
        const namedService = Model.uniqueMention(transcript, services);
        const customerId = namedCustomer?.id || namedProject?.customer || 0;
        customer.currentIndex = Math.max(0, customer.indexOfValue(customerId));
        if (namedProject)
            project.currentIndex = Math.max(0, project.indexOfValue(namedProject.id));
        if (namedService)
            service.currentIndex = Math.max(0, service.indexOfValue(namedService.id));
        feedback = dateField.text && startField.text && endField.text
            ? "voiceReview" : "voiceReviewMissingTime";
    }

    Process {
        id: capture
        command: [root.python, "-I", "-m", "clockodo_plasma.voice_capture", root.timezone, "de"]
        stdinEnabled: true
        stdout: SplitParser {
            onRead: function(line) {
                if (!root.active || line.length > 10000)
                    return;
                let result;
                try {
                    result = JSON.parse(line);
                } catch (error) {
                    return;
                }
                if (!result || typeof result.event !== "string")
                    return;
                if (result.event === "recording")
                    root.recordedSeconds = 0;
                if (result.event === "recording" || result.event === "transcribing")
                    root.stage = result.event;
                else if (result.event === "draft")
                    root.acceptDraft(result.draft);
                else if (["voiceBusy", "voiceCaptureFailed", "voiceSetup", "voiceSilence", "voiceFailed"].includes(result.event))
                    root.feedback = result.event;
            }
        }
        onExited: function(code) {
            root.stage = "";
            if (code !== 0 && root.active && !root.feedback)
                root.feedback = "voiceFailed";
        }
    }

    Timer {
        interval: 1000
        repeat: true
        running: root.stage === "recording"
        onTriggered: root.recordedSeconds = Math.min(60, root.recordedSeconds + 1)
    }

    component PlainLabel: Text {
        Layout.fillWidth: true
        textFormat: Text.PlainText
        color: Commons.Color.foreground
        font.family: Commons.Style.font.family
        font.pixelSize: Math.max(Commons.Style.font.subtitle, Commons.Style.space(14))
        wrapMode: Text.Wrap
    }

    Rectangle {
        id: recorder
        Layout.fillWidth: true
        implicitHeight: recordingControls.implicitHeight + 2 * inset
        readonly property real inset: Commons.Style.space(14)
        color: Commons.Style.normalFillFor(Commons.Color.foreground, Commons.Color.accent)
        border.color: Commons.Color.popups.border
        radius: Commons.Style.cornerRadius

        ColumnLayout {
            id: recordingControls
            width: parent.width - 2 * recorder.inset
            x: recorder.inset
            y: recorder.inset
            spacing: Commons.Style.space(10)

            RowLayout {
                Layout.fillWidth: true
                visible: root.stage.length > 0
                spacing: Commons.Style.space(8)
                Rectangle {
                    visible: root.stage === "recording"
                    implicitWidth: Commons.Style.space(8)
                    implicitHeight: implicitWidth
                    radius: width / 2
                    color: Commons.Color.urgent
                }
                PlainLabel { text: catalog.t(root.stage) }
                PlainLabel {
                    Layout.fillWidth: false
                    visible: root.stage === "recording"
                    text: Model.recordingTimer(root.recordedSeconds)
                    font.weight: Font.DemiBold
                }
            }
            PlainLabel {
                visible: root.stage.length === 0 && !root.draftVisible
                text: catalog.t("voiceHelp")
            }
            GridLayout {
                Layout.fillWidth: true
                columns: width < Commons.Style.space(310) ? 1 : 2
                uniformCellWidths: true
                columnSpacing: Commons.Style.space(8)
                rowSpacing: Commons.Style.space(8)
                PanelAction {
                    Layout.fillWidth: true
                    primary: true
                    recording: root.stage === "recording"
                    text: catalog.t(root.stage === "recording" ? "voiceStop" : "voiceRecord")
                    enabled: !root.processing || root.stage === "recording"
                    onClicked: {
                        if (root.stage === "recording") {
                            root.stage = "transcribing";
                            capture.write("stop\n");
                        } else {
                            root.feedback = "";
                            root.stage = "voiceStarting";
                            capture.running = true;
                        }
                    }
                }
                PanelAction {
                    Layout.fillWidth: true
                    visible: root.processing
                    text: catalog.t("voiceCancel")
                    onClicked: {
                        root.stage = "";
                        root.feedback = "";
                        capture.running = false;
                    }
                }
                PanelAction {
                    Layout.fillWidth: true
                    visible: !root.draftVisible && !root.processing
                    text: catalog.t("voiceManual")
                    onClicked: root.draftVisible = true
                }
            }
        }
    }
    PlainLabel {
        visible: text.length > 0
        text: root.stage || !root.feedback ? "" : catalog.t(root.feedback)
    }
    PlainLabel {
        visible: !root.connected
        text: catalog.t("voiceConnectFirst")
    }
    ColumnLayout {
        Layout.fillWidth: true
        visible: root.draftVisible
        enabled: !root.processing
        spacing: Commons.Style.space(10)
        PlainLabel {
            text: catalog.t("voiceDraft")
            font.weight: Font.DemiBold
            font.pixelSize: Commons.Style.font.heading
        }
        PlainLabel {
            visible: root.timezone.length > 0
            text: catalog.t("voiceTimezone").arg(Model.boundedText(root.timezone, 80))
        }
        GridLayout {
            id: period
            Layout.fillWidth: true
            columns: width < Commons.Style.space(340) ? 2 : 3
            columnSpacing: Commons.Style.space(8)
            rowSpacing: Commons.Style.space(8)
            ColumnLayout {
                Layout.fillWidth: true
                Layout.columnSpan: period.columns === 2 ? 2 : 1
                Layout.preferredWidth: Commons.Style.space(148)
                PlainLabel { text: catalog.t("voiceDateLabel") }
                PanelField {
                    id: dateField
                    Layout.fillWidth: true
                    placeholderText: catalog.t("voiceDate")
                    Accessible.name: placeholderText
                    maximumLength: 10
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: Commons.Style.space(95)
                PlainLabel { text: catalog.t("voiceStart") }
                PanelField {
                    id: startField
                    Layout.fillWidth: true
                    placeholderText: "09:00"
                    Accessible.name: catalog.t("voiceStart")
                    maximumLength: 5
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: Commons.Style.space(95)
                PlainLabel { text: catalog.t("voiceEnd") }
                PanelField {
                    id: endField
                    Layout.fillWidth: true
                    placeholderText: "10:00"
                    Accessible.name: catalog.t("voiceEnd")
                    maximumLength: 5
                }
            }
        }
        ChoiceBox {
            id: customer
            Layout.fillWidth: true
            model: [{id: 0, name: catalog.t("customer")}].concat(root.customers)
            onModelChanged: currentIndex = 0
        }
        ChoiceBox {
            id: project
            Layout.fillWidth: true
            model: [{id: 0, name: catalog.t("project")}]
                .concat(root.projects.filter(item => item.customer === customer.currentValue))
            onModelChanged: currentIndex = 0
        }
        ChoiceBox {
            id: service
            Layout.fillWidth: true
            model: [{id: 0, name: catalog.t("service")}].concat(root.services)
            onModelChanged: currentIndex = 0
        }
        Controls.ScrollView {
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(Commons.Style.space(152),
                Math.max(Commons.Style.space(82), description.implicitHeight))
            contentWidth: availableWidth
            clip: true
            Controls.ScrollBar.horizontal.policy: Controls.ScrollBar.AlwaysOff
            background: Rectangle {
                color: Commons.Style.controlFill(description.activeFocus, description.hovered,
                    Commons.Color.foreground, Commons.Color.accent)
                border.color: description.activeFocus ? Commons.Color.accent : Commons.Color.popups.border
                radius: Commons.Style.cornerRadius
            }
            Controls.TextArea {
                id: description
                placeholderText: catalog.t("description")
                Accessible.name: placeholderText
                textFormat: TextEdit.PlainText
                wrapMode: TextEdit.Wrap
                color: Commons.Color.foreground
                placeholderTextColor: Commons.Color.foreground
                selectionColor: Commons.Style.selectionFillFor(Commons.Color.foreground, Commons.Color.accent)
                selectedTextColor: color
                font.family: Commons.Style.font.family
                font.pixelSize: Math.max(Commons.Style.font.subtitle, Commons.Style.space(14))
                padding: Commons.Style.space(12)
                background: null
                onTextChanged: if (length > 1000) remove(1000, length)
            }
        }
        RowLayout {
            PanelAction {
                Layout.fillWidth: true
                primary: true
                text: catalog.t("voiceBook")
                enabled: root.canBook && !root.reviewRequired
                    && /^[0-9]{4}-[0-9]{2}-[0-9]{2}$/.test(dateField.text)
                    && /^[0-9]{2}:[0-9]{2}$/.test(startField.text)
                    && /^[0-9]{2}:[0-9]{2}$/.test(endField.text)
                    && Model.validId(customer.currentValue) && Model.validId(service.currentValue)
                onClicked: root.bookingRequested(JSON.stringify({
                    date: dateField.text, start: startField.text, end: endField.text,
                    customers_id: customer.currentValue, projects_id: project.currentValue || null,
                    services_id: service.currentValue, text: description.text.trim()
                }))
            }
            PanelAction {
                text: catalog.t("voiceDiscard")
                onClicked: {
                    root.clearDraft();
                    root.feedback = "";
                }
            }
        }
    }
    PanelAction {
        visible: root.reviewRequired
        text: catalog.t("voiceReviewed")
        onClicked: root.reviewRequired = false
    }
}
