import QtQuick
import QtTest
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import qs.Common
import qs.DCommon.Common
import qs.Services
import ".."

// Each suite creates its own widget, simulated players and offscreen window.
TestCase {
    visible: true
    when: windowShown
    width: 900
    height: 950

    readonly property alias widget: widgetObject
    readonly property alias settings: settingsObject
    readonly property alias horizontal: horizontalObject
    readonly property alias vertical: verticalObject
    readonly property alias popup: popupObject
    readonly property alias secondPlayer: secondPlayerObject
    readonly property alias music: musicObject
    readonly property alias browser: browserObject
    readonly property alias headphones: headphonesObject
    readonly property alias outputFactory: outputFactoryObject

    LyricsStatusSettings {
        id: settingsObject
        x: 450
        width: 420
        Component.onCompleted: pluginService = PluginService
    }
    LyricsStatus { id: widgetObject; z: 1; pluginService: PluginService }
    Loader { id: horizontalObject; sourceComponent: widget.horizontalBarPill }
    Loader { id: verticalObject; sourceComponent: widget.verticalBarPill }
    Loader { id: popupObject; y: 80; width: widget.popoutWidth - 32; sourceComponent: widget.popoutContent }
    MprisPlayer { id: secondPlayerObject; isPlaying: false; canGoNext: false; trackTitle: "第二个播放器"; identity: "浏览器" }
    component PlaybackStream: QtObject {
        required property int nodeId
        readonly property int id: nodeId
        required property string name
        property var properties: ({})
        property bool isSink: true
        readonly property bool isStream: true
        readonly property bool audio: true
        property real level: 0
        property var levels: null
    }
    PlaybackStream { id: musicObject; nodeId: 92; name: "音乐播放器" }
    PlaybackStream { id: browserObject; nodeId: 94; name: "浏览器" }
    Component { id: streamFactory; PlaybackStream {} }
    QtObject {
        id: headphonesObject
        property bool isSink: true
        property bool isStream: false
        property bool audio: true
        property var properties: ({"object.serial": "782"})
        property string name: "无线耳机"
        property string icon: "headset"
        property real level: 0
    }
    Component {
        id: outputFactoryObject
        QtObject {
            required property string name
            required property var properties
            property bool isSink: true
            property bool isStream: false
            property bool audio: true
        }
    }

    Component {
        id: controllerFactory
        LyricsController {
            player: MprisController.activePlayer
            playing: player?.isPlaying ?? false
            track: ({length: 180})
        }
    }

    readonly property var player: MprisController.player
    readonly property var horizontalBlock: horizontal.item.children[0].children[1]
    readonly property var verticalBlock: vertical.item.children[0].children[1]
    readonly property var horizontalViewport: horizontalBlock.children[0]
    readonly property var verticalViewport: verticalBlock.children[0]
    readonly property var horizontalLabel: horizontalViewport.children[0].children[0]
    readonly property var verticalLabel: verticalViewport.children[0].children[0]
    readonly property var horizontalWaveform: horizontalBlock.children[1]
    readonly property var verticalWaveform: verticalBlock.children[1]
    readonly property var cover: popup.item?.children[0]
    readonly property var column: popup.item?.children[1]
    readonly property var header: column?.children[0]
    readonly property var artworkSlot: header?.children[0]
    readonly property var albumArt: artworkSlot?.children[0]
    readonly property var followButton: artworkSlot?.children[1]
    readonly property var trackInfo: header?.children[1]
    readonly property var titleLabel: trackInfo?.children[0]
    readonly property var artistLabel: trackInfo?.children[1]
    readonly property var transport: header?.children[2]
    readonly property var sourceButton: transport?.children[0]
    readonly property var buttons: Array.from(transport?.children ?? []).slice(1, -1)
    readonly property var deviceButton: transport?.children[4]
    readonly property var progress: column?.children[1]
    readonly property var seekbar: progress?.item
    readonly property var emptyLabel: column?.children[column.children.length - 2]
    readonly property var view: column?.children[column.children.length - 1]

    function initTestCase() {
        // DCommon's spring animations normally use Quickshell's native solver.
        Style.settings = {reduceMotion: true};
    }

    function stream(id, name, props = {}) {
        return createTemporaryObject(streamFactory, widget, {nodeId: id, name, properties: props});
    }

    function link(source, target, state = PwLinkState.Active) {
        return {source, target, state};
    }

    function init() {
        failOnWarning(/.*/);
        PopoutManager.current?.close();
        widget.surfaceContext = null;
        widget.visible = true;
        widget.axis = null;
        widget.barConfig = null;
        widget.parentScreen = null;
        MediaOptions.waveProgress = false;
        SettingsData.audioVisualizerEnabled = false;
        PluginService.saved = {};
        tryCompare(AudioService, "monitors", 0);
        AudioService.pipewireReady = true;
        music.levels = null;
        music.level = browser.level = 0;
        AudioService.output.levels = null;
        AudioService.output.level = 0;
        headphones.level = 0;
        AudioService.sink = AudioService.output;
        AudioService.outputs = [AudioService.output, headphones];
        AudioService.selections = 0;
        Pipewire.nodes.values = [music, browser, AudioService.output, headphones];
        Pipewire.links.values = [link(music, AudioService.output), link(browser, headphones)];
        Proc.moves = [];
        LyricsService.allowed = true;
        DMSService.isConnected = false;
        DMSService.reads = [];
        DMSService.ownerQueries = [];
        player.dbusName = "";
        player.desktopEntry = "";
        secondPlayer.dbusName = "";
        ProcessLog.starts = 0;
        ProcessLog.failToStart = false;
        player.trackTitle = "测试曲目";
        player.trackArtist = "测试歌手";
        player.canPlay = player.canSeek = true;
        player.lengthSupported = player.positionSupported = true;
        player.length = 180;
        player.rate = 1;
        player.position = player.playCalls = 0;
        player.skipped = 0;
        secondPlayer.skipped = 0;
        secondPlayer.position = secondPlayer.playCalls = 0;
        secondPlayer.isPlaying = false;
        secondPlayer.stopped = false;
        secondPlayer.identity = "浏览器";
        player.isPlaying = player.canGoPrevious = player.canTogglePlaying = player.canGoNext = true;
        MprisController.activePlayer = player;
        player.positionChanged();
        MprisController.availablePlayers = [player, secondPlayer];
        MprisController.selections = 0;
        Theme.windowRadius = 24;
        Theme.reduceMotion = false;
        popup.width = widget.popoutWidth - 32;
        TrackArtService.ready = true;
        TrackArtService.resolvedArtUrl = "";
        LyricsService.controller = {player, synced: true, lines: [{t: 0, x: "测试"}]};
        tryCompare(view, "count", 1);
        verify(waitForPolish(popup.Window.window));
    }

    function loadTimedLyrics(lines) {
        const controller = createTemporaryObject(controllerFactory, widget);
        controller.lines = controller.prepareLines(lines, {});
        controller.synced = true;
        controller.state = "ready";
        controller.requestedKey = controller.trackKey;
        controller.requestedDuration = controller.duration;
        controller.enabled = true;
        LyricsService.controller = controller;
        tryCompare(view, "count", lines.length);
        verify(waitForPolish(popup.Window.window));
        return controller;
    }

    function loadEmbeddedLyrics(text) {
        // With no searchable metadata DMS falls back to the player's xesam:asText.
        const controller = createTemporaryObject(controllerFactory, widget);
        controller.embeddedText = text;
        controller.enabled = true;
        controller.request();
        compare(controller.state, "ready");
        verify(!controller.synced && !controller.canSeekLines);
        LyricsService.controller = controller;
        verify(waitForPolish(popup.Window.window));
        return controller;
    }

    function centered(index) {
        const row = view.itemAtIndex(index);
        return !!row && row.highlighted && Math.abs(row.mapToItem(popup, 0, row.height / 2).y - popup.height / 2) <= 1;
    }

    function firstAtTop() {
        const first = view.itemAtIndex(0);
        return !!first && view.atYBeginning && Math.abs(first.mapToItem(view, 0, 0).y) <= 1;
    }

    function insideCover(item) {
        const pos = item.mapToItem(cover, 0, 0);
        const dx = Math.min(pos.x, cover.width - pos.x - item.width);
        const dy = Math.min(pos.y, cover.height - pos.y - item.height);
        const r = Math.min(cover.radius, cover.width / 2, cover.height / 2);
        verify(dx >= 0 && dy >= 0, "outside cover");
        verify(Math.hypot(Math.max(0, r - dx), Math.max(0, r - dy)) <= r + 0.01,
               "crosses rounded corner at radius " + r);
    }

    function expectRequest(text) {
        tryVerify(() => !!ProcessLog.current);
        const request = ProcessLog.current;
        compare(request.input, text);
        verify(!request.stdinEnabled);
        verify(request.command.includes("q@-"));
        verify(!request.command.join(" ").includes(text));
        return request;
    }

    function checkPopupLine(row, main, original = "") {
        verify(!!row && row.children.length >= 2, "Missing lyric labels");
        const primary = row.children[0];
        const secondary = row.children[1];
        compare(primary.text, main);
        compare(secondary.text, original);
        compare(secondary.visible, !!original);
        compare(row.Accessible.name, original ? main + "\n" + original : main);
        if (original)
            verify(secondary.font.pixelSize < primary.font.pixelSize);
    }

    function checkLineStyle(index, style, active) {
        const row = view.itemAtIndex(index);
        verify(!!row);
        compare(row.highlighted, active);
        const label = row.children[0];
        compare(label.font.pixelSize, style.size);
        compare(label.font.family, style.family);
        compare(label.font.weight, active ? Font.DemiBold : Font.Normal);
        compare(label.sweeping ? label.sungColor : label.color, Qt.color(style.color));
    }

    function control(page, key) {
        return Array.from(page.content).find(child => child.settingKey === key);
    }

    function dialogContents(dialog) {
        const panel = dialog.item.children[0].children[0].item;
        const scroll = panel.children[panel.children.length - 1];
        const loader = Array.from(scroll.contentItem.children).find(child => child instanceof Loader);
        return {panel, scroll, page: loader.item, loader};
    }

    function selectChoice(page, key, label) {
        const group = control(page, key);
        const button = Array.from(group.children).find(child => child.text === label);
        verify(!!button && button.visible);
        mouseClick(button);
        tryCompare(button, "checked", true);
    }

    function inputColor(field, text) {
        field.forceActiveFocus();
        field.selectAll();
        keyClick(Qt.Key_Backspace);
        field.insertText(text);
        keyClick(Qt.Key_Return);
    }

    function rightClickWidget() {
        mouseClick(widget, widget.width / 2, widget.height / 2, Qt.RightButton);
    }

    function openChoices(button, count) {
        mouseClick(button);
        verify(waitForPolish(popup.Window.window));
        verify(button.expanded);
        const list = findChild(popup.item, "playbackChoices");
        verify(!!list && list.visible);
        tryCompare(list, "count", count);
        insideCover(list);
        return list;
    }
}
