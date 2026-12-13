import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "MarkdownBlocks.js" as MarkdownBlocks

Item {
  id: root

  property var shell: null
  property var manifest: null

  readonly property string pluginId: (manifest && manifest.id) || "victorarocha.super-backslash"
  readonly property string pluginDir: Quickshell.env("HOME") + "/.config/omarchy/plugins/" + pluginId
  readonly property string shellJsonPath: Quickshell.env("HOME") + "/.config/omarchy/shell.json"

  property bool opened: false
  property bool settingsOpen: false
  property bool chatMode: false
  property bool busy: false

  // Settings (persisted in ~/.config/omarchy/shell.json under plugins[])
  property string defaultFromLang: "auto"
  property string defaultToLang: "es"
  property var fromLanguages: ["auto", "en", "es", "fr", "de", "pt", "it", "ja", "zh-Hans"]
  property var toLanguages: ["es", "en", "fr", "de", "pt", "it", "ja", "zh-Hans"]
  property string translateProvider: "libretranslate"
  property string translateApiKey: ""
  property string googleTranslateApiKey: ""
  property string deeplApiKey: ""
  readonly property string defaultIttPrompt: "Improve the text below for clarity, flow, and readability while keeping my original meaning and voice. Fix any grammar or awkward phrasing, cut unnecessary fluff, and keep the tone natural and direct. Do not invent facts or add new information. Only output the improved text."
  property string ittPrompt: defaultIttPrompt

  // Active session translation languages
  property string activeFromLang: "auto"
  property string activeToLang: "es"

  // Output / conversation state
  property string activeAgent: "agent"
  property string resultText: ""
  property string errorText: ""
  property string statusBanner: ""
  property var chatMessages: []
  property string chatSessionId: ""
  property bool chatSessionEstablished: false
  property string streamingAgentText: ""
  property string pendingMode: ""
  property bool calcLive: false
  property string pendingUserPrompt: ""
  property string capturedSelection: ""

  // Theme tokens (follows current Omarchy theme live)
  readonly property color bgColor: Commons.Color.menu.background
  readonly property color fgColor: Commons.Color.menu.text
  readonly property color borderColor: Commons.Color.menu.border
  readonly property var borderSpec: Border.surfaceSpec("menu", "border", borderColor, Math.max(1, Style.space(2)))
  readonly property color scrimColor: Commons.Color.menu.scrim
  readonly property color accentBg: Commons.Color.menu.selectedBackground
  readonly property color accentFg: Commons.Color.menu.selectedText
  readonly property color themeAccent: Commons.Color.accent
  readonly property int cornerRadius: Style.cornerRadius
  readonly property string fontFamily: Style.font.menuFamily
  readonly property int contentMargin: Style.spacing.panelPadding
  readonly property int cardWidth: Math.min(Style.space(700), Math.max(Style.space(380), panel.width - Style.gapsOut * 2))
  readonly property int maxResultHeight: Math.min(root.chatMode ? Style.space(440) : Style.space(360), Math.max(Style.space(200), panel.height - Style.space(240)))
  readonly property string inlineCodeBgHex: Qt.rgba(fgColor.r, fgColor.g, fgColor.b, 0.14).toString()

  readonly property string rawInput: searchInput.text
  readonly property string trimmedInput: rawInput.trim()
  readonly property bool isTranslateMode: !settingsOpen && !chatMode && (/^tr(\s|$)/i.test(rawInput))
  readonly property bool isCalcMode: !settingsOpen && !chatMode && (/^c(\s|$)/i.test(rawInput))
  readonly property bool isIttMode: !settingsOpen && !chatMode && (/^itt(\s|$)/i.test(trimmedInput))

  readonly property string modeBadge: {
    if (settingsOpen) return strings.t("mode.settings")
    if (chatMode) return strings.t("mode.chat")
    if (isTranslateMode) return activeFromLang.toUpperCase() + " → " + activeToLang.toUpperCase()
    if (isCalcMode) return strings.t("mode.calc")
    if (isIttMode) return strings.t("mode.itt")
    return strings.t("mode.search")
  }

  readonly property string hintText: {
    if (settingsOpen) return strings.t("hint.settings")
    if (chatMode) return strings.t("hint.chat")
    if (isTranslateMode) return strings.t("hint.translate").arg(activeToLang).arg(activeFromLang)
    if (isCalcMode) return strings.t("hint.calc")
    if (isIttMode) return (root.resultText.length > 0 && (root.pendingMode === "itt" || root.pendingMode === "itt-inline"))
      ? strings.t("hint.ittResult")
      : strings.t("hint.itt")
    return strings.t("hint.idle")
  }

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  // Load plugin settings from ~/.config/omarchy/shell.json
  FileView {
    id: shellConfigFile
    path: root.shellJsonPath
    watchChanges: true
    onLoaded: root.loadSettingsFromJson(text())
    onFileChanged: reload()
  }

  function parseLangList(val, fallback) {
    if (Array.isArray(val) && val.length > 0) {
      var cleaned = []
      for (var i = 0; i < val.length; i++) {
        var s = String(val[i]).trim()
        if (s.length > 0 && cleaned.indexOf(s) === -1) cleaned.push(s)
      }
      if (cleaned.length > 0) return cleaned
    }
    return fallback
  }

  function normalizeTranslateProvider(value) {
    var provider = String(value || "").trim().toLowerCase()
    if (provider === "google" || provider === "googletranslate" || provider === "google-translate")
      return "google"
    if (provider === "deepl" || provider === "deepl.com")
      return "deepl"
    return "libretranslate"
  }

  function loadSettingsFromJson(raw) {
    try {
      var doc = JSON.parse(raw)
      if (!doc || !Array.isArray(doc.plugins)) return
      for (var i = 0; i < doc.plugins.length; i++) {
        var entry = doc.plugins[i]
        if (entry && entry.id === root.pluginId) {
          if (typeof entry.translateFrom === "string" && entry.translateFrom.trim() !== "")
            root.defaultFromLang = entry.translateFrom.trim()
          if (typeof entry.translateTo === "string" && entry.translateTo.trim() !== "")
            root.defaultToLang = entry.translateTo.trim()
          root.fromLanguages = root.parseLangList(entry.translateFromLanguages, root.fromLanguages)
          root.toLanguages = root.parseLangList(entry.translateToLanguages, root.toLanguages)
          if (typeof entry.translateProvider === "string" && entry.translateProvider.trim() !== "")
            root.translateProvider = root.normalizeTranslateProvider(entry.translateProvider)
          if (typeof entry.translateApiKey === "string")
            root.translateApiKey = entry.translateApiKey.trim()
          if (typeof entry.googleTranslateApiKey === "string")
            root.googleTranslateApiKey = entry.googleTranslateApiKey.trim()
          if (typeof entry.deeplApiKey === "string")
            root.deeplApiKey = entry.deeplApiKey.trim()
          if (typeof entry.ittPrompt === "string" && entry.ittPrompt.trim() !== "")
            root.ittPrompt = entry.ittPrompt.trim()
          break
        }
      }
    } catch (e) {
      // Keep defaults on malformed JSON
    }
    if (!root.opened) {
      root.activeFromLang = root.defaultFromLang
      root.activeToLang = root.defaultToLang
    }
  }

  function generateUuid() {
    return "xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx".replace(/[xy]/g, function(c) {
      var r = Math.floor(Math.random() * 16)
      var v = c === "x" ? r : ((r & 0x3) | 0x8)
      return v.toString(16)
    })
  }

  function clearChat() {
    stopActiveProcesses()
    root.chatMode = false
    root.chatMessages = []
    root.chatSessionId = ""
    root.chatSessionEstablished = false
    root.streamingAgentText = ""
    root.resultText = ""
    root.errorText = ""
  }

  function scrollChatToBottom() {
    Qt.callLater(function() {
      if (chatFlickable.contentHeight > chatFlickable.height)
        chatFlickable.contentY = chatFlickable.contentHeight - chatFlickable.height
    })
  }

  function open(payloadJson) {
    root.opened = true
    root.settingsOpen = false
    root.busy = false
    root.streamingAgentText = ""
    if (root.chatMessages.length === 0) {
      root.chatMode = false
    } else {
      root.chatMode = true
      root.scrollChatToBottom()
    }
    root.resultText = ""
    root.errorText = ""
    root.statusBanner = ""
    root.activeFromLang = root.defaultFromLang
    root.activeToLang = root.defaultToLang
    searchInput.text = ""
    detectAgentProc.running = true
    captureSelectionProc.running = true
    Qt.callLater(function() { searchInput.forceActiveFocus() })
  }

  function close() {
    root.opened = false
    stopActiveProcesses()
  }

  function dismiss() {
    root.opened = false
    stopActiveProcesses()
    if (root.shell && typeof root.shell.hide === "function")
      root.shell.hide(root.pluginId)
  }

  function toggle() {
    if (root.opened) root.dismiss()
    else root.open("{}")
  }

  function stopActiveProcesses() {
    if (translateProc.running) translateProc.running = false
    if (calcProc.running) calcProc.running = false
    if (agentProc.running) agentProc.running = false
    if (chatAgentProc.running) chatAgentProc.running = false
    root.streamingAgentText = ""
    root.busy = false
  }

  function showToast(msg) {
    root.statusBanner = msg
    toastTimer.restart()
  }

  function cycleToLanguage() {
    var list = root.toLanguages
    if (!list || list.length === 0) return
    var idx = list.indexOf(root.activeToLang)
    root.activeToLang = list[(idx + 1) % list.length]
    var textToTranslate = extractTranslateQuery(searchInput.text)
    if (textToTranslate.length > 0) runTranslate(textToTranslate)
  }

  function cycleFromLanguage() {
    var list = root.fromLanguages
    if (!list || list.length === 0) return
    var idx = list.indexOf(root.activeFromLang)
    root.activeFromLang = list[(idx + 1) % list.length]
    var textToTranslate = extractTranslateQuery(searchInput.text)
    if (textToTranslate.length > 0) runTranslate(textToTranslate)
  }

  function extractTranslateQuery(text) {
    return text.replace(/^tr\s*/i, "").trim()
  }

  function runTranslate(query) {
    if (!query) {
      root.errorText = strings.t("error.emptyTranslate")
      return
    }
    stopActiveProcesses()
    root.errorText = ""
    root.resultText = ""
    root.busy = true
    root.pendingMode = "tr"
    var provider = root.normalizeTranslateProvider(root.translateProvider)
    var env = { TRANSLATE_PROVIDER: provider }
    if (provider === "google") {
      var googleKey = root.googleTranslateApiKey.trim()
      if (googleKey.length === 0)
        googleKey = String(Quickshell.env("GOOGLE_TRANSLATE_API_KEY") || "").trim()
      if (googleKey.length === 0) {
        root.busy = false
        root.errorText = strings.t("error.missingGoogleApiKey")
        return
      }
      env.GOOGLE_TRANSLATE_API_KEY = googleKey
    } else if (provider === "deepl") {
      var deeplKey = root.deeplApiKey.trim()
      if (deeplKey.length === 0)
        deeplKey = String(Quickshell.env("DEEPL_API_KEY") || "").trim()
      if (deeplKey.length === 0) {
        root.busy = false
        root.errorText = strings.t("error.missingDeeplApiKey")
        return
      }
      env.DEEPL_API_KEY = deeplKey
    } else {
      var libreKey = root.translateApiKey.trim()
      if (libreKey.length === 0)
        libreKey = String(Quickshell.env("LIBRETRANSLATE_API_KEY") || "").trim()
      if (libreKey.length === 0) {
        root.busy = false
        root.errorText = strings.t("error.missingApiKey")
        return
      }
      env.LIBRETRANSLATE_API_KEY = libreKey
    }
    translateProc.environment = env
    translateProc.command = [
      root.pluginDir + "/bin/translate.py",
      root.activeFromLang,
      root.activeToLang,
      query
    ]
    translateProc.running = true
  }

  function extractCalcQuery(text) {
    return text.replace(/^c\s*/i, "").trim()
  }

  function runCalc(query, live) {
    liveCalcTimer.stop()
    if (!query) {
      if (!live) root.errorText = strings.t("error.emptyCalc")
      return
    }
    stopActiveProcesses()
    root.calcLive = !!live
    root.errorText = ""
    if (!live) {
      root.resultText = ""
      root.busy = true
    }
    root.pendingMode = "calc"
    calcProc.command = [
      root.pluginDir + "/bin/calc.py",
      query
    ]
    calcProc.running = true
  }

  function extractIttQuery(text) {
    return text.replace(/^itt\s*/i, "").trim()
  }

  function runItt() {
    stopActiveProcesses()
    root.errorText = ""
    root.resultText = ""
    root.busy = true
    root.pendingMode = "itt"
    var inlineText = extractIttQuery(searchInput.text)
    if (inlineText.length > 0) {
      root.pendingMode = "itt-inline"
      root.dispatchIttWithText(inlineText)
      return
    }
    // Refresh selection right now, falling back to what we captured on open
    ittSelectionProc.running = true
  }

  function dispatchIttWithText(selected) {
    var source = (selected && selected.trim().length > 0) ? selected.trim() : root.capturedSelection.trim()
    if (!source) {
      root.busy = false
      root.errorText = strings.t("error.emptySelection")
      return
    }
    var prompt = root.ittPrompt + "\n\n" + source
    agentProc.command = [root.pluginDir + "/bin/ask-agent.sh", prompt]
    agentProc.running = true
  }

  function handleChatStreamLine(line) {
    var trimmed = String(line || "").trim()
    if (!trimmed) return
    try {
      var ev = JSON.parse(trimmed)
      if (!ev || typeof ev !== "object") return
      if (ev.event === "session" && typeof ev.id === "string" && ev.id.length > 0) {
        root.chatSessionId = ev.id
        root.chatSessionEstablished = true
      } else if (ev.event === "delta" && typeof ev.text === "string") {
        root.streamingAgentText += ev.text
        root.scrollChatToBottom()
      } else if (ev.event === "replace" && typeof ev.text === "string") {
        root.streamingAgentText = ev.text
        root.scrollChatToBottom()
      }
    } catch (e) {
      // Ignore non-JSON lines
    }
  }

  function sendChatMessage(message) {
    var trimmed = message.trim()
    if (!trimmed) return
    stopActiveProcesses()
    root.chatMode = true
    root.errorText = ""
    root.busy = true
    root.pendingMode = "chat"
    root.pendingUserPrompt = trimmed
    root.streamingAgentText = ""

    var next = root.chatMessages.slice()
    next.push({ role: "user", text: trimmed })
    root.chatMessages = next
    searchInput.text = ""

    var supportsNativeSession = (root.activeAgent === "grok" || root.activeAgent === "claude")
    var cmd = [root.pluginDir + "/bin/ask-agent.sh", "--stream"]
    var prompt = trimmed

    if (supportsNativeSession) {
      if (root.chatSessionId.length === 0) {
        root.chatSessionId = root.generateUuid()
        root.chatSessionEstablished = false
      }
      if (root.chatSessionEstablished) {
        cmd.push("--session", root.chatSessionId)
      } else {
        cmd.push("--new-session", root.chatSessionId)
      }
    } else if (root.chatMessages.length > 1) {
      // Build compact conversation context for agents without native session resume
      var lines = []
      var start = Math.max(0, root.chatMessages.length - 8)
      for (var i = start; i < root.chatMessages.length - 1; i++) {
        var m = root.chatMessages[i]
        lines.push((m.role === "user" ? "User: " : "Assistant: ") + m.text)
      }
      lines.push("User: " + trimmed)
      prompt = lines.join("\n\n")
    }

    cmd.push("--", prompt)
    chatAgentProc.command = cmd
    chatAgentProc.running = true
    root.scrollChatToBottom()
  }

  function copyText(str) {
    if (!str) return
    Quickshell.execDetached(["wl-copy", "--", str])
    root.showToast(strings.t("status.copied"))
  }

  function pasteResultText() {
    var str = root.resultText
    if (!str) return
    root.dismiss()
    Quickshell.execDetached(["omarchy-clipboard-paste-text", "--universal", str])
  }

  function copyCurrentOutput() {
    var toCopy = ""
    if (root.chatMode && root.chatMessages.length > 0) {
      for (var i = root.chatMessages.length - 1; i >= 0; i--) {
        if (root.chatMessages[i].role === "agent") {
          toCopy = root.chatMessages[i].text
          break
        }
      }
    } else if (root.resultText.length > 0) {
      toCopy = root.resultText
    }
    copyText(toCopy)
  }

  function openSettings() {
    root.settingsOpen = true
    fromLangField.text = root.defaultFromLang
    toLangField.text = root.defaultToLang
    fromListField.text = root.fromLanguages.join(", ")
    toListField.text = root.toLanguages.join(", ")
    providerField.text = root.translateProvider
    apiKeyField.text = root.translateApiKey
    googleApiKeyField.text = root.googleTranslateApiKey
    deeplApiKeyField.text = root.deeplApiKey
    ittPromptField.text = root.ittPrompt
    Qt.callLater(function() { fromLangField.forceActiveFocus() })
  }

  function closeSettings() {
    root.settingsOpen = false
    Qt.callLater(function() { searchInput.forceActiveFocus() })
  }

  function parseCsvList(csv, fallback) {
    var parts = csv.split(",")
    var out = []
    for (var i = 0; i < parts.length; i++) {
      var s = parts[i].trim()
      if (s.length > 0 && out.indexOf(s) === -1) out.push(s)
    }
    return out.length > 0 ? out : fallback
  }

  function saveSettings() {
    var newFrom = fromLangField.text.trim() || "auto"
    var newTo = toLangField.text.trim() || "es"
    var newFromList = parseCsvList(fromListField.text, root.fromLanguages)
    var newToList = parseCsvList(toListField.text, root.toLanguages)
    var newPrompt = ittPromptField.text.trim() || root.defaultIttPrompt
    var newProvider = root.normalizeTranslateProvider(providerField.text)
    var newApiKey = apiKeyField.text.trim()
    var newGoogleApiKey = googleApiKeyField.text.trim()
    var newDeeplApiKey = deeplApiKeyField.text.trim()

    if (newFromList.indexOf(newFrom) === -1) newFromList.unshift(newFrom)
    if (newToList.indexOf(newTo) === -1) newToList.unshift(newTo)

    root.defaultFromLang = newFrom
    root.defaultToLang = newTo
    root.fromLanguages = newFromList
    root.toLanguages = newToList
    root.translateProvider = newProvider
    root.translateApiKey = newApiKey
    root.googleTranslateApiKey = newGoogleApiKey
    root.deeplApiKey = newDeeplApiKey
    root.ittPrompt = newPrompt
    root.activeFromLang = newFrom
    root.activeToLang = newTo

    var payload = JSON.stringify({
      translateFrom: newFrom,
      translateTo: newTo,
      translateFromLanguages: newFromList,
      translateToLanguages: newToList,
      translateProvider: newProvider,
      translateApiKey: newApiKey,
      googleTranslateApiKey: newGoogleApiKey,
      deeplApiKey: newDeeplApiKey,
      ittPrompt: newPrompt
    })
    saveSettingsProc.command = [root.pluginDir + "/bin/save-settings.py", payload]
    saveSettingsProc.running = true
    root.closeSettings()
    root.showToast(strings.t("status.saved"))
  }

  Timer {
    id: toastTimer
    interval: 2200
    repeat: false
    onTriggered: root.statusBanner = ""
  }

  Timer {
    id: liveCalcTimer
    interval: 120
    repeat: false
    onTriggered: {
      if (root.isCalcMode) {
        var q = root.extractCalcQuery(searchInput.text)
        if (q.length > 0) root.runCalc(q, true)
      }
    }
  }

  Process {
    id: detectAgentProc
    command: ["sh", "-c", "command -v omarchy-default-agent >/dev/null && omarchy-default-agent || echo grok"]
    stdout: StdioCollector {
      onStreamFinished: {
        var name = text.trim()
        if (name.length > 0) root.activeAgent = name
      }
    }
  }

  Process {
    id: captureSelectionProc
    command: ["sh", "-c", "wl-paste --primary --no-newline 2>/dev/null || wl-paste --no-newline 2>/dev/null || true"]
    stdout: StdioCollector {
      onStreamFinished: {
        root.capturedSelection = text
      }
    }
  }

  Process {
    id: ittSelectionProc
    command: ["sh", "-c", "wl-paste --primary --no-newline 2>/dev/null || wl-paste --no-newline 2>/dev/null || true"]
    stdout: StdioCollector {
      onStreamFinished: {
        root.dispatchIttWithText(text)
      }
    }
  }

  Process {
    id: translateProc
    stdout: StdioCollector {
      onStreamFinished: {
        var out = text.trim()
        if (out.length > 0) root.resultText = out
      }
    }
    stderr: StdioCollector {
      onStreamFinished: {
        var err = text.trim()
        if (err.length > 0 && root.resultText.length === 0) root.errorText = err
      }
    }
    onExited: function(code) {
      root.busy = false
      if (code !== 0 && root.errorText.length === 0)
        root.errorText = "Translation failed (exit " + code + ")."
    }
  }

  Process {
    id: calcProc
    stdout: StdioCollector {
      onStreamFinished: {
        var out = text.trim()
        if (out.length > 0) {
          root.resultText = out
          root.errorText = ""
        }
      }
    }
    stderr: StdioCollector {
      onStreamFinished: {
        var err = text.trim()
        if (!root.calcLive && err.length > 0 && root.resultText.length === 0) root.errorText = err
      }
    }
    onExited: function(code) {
      root.busy = false
      if (!root.calcLive && code !== 0 && root.errorText.length === 0)
        root.errorText = "Calculation failed (exit " + code + ")."
    }
  }

  Process {
    id: chatAgentProc
    stdout: SplitParser {
      onRead: function(line) {
        root.handleChatStreamLine(line)
      }
    }
    stderr: StdioCollector {
      onStreamFinished: {
        var err = text.trim()
        if (err.length > 0) root.errorText = err
      }
    }
    onExited: function(code) {
      root.busy = false
      var finalText = root.streamingAgentText.trim()
      if (finalText.length > 0) {
        var next = root.chatMessages.slice()
        next.push({ role: "agent", text: finalText })
        root.chatMessages = next
        if (root.chatSessionId.length > 0) root.chatSessionEstablished = true
        root.scrollChatToBottom()
      }
      root.streamingAgentText = ""
      if (code !== 0 && root.errorText.length === 0)
        root.errorText = "Agent command failed (exit " + code + ")."
    }
  }

  Process {
    id: agentProc
    stdout: StdioCollector {
      onStreamFinished: {
        var out = text.trim()
        if (root.pendingMode === "chat") {
          if (out.length > 0) {
            var next = root.chatMessages.slice()
            next.push({ role: "agent", text: out })
            root.chatMessages = next
            Qt.callLater(function() {
              if (chatFlickable.contentHeight > chatFlickable.height)
                chatFlickable.contentY = chatFlickable.contentHeight - chatFlickable.height
            })
          }
        } else if (out.length > 0) {
          root.resultText = out
        }
      }
    }
    stderr: StdioCollector {
      onStreamFinished: {
        var err = text.trim()
        if (err.length > 0) root.errorText = err
      }
    }
    onExited: function(code) {
      root.busy = false
      if (code !== 0 && root.errorText.length === 0)
        root.errorText = "Agent command failed (exit " + code + ")."
    }
  }

  Process {
    id: saveSettingsProc
  }

  OverlayWindow {
    id: panel
    shown: root.opened
    WlrLayershell.namespace: "omarchy-super-backslash"

    Rectangle {
      anchors.fill: parent
      color: root.scrimColor
    }

    MouseArea {
      anchors.fill: parent
      onClicked: root.dismiss()
    }

    BorderSurface {
      id: card
      width: root.cardWidth
      height: Math.min(panel.height - Style.gapsOut * 2, mainColumn.implicitHeight + card.contentTopInset + card.contentBottomInset)
      radius: root.cornerRadius
      anchors.centerIn: parent
      color: root.bgColor
      borderSpec: root.borderSpec
      padding: root.contentMargin

      Behavior on height {
        NumberAnimation {
          duration: Style.duration(160)
          easing.type: Easing.OutCubic
        }
      }

      MouseArea { anchors.fill: parent; onClicked: {} }

      Column {
        id: mainColumn
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.topMargin: card.contentTopInset
        anchors.leftMargin: card.contentLeftInset
        anchors.rightMargin: card.contentRightInset
        spacing: Style.spacing.md

        // Top search bar row
        Row {
          id: searchRow
          width: parent.width
          spacing: Style.spacing.sm
          visible: !root.settingsOpen

          // Mode badge pill
          Rectangle {
            id: badgePill
            height: Math.max(Style.space(28), Style.font.body + Style.space(10))
            width: badgeText.implicitWidth + Style.space(16)
            radius: root.cornerRadius
            color: (root.isTranslateMode || root.isCalcMode || root.isIttMode || root.chatMode) ? root.accentBg : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.12)
            anchors.verticalCenter: parent.verticalCenter

            Text {
              id: badgeText
              textFormat: Text.PlainText
              anchors.centerIn: parent
              text: root.modeBadge
              color: (root.isTranslateMode || root.isCalcMode || root.isIttMode || root.chatMode) ? root.accentFg : root.fgColor
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              font.bold: true
            }
          }

          // Search input
          Item {
            width: parent.width - badgePill.width - settingsBtn.width - Style.spacing.sm * 2
            height: Math.max(Style.space(34), Style.font.heading + Style.space(10))
            anchors.verticalCenter: parent.verticalCenter

            Text {
              textFormat: Text.PlainText
              anchors.verticalCenter: parent.verticalCenter
              anchors.left: parent.left
              anchors.right: parent.right
              text: root.chatMode ? strings.t("placeholder.chat") : strings.t("placeholder")
              color: root.fgColor
              opacity: 0.45
              font.family: root.fontFamily
              font.pixelSize: Style.font.heading
              elide: Text.ElideRight
              visible: searchInput.text.length === 0
            }

            TextInput {
              id: searchInput
              anchors.fill: parent
              verticalAlignment: TextInput.AlignVCenter
              color: root.fgColor
              selectionColor: root.accentBg
              selectedTextColor: root.accentFg
              font.family: root.fontFamily
              font.pixelSize: Style.font.heading
              clip: true
              focus: true

              onTextChanged: {
                if (root.isCalcMode) {
                  var q = root.extractCalcQuery(text)
                  if (q.length > 0) {
                    liveCalcTimer.restart()
                  } else {
                    liveCalcTimer.stop()
                    if (root.pendingMode === "calc") {
                      root.resultText = ""
                      root.errorText = ""
                    }
                  }
                } else {
                  liveCalcTimer.stop()
                }
              }

              Keys.onPressed: function(event) {
                if (event.key === Qt.Key_Escape) {
                  if (searchInput.text.length > 0) {
                    searchInput.text = ""
                  } else if (root.chatMode || root.resultText.length > 0 || root.errorText.length > 0) {
                    root.clearChat()
                  } else {
                    root.dismiss()
                  }
                  event.accepted = true
                } else if (event.key === Qt.Key_Comma && (event.modifiers & Qt.ControlModifier)) {
                  root.openSettings()
                  event.accepted = true
                } else if (event.key === Qt.Key_C && (event.modifiers & Qt.ControlModifier) && searchInput.selectedText.length === 0) {
                  if (root.resultText.length > 0 || (root.chatMode && root.chatMessages.length > 0)) {
                    root.copyCurrentOutput()
                    event.accepted = true
                  }
                } else if (event.key === Qt.Key_Backtab || (event.key === Qt.Key_Tab && (event.modifiers & Qt.ShiftModifier))) {
                  if (root.isTranslateMode) {
                    root.cycleFromLanguage()
                    event.accepted = true
                  }
                } else if (event.key === Qt.Key_Tab) {
                  if (root.isTranslateMode) {
                    root.cycleToLanguage()
                  } else if (!root.isIttMode && !root.isCalcMode && root.trimmedInput.length > 0) {
                    root.sendChatMessage(root.trimmedInput)
                  }
                  event.accepted = true
                } else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && (event.modifiers & Qt.ControlModifier)) {
                  if (!root.chatMode && (root.pendingMode === "itt" || root.pendingMode === "itt-inline") && root.resultText.length > 0) {
                    root.pasteResultText()
                    event.accepted = true
                  }
                } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                  if (root.chatMode) {
                    root.sendChatMessage(root.trimmedInput)
                  } else if (root.isTranslateMode) {
                    root.runTranslate(root.extractTranslateQuery(searchInput.text))
                  } else if (root.isCalcMode) {
                    root.runCalc(root.extractCalcQuery(searchInput.text), false)
                  } else if (root.isIttMode) {
                    root.runItt()
                  } else if (root.trimmedInput.length > 0) {
                    root.sendChatMessage(root.trimmedInput)
                  }
                  event.accepted = true
                }
              }
            }
          }

          // Settings button
          Rectangle {
            id: settingsBtn
            width: Style.space(30)
            height: Style.space(30)
            radius: root.cornerRadius
            anchors.verticalCenter: parent.verticalCenter
            color: settingsMouse.containsMouse ? Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.14) : "transparent"

            Text {
              textFormat: Text.PlainText
              anchors.centerIn: parent
              text: "󰒓"
              color: root.fgColor
              opacity: settingsMouse.containsMouse ? 1.0 : 0.7
              font.family: root.fontFamily
              font.pixelSize: Style.font.title
            }

            MouseArea {
              id: settingsMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.openSettings()
            }
          }
        }

        // Subtle divider + hint line
        Rectangle {
          width: parent.width
          height: 1
          color: root.fgColor
          opacity: 0.12
          visible: !root.settingsOpen
        }

        Row {
          width: parent.width
          visible: !root.settingsOpen
          spacing: Style.spacing.sm

          Text {
            textFormat: Text.PlainText
            width: parent.width - (toastLabel.visible ? toastLabel.implicitWidth + Style.spacing.sm : 0)
            text: root.hintText
            color: root.fgColor
            opacity: 0.58
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            elide: Text.ElideRight
          }

          Text {
            id: toastLabel
            textFormat: Text.PlainText
            visible: root.statusBanner.length > 0
            text: root.statusBanner
            color: root.accentFg
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            font.bold: true
          }
        }

        // Busy indicator (non-chat modes; chat shows an inline thinking bubble)
        Text {
          textFormat: Text.PlainText
          visible: !root.settingsOpen && !root.chatMode && root.busy
          width: parent.width
          text: root.pendingMode === "tr"
            ? strings.t("status.translating")
            : (root.pendingMode === "calc"
              ? strings.t("status.calculating")
              : (root.pendingMode === "itt-inline"
                ? strings.t("status.improvingEntered")
                : (root.pendingMode === "itt"
                  ? strings.t("status.improving")
                  : strings.t("status.thinking").arg(root.activeAgent))))
          color: root.fgColor
          opacity: 0.78
          font.family: root.fontFamily
          font.pixelSize: Style.font.body
        }

        // Error box
        Text {
          textFormat: Text.PlainText
          visible: !root.settingsOpen && root.errorText.length > 0
          width: parent.width
          wrapMode: Text.Wrap
          text: root.errorText
          color: Commons.Color.urgent || root.fgColor
          font.family: root.fontFamily
          font.pixelSize: Style.font.body
        }

        // Single result box (Translate / ITT)
        Rectangle {
          visible: !root.settingsOpen && !root.chatMode && root.resultText.length > 0
          width: parent.width
          height: Math.min(root.maxResultHeight, resultTextItem.implicitHeight + Style.space(28) + resultActionsRow.implicitHeight)
          radius: root.cornerRadius
          color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.06)

          Column {
            anchors.fill: parent
            anchors.margins: Style.space(12)
            spacing: Style.spacing.sm

            Flickable {
              width: parent.width
              height: parent.height - resultActionsRow.implicitHeight - Style.spacing.sm
              contentWidth: width
              contentHeight: resultTextItem.implicitHeight
              clip: true
              boundsBehavior: Flickable.StopAtBounds

              Text {
                id: resultTextItem
                textFormat: Text.PlainText
                width: parent.width
                wrapMode: Text.Wrap
                text: root.resultText
                color: root.fgColor
                font.family: root.fontFamily
                font.pixelSize: root.pendingMode === "calc" ? Math.round(Style.font.title * 1.6) : Style.font.body
                font.bold: root.pendingMode === "calc"
              }
            }

            Row {
              id: resultActionsRow
              spacing: Style.spacing.sm
              anchors.right: parent.right

              Rectangle {
                visible: root.pendingMode === "itt" || root.pendingMode === "itt-inline"
                width: pasteBtnText.implicitWidth + Style.space(18)
                height: Style.space(28)
                radius: root.cornerRadius
                color: pasteBtnMouse.containsMouse ? root.accentBg : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.12)

                Text {
                  id: pasteBtnText
                  textFormat: Text.PlainText
                  anchors.centerIn: parent
                  text: strings.t("button.paste")
                  color: pasteBtnMouse.containsMouse ? root.accentFg : root.fgColor
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                  font.bold: true
                }

                MouseArea {
                  id: pasteBtnMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.pasteResultText()
                }
              }

              Rectangle {
                width: copyBtnText.implicitWidth + Style.space(18)
                height: Style.space(28)
                radius: root.cornerRadius
                color: copyBtnMouse.containsMouse ? root.accentBg : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.12)

                Text {
                  id: copyBtnText
                  textFormat: Text.PlainText
                  anchors.centerIn: parent
                  text: strings.t("button.copy")
                  color: copyBtnMouse.containsMouse ? root.accentFg : root.fgColor
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                  font.bold: true
                }

                MouseArea {
                  id: copyBtnMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.copyCurrentOutput()
                }
              }
            }
          }
        }

        // Quick chat conversation view
        Rectangle {
          visible: !root.settingsOpen && root.chatMode && root.chatMessages.length > 0
          width: parent.width
          height: Math.min(root.maxResultHeight, Math.max(Style.space(100), chatListCol.implicitHeight + Style.space(24)))
          radius: root.cornerRadius
          color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.04)

          Flickable {
            id: chatFlickable
            anchors.fill: parent
            anchors.margins: Style.space(12)
            contentWidth: width
            contentHeight: chatListCol.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            Column {
              id: chatListCol
              width: parent.width
              spacing: Style.spacing.md

              Repeater {
                model: root.chatMessages

                Item {
                  id: msgRow
                  required property var modelData
                  readonly property bool isUser: modelData.role === "user"
                  readonly property var mdBlocks: isUser ? [] : MarkdownBlocks.parseBlocks(modelData.text, root.inlineCodeBgHex)
                  width: chatListCol.width
                  height: msgContent.implicitHeight

                  Column {
                    id: msgContent
                    width: isUser
                      ? Math.min(msgRow.width * 0.82, userMsgText.implicitWidth)
                      : msgRow.width
                    anchors.right: isUser ? parent.right : undefined
                    anchors.left: isUser ? undefined : parent.left
                    spacing: Style.space(4)

                    // Header row for agent messages
                    Item {
                      visible: !msgRow.isUser
                      width: parent.width
                      height: Style.space(18)

                      Text {
                        textFormat: Text.PlainText
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.activeAgent
                        color: root.themeAccent
                        font.family: root.fontFamily
                        font.pixelSize: Style.font.caption
                        font.bold: true
                      }

                      Text {
                        textFormat: Text.PlainText
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        text: strings.t("button.copy")
                        color: root.fgColor
                        opacity: msgCopyMouse.containsMouse ? 1.0 : 0.55
                        font.family: root.fontFamily
                        font.pixelSize: Style.font.caption

                        MouseArea {
                          id: msgCopyMouse
                          anchors.fill: parent
                          hoverEnabled: true
                          cursorShape: Qt.PointingHandCursor
                          onClicked: root.copyText(msgRow.modelData.text)
                        }
                      }
                    }

                    // User message text (right-aligned, plain text)
                    Text {
                      id: userMsgText
                      visible: msgRow.isUser
                      textFormat: Text.PlainText
                      width: parent.width
                      horizontalAlignment: Text.AlignRight
                      wrapMode: Text.Wrap
                      text: msgRow.modelData.text
                      color: root.themeAccent
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.body
                    }

                    // Agent message markdown blocks (left-aligned, HTML-escaped + safe formatting)
                    Repeater {
                      model: msgRow.mdBlocks

                      Item {
                        required property var modelData
                        width: msgContent.width
                        implicitHeight: modelData.type === "code" ? codeCard.implicitHeight : mdText.implicitHeight
                        height: implicitHeight

                        Text {
                          id: mdText
                          visible: modelData.type !== "code"
                          textFormat: Text.RichText
                          width: parent.width
                          wrapMode: Text.Wrap
                          text: modelData.html
                          color: root.fgColor
                          font.family: root.fontFamily
                          font.pixelSize: Style.font.body
                        }

                        Rectangle {
                          id: codeCard
                          visible: modelData.type === "code"
                          width: parent.width
                          implicitHeight: codeCol.implicitHeight + Style.space(14)
                          height: implicitHeight
                          radius: Math.max(4, root.cornerRadius - 2)
                          color: Qt.rgba(0, 0, 0, 0.28)
                          border.width: 1
                          border.color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.12)

                          Column {
                            id: codeCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: Style.space(8)
                            spacing: Style.space(4)

                            Item {
                              width: parent.width
                              height: Style.space(16)

                              Text {
                                textFormat: Text.PlainText
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                text: modelData.lang || "code"
                                color: root.fgColor
                                opacity: 0.55
                                font.family: "monospace"
                                font.pixelSize: Style.font.caption
                              }

                              Text {
                                textFormat: Text.PlainText
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                text: strings.t("button.copy")
                                color: root.themeAccent
                                opacity: codeCopyMouse.containsMouse ? 1.0 : 0.8
                                font.family: root.fontFamily
                                font.pixelSize: Style.font.caption
                                font.bold: true

                                MouseArea {
                                  id: codeCopyMouse
                                  anchors.fill: parent
                                  hoverEnabled: true
                                  cursorShape: Qt.PointingHandCursor
                                  onClicked: root.copyText(modelData.raw)
                                }
                              }
                            }

                            Text {
                              textFormat: Text.PlainText
                              width: parent.width
                              wrapMode: Text.WrapAnywhere
                              text: modelData.raw
                              color: root.fgColor
                              font.family: "monospace"
                              font.pixelSize: Math.max(11, Style.font.body - 1)
                            }
                          }
                        }
                      }
                    }
                  }
                }
              }

              // Live streaming agent message
              Column {
                visible: root.busy && root.streamingAgentText.length > 0
                width: chatListCol.width
                spacing: Style.space(4)

                Text {
                  textFormat: Text.PlainText
                  text: root.activeAgent
                  color: root.themeAccent
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                  font.bold: true
                }

                Repeater {
                  model: (root.busy && root.streamingAgentText.length > 0)
                    ? MarkdownBlocks.parseBlocks(root.streamingAgentText, root.inlineCodeBgHex)
                    : []

                  Item {
                    required property var modelData
                    width: chatListCol.width
                    implicitHeight: modelData.type === "code" ? streamCodeCard.implicitHeight : streamMdText.implicitHeight
                    height: implicitHeight

                    Text {
                      id: streamMdText
                      visible: modelData.type !== "code"
                      textFormat: Text.RichText
                      width: parent.width
                      wrapMode: Text.Wrap
                      text: modelData.html
                      color: root.fgColor
                      font.family: root.fontFamily
                      font.pixelSize: Style.font.body
                    }

                    Rectangle {
                      id: streamCodeCard
                      visible: modelData.type === "code"
                      width: parent.width
                      implicitHeight: streamCodeText.implicitHeight + Style.space(16)
                      height: implicitHeight
                      radius: Math.max(4, root.cornerRadius - 2)
                      color: Qt.rgba(0, 0, 0, 0.28)
                      border.width: 1
                      border.color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.12)

                      Text {
                        id: streamCodeText
                        anchors.fill: parent
                        anchors.margins: Style.space(8)
                        textFormat: Text.PlainText
                        wrapMode: Text.WrapAnywhere
                        text: modelData.raw
                        color: root.fgColor
                        font.family: "monospace"
                        font.pixelSize: Math.max(11, Style.font.body - 1)
                      }
                    }
                  }
                }
              }

              // Inline thinking status while waiting for first token
              Text {
                visible: root.busy && root.streamingAgentText.length === 0
                textFormat: Text.PlainText
                width: parent.width
                text: strings.t("status.thinking").arg(root.activeAgent)
                color: root.fgColor
                opacity: 0.72
                font.family: root.fontFamily
                font.pixelSize: Style.font.body
                font.italic: true
              }
            }
          }
        }

        // Settings view
        Column {
          visible: root.settingsOpen
          width: parent.width
          spacing: Style.spacing.md

          Text {
            textFormat: Text.PlainText
            text: strings.t("settings.title")
            color: root.fgColor
            font.family: root.fontFamily
            font.pixelSize: Style.font.title
            font.bold: true
          }

          Row {
            width: parent.width
            spacing: Style.spacing.md

            Column {
              width: (parent.width - Style.spacing.md) / 2
              spacing: Style.space(4)

              Text {
                textFormat: Text.PlainText
                text: strings.t("settings.fromLang")
                color: root.fgColor
                opacity: 0.72
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
              }

              Rectangle {
                width: parent.width
                height: Style.space(34)
                radius: root.cornerRadius
                color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.08)

                TextInput {
                  id: fromLangField
                  anchors.fill: parent
                  anchors.margins: Style.space(8)
                  verticalAlignment: TextInput.AlignVCenter
                  color: root.fgColor
                  selectionColor: root.accentBg
                  selectedTextColor: root.accentFg
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.body
                  clip: true
                  KeyNavigation.tab: toLangField
                  Keys.onEscapePressed: root.closeSettings()
                  Keys.onReturnPressed: root.saveSettings()
                }
              }
            }

            Column {
              width: (parent.width - Style.spacing.md) / 2
              spacing: Style.space(4)

              Text {
                textFormat: Text.PlainText
                text: strings.t("settings.toLang")
                color: root.fgColor
                opacity: 0.72
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
              }

              Rectangle {
                width: parent.width
                height: Style.space(34)
                radius: root.cornerRadius
                color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.08)

                TextInput {
                  id: toLangField
                  anchors.fill: parent
                  anchors.margins: Style.space(8)
                  verticalAlignment: TextInput.AlignVCenter
                  color: root.fgColor
                  selectionColor: root.accentBg
                  selectedTextColor: root.accentFg
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.body
                  clip: true
                  KeyNavigation.tab: fromListField
                  Keys.onEscapePressed: root.closeSettings()
                  Keys.onReturnPressed: root.saveSettings()
                }
              }
            }
          }

          Column {
            width: parent.width
            spacing: Style.space(4)

            Text {
              textFormat: Text.PlainText
              text: strings.t("settings.fromList")
              color: root.fgColor
              opacity: 0.72
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
            }

            Rectangle {
              width: parent.width
              height: Style.space(34)
              radius: root.cornerRadius
              color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.08)

              TextInput {
                id: fromListField
                anchors.fill: parent
                anchors.margins: Style.space(8)
                verticalAlignment: TextInput.AlignVCenter
                color: root.fgColor
                selectionColor: root.accentBg
                selectedTextColor: root.accentFg
                font.family: root.fontFamily
                font.pixelSize: Style.font.body
                clip: true
                KeyNavigation.tab: toListField
                Keys.onEscapePressed: root.closeSettings()
                Keys.onReturnPressed: root.saveSettings()
              }
            }
          }

          Column {
            width: parent.width
            spacing: Style.space(4)

            Text {
              textFormat: Text.PlainText
              text: strings.t("settings.toList")
              color: root.fgColor
              opacity: 0.72
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
            }

            Rectangle {
              width: parent.width
              height: Style.space(34)
              radius: root.cornerRadius
              color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.08)

              TextInput {
                id: toListField
                anchors.fill: parent
                anchors.margins: Style.space(8)
                verticalAlignment: TextInput.AlignVCenter
                color: root.fgColor
                selectionColor: root.accentBg
                selectedTextColor: root.accentFg
                font.family: root.fontFamily
                font.pixelSize: Style.font.body
                clip: true
                KeyNavigation.tab: providerField
                Keys.onEscapePressed: root.closeSettings()
                Keys.onReturnPressed: root.saveSettings()
              }
            }
          }

          Column {
            width: parent.width
            spacing: Style.space(4)

            Text {
              textFormat: Text.PlainText
              text: strings.t("settings.provider")
              color: root.fgColor
              opacity: 0.72
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
            }

            Rectangle {
              width: parent.width
              height: Style.space(34)
              radius: root.cornerRadius
              color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.08)

              TextInput {
                id: providerField
                anchors.fill: parent
                anchors.margins: Style.space(8)
                verticalAlignment: TextInput.AlignVCenter
                color: root.fgColor
                selectionColor: root.accentBg
                selectedTextColor: root.accentFg
                font.family: root.fontFamily
                font.pixelSize: Style.font.body
                clip: true
                KeyNavigation.tab: apiKeyField
                Keys.onEscapePressed: root.closeSettings()
                Keys.onReturnPressed: root.saveSettings()
              }
            }
          }

          Column {
            width: parent.width
            spacing: Style.space(4)

            Text {
              textFormat: Text.PlainText
              text: strings.t("settings.apiKey")
              color: root.fgColor
              opacity: 0.72
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
            }

            Rectangle {
              width: parent.width
              height: Style.space(34)
              radius: root.cornerRadius
              color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.08)

              TextInput {
                id: apiKeyField
                anchors.fill: parent
                anchors.margins: Style.space(8)
                verticalAlignment: TextInput.AlignVCenter
                echoMode: TextInput.PasswordEchoOnEdit
                color: root.fgColor
                selectionColor: root.accentBg
                selectedTextColor: root.accentFg
                font.family: root.fontFamily
                font.pixelSize: Style.font.body
                clip: true
                KeyNavigation.tab: googleApiKeyField
                Keys.onEscapePressed: root.closeSettings()
                Keys.onReturnPressed: root.saveSettings()
              }
            }
          }

          Column {
            width: parent.width
            spacing: Style.space(4)

            Text {
              textFormat: Text.PlainText
              text: strings.t("settings.googleApiKey")
              color: root.fgColor
              opacity: 0.72
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
            }

            Rectangle {
              width: parent.width
              height: Style.space(34)
              radius: root.cornerRadius
              color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.08)

              TextInput {
                id: googleApiKeyField
                anchors.fill: parent
                anchors.margins: Style.space(8)
                verticalAlignment: TextInput.AlignVCenter
                echoMode: TextInput.PasswordEchoOnEdit
                color: root.fgColor
                selectionColor: root.accentBg
                selectedTextColor: root.accentFg
                font.family: root.fontFamily
                font.pixelSize: Style.font.body
                clip: true
                KeyNavigation.tab: deeplApiKeyField
                Keys.onEscapePressed: root.closeSettings()
                Keys.onReturnPressed: root.saveSettings()
              }
            }
          }

          Column {
            width: parent.width
            spacing: Style.space(4)

            Text {
              textFormat: Text.PlainText
              text: strings.t("settings.deeplApiKey")
              color: root.fgColor
              opacity: 0.72
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
            }

            Rectangle {
              width: parent.width
              height: Style.space(34)
              radius: root.cornerRadius
              color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.08)

              TextInput {
                id: deeplApiKeyField
                anchors.fill: parent
                anchors.margins: Style.space(8)
                verticalAlignment: TextInput.AlignVCenter
                echoMode: TextInput.PasswordEchoOnEdit
                color: root.fgColor
                selectionColor: root.accentBg
                selectedTextColor: root.accentFg
                font.family: root.fontFamily
                font.pixelSize: Style.font.body
                clip: true
                KeyNavigation.tab: ittPromptField
                Keys.onEscapePressed: root.closeSettings()
                Keys.onReturnPressed: root.saveSettings()
              }
            }
          }

          Column {
            width: parent.width
            spacing: Style.space(4)

            Item {
              width: parent.width
              height: Math.max(ittPromptLabel.implicitHeight, resetPromptBtn.height)

              Text {
                id: ittPromptLabel
                textFormat: Text.PlainText
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: strings.t("settings.ittPrompt")
                color: root.fgColor
                opacity: 0.72
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
              }

              Rectangle {
                id: resetPromptBtn
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: resetPromptText.implicitWidth + Style.space(16)
                height: Style.space(24)
                radius: root.cornerRadius
                color: resetPromptMouse.containsMouse ? root.accentBg : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.14)

                Text {
                  id: resetPromptText
                  textFormat: Text.PlainText
                  anchors.centerIn: parent
                  text: strings.t("button.resetDefault")
                  color: resetPromptMouse.containsMouse ? root.accentFg : root.fgColor
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                  font.bold: true
                }

                MouseArea {
                  id: resetPromptMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: ittPromptField.text = root.defaultIttPrompt
                }
              }
            }

            Rectangle {
              width: parent.width
              height: Style.space(84)
              radius: root.cornerRadius
              color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.08)

              Flickable {
                anchors.fill: parent
                anchors.margins: Style.space(8)
                contentWidth: width
                contentHeight: ittPromptField.contentHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                TextEdit {
                  id: ittPromptField
                  width: parent.width
                  wrapMode: TextEdit.Wrap
                  color: root.fgColor
                  selectionColor: root.accentBg
                  selectedTextColor: root.accentFg
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.body
                  KeyNavigation.tab: fromLangField
                  Keys.onEscapePressed: root.closeSettings()
                  Keys.onPressed: function(event) {
                    if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && (event.modifiers & Qt.ControlModifier)) {
                      root.saveSettings()
                      event.accepted = true
                    }
                  }
                }
              }
            }
          }

          Row {
            spacing: Style.spacing.sm
            anchors.right: parent.right

            Rectangle {
              width: backBtnText.implicitWidth + Style.space(20)
              height: Style.space(30)
              radius: root.cornerRadius
              color: backBtnMouse.containsMouse ? Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.18) : Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.1)

              Text {
                id: backBtnText
                textFormat: Text.PlainText
                anchors.centerIn: parent
                text: strings.t("button.back")
                color: root.fgColor
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
              }

              MouseArea {
                id: backBtnMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.closeSettings()
              }
            }

            Rectangle {
              width: saveBtnText.implicitWidth + Style.space(24)
              height: Style.space(30)
              radius: root.cornerRadius
              color: root.accentBg

              Text {
                id: saveBtnText
                textFormat: Text.PlainText
                anchors.centerIn: parent
                text: strings.t("button.save")
                color: root.accentFg
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                font.bold: true
              }

              MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.saveSettings()
              }
            }
          }
        }

        Text {
          textFormat: Text.PlainText
          width: parent.width
          horizontalAlignment: Text.AlignRight
          text: "super+backslash | by victorarocha"
          color: root.themeAccent
          opacity: 0.9
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          font.bold: true
        }
      }
    }
  }
}
