"""Telegram Remote Controller for AlwaysOnTrendScalperEA v5.0 (On-Demand Buttons Only)."""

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
            {"text": "💰 เช็ค Balance & ไม้ที่เปิดอยู่", "callback_data": "cb_balance"},
        ],
        [
            {"text": "🟢 เริ่ม EA (Start)", "callback_data": "cb_on"},
            {"text": "🔴 หยุด EA (Stop)", "callback_data": "cb_off"},
        ],
        [
            {"text": "🧹 เคลียร์ไม้ทั้งหมด (Close All)", "callback_data": "cb_closeall"},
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


def fmt_status(s: dict[str, str], header: str = "💰 Balance & ออเดอร์ปัจจุบัน") -> str:
    if not s:
        return f"{header}\n⏳ กำลังรอข้อมูลจาก MT5 EA..."
    status_icon = "🟢 กำลังทำงาน (RUNNING)" if s.get("ea_enabled") == "RUNNING" else "🔴 หยุดพัก (PAUSED)"
    return (
        f"{header}\n"
        f"━━━━━━━━━━━━━━\n"
        f"สถานะ EA    : {status_icon}\n"
        f"คู่เงิน       : {s.get('symbol', '?')} (Round #{s.get('round_num', '0')})\n"
        f"Balance     : ${s.get('balance', '0.00')}\n"
        f"Equity      : ${s.get('equity', '0.00')}\n"
        f"Free Margin : ${s.get('free_margin', '0.00')}\n"
        f"━━━━━━━━━━━━━━\n"
        f"🟢 ฝั่ง BUY  : เปิด {s.get('buy_pos', '0')} ไม้ ({s.get('buy_lots', '0.00')} lots)\n"
        f"   • กำไร/ขาดทุน : ${s.get('buy_pnl', '0.00')} | Stop รอ: {s.get('buy_stops', '0')} ไม้\n"
        f"🔴 ฝั่ง SELL : เปิด {s.get('sell_pos', '0')} ไม้ ({s.get('sell_lots', '0.00')} lots)\n"
        f"   • กำไร/ขาดทุน : ${s.get('sell_pnl', '0.00')} | Stop รอ: {s.get('sell_stops', '0')} ไม้\n"
        f"━━━━━━━━━━━━━━\n"
        f"📦 รวมเปิดอยู่ : {s.get('pos_count', '0')} ไม้ ({s.get('total_lots', '0.00')} lots)\n"
        f"💵 กำไรลอยรวม : ${s.get('float_pnl', '0.00')}"
    )


def _load_config() -> tuple[str, str, Path]:
    token = os.environ.get("TG_BOT_TOKEN", "").strip()
    chat_id = os.environ.get("TG_CHAT_ID", "").strip()
    mt5_env = os.environ.get("MT5_FILES_DIR", "").strip()

    # Fallback: read tg_config.bat next to this script
    cfg_path = Path(__file__).resolve().parent / "tg_config.bat"
    if (not token or not chat_id) and cfg_path.exists():
        for line in cfg_path.read_text(encoding="utf-8", errors="ignore").splitlines():
            s = line.strip()
            if "TG_BOT_TOKEN=" in s and not token:
                token = s.split("TG_BOT_TOKEN=", 1)[1].strip().strip('"')
            elif "TG_CHAT_ID=" in s and not chat_id:
                chat_id = s.split("TG_CHAT_ID=", 1)[1].strip().strip('"')

    mt5_files = Path(mt5_env) if mt5_env else Path("")
    if not mt5_env or not mt5_files.exists():
        appdata = Path(os.environ.get("APPDATA", ""))
        term_root = appdata / "MetaQuotes" / "Terminal"
        if term_root.exists():
            for d in term_root.iterdir():
                cand = d / "MQL5" / "Files"
                if cand.exists():
                    mt5_files = cand
                    break

    return token, chat_id, mt5_files


def main() -> None:
    token, chat_id, mt5_files = _load_config()
    if not token or not chat_id or not mt5_files.exists():
        print("Set TG_BOT_TOKEN, TG_CHAT_ID, and MT5_FILES_DIR", file=sys.stderr)
        sys.exit(1)

    offset = 0
    try:
        res = tg_call(token, "getUpdates?offset=-1&limit=1")
        if res.get("result"):
            offset = res["result"][-1]["update_id"] + 1
    except Exception:
        pass

    # Clear any old notification queue without sending spam
    (mt5_files / "ea_notify.txt").unlink(missing_ok=True)

    tg_call(token, "sendMessage", {
        "chat_id": chat_id,
        "text": fmt_status(read_state(mt5_files), "🤖 เมนูควบคุม EA (กดปุ่มเมื่อต้องการดูหรือสั่งงาน)"),
        "reply_markup": MAIN_MENU,
    })

    while True:
        try:
            # Discard auto-notifications (on-demand buttons only, no spam)
            notify_path = mt5_files / "ea_notify.txt"
            if notify_path.exists():
                notify_path.unlink(missing_ok=True)

            updates = tg_call(token, f"getUpdates?offset={offset}&timeout=10").get("result", [])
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

                if action in ("/start", "/menu", "/balance", "/status", "cb_balance"):
                    tg_call(token, "sendMessage", {
                        "chat_id": chat_id,
                        "text": fmt_status(read_state(mt5_files)),
                        "reply_markup": MAIN_MENU,
                    })
                elif action in ("/on", "cb_on"):
                    s = send_cmd_and_wait(mt5_files, "cb_on")
                    tg_call(token, "sendMessage", {
                        "chat_id": chat_id,
                        "text": fmt_status(s, "🟢 เริ่มการทำงาน EA แล้ว"),
                        "reply_markup": MAIN_MENU,
                    })
                elif action in ("/off", "cb_off"):
                    s = send_cmd_and_wait(mt5_files, "cb_off")
                    tg_call(token, "sendMessage", {
                        "chat_id": chat_id,
                        "text": fmt_status(s, "🔴 หยุดการทำงาน EA แล้ว"),
                        "reply_markup": MAIN_MENU,
                    })
                elif action in ("/closeall", "cb_closeall"):
                    s = send_cmd_and_wait(mt5_files, "cb_closeall")
                    tg_call(token, "sendMessage", {
                        "chat_id": chat_id,
                        "text": fmt_status(s, "🧹 เคลียร์ทุกไม้และลบ Stop ทั้งหมดแล้ว"),
                        "reply_markup": MAIN_MENU,
                    })
        except Exception as exc:
            print(f"[tg_controller] {exc}", file=sys.stderr)
            time.sleep(2)


if __name__ == "__main__":
    main()
