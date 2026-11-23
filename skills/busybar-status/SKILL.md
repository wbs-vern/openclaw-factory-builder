---
name: busybar-status
description: "Show a foreman mini-milestone on the BUSY Bar, such as code ready to test, with a chime. On by default: when a foreman reaches a mini milestone, post it without waiting to be asked. Reads ~/.config/busybar/api. Does not update firmware."
---

# BUSY Bar milestone status

Do this when a mini milestone is reached. Do not wait for the owner to ask.

Post one line on the front panel: `<name> <description> code ready`. The panel gets a bright green-to-gold wash, the line scrolls in black, and the status LED blinks green. The bar also plays its calendar-event chime once. The line uses the normal font and scrolls slowly. The sign stays until the next milestone or a clear. Pass `--no-sound` to skip the chime.

## Post

1. Pick the short name a person would recognize for this foreman, and a few words for what is ready. Plain ASCII only.
   - Done when both are set and the description does not already end with "code ready".
2. Run the script from any directory. It reads `BUSYBAR_HOST` and `BUSYBAR_TOKEN` from `~/.config/busybar/api` inside the process.
   - Done when it prints `SHOWING` and exits 0.

```bash
python3 ~/.openclaw/skills/busybar-status/scripts/milestone.py \
  --name "Busybar" \
  --description "status"
```

That draws `Busybar status code ready`.

3. If the script says the config file or a value is missing, stop. Do not invent a host or token, and do not copy the token into a command, chat, or file.
   - Done when the missing config is reported and nothing was sent.
4. If the bar does not answer, report the script's message. Do not retry in a loop.
   - Done when the failure is that message.

## Clear

```bash
python3 ~/.openclaw/skills/busybar-status/scripts/milestone.py clear
```

Done when it prints `CLEARED`.

## Do not

- Do not call the firmware update API. A milestone draw is not an update.
- Do not stop a BUSY focus session. Priority 100 lets the sign sit on top.
- Do not send this status anywhere except the bar.
