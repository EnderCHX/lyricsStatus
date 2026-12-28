import QtQuick

QtObject {
    property bool isPlaying: true
    property bool canGoPrevious: true
    property bool canGoNext: true
    property bool canTogglePlaying: true
    property int skipped: 0
    property string trackTitle: "测试曲目"
    property string trackArtist: "测试歌手"

    function previous() { skipped--; }
    function next() { skipped++; }
    function togglePlaying() { isPlaying = !isPlaying; }
}
