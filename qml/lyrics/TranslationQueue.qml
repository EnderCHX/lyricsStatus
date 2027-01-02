pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Io
import "Lrc.js" as Lrc

QtObject {
    id: root

    // Null disables the queue. Changing the active line alone must not reset it.
    required property var translationLines
    required property int activeLine
    required property bool timedLyrics

    property var translationCache: new Map()
    readonly property var translationQueue: new Set()
    property var activeTranslation: null
    property int translationFailures: 0

    function translationFor(original) {
        return translationCache.get(original) || "";
    }

    onTranslationLinesChanged: {
        if (activeTranslation) {
            const previous = activeTranslation;
            activeTranslation = null;
            previous.running = false;
            previous.destroy();
        }
        translationQueue.clear();
        translationCache = new Map();
        translationFailures = 0;
        // DMS can update synced, lines and plainLines together in one event.
        if (translationLines?.length)
            Qt.callLater(prepareTranslations);
    }

    function hasForeignText(text) {
        // Cased alphabets plus common scripts without case. Skip Han-only lines,
        // numbers and punctuation, which need no translation.
        return text.toLowerCase() !== text.toUpperCase()
            || /[\u05d0-\u05ea\u0620-\u064a\u066e-\u06d3\u0904-\u0d7f\u0e01-\u0e46\u1100-\u11ff\u3041-\u3096\u30a1-\u30fa\uac00-\ud7a3\uff66-\uff9d]/.test(text);
    }

    function parseTranslationResponse(payload) {
        try {
            const parts = JSON.parse(payload)?.[0];
            if (!Array.isArray(parts) || !parts.every(part => Array.isArray(part) && typeof part[0] === "string"))
                return "";
            return parts.map(part => part[0]).join("").trim();
        } catch (error) {
            return "";
        }
    }

    function prepareTranslations() {
        if (!translationLines)
            return;
        for (const line of translationLines) {
            const text = Lrc.originalLineText(line, timedLyrics);
            if (hasForeignText(text))
                translationQueue.add(text);
        }
        translateNext();
    }

    function translateNext() {
        if (!translationLines || activeTranslation || !translationQueue.size)
            return;
        const current = timedLyrics ? Lrc.originalLineText(translationLines[activeLine], true) : "";
        const text = translationQueue.has(current) ? current : translationQueue.values().next().value;
        translationQueue.delete(text);
        activeTranslation = translationProcess.createObject(root, {sourceText: text});
        activeTranslation.running = true;
    }

    function finishTranslation(process, exitCode) {
        if (process !== activeTranslation)
            return;
        const translated = exitCode === 0 ? parseTranslationResponse(process.output) : "";
        translationFailures = translated ? 0 : translationFailures + 1;
        if (translated && translated !== process.sourceText) {
            translationCache.set(process.sourceText, translated);
            translationCacheChanged();
        }
        activeTranslation = null;
        process.destroy();
        // Avoid launching curl for every remaining line when the service is down.
        if (translationFailures >= 3)
            translationQueue.clear();
        else
            translateNext();
    }

    readonly property Component translationProcess: Component {
        Process {
            id: translationProc
            required property string sourceText
            property string output: ""

            // Keep lyrics out of process arguments and ignore user curl configuration.
            command: ["curl", "-q", "--fail", "--silent", "--max-time", "12", "--max-filesize", "65536", "--get",
                "https://translate.googleapis.com/translate_a/single?client=gtx&sl=auto&tl=zh-CN&dt=t",
                "--data-urlencode", "q@-"]
            stdinEnabled: true
            onStarted: {
                if (root.activeTranslation === translationProc)
                    translationProc.write(sourceText);
                stdinEnabled = false;
            }
            onRunningChanged: {
                // If curl cannot start, Quickshell never emits started or exited.
                if (!running && stdinEnabled && root.activeTranslation === translationProc) {
                    root.translationQueue.clear();
                    root.finishTranslation(translationProc, -1);
                }
            }
            stdout: StdioCollector {
                onStreamFinished: translationProc.output = text || ""
            }
            onExited: exitCode => root.finishTranslation(translationProc, exitCode)
        }
    }
}
