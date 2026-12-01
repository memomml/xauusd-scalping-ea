"""Telegram Remote Controller for AlwaysOnTrendScalperEA (File-Bridge)."""

from __future__ import annotations

import json
import os
import sys
import time
import urllib.request
from pathlib import Path

MAIN_MENU = {
    "inline_keyboard": [
        [
            {"text": "Balance & PnL", "callback_data": "cb_balance"},
            {"text": "Trend & Market", "callback_data": "cb_trend"},
        ],
        [
            {"text": "Start EA", "callback_data": "cb_on"},
            {"text": "Pause EA", "callback_data": "cb_off"},
        ],
        [
            {"text": "Settings", "callback_data": "cb_settings"},
            {"text": "Close All", "callback_data": "cb_closeall"},
        ],
    ]
}

SETTINGS_MENU = {
    "inline_keyboard": [
        [
            {"text": "TF: M1", "callback_data": "cb_tf_m1"},
            {"text": "TF: M5", "callback_data": "cb_tf_m5"},
            {"text": "TF: M15", "callback_data": "cb_tf_m15"},
        ],
        [
            {"text": "TP $1", "callback_data": "cb_tp_1"},
            {"text": "TP $2.5", "callback_data": "cb_tp_25"},
            {"text": "TP $5", "callback_data": "cb_tp_5"},
        ],
        [
            {"text": "Step 50", "callback_data": "cb_st_50"},
            {"text": "Step 100", "callback_data": "cb_st_100"},
            {"text": "Step 200", "callback_data": "cb_st_200"},
        ],
        [
            {"text": "CL 10%", "callback_data": "cb_cl_10"},
            {"text": "CL 20%", "callback_data": "cb_cl_20"},
            {"text": "CL 30%", "callback_data": "cb_cl_30"},
        ],
        [
            {"text": "Toggle Flip", "callback_data": "cb_flip"},
            {"text": "Back", "callback_data": "cb_menu"},
        ],
    ]
}


def tg_call(token: str, method: str, payload: dict | None = None) -> dict:
    url = f"https://api.telegram.org/bot{token}/{method}"
    data = json.dumps(payload).encode("utf-8") if payload is not None else None
    headers = {"Content-Type": "application/json"} if data else {}
    req = urllib.request.Request(url, data=data, headers=headers)
    with urllib.request.urlopen(req, timeout=25) as resp:
        return json.loads(resp.read().decode("utf-8"))


def read_state(files_dir: Path) -> dict[str, str]:
    p = files_dir / "ea_state.txt"
    if not p.exists():
        return {}
    out: dict[str, str] = {}
    for line in p.read_text(encoding="utf-8", errors="ignore").splitlines():
        if "=" in line:
            k, v = line.split("=", 1)
            out[k.strip()] = v.strip()
    return out


def send_cmd_and_wait(files_dir: Path, cmd: str) -> dict[str, str]:
    (files_dir / "ea_cmd.txt").write_text(cmd, encoding="ascii")
    time.sleep(1.2)
    return read_state(files_dir)


def fmt_menu(s: dict[str, str], header: str = "Control Panel") -> str:
    if not s:
        return f"{header}\nWaiting for MT5 EA state..."
    return (
        f"{header}\n"
        f"Symbol: {s.get('symbol', '?')} | EA: {s.get('ea_enabled', '?')} | TF: {s.get('trend_tf', '?')}\n"
        f"Step: {s.get('step_pips', '?')} pts | TP: ${s.get('basket_tp', '?')} | "
        f"CL: {s.get('cut_loss_pct', '?')}% | Flip: {s.get('close_on_flip', '?')}"
    )


def fmt_balance(s: dict[str, str]) -> str:
    if not s:
        return "Waiting for MT5 EA state..."
    return (
        f"ACCOUNT & BASKET ({s.get('symbol', '?')})\n"
        f"Balance    : ${s.get('balance', '0.00')}\n"
        f"Equity     : ${s.get('equity', '0.00')}\n"
        f"Free Margin: ${s.get('free_margin', '0.00')}\n"
        f"Positions  : {s.get('pos_count', '0')} / {s.get('max_pos', '25')} ({s.get('total_lots', '0.00')} lots)\n"
        f"Floating   : ${s.get('float_pnl', '0.00')} / Target +${s.get('basket_tp', '2.50')}\n"
        f"Cut Loss   : -${s.get('cut_loss_usd', '0.00')} (Floor ${s.get('equity_floor', '0.00')})"
    )


def fmt_trend(s: dict[str, str]) -> str:
    if not s:
        return "Waiting for MT5 EA state..."
    return (
        f"MARKET & TREND\n"
        f"Symbol : {s.get('symbol', '?')}\n"
        f"Trend  : {s.get('trend', '?')} ({s.get('trend_tf', '?')})\n"
        f"Bid/Ask: {s.get('bid', '?')} / {s.get('ask', '?')}\n"
        f"Spread : {s.get('spread', '?')} pts\n"
        f"EA     : {s.get('ea_enabled', '?')}"
    )


def main() -> None:
    token = os.environ.get("TG_BOT_TOKEN", "").strip()
    chat_id = os.environ.get("TG_CHAT_ID", "").strip()
    mt5_files = Path(os.environ.get("MT5_FILES_DIR", ""))
    if not token or not chat_id or not mt5_files.exists():
        print("Set TG_BOT_TOKEN, TG_CHAT_ID, and MT5_FILES_DIR", file=sys.stderr)
        sys.exit(1)

    offset = 0
    # Fast-forward past backlog on startup
    try:
        res = tg_call(token, "getUpdates?offset=-1&limit=1")
        if res.get("result"):
            offset = res["result"][-1]["update_id"] + 1
    except Exception:
        pass

    tg_call(token, "sendMessage", {
        "chat_id": chat_id,
        "text": fmt_menu(read_state(mt5_files), "EA v3.1 Online"),
        "reply_markup": MAIN_MENU,
    })

    while True:
        try:
            # Flush EA notifications
            notify_path = mt5_files / "ea_notify.txt"
            if notify_path.exists():
                lines = notify_path.read_text(encoding="utf-8", errors="ignore").splitlines()
                notify_path.unlink(missing_ok=True)
                for line in lines:
                    if line.strip():
                        tg_call(token, "sendMessage", {"chat_id": chat_id, "text": line.strip()})

            updates = tg_call(token, f"getUpdates?offset={offset}&timeout=5").get("result", [])
            for upd in updates:
                offset = upd["update_id"] + 1
                if "callback_query" in upd:
                    cq = upd["callback_query"]
                    if str(cq["from"]["id"]) != chat_id:
                        continue
                    tg_call(token, "answerCallbackQuery", {"callback_query_id": cq["id"]})
                    action = cq.get("data", "")
                elif "message" in upd:
                    msg = upd["message"]
                    if str(msg["chat"]["id"]) != chat_id:
                        continue
                    action = msg.get("text", "").strip()
                else:
                    continue

                if action in ("/start", "/menu", "cb_menu"):
                    tg_call(token, "sendMessage", {"chat_id": chat_id, "text": fmt_menu(read_state(mt5_files)), "reply_markup": MAIN_MENU})
                elif action in ("/balance", "/status", "cb_balance"):
                    tg_call(token, "sendMessage", {"chat_id": chat_id, "text": fmt_balance(read_state(mt5_files)), "reply_markup": MAIN_MENU})
                elif action in ("/trend", "cb_trend"):
                    tg_call(token, "sendMessage", {"chat_id": chat_id, "text": fmt_trend(read_state(mt5_files)), "reply_markup": MAIN_MENU})
                elif action == "cb_settings":
                    tg_call(token, "sendMessage", {"chat_id": chat_id, "text": fmt_menu(read_state(mt5_files), "Settings Menu"), "reply_markup": SETTINGS_MENU})
                elif action in ("/on", "cb_on"):
                    s = send_cmd_and_wait(mt5_files, "cb_on")
                    tg_call(token, "sendMessage", {"chat_id": chat_id, "text": fmt_menu(s, "EA STARTED"), "reply_markup": MAIN_MENU})
                elif action in ("/off", "cb_off"):
                    s = send_cmd_and_wait(mt5_files, "cb_off")
                    tg_call(token, "sendMessage", {"chat_id": chat_id, "text": fmt_menu(s, "EA PAUSED"), "reply_markup": MAIN_MENU})
                elif action in ("/closeall", "cb_closeall"):
                    s = send_cmd_and_wait(mt5_files, "cb_closeall")
                    tg_call(token, "sendMessage", {"chat_id": chat_id, "text": fmt_menu(s, "CLOSE ALL SENT"), "reply_markup": MAIN_MENU})
                elif action.startswith(("cb_tf_", "cb_tp_", "cb_st_", "cb_cl_", "cb_flip")):
                    s = send_cmd_and_wait(mt5_files, action)
                    tg_call(token, "sendMessage", {"chat_id": chat_id, "text": fmt_menu(s, "Updated!"), "reply_markup": SETTINGS_MENU})
                elif action.startswith(("/tp ", "/cl ", "/step ", "/lot ")):
                    s = send_cmd_and_wait(mt5_files, action)
                    tg_call(token, "sendMessage", {"chat_id": chat_id, "text": fmt_menu(s, "Updated!"), "reply_markup": MAIN_MENU})
        except Exception as exc:
            print(f"[tg_controller] {exc}", file=sys.stderr)
            time.sleep(2)


if __name__ == "__main__":
    main()
