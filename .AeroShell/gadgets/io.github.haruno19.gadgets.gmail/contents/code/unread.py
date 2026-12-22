#!/usr/bin/env python3
"""Newest mails in the Gmail inbox (read or not), for the Gmail sidebar gadget.

Read-only: the inbox is opened with EXAMINE (read-only) and only headers are
fetched with BODY.PEEK, so nothing is ever marked as read or changed.

Credentials: the app password Vista Mail (~/Code/GitHub/Vista-Mail) keeps in
~/.config/vista-mail/password, with the address from its account.conf, if it
has one; otherwise ~/.config/gmail-gadget/credentials (mode 600, not in
dotfiles), two lines: the Gmail address, then an app password
(myaccount.google.com -> Security -> App passwords). Vista Mail uses that same
file when it has no password of its own, so one app password serves both.

Prints one JSON object:
  {"ok": true, "unread": N, "mails": [{"subject", "from", "unread", "url", "gmid"}, ...]}
("gmid" is Gmail's message id, which `vista-mail --open` takes)
(newest first; "unread" at the top level counts every unread inbox mail)
  {"ok": false, "error": "short message"}
"""
import email
import email.header
import email.utils
import imaplib
import json
import os
import re
import configparser
import socket
import sys

LIMIT = 5
CONFIG = os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config")
CREDENTIALS = os.path.join(CONFIG, "gmail-gadget", "credentials")
VISTA_MAIL = os.path.join(CONFIG, "vista-mail")


def vista_mail_account():
    """Vista Mail's address and app password, if it has its own."""
    cp = configparser.ConfigParser()
    cp.read(os.path.join(VISTA_MAIL, "account.conf"))
    address = cp.get("account", "address", fallback="").strip()
    try:
        with open(os.path.join(VISTA_MAIL, "password")) as f:
            password = f.read().strip().replace(" ", "")
    except OSError:
        return None
    return (address, password) if address and password else None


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
    account = vista_mail_account()
    if account:
        user, password = account
    else:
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

        typ, data = imap.select("INBOX", readonly=True)
        if typ != "OK":
            out({"ok": False, "error": "No inbox"})
        total = int(data[0])

        typ, data = imap.uid("SEARCH", None, "UNSEEN")
        unread = len(data[0].split()) if typ == "OK" and data and data[0] else 0

        # sequence numbers follow arrival order, so the last ones are the newest
        mails = []
        if total:
            first = max(1, total - LIMIT + 1)
            typ, data = imap.fetch(
                "%d:%d" % (first, total),
                "(UID FLAGS X-GM-MSGID X-GM-THRID BODY.PEEK[HEADER.FIELDS (FROM SUBJECT)])")
            for part in data if typ == "OK" else []:
                if not isinstance(part, tuple):
                    continue
                meta = part[0].decode(errors="replace")
                seq = re.match(r"(\d+) ", meta)
                flags = re.search(r"FLAGS \(([^)]*)\)", meta)
                thrid = re.search(r"X-GM-THRID (\d+)", meta)
                msgid = re.search(r"X-GM-MSGID (\d+)", meta)
                msg = email.message_from_bytes(part[1])
                name, addr = email.utils.parseaddr(decode(msg.get("From")))
                # /mail/u/<address>/ gives a 404; authuser= picks the account
                url = "https://mail.google.com/mail/?authuser=%s" % user
                url += "#inbox/%x" % int(thrid.group(1)) if thrid else "#inbox"
                mails.append({
                    "seq": int(seq.group(1)) if seq else 0,
                    "subject": decode(msg.get("Subject")) or "(no subject)",
                    "from": name or addr,
                    "unread": not (flags and "\\Seen" in flags.group(1)),
                    "url": url,
                    "gmid": msgid.group(1) if msgid else "",
                })
            mails.sort(key=lambda m: m.pop("seq"), reverse=True)

        out({"ok": True, "unread": unread, "mails": mails})
    except (OSError, socket.timeout, imaplib.IMAP4.abort):
        out({"ok": False, "error": "Offline"})
    finally:
        try:
            imap.logout()
        except Exception:
            pass


main()
