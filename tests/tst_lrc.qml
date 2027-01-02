import QtTest
import "../qml/lyrics/Lrc.js" as Lrc

TestCase {
    name: "Lrc"

    function test_repeatedWordTiming() {
        const lines = ["[00:02][00:12]<00:02.5>甲<00:03>乙<00:04.25>", "[offset:-50]"];
        const cues = Lrc.parseLrc(lines);
        compare(cues.length, 2);
        for (const [i, cue] of cues.entries()) {
            compare(cue.t, 2.05 + 10 * i);
            compare(cue.x, "甲乙");
            compare(cue.w[0].t, 2.55 + 10 * i);
            compare(cue.w[0].e, cue.w[1].t);
            compare(cue.w[1].e, 4.3 + 10 * i);
            compare(cue.e, cue.w[1].e);
        }
        compare(lines[0], "[00:02][00:12]<00:02.5>甲<00:03>乙<00:04.25>");
    }

    function test_simultaneousLines() {
        const [cue] = Lrc.parseLrc(["[00:02]<00:02>原文<00:04>", "[00:02]译文"]);
        compare(Lrc.originalLineText(cue, true), "原文 / 译文");
        verify(cue.w === undefined && cue.e === undefined);
    }

    function test_fallbackToPlainText() {
        for (const lines of [[], ["[00:01]甲", "纯文本"], ["[00:60]甲"], ["[ar:示例]"], [null]])
            compare(Lrc.parseLrc(lines), null);
        compare(Lrc.originalLineText("  甲  \n 乙 ", false), "甲 / 乙");
    }
}
