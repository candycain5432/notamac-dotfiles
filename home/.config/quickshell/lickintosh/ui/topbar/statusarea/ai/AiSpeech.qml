import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

// Voice for the AI panel: listens, and reads replies out as GLaDOS. The work is done by
// tools/ai-voice/voice.py, started on the first use (its models are slow to load) and
// kept while it is being used. Set it up with tools/ai-voice/setup.sh.
Scope {
    id: root

    signal heard(string text)
    signal failed(string msg)

    property bool recording: false
    property bool transcribing: false
    property bool speaking: false

    readonly property string _script: Quickshell.shellDir + "/tools/ai-voice/voice.py"
    property var    _waiting: []
    property bool   _up: false
    property bool   _wanted: false   // a recording that has not produced a result yet

    function start() {
        if (root.recording || root.transcribing) return
        root._wanted = true
        root.recording = true
        root._send({ cmd: "listen" })
    }
    // Don't wait for the silence: use what was said so far.
    function stop() { if (root.recording) root._send({ cmd: "done" }) }

    // The reply, piece by piece as it arrives, then finish().
    function feed(text) { root._send({ cmd: "feed", text: text }) }
    function finish()   { if (voiceProc.running) root._send({ cmd: "finish" }) }
    function hush()     { if (voiceProc.running) root._send({ cmd: "hush" }) }

    // The panel closed: stop listening and speaking.
    function cancel() {
        root._wanted = false
        root.recording = false
        root.transcribing = false
        if (voiceProc.running) root._send({ cmd: "cancel" })
    }

    function _send(msg) {
        if (root._up) { voiceProc.write(JSON.stringify(msg) + "\n"); return }
        root._waiting.push(msg)
        if (!voiceProc.running) {
            voiceProc.stdinEnabled = true
            voiceProc.running = true
        }
    }

    function _explain(code) {
        if (code === "mic")           return I18n.tr("Micro inaccessible. Vérifie qu'il est branché et choisi comme entrée dans les réglages du son.")
        if (code === "stt")           return I18n.tr("La reconnaissance vocale n'a pas démarré. Relance tools/ai-voice/setup.sh.")
        if (code === "voice-missing") return I18n.tr("Voix de GLaDOS introuvable (/data/glados-tts) : la réponse reste écrite.")
        return I18n.tr("La voix de GLaDOS n'a pas démarré : la réponse reste écrite.")
    }

    function _onEvent(line) {
        var o
        try { o = JSON.parse(line) } catch(e) { return }
        if (o.ev === "state") {
            root.recording    = root._wanted && o.state === "listening"
            root.transcribing = root._wanted && o.state === "transcribing"
        } else if (o.ev === "heard") {
            if (!root._wanted) return
            root._wanted = false
            root.heard(o.text)
        } else if (o.ev === "speaking") {
            root.speaking = o.on
        } else if (o.ev === "error") {
            if (o.code === "mic" || o.code === "stt") {
                if (!root._wanted) return
                root._wanted = false
            }
            root.failed(root._explain(o.code))
        }
    }

    Process {
        id: voiceProc
        stdinEnabled: true
        command: ["sh", "-c",
            'py="${XDG_DATA_HOME:-$HOME/.local/share}/lickintosh/voice/venv/bin/python"; [ -x "$py" ] || exit 127; '
            + 'exec "$py" -W ignore "$@"',
            "voice", root._script, "--model", AiConfig.whisperModel, "--lang", AiConfig.whisperLang]
        stdout: SplitParser { onRead: function(data) { root._onEvent(data) } }
        onStarted: {
            root._up = true
            var list = root._waiting
            root._waiting = []
            for (var i = 0; i < list.length; i++) voiceProc.write(JSON.stringify(list[i]) + "\n")
        }
        onExited: function(exitCode) {
            var interrupted = root._wanted
            root._up = false
            root._waiting = []
            root._wanted = false
            root.recording = false
            root.transcribing = false
            root.speaking = false
            if (exitCode === 127)
                root.failed(I18n.tr("La voix n'est pas installée sur cet ordinateur. Lance une fois : ~/.config/quickshell/lickintosh/tools/ai-voice/setup.sh"))
            else if (interrupted)
                root.failed(root._explain("stt"))
        }
    }
}
