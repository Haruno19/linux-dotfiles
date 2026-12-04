#!/usr/bin/env python3
"""Newest unread mails in the Gmail inbox, for the Gmail sidebar gadget.

Read-only: the inbox is opened with EXAMINE (read-only) and only headers are
fetched with BODY.PEEK, so nothing is ever marked as read or changed.

Credentials: ~/.config/gmail-gadget/credentials (mode 600, not in dotfiles),
two lines: the Gmail address, then an app password
(myaccount.google.com -> Security -> App passwords).

Prints one JSON object:
  {"ok": true, "unread": N, "mails": [{"subject", "from", "url"}, ...]}
  {"ok": false, "error": "short message"}
"""
import email
import email.header
import email.utils
import imaplib
import json
import os
import re
import socket
import sys

LIMIT = 5
CREDENTIALS = os.path.expanduser("~/.config/gmail-gadget/credentials")


def out(obj):
    print(json.dumps(obj))
    sys.exit(0)


def decode(value):
    if not value:
        return ""
    try:
        text = str(email.header.make_header(email.header.decode_header(value)))
    except Exception:
        text = value
    return " ".join(text.split())


def main():
    try:
        with open(CREDENTIALS) as f:
            lines = [l.strip() for l in f.read().splitlines() if l.strip()]
        user, password = lines[0], lines[1].replace(" ", "")
    except (OSError, IndexError):
        out({"ok": False, "error": "No credentials"})

    try:
        imap = imaplib.IMAP4_SSL("imap.gmail.com", timeout=20)
    except (OSError, socket.timeout):
        out({"ok": False, "error": "Offline"})

    try:
        try:
            imap.login(user, password)
        except imaplib.IMAP4.error:
            out({"ok": False, "error": "Sign-in failed"})

        typ, _ = imap.select("INBOX", readonly=True)
        if typ != "OK":
            out({"ok": False, "error": "No inbox"})

        typ, data = imap.uid("SEARCH", None, "UNSEEN")
        uids = data[0].split() if typ == "OK" and data and data[0] else []
        newest = sorted(uids, key=int)[-LIMIT:][::-1]

        mails = []
        if newest:
            typ, data = imap.uid(
                "FETCH", b",".join(newest),
                "(X-GM-THRID BODY.PEEK[HEADER.FIELDS (FROM SUBJECT)])")
            by_uid = {}
            for part in data if typ == "OK" else []:
                if not isinstance(part, tuple):
                    continue
                meta = part[0].decode(errors="replace")
                uid = re.search(r"UID (\d+)", meta)
                thrid = re.search(r"X-GM-THRID (\d+)", meta)
                if not uid:
                    continue
                msg = email.message_from_bytes(part[1])
                name, addr = email.utils.parseaddr(decode(msg.get("From")))
                url = "https://mail.google.com/mail/u/%s/" % user
                if thrid:
                    url += "#inbox/%x" % int(thrid.group(1))
                by_uid[uid.group(1).encode()] = {
                    "subject": decode(msg.get("Subject")) or "(no subject)",
                    "from": name or addr,
                    "url": url,
                }
            mails = [by_uid[u] for u in newest if u in by_uid]

        out({"ok": True, "unread": len(uids), "mails": mails})
    except (OSError, socket.timeout, imaplib.IMAP4.abort):
        out({"ok": False, "error": "Offline"})
    finally:
        try:
            imap.logout()
        except Exception:
            pass


main()
