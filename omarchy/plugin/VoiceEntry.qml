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
    readonly property bool processing: capture.running

    spacing: Commons.Style.space(8)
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

    component PlainLabel: Text {
        Layout.fillWidth: true
        textFormat: Text.PlainText
        color: Commons.Color.foreground
        font.family: Commons.Style.font.family
        font.pixelSize: Commons.Style.font.body
        wrapMode: Text.Wrap
    }

    PlainLabel {
        text: catalog.t("voiceHelp")
    }
    PlainLabel {
        visible: !root.connected
        text: catalog.t("voiceConnectFirst")
    }
    RowLayout {
        Controls.Button {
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
        Controls.Button {
            visible: root.processing
            text: catalog.t("voiceCancel")
            onClicked: {
                root.stage = "";
                root.feedback = "";
                capture.running = false;
            }
        }
        Controls.Button {
            visible: !root.draftVisible && !root.processing
            text: catalog.t("voiceManual")
            onClicked: root.draftVisible = true
        }
    }
    PlainLabel {
        visible: text.length > 0
        text: root.stage ? catalog.t(root.stage) : root.feedback ? catalog.t(root.feedback) : ""
    }
    ColumnLayout {
        Layout.fillWidth: true
        visible: root.draftVisible
        enabled: !root.processing
        PlainLabel {
            visible: root.timezone.length > 0
            text: catalog.t("voiceTimezone").arg(Model.boundedText(root.timezone, 80))
        }
        RowLayout {
            Controls.TextField {
                id: dateField
                Layout.fillWidth: true
                placeholderText: catalog.t("voiceDate")
                Accessible.name: placeholderText
                maximumLength: 10
            }
            Controls.TextField {
                id: startField
                Layout.preferredWidth: Commons.Style.space(95)
                placeholderText: catalog.t("voiceStart")
                Accessible.name: placeholderText
                maximumLength: 5
            }
            Controls.TextField {
                id: endField
                Layout.preferredWidth: Commons.Style.space(95)
                placeholderText: catalog.t("voiceEnd")
                Accessible.name: placeholderText
                maximumLength: 5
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
        Controls.TextField {
            id: description
            Layout.fillWidth: true
            placeholderText: catalog.t("description")
            Accessible.name: placeholderText
            maximumLength: 1000
        }
        RowLayout {
            Controls.Button {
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
            Controls.Button {
                text: catalog.t("voiceDiscard")
                onClicked: {
                    root.clearDraft();
                    root.feedback = "";
                }
            }
        }
    }
    Controls.Button {
        visible: root.reviewRequired
        text: catalog.t("voiceReviewed")
        onClicked: root.reviewRequired = false
    }
}
