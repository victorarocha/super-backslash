#!/usr/bin/env python3
import json
import os
import sys
import urllib.error
import urllib.parse
import urllib.request

LIBRE_API_URL = "https://libretranslate.com/translate"
GOOGLE_API_URL = "https://translation.googleapis.com/language/translate/v2"
DEEPL_FREE_API_URL = "https://api-free.deepl.com/v2/translate"
DEEPL_PRO_API_URL = "https://api.deepl.com/v2/translate"
MAX_BYTES = 65536
LIBRE_MAX_CHARS = 2000
GOOGLE_MAX_CHARS = 5000
DEEPL_MAX_CHARS = 10000
TIMEOUT_SECS = 20

LIBRE_LANG_ALIASES = {
    "zh-cn": "zh-Hans",
    "zh-tw": "zh-Hant",
    "zh": "zh-Hans",
    "pt-br": "pt-BR",
}

GOOGLE_LANG_ALIASES = {
    "zh-hans": "zh-CN",
    "zh-hant": "zh-TW",
    "zh": "zh-CN",
    "pt-br": "pt",
}

DEEPL_LANG_ALIASES = {
    "zh-cn": "ZH",
    "zh-hans": "ZH",
    "zh-tw": "ZH",
    "zh-hant": "ZH",
    "zh": "ZH",
    "pt-br": "PT-BR",
    "pt-pt": "PT-PT",
    "en-us": "EN-US",
    "en-gb": "EN-GB",
}


def normalize_lang(code: str, fallback: str, aliases: dict, upper: bool = False) -> str:
    value = (code or "").strip() or fallback
    mapped = aliases.get(value.lower(), value)
    return mapped.upper() if upper else mapped


def error_message(exc: BaseException) -> str:
    if isinstance(exc, urllib.error.HTTPError):
        try:
            body = exc.read(MAX_BYTES).decode("utf-8", errors="replace").strip()
        except Exception:
            body = ""
        if body:
            try:
                payload = json.loads(body)
            except Exception:
                payload = None
            if isinstance(payload, dict):
                err = payload.get("error")
                if isinstance(err, str):
                    return err
                if isinstance(err, dict):
                    message = err.get("message")
                    if isinstance(message, str) and message.strip():
                        return message.strip()
                message = payload.get("message")
                if isinstance(message, str) and message.strip():
                    return message.strip()
            return body
        return f"HTTP {exc.code}"
    return str(exc)


def post_json(url: str, payload: dict, headers: dict | None = None):
    req_headers = {
        "User-Agent": "Mozilla/5.0",
        "Accept": "application/json",
        "Content-Type": "application/json",
    }
    if headers:
        req_headers.update(headers)
    req = urllib.request.Request(
        url,
        data=json.dumps(payload).encode("utf-8"),
        headers=req_headers,
        method="POST",
    )
    with urllib.request.urlopen(req, timeout=TIMEOUT_SECS) as resp:
        return json.loads(resp.read(MAX_BYTES).decode("utf-8", errors="replace"))


def translate_libre(src: str, dst: str, text: str, api_key: str) -> str:
    if not api_key:
        raise ValueError(
            "LibreTranslate requires an API key. Set it in overlay settings or LIBRETRANSLATE_API_KEY. Get one at https://portal.libretranslate.com"
        )
    if dst.lower() == "auto":
        raise ValueError("Choose a target language. LibreTranslate cannot translate to 'auto'.")

    data = post_json(
        LIBRE_API_URL,
        {
            "q": text[:LIBRE_MAX_CHARS],
            "source": normalize_lang(src, "auto", LIBRE_LANG_ALIASES),
            "target": normalize_lang(dst, "en", LIBRE_LANG_ALIASES),
            "format": "text",
            "api_key": api_key,
        },
    )
    translated = data.get("translatedText") if isinstance(data, dict) else None
    if not isinstance(translated, str) or not translated.strip():
        raise ValueError("No translation returned.")
    return translated.strip()


def translate_google(src: str, dst: str, text: str, api_key: str) -> str:
    if not api_key:
        raise ValueError(
            "Google Translate requires an API key. Set it in overlay settings or GOOGLE_TRANSLATE_API_KEY."
        )
    if dst.lower() == "auto":
        raise ValueError("Choose a target language. Google Translate cannot translate to 'auto'.")

    payload = {
        "q": text[:GOOGLE_MAX_CHARS],
        "target": normalize_lang(dst, "en", GOOGLE_LANG_ALIASES),
        "format": "text",
    }
    source = normalize_lang(src, "auto", GOOGLE_LANG_ALIASES)
    if source.lower() != "auto":
        payload["source"] = source

    url = f"{GOOGLE_API_URL}?{urllib.parse.urlencode({'key': api_key})}"
    data = post_json(url, payload)
    translations = (((data or {}).get("data") or {}).get("translations") or [])
    if not translations or not isinstance(translations[0], dict):
        raise ValueError("No translation returned.")
    translated = translations[0].get("translatedText")
    if not isinstance(translated, str) or not translated.strip():
        raise ValueError("No translation returned.")
    return translated.strip()


def deepl_api_url(api_key: str) -> str:
    # Free DeepL keys end with ":fx"; Pro keys use api.deepl.com.
    if api_key.endswith(":fx"):
        return DEEPL_FREE_API_URL
    return DEEPL_PRO_API_URL


def translate_deepl(src: str, dst: str, text: str, api_key: str) -> str:
    if not api_key:
        raise ValueError(
            "DeepL requires an API key. Set it in overlay settings or DEEPL_API_KEY. Get one at https://www.deepl.com/pro-api"
        )
    if dst.lower() == "auto":
        raise ValueError("Choose a target language. DeepL cannot translate to 'auto'.")

    payload = {
        "text": [text[:DEEPL_MAX_CHARS]],
        "target_lang": normalize_lang(dst, "EN", DEEPL_LANG_ALIASES, upper=True),
    }
    source = normalize_lang(src, "auto", DEEPL_LANG_ALIASES, upper=True)
    if source.lower() != "auto":
        payload["source_lang"] = source

    data = post_json(
        deepl_api_url(api_key),
        payload,
        headers={"Authorization": f"DeepL-Auth-Key {api_key}"},
    )
    translations = (data or {}).get("translations") if isinstance(data, dict) else None
    if not isinstance(translations, list) or not translations or not isinstance(translations[0], dict):
        raise ValueError("No translation returned.")
    translated = translations[0].get("text")
    if not isinstance(translated, str) or not translated.strip():
        raise ValueError("No translation returned.")
    return translated.strip()


def normalize_provider(value: str) -> str:
    provider = (value or "libretranslate").strip().lower()
    if provider in ("google", "googletranslate", "google-translate"):
        return "google"
    if provider in ("deepl", "deepl.com"):
        return "deepl"
    return "libretranslate"


def main() -> int:
    if len(sys.argv) < 4:
        print("Usage: translate.py <from> <to> <text>", file=sys.stderr)
        return 1

    src = sys.argv[1].strip() or "auto"
    dst = sys.argv[2].strip() or "en"
    text = sys.argv[3].strip()
    if not text:
        return 0

    provider = normalize_provider(os.environ.get("TRANSLATE_PROVIDER") or "libretranslate")

    try:
        if provider == "google":
            api_key = os.environ.get("GOOGLE_TRANSLATE_API_KEY", "").strip()
            print(translate_google(src, dst, text, api_key))
        elif provider == "deepl":
            api_key = os.environ.get("DEEPL_API_KEY", "").strip()
            print(translate_deepl(src, dst, text, api_key))
        else:
            api_key = os.environ.get("LIBRETRANSLATE_API_KEY", "").strip()
            print(translate_libre(src, dst, text, api_key))
        return 0
    except Exception as exc:
        print(f"Translation failed: {error_message(exc)}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
