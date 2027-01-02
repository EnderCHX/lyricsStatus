import QtQuick
import Quickshell.Services.Mpris

QtObject {
    property string identity: "音乐播放器"
    property string desktopEntry: ""
    property string dbusName: ""
    property bool isPlaying: true
    property bool stopped: false
    readonly property int playbackState: stopped ? MprisPlaybackState.Stopped
        : isPlaying ? MprisPlaybackState.Playing : MprisPlaybackState.Paused
    property bool canGoPrevious: true
    property bool canGoNext: true
    property bool canTogglePlaying: true
    property bool canSeek: true
    property bool canPlay: true
    property bool lengthSupported: true
    property bool positionSupported: true
    property real length: 180
    property real position: 0
    property real rate: 1
    property int playCalls: 0
    property int skipped: 0
    property string trackTitle: "测试曲目"
    property string trackArtist: "测试歌手"
    signal trackChanged()
    onTrackTitleChanged: trackChanged()

    function previous() { skipped--; }
    function next() { skipped++; }
    function togglePlaying() { isPlaying = !isPlaying; }
    function play() {
        playCalls++;
        isPlaying = true;
    }
}
