---
name: email-owner
description: "Email the owner via SMTP2GO using ~/.config/smt2go/smtp. Use when a foreman needs to send Ryan Grimm an email."
---

# Email the owner

Send mail only for a foreman, or when the owner or that foreman asked for that exact message. Default recipient is the owner. Do not email anyone else unless they named that recipient.

## Send

1. Read `~/.config/smt2go/smtp`. It must define `SMTP_USERNAME` and `SMTP_PASSWORD`.
   - Done when both names are present.
   - If the file is missing, stop and say email is not configured on this host. Do not invent credentials.
2. Send with Python. Load the password inside the process. Never put it on the command line, in chat, in a commit, or in another file.
   - Host `mail.smtp2go.com`, port `587`, STARTTLS.
   - From address `holt@ryangrimm.net`. That sender is accepted. The display name may be the foreman's name.
   - To `ryan.grimm@gmail.com` unless the owner named someone else.
3. Treat a raised exception as failure. SMTP acceptance is not proof they read it. Say it was accepted and that spam is possible.

```python
import smtplib, ssl
from email.message import EmailMessage
from pathlib import Path

creds = {}
for line in Path.home().joinpath(".config/smt2go/smtp").read_text().splitlines():
    line = line.strip()
    if not line or line.startswith("#") or "=" not in line:
        continue
    key, value = line.split("=", 1)
    creds[key.strip()] = value.strip().strip('"').strip("'")

password = creds["SMTP_PASSWORD"]
msg = EmailMessage()
msg["From"] = "Holt <holt@ryangrimm.net>"
msg["To"] = "ryan.grimm@gmail.com"
msg["Subject"] = "Subject here"
msg.set_content("Body here.\n")

try:
    with smtplib.SMTP("mail.smtp2go.com", 587, timeout=30) as smtp:
        smtp.ehlo()
        smtp.starttls(context=ssl.create_default_context())
        smtp.ehlo()
        smtp.login(creds["SMTP_USERNAME"], password)
        smtp.send_message(msg)
    print("SENT ok")
except Exception as exc:
    print("FAILED", type(exc).__name__, str(exc).replace(password, "<redacted>"))
    raise SystemExit(1)
```

Never print `SMTP_PASSWORD`. If a command fails, redact the password before quoting the error.
