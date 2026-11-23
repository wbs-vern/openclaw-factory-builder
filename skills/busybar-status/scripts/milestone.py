#!/usr/bin/env python3
"""Show a foreman milestone on the BUSY Bar. Does not update firmware."""

from __future__ import annotations

import argparse
import json
import sys
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

CONFIG_PATH = Path.home() / ".config" / "busybar" / "api"
APP_NAME = "foreman-status"
TIMEOUT_SECONDS = 8
FRONT_WIDTH = 72
FRONT_HEIGHT = 16
# Other local signs use this priority. Matching it replaces them.
PRIORITY = 100
LED = "#39FF14FF"
# Stock chime on the device: /ext/apps_assets/shared/sounds/calendar_event_starts.snd
CHIME = "shared/sounds/calendar_event_starts.snd"
INK = "#101010FF"
WASH_LEFT = "#00FF66FF"
WASH_RIGHT = "#FFE14DFF"
# Signs this host draws. Cleared so they do not sit on top of the milestone.
OTHER_APPS = (
    "busybar-say",
    "busybar-gym",
    "busybar-freetime",
    "busybar-tinkering",
    "busybar-quotes",
)


def parse_env(text: str) -> dict[str, str]:
    values: dict[str, str] = {}
    for raw in text.splitlines():
        line = raw.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, value = line.split("=", 1)
        key = key.strip()
        value = value.strip().strip("'").strip('"')
        if key:
            values[key] = value
    return values


def load_bar(host_override: str | None = None) -> tuple[str, str]:
    """Return host and token, or raise before any network call."""
    path = CONFIG_PATH
    if not path.is_file():
        raise RuntimeError(
            f"Missing {path}. Put BUSYBAR_HOST= and BUSYBAR_TOKEN= in that file. Not connecting."
        )
    values = parse_env(path.read_text(encoding="utf-8"))
    host = (host_override or values.get("BUSYBAR_HOST") or "").strip()
    token = (values.get("BUSYBAR_TOKEN") or "").strip()
    missing = []
    if not host:
        missing.append("BUSYBAR_HOST")
    if not token:
        missing.append("BUSYBAR_TOKEN")
    if missing:
        names = " and ".join(missing)
        raise RuntimeError(f"Missing {names} in {path}. Not connecting.")
    return host, token


def clean_phrase(value: str, label: str) -> str:
    if any(ord(ch) < 32 or ord(ch) > 126 for ch in value):
        raise RuntimeError(f"The {label} has to be plain ASCII. The bar font cannot show the rest.")
    text = " ".join(value.split())
    if not text:
        raise RuntimeError(f"Give a {label}.")
    return text


def milestone_text(name: str, description: str) -> str:
    """Return `<name> <description> code ready`."""
    who = clean_phrase(name, "name")
    what = clean_phrase(description, "description")
    if what.lower().endswith("code ready"):
        what = what[: -len("code ready")].strip()
    if not what:
        raise RuntimeError("Description was only 'code ready'. Say what is ready.")
    text = f"{who} {what} code ready"
    if len(text) > 80:
        raise RuntimeError("That line is longer than 80 characters. Shorten the name or description.")
    return text


def request(
    host: str,
    token: str,
    method: str,
    path: str,
    payload: dict | None = None,
    params: dict[str, str] | None = None,
) -> tuple[int, bytes, str]:
    query = urllib.parse.urlencode(params or {})
    url = f"http://{host}{path}"
    if query:
        url = f"{url}?{query}"
    headers = {"Accept": "application/json"}
    if token:
        headers["X-API-Token"] = token
    data = None
    if payload is not None:
        data = json.dumps(payload).encode("utf-8")
        headers["Content-Type"] = "application/json; charset=utf-8"
    req = urllib.request.Request(url, data=data, headers=headers, method=method)
    try:
        with urllib.request.urlopen(req, timeout=TIMEOUT_SECONDS) as response:
            content_type = response.headers.get("Content-Type", "")
            return response.status, response.read(), content_type
    except urllib.error.HTTPError as exc:
        return exc.code, exc.read(), exc.headers.get("Content-Type", "")


def plate(element_id: str, x: int, y: int, width: int, height: int, colors: list[str], fill: str) -> dict:
    return {
        "id": element_id,
        "type": "rectangle",
        "display": "front",
        "x": x,
        "y": y,
        "width": width,
        "height": height,
        "fill": fill,
        "fill_colors": colors,
        "border_width": 0,
        "align": "top_left",
        "z_index": 0,
    }


def sign(text: str) -> dict:
    return {
        "application_name": APP_NAME,
        "priority": PRIORITY,
        "led_notification_color": LED,
        "elements": [
            plate("wash", 0, 0, FRONT_WIDTH, FRONT_HEIGHT, [WASH_LEFT, WASH_RIGHT], "gradient_h"),
            {
                "id": "label",
                "type": "text",
                "display": "front",
                "x": 0,
                "y": FRONT_HEIGHT // 2,
                "text": text,
                "font": "normal",
                "align": "mid_left",
                "color": INK,
                "width": FRONT_WIDTH,
                "scroll_rate": 480,
                "scroll_start_delay": 800,
                "scroll_repeat_delay": 1200,
                "z_index": 2,
            },
        ],
    }


def plain_sign(text: str) -> dict:
    """Fallback if this firmware rejects the gradient or scroll fields."""
    return {
        "application_name": APP_NAME,
        "priority": PRIORITY,
        "led_notification_color": LED,
        "elements": [
            {
                "id": "label",
                "type": "text",
                "display": "front",
                "x": 0,
                "y": FRONT_HEIGHT // 2,
                "text": text,
                "font": "normal",
                "color": "#39FF14FF",
            }
        ],
    }


def body_text(raw: bytes) -> str:
    return raw.decode("utf-8", errors="replace").strip()


def clear_app(host: str, token: str, name: str) -> None:
    request(host, token, "DELETE", "/api/display/draw", params={"application_name": name})


def draw(host: str, token: str, text: str) -> str:
    for name in (*OTHER_APPS, APP_NAME):
        clear_app(host, token, name)
    status, raw, _ctype = request(host, token, "POST", "/api/display/draw", sign(text))
    style = "bright wash, scrolling"
    if status == 400:
        status, raw, _ctype = request(host, token, "POST", "/api/display/draw", plain_sign(text))
        style = "plain green text"
    if status >= 400:
        detail = body_text(raw)
        if status == 403:
            detail = f"{detail}\nWi-Fi needs BUSYBAR_TOKEN set to the HTTP API password.".strip()
        raise RuntimeError(f"draw failed ({status}): {detail}")
    return style


def play_chime(host: str, token: str) -> None:
    status, raw, _ctype = request(
        host,
        token,
        "POST",
        "/api/audio/play",
        {"application_name": APP_NAME, "stock_path": CHIME},
    )
    if status >= 400:
        raise RuntimeError(f"sound failed ({status}): {body_text(raw)}")


def clear(host: str, token: str) -> None:
    status, raw, _ctype = request(
        host, token, "DELETE", "/api/display/draw", params={"application_name": APP_NAME}
    )
    if status >= 400:
        raise RuntimeError(f"clear failed ({status}): {body_text(raw)}")
    # 410 means nothing was playing. Leave that alone.
    request(host, token, "DELETE", "/api/audio/play")


def self_check() -> int:
    cases = [
        ("Busybar", "status", "Busybar status code ready"),
        ("Holt", "  calendar   sync  ", "Holt calendar sync code ready"),
        ("Busybar", "status code ready", "Busybar status code ready"),
    ]
    for name, description, expected in cases:
        got = milestone_text(name, description)
        if got != expected:
            print(f"SELF-CHECK failed: {got!r} != {expected!r}")
            return 1
    for name, description in (("Bad\nname", "status"), ("Busybar", "café")):
        try:
            milestone_text(name, description)
        except RuntimeError:
            continue
        print(f"SELF-CHECK failed: accepted {name!r} {description!r}")
        return 1
    try:
        milestone_text("Busybar", "code ready")
    except RuntimeError:
        pass
    else:
        print("SELF-CHECK failed: accepted an empty description")
        return 1
    print("SELF-CHECK ok")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Show '<name> <description> code ready' on the BUSY Bar. Does not update firmware."
    )
    parser.add_argument("action", nargs="?", choices=["show", "clear"], default="show")
    parser.add_argument("--name", help="Foreman name, as it should appear on the bar.")
    parser.add_argument("--description", help="What is ready. 'code ready' is added for you.")
    parser.add_argument("--host", help="Bar address. Overrides BUSYBAR_HOST in ~/.config/busybar/api.")
    parser.add_argument("--self-check", action="store_true", help="Check the line format and exit.")
    parser.add_argument("--no-sound", action="store_true", help="Draw the sign without the chime.")
    args = parser.parse_args()
    if args.self_check:
        return self_check()

    try:
        if args.action == "show":
            if not args.name or not args.description:
                print("Pass --name and --description.", file=sys.stderr)
                return 2
            text = milestone_text(args.name, args.description)
        host, token = load_bar(args.host)
        if args.action == "clear":
            clear(host, token)
            print(f"CLEARED http://{host}")
            return 0
        style = draw(host, token, text)
        if not args.no_sound:
            play_chime(host, token)
            style = f"{style}, chime"
    except RuntimeError as exc:
        print(exc)
        return 1
    except TimeoutError:
        host = args.host or "the configured host"
        print(f"BUSY Bar did not answer at {host} within {TIMEOUT_SECONDS}s.")
        return 1
    except urllib.error.URLError as exc:
        print("BUSY Bar is not reachable.")
        print(f"({exc.reason})")
        return 1
    except OSError as exc:
        print(exc)
        return 1

    print(f"SHOWING http://{host}: {text} ({style})")
    return 0


if __name__ == "__main__":
    sys.exit(main())
