# Paper Planes

Write a note, fold it into a paper plane, and throw it at anyone's GitHub name.

It glides across their screen, swoops, floats, touches down at the foot of their desktop, skids to a stop and settles on a wing tip. It waits there until they click it. Then it lifts off the floor, unfolds in the air, and lies open in front of them with its creases still in it.

![A plane opened on the desktop](preview.png)

## Is it safe? Check it yourself in two minutes

Paper Planes is a small open-source plugin (MIT): plain text files you can read, about 6,000 lines in total, no compiled programs, and no code is ever downloaded or run from the network. You don't have to take our word for anything below; each point comes with a way to check it.

**It can't touch your code, your repositories or your password.**
It asks GitHub for one permission: **gist**. GitHub's own sign-in page shows that before you press Authorize, and you type your password on github.com, never in Paper Planes. With gist permission an app can read and write gists and nothing else: no repositories, no email, no SSH keys, no settings.
(If you already use the GitHub CLI, Paper Planes borrows its sign-in instead of asking again. That sign-in usually holds more permissions, but Paper Planes only calls the gist, user and user-search endpoints with it; run `planes login --device` if you'd rather give it its own gist-only sign-in.)
*Check:* github.com/settings/applications lists "Paper Planes" with the permissions it holds. Press **Revoke** there and it loses access at once.

**It only talks to three places.**
`api.github.com` and `github.com` (your card, sign-in, pictures) and `ntfy.sh` (a public relay that only ever carries sealed planes). Every request is HTTPS only.
*Check:*
```bash
cd ~/.config/omarchy/plugins/io.github.itscallssh.paperplanes
grep -rhoE 'https?://[a-z0-9.-]+' --exclude-dir=test --exclude='*.md' --exclude='*.svg' --exclude='*.png' . | sort -u
```
You'll see those three, plus `http://127.0.0.1`, which only the tests use for a fake GitHub.

**There's nothing hidden in it.**
*Check:* every file except the preview picture is text:
```bash
find . -type f ! -name '*.png' -exec file {} + | grep -v text   # prints nothing
```

**It only writes in two folders.**
The plugin folder and `~/.local/state/omarchy/paperplanes` (your sign-in, your plane keys, your letters). It runs no services, no cron jobs and nothing at startup outside the Omarchy shell. It never asks for root, with one exception you start yourself: if `jq`, `curl`, `openssl` or `gzip` were missing, an **Install** button opens a terminal running Omarchy's package installer, so you see the command and type the password there.

**Your letters are private.**
Planes are end-to-end encrypted and signed (details under "Trust and safety"). Not GitHub, not the relay, not us: only the person you wrote to can read them. We run no server and collect nothing.

**You can see and cut its access from inside it.**
Open your letters (middle-click the bar icon, or Ctrl+L in the quick throw). At the bottom you'll see which account it's signed in as, a **GitHub access** button that opens GitHub's own page for this sign-in (with its Revoke button), and **Sign out**.

**Leaving takes one minute.** See "Remove": it deletes your card, your sign-in and every file it made.

If something here doesn't match the code, please open an issue. That's a bug.

## Install

```bash
omarchy plugin add https://github.com/itscallssh/omarchy-paperplanes --enable
omarchy bar put io.github.itscallssh.paperplanes --section right
```

Nothing else to install: it uses only what every Omarchy already has (`openssl`, `jq`, `curl`). All you need is a GitHub account. Open it from the bar and sign in.

## Update

```bash
omarchy plugin update io.github.itscallssh.paperplanes --yes && omarchy restart shell
```

## First time

Click the plane in the bar and press **Sign in with GitHub**.

- If you use the GitHub CLI (`gh`) and it's signed in with gist permission (it is by default), that's it: you're done.
- Otherwise GitHub's sign-in page opens and a short code is already copied for you. Paste it, press **Authorize**, and the sheet turns into a letter to write.

Paper Planes asks for **gist permission only**, and uses nothing else even when it borrows the GitHub CLI's sign-in. No SSH keys to add, nothing to copy.

From the terminal: `planes login` (or `planes login --device` to skip the GitHub CLI).

**Coming from 1.x?** Sign in once; that's the whole migration. The old "Paper Planes" key in your GitHub SSH keys isn't used any more, and you can delete it at github.com/settings/keys.

## Using it

**The quick throw.** Click the bar icon, or press **Super+Shift+P** anywhere, type `@name` and what you want to say, and press **Enter**. That's it: the strip folds away and the plane goes.

```
@dhh  your bonsai is ridiculous, in the best way
```

- Names come up as you type: people you've thrown to first, then everyone on GitHub, with their picture. **Tab** or **Enter** picks one.
- As soon as you've picked someone you can see whether they can catch it: **online** (their computer answered just now), **has Paper Planes**, or **hasn't installed it yet**. For someone who hasn't, **Copy invite** copies a short note with the one-line install for them to paste. Once they've installed it and signed in, you can throw.
- **Shift+Enter** opens the full sheet, where you pick the paper, write something longer, and press a rubber stamp at the foot of it: a kiss, a laugh, a flower, a heart, or IMPORTANT, THANKS, SECRET. Press it again to lift it off.
- The first time, the quick throw offers **Add Super+Shift+P**. It adds one line to `~/.config/hypr/bindings.conf`:
  `bindd = SUPER SHIFT, P, Throw a paper plane, exec, omarchy-shell shell toggle io.github.itscallssh.paperplanes`

**From the terminal.**

```bash
planes to dhh "see you at the meetup"
git log -1 --format=%s | planes to tobi
```

(`planes` lives in the plugin folder; link it into your PATH with `ln -s ~/.config/omarchy/plugins/io.github.itscallssh.paperplanes/planes ~/.local/bin/planes`.)

**Catching planes.**

- Planes that land for you rest along the bottom of the screen. An unread one carries a red seal. Point at one to see who sent it; click to open it.
- On an open note: **Throw one back**, **Keep** (it folds back up and returns to its spot), or **Let it go**.
- **Right-click** the bar icon to open the newest plane waiting for you.
- You get a notification when a plane is coming in for you, when yours lands on their desktop, and when they open it. Receipts are sealed and signed like planes, so they can't be faked.
- The bar icon shows what's happening: not set up, offline, sending, still in the air, landed (green dot), opened, or planes waiting for you (red seal with a count).

**Your letters.** **Middle-click** the bar icon (or press **Ctrl+L** in the quick throw) to open your letters: everyone you've written with, newest conversation first, and the whole conversation with each of them on the papers it was written on.

- Your own planes show how far they got: waiting to go, in the air, landed, opened, or couldn't be delivered.
- A plane still resting on your desk says **On your desk · Open**; that opens it the proper way, receipt and all.
- **Add friend** keeps someone at the top of the list and first among the names in the quick throw, even before you've written. **Full sheet** writes to them on the full sheet, and the box at the bottom writes back straight from the conversation (**Enter** throws, **Shift+Enter** for a new line).
- **Clear** forgets a conversation (press it twice). Letters are kept on this computer only, in `~/.local/state/omarchy/paperplanes/history.json` (the newest 1,000), and never leave it.

The person you throw to needs Paper Planes too (the quick throw tells you when they don't). Planes are held for 12 hours, so one thrown while they're away lands when they come back. Signed in on several computers? Planes land on all of them, and any of them can throw.

## How it works, and what it can see

- **Signing in.** Your identity is your GitHub name, proved by a GitHub sign-in. GitHub's device sign-in asks for gist permission only; if you use the GitHub CLI, its existing sign-in is borrowed, and Paper Planes only ever uses it for gists. The token stays in `~/.local/state/omarchy/paperplanes/token`, readable only by you, and is never put on a command line or in a log. With the GitHub CLI, its sign-in is read when needed and never copied. Paper Planes never touches your repositories or SSH keys.
- **Your card.** Each computer makes its own pair of plane keys in `~/.local/state/omarchy/paperplanes/` (Ed25519 to sign, X25519 to be sealed to). Their public halves go in a public gist of yours called `paperplanes.json`, with your other computers' keys (up to eight), the Paper Planes version, and when you were last around (refreshed once a day while it runs). That one gist is the whole public footprint, and it's how friends see you have Paper Planes.
- **Who has it.** Your computer reads the other person's public gists and accepts a card only if it's a gist they own (checked twice: in the list and when it's opened through GitHub's API), naming them. Whether they're online right now is a sealed, signed knock their computer answers; nothing about that is public. Name suggestions come from GitHub's user search, and pictures from github.com.
- **Planes.** A plane is **signed** with your plane key and **sealed to the keys on the recipient's card**. Only their computers can open it, and theirs check the signature against the keys on *your* card, so nobody can throw a plane in your name.
- Sealed planes go two ways at once, and the first to arrive wins: as a comment on the recipient's `paperplanes.json` gist, through GitHub's API, and through [ntfy.sh](https://ntfy.sh), a public relay, on a topic derived from the recipient's name. GitHub's API stays reachable on filtered networks where the relay doesn't, so planes get through without a VPN.
- Both routes only ever carry ciphertext. The gist comment does show, publicly, that the sender wrote to you and when, until it's taken away: the recipient's computer deletes it once it's in, and since GitHub may only let a comment's author delete it, the sender's computer also takes its own comments away (a plane once it has landed, a receipt after a day, an online knock after ten minutes, anything after three days). `planes tidy` does that by hand. The relay sees a topic and the time, never who sent it.
- A plane that can't get out right now waits on your computer and goes by itself when the connection is back (for up to a day). The plane on screen leaves at once either way.
- While you're set up, the plugin asks GitHub every few seconds whether your gist has a new comment (a free question when nothing changed) and keeps one quiet connection open to ntfy.sh. Nothing else runs in the background, and nothing runs at all until you set it up.
- Notes are plain text, up to 1,500 characters. Nothing in a plane is ever run, and names are checked against GitHub's rules before they are used anywhere.

## Trust and safety

- **Only the recipient can read a plane.** It is sealed to the keys on their card: a one-time X25519 key agreement with each of their computers, HKDF-SHA256, then AES-256-CTR with an HMAC-SHA256 tag over everything (encrypt-then-MAC). A plane that has been changed in any way is refused before it is unzipped or read. GitHub, the ntfy relay and anyone reading the gist comment see ciphertext.
- **Every plane is signed.** The signature (Ed25519, over the note and a version label) must match a key on the sender's own card, or the plane is dropped. Replays and planes older than 3 days are dropped too.
- **Keys are pinned.** The first key a sender reaches you with is remembered. A plane signed by a key you have not seen from them before still arrives, with a red line saying so: maybe a new computer, maybe not them.
- **Block anyone.** Open one of their planes and press Block, or run `planes block NAME` (`planes unblock NAME` to undo). Their planes, pings and receipts are dropped before anything is looked up, and they get no answer back.
- **Friends only.** `planes allow NAME...` lets only those names through; `planes allow off` opens up again.
- **No floods.** At most 30 planes an hour are accepted from any one sender.
- **What is not hidden.** Who sent a plane to whom, and when, is visible on the recipient's public gist until their listener takes the comment (usually seconds). The trust root is GitHub: someone who takes over a GitHub account can publish keys for it, which is what the new-key warning is for.
- **Coming from 2.x?** Update and you're done: your computer makes its new keys and updates your card by itself. Friends still on 2.x show as "has an older Paper Planes", with a button that copies the update command for them.
- **The token** only has the `gist` scope, sits in a 600 file in `~/.local/state/omarchy/paperplanes`, and never goes on a command line or into a log. Like every Omarchy plugin, Paper Planes runs inside the shell without a sandbox, so read the code before you install it.

## Remove

```bash
~/.config/omarchy/plugins/io.github.itscallssh.paperplanes/planes logout
omarchy plugin remove io.github.itscallssh.paperplanes
rm -rf ~/.local/state/omarchy/paperplanes
```

`planes logout` takes this computer's key off your card, deletes the `paperplanes.json` gist when this was the last computer on it, and forgets the sign-in. If you've already removed the plugin, delete the `paperplanes.json` gist at gist.github.com yourself. To revoke the sign-in itself, find "Paper Planes" under github.com/settings/applications (or sign the GitHub CLI out, if that's what it used).

## Develop

```bash
node test/flight.test.js      # the flight lands where it should, on the floor
node test/ink.test.js         # the rubber stamps
node test/qml.test.js         # no QML file declares a name twice (it would not load)
bash test/planes.test.sh      # sign-in, cards, sealing, signing and refusing, against a local stand-in for GitHub (needs python3)
```

MIT licensed.
