<h1 align="center">antigravity-cli-clock</h1>

<p align="center">The time, in the corner of Antigravity CLI.</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="images/clock-dark.png">
    <img src="images/clock-light.png" width="880" alt="The bottom of an Antigravity CLI session: the time at the left of the status line, mode, model and effort at the right">
  </picture>
</p>

A fullscreen terminal hides the menu bar, and the clock goes with it. This script puts the time at the left end of Antigravity CLI's status line, in place of `? for shortcuts`, so it takes no extra row.

## Install

Download `clock.sh` and make it executable:

```sh
curl -fsSL -o ~/.gemini/antigravity-cli/clock.sh \
  https://raw.githubusercontent.com/Maksim-Burtsev/antigravity-cli-clock/main/clock.sh
chmod +x ~/.gemini/antigravity-cli/clock.sh
```

Then in an Antigravity CLI session:

```text
/statusline ~/.gemini/antigravity-cli/clock.sh
```

`/statusline delete` brings the built-in line back.

## Time format

The clock is 24-hour. For anything else, add a strftime format or `TZ` to the command:

| You see | You set |
| :-- | :-- |
| `22:45` | `/statusline ~/.gemini/antigravity-cli/clock.sh` |
| `10:45 PM` | `/statusline ~/.gemini/antigravity-cli/clock.sh '%-I:%M %p'` |
| `18:45Z` | `/statusline TZ=UTC ~/.gemini/antigravity-cli/clock.sh '%H:%MZ'` |
| the time in another zone | `/statusline TZ=Europe/London ~/.gemini/antigravity-cli/clock.sh` |

The clock moves once a minute, so a format with seconds won't tick.

## How it keeps ticking

Antigravity CLI runs the status line script only when its state changes, so the clock of an idle session would freeze. There is no refresh interval yet ([#849](https://github.com/google-antigravity/antigravity-cli/issues/849)). Until there is, `clock.sh` keeps one small background process per CLI session. Once a minute it sends the CLI a `SIGWINCH`; the CLI takes that for a resized window, redraws in one frame and runs the script again. Your prompt, cursor and scroll position stay where they are. The process writes nothing to disk and is gone within seconds after the CLI exits.

## Good to know

- A status line script replaces the whole built-in line. `clock.sh` draws the mode, model and effort again, but the `? for shortcuts` and `esc to cancel` hints and the `quota` and `reset` usage indicators go away.
- In a narrow window it prints the time alone.
- It needs [`jq`](https://jqlang.org/) for the right side; without it, it prints the time alone.
- It runs on macOS and Linux.

## Develop

```sh
./test.sh
```

## License

[MIT](LICENSE)
