# Paper Planes

Write a note, fold it into a paper plane, and throw it at anyone's GitHub name.

It glides across their screen, swoops, floats, touches down at the foot of their desktop, skids to a stop and settles on a wing tip. It waits there until they click it. Then it lifts off the floor, unfolds in the air, and lies open in front of them with its creases still in it.

![A plane opened on the desktop](preview.png)

## Install

```bash
omarchy plugin add https://github.com/itscallssh/omarchy-paperplanes --enable
omarchy bar put io.github.itscallssh.paperplanes --section right
```

It needs `age`, `jq`, `curl` and `ssh-keygen` (`sudo pacman -S age` if you don't have it).

## First time

Click the plane in the bar. Paper Planes asks for your GitHub name (it fills it in from the GitHub CLI when it can) and makes a key for this computer. Add that key to your GitHub account with one click (**Add with GitHub CLI**), or copy it and add it at github.com/settings/keys. That's all.

## Using it

- **Click** the bar icon to write. Type a GitHub name, write, pick the paper, and press **Fold & throw** (or Ctrl+Enter).
- Planes that land for you rest along the bottom of the screen. An unread one carries a red seal. Point at one to see who sent it; click to open it.
- On an open note: **Throw one back**, **Keep** (it folds back up and returns to its spot), or **Let it go**.
- **Right-click** the bar icon to open the newest plane waiting for you.
- You get a notification when a plane is coming in for you, when yours lands on their desktop, and when they open it. Receipts are sealed and signed like planes, so they can't be faked.
- The bar icon shows what's happening: not set up, offline, sending, still in the air, landed (green dot), opened, or planes waiting for you (red seal with a count).

The person you throw to needs Paper Planes too, and an SSH key on their GitHub account. Planes are held for 12 hours, so one thrown while they're away lands when they come back.

## How it works, and what it can see

- Your identity is your GitHub name. Each computer has its own plane key in `~/.local/state/omarchy/paperplanes/`, and you add its public half to your GitHub account.
- A plane is **signed** with your plane key and **sealed with [age](https://age-encryption.org) to the recipient's public SSH keys** from `github.com/<name>.keys`. Only they can open it, and their computer checks the signature against the keys on *your* GitHub account, so nobody can throw a plane in your name.
- Sealed planes travel through [ntfy.sh](https://ntfy.sh), a public relay, on a topic derived from the recipient's name. The relay sees ciphertext, a topic, and the time; never the text or who sent it.
- While you're set up, the plugin keeps one quiet connection open to ntfy.sh to hear planes arrive. Nothing else runs in the background, and nothing runs at all until you set it up.
- Notes are plain text, up to 1,500 characters. Nothing in a plane is ever run, and names are checked against GitHub's rules before they are used anywhere.

## Remove

```bash
omarchy plugin remove io.github.itscallssh.paperplanes
rm -rf ~/.local/state/omarchy/paperplanes
```

Then delete the "Paper Planes" key from github.com/settings/keys.

## Develop

```bash
node test/flight.test.js      # the flight lands where it should, on the floor
bash test/planes.test.sh      # sealing, signing and refusing, with local keys
```

MIT licensed.
