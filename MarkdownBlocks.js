.pragma library

function escapeHtml(s) {
  return String(s || "")
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;")
    .replace(/'/g, "&#39;")
}

function formatInline(raw, codeBgHex) {
  var escaped = escapeHtml(raw)
  // Extract inline code spans first so bold/italic inside code aren't touched
  var codeSpans = []
  escaped = escaped.replace(/`([^`\n]+)`/g, function(_, code) {
    var idx = codeSpans.length
    codeSpans.push("<span style=\"font-family:monospace; background-color:" + codeBgHex + ";\">&nbsp;" + code + "&nbsp;</span>")
    return "\u0000CODE" + idx + "\u0000"
  })

  // Bold (**text** or __text__)
  escaped = escaped.replace(/\*\*([^*]+)\*\*/g, "<b>$1</b>")
  escaped = escaped.replace(/__([^_]+)__/g, "<b>$1</b>")
  // Italic (*text*)
  escaped = escaped.replace(/(^|[^\*])\*([^*\n]+)\*/g, "$1<i>$2</i>")

  // Restore inline code spans
  escaped = escaped.replace(/\u0000CODE(\d+)\u0000/g, function(_, i) {
    return codeSpans[Number(i)] || ""
  })

  return escaped
}

// Parse markdown into safe blocks: { type: "code"|"heading"|"text", lang, raw, html, level }
function parseBlocks(markdown, codeBgHex) {
  var lines = String(markdown || "").replace(/\r\n/g, "\n").split("\n")
  var blocks = []
  var inCode = false
  var codeLang = ""
  var codeLines = []
  var textLines = []

  function flushText() {
    if (textLines.length === 0) return
    var htmlLines = []
    for (var i = 0; i < textLines.length; i++) {
      var line = textLines[i]
      var headingMatch = line.match(/^(#{1,3})\s+(.*)$/)
      if (headingMatch) {
        var lvl = headingMatch[1].length
        var size = lvl === 1 ? "large" : (lvl === 2 ? "medium" : "normal")
        htmlLines.push("<div style=\"font-weight:bold; font-size:" + size + "; margin-top:4px; margin-bottom:2px;\">" + formatInline(headingMatch[2], codeBgHex) + "</div>")
      } else if (/^\s*[-*]\s+/.test(line)) {
        var bullet = line.replace(/^\s*[-*]\s+/, "")
        htmlLines.push("&nbsp;&nbsp;&#8226;&nbsp;" + formatInline(bullet, codeBgHex))
      } else if (/^\s*\d+\.\s+/.test(line)) {
        var m = line.match(/^\s*(\d+\.)\s+(.*)$/)
        htmlLines.push("&nbsp;&nbsp;<b>" + escapeHtml(m[1]) + "</b>&nbsp;" + formatInline(m[2], codeBgHex))
      } else if (line.trim() === "") {
        htmlLines.push("")
      } else {
        htmlLines.push(formatInline(line, codeBgHex))
      }
    }
    var joined = htmlLines.join("<br>")
    if (joined.trim().length > 0) {
      blocks.push({ type: "text", lang: "", raw: textLines.join("\n"), html: joined })
    }
    textLines = []
  }

  for (var i = 0; i < lines.length; i++) {
    var line = lines[i]
    var fence = line.match(/^```(\S*)\s*$/)
    if (fence) {
      if (!inCode) {
        flushText()
        inCode = true
        codeLang = fence[1] || ""
        codeLines = []
      } else {
        blocks.push({
          type: "code",
          lang: codeLang,
          raw: codeLines.join("\n"),
          html: ""
        })
        inCode = false
        codeLang = ""
        codeLines = []
      }
      continue
    }

    if (inCode) {
      codeLines.push(line)
    } else {
      textLines.push(line)
    }
  }

  if (inCode) {
    blocks.push({
      type: "code",
      lang: codeLang,
      raw: codeLines.join("\n"),
      html: ""
    })
  } else {
    flushText()
  }

  return blocks
}
