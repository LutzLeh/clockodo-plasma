// SPDX-License-Identifier: MPL-2.0
import assert from "node:assert/strict";
import {readFileSync} from "node:fs";
import {runInNewContext} from "node:vm";

const read = name => readFileSync(new URL("plugin/" + name, import.meta.url), "utf8");
const model = {};
runInNewContext(read("Model.js").replace(/^\.pragma library$/m, ""), model);

const markup = '<img src="https://example.invalid/tracker">';
const [customer] = model.choices([{id: 42, name: markup}], false);
assert.equal(customer.name, markup);
assert.equal(model.boundedText(markup, 240), markup);
assert.equal(model.choices([{id: -1, name: markup}], false).length, 0);
assert.equal(model.choices(Array(10001), false).length, 0);
assert.equal(model.duration(markup), "—");
assert.equal(model.recordingTimer(8), "00:08");
assert.equal(model.recordingTimer(60), "01:00");

// Each display of API-controlled text forces plain text. The Omarchy bar's
// shared tooltip receives only the fixed app name.
const widget = read("ClockodoWidget.qml");
const picker = read("ChoiceBox.qml");
assert.match(widget, /component Copy: Text \{[^}]*textFormat: Text\.PlainText/);
assert.match(widget, /Copy \{[^}]*text: Model\.boundedText\(root\.snapshot\.running/);
assert.match(widget, /Copy \{[^}]*text: root\.notice\.key/);
assert.match(widget, /tooltipText: "Clockodo"/);
assert.match(picker, /text: root\.displayText\s+textFormat: Text\.PlainText/);
assert.match(picker, /text: modelData\.name\s+textFormat: Text\.PlainText/);
const voice = read("VoiceEntry.qml");
assert.match(voice, /component PlainLabel: Text \{[^}]*textFormat: Text\.PlainText/);
assert.match(voice, /PlainLabel \{[^}]*text: catalog\.t\("voiceTimezone"\)\.arg\(Model\.boundedText/);
assert.equal(model.uniqueMention("Arbeit für Müster-Firma", [{id: 42, name: "Muster Firma"}]).id, 42);
assert.equal(model.uniqueMention("Projekt Alt und Neu", [{name: "Alt"}, {name: "Neu"}]), null);
assert.equal(model.uniqueMention("Projekt Alternativ", [{name: "Alt"}]), null);
