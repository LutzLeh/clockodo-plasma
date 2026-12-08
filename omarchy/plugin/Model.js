// SPDX-License-Identifier: MPL-2.0
.pragma library

function boundedText(value, limit) {
    return typeof value === "string" ? value.slice(0, limit) : "";
}

function validId(value) {
    return Number.isSafeInteger(value) && value > 0;
}

function choices(items, hasCustomer) {
    if (!Array.isArray(items) || items.length > 10000)
        return [];
    return items.filter(item => item && validId(item.id) && (!hasCustomer || validId(item.customers_id)))
                .map(item => ({id: item.id, name: boundedText(item.name, 160) || "#" + item.id,
                               customer: hasCustomer ? item.customers_id : 0}));
}

function duration(seconds) {
    if (!Number.isFinite(seconds) || seconds < 0 || seconds > 604800)
        return "—";
    const minutes = Math.floor(seconds / 60);
    return String(Math.floor(minutes / 60)).padStart(2, "0") + ":" + String(minutes % 60).padStart(2, "0");
}

function words(value) {
    return value.normalize("NFKD").toLowerCase().replace(/ß/g, "ss")
        .replace(/[\u0300-\u036f]/g, "").replace(/[^a-z0-9]+/g, " ").trim();
}

function uniqueMention(text, items) {
    const transcript = " " + words(text) + " ";
    const matches = items.filter(item => {
        const name = words(item.name);
        return name.length >= 2 && transcript.includes(" " + name + " ");
    });
    return matches.length === 1 ? matches[0] : null;
}

function recordingTimer(seconds) {
    return String(Math.floor(seconds / 60)).padStart(2, "0") + ":" + String(seconds % 60).padStart(2, "0");
}
