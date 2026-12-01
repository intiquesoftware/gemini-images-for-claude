# gemini-images-for-claude

![Love-triangle meme made with Gemini: "You", a vibe coder holding hands with the orange Claude mascot, looks back at a blue-violet "Gemini Images" mascot](assets/love-triangle-meme.jpg)

Do you love using Claude but want Gemini to make your images?

This is a Claude Code skill that makes images with Google Gemini's image model without leaving
Claude Code, and without a Gemini API key.

Claude writes the prompt. The Antigravity CLI (`agy`), signed in with your Google account, runs
Gemini's built-in image generation tool. Claude reads the result and checks any on-image text
letter by letter. A small Pillow script then finishes the file to spec: exact pixel or print
size, DPI, padding, fit, background, upscale, and format (PNG, JPG, WebP, TIFF, PDF).

Nothing is generated until you approve it, and you never have to leave the chat. The reference
images, the prompt and the finished image all show up right in the conversation (in the Claude
desktop app they open in the side panel). You reply "go", or type a change in plain words. No
browser page opens unless you choose one: for a batch of more than 4 images, Claude asks whether
you want to review it in the chat or on an HTML page that shows every prompt and result side by
side.

Prefer ChatGPT's image model? The sister skill is
[chatgpt-images-for-claude](https://github.com/intiquesoftware/chatgpt-images-for-claude). The
two are separate skills; install one or both and ask Claude for whichever you want.

## Why a finishing step

The image model picks its own pixel size (about 1 MP) and does not hold exact margins. So the
prompt asks only for aspect ratio and composition, and `finish_image.py` sets the exact size,
margins and format afterward. Ask for a letter-size PDF with 1.25 in margins and that is what
you get, every time.

## Requirements

- **Claude Code.**
- **Antigravity CLI (`agy`) signed in with Google.** Image generation needs a Google account
  whose plan includes it (tested on Google AI Pro). The Antigravity desktop app is not needed.
- **Python 3 with Pillow:** `python3 -m pip install Pillow`
- **macOS** is the tested platform. The scripts are plain bash and Python and should run on
  Linux, but that is untested.

The scripts find `agy` in this order:

1. `$AGY_BIN`
2. `agy` on your `PATH`
3. `~/.local/bin/agy` (where the installer puts it)

## Install

Copy this folder into your Claude Code skills directory under the skill's name,
`gemini-imagegen` (the installed folder name must match the `name` in `SKILL.md`).

```bash
cp -R gemini-images-for-claude ~/.claude/skills/gemini-imagegen
```

For a single project, copy it to `<project>/.claude/skills/` instead.

Sign in once:

1. Run `agy` in a terminal.
2. Choose **Google OAuth** and finish the Google sign-in page.
3. Paste the code it shows back into that same terminal and press Enter.

Check that it works:

```bash
agy -p "Reply with just: OK"
```

## Quick start

In Claude Code:

> Make a portrait 4:5 poster with Gemini for a spring bake sale, headline "Spring Bake Sale",
> letter size PDF with 1 inch margins, save it in ./print

Claude will:

1. Ask for an output folder if you didn't give one. There is no default.
2. Show you the reference images and the prompt as a short table in the chat.
3. Wait. Type a change ("make the text white") and it re-posts only what changed, or say **go**.
4. Generate (about 1 to 3 minutes per image), check the text letter by letter, finish the
   files, show the finished image in the chat and report the paths.
5. If the image is the start frame for something else, such as an image-to-video model, write
   that prompt in a copyable block with a link to the tool, and reveal the file in Finder so you
   can drag it in.

Output layout:

```
<your folder>/
  spring-bake-sale.pdf        finished files
  gemini-raw/                 manifest, status, raw PNGs, prompts, agy logs (and the preview page, if used)
```

Files are never overwritten; repeats get `-v2`, `-v3`.

## The scripts

They also work on their own.

| Script | What it does |
|---|---|
| `scripts/gemini_generate.sh` | One image through a headless `agy -p` call. |
| `scripts/finish_image.py` | Size, DPI, padding, fit, background, upscale, format. |
| `scripts/make_preview.py` | Read-only HTML preview of a manifest, offered for batches of more than 4 images; shows results once a batch runs. |
| `scripts/batch_generate.py` | Runs a manifest: 2 at a time by default (max 4), resumable, `--redo NAME`, `--dry-run`. |

Re-finish an existing image without generating a new one:

```bash
python3 scripts/finish_image.py raw.png --preset ig-feed --fit cover --out out/promo.jpg
```

All presets and flags: [references/output-options.md](references/output-options.md). The
manifest format is in the docstring of `scripts/batch_generate.py`.

## Limits

- One image per generation; variants are separate generations.
- Native output is about 1 MP. Anything larger is interpolated; the finisher warns when it
  enlarges more than 1.5x.
- Exact margins in the prompt are ignored by the model. Use `--trim` and `--padding`.
- Gemini follows exact character shapes from reference images less closely than ChatGPT's
  model; check mascots and logos closely.
- Google plan image limits are not published. When Gemini says image generation is unavailable
  (usually the plan limit), a batch pauses on its own: it lets the running images finish, waits
  2 minutes, and retries (then 4 and 8 minutes if it is still refused). Claude tells you in the
  chat when it pauses. After 3 pauses it stops; re-run the same command later and it picks up
  where it left off. The skill never switches to a paid API key without asking you.

## Tested on

macOS, Antigravity CLI 1.5.21, Google AI Pro, December 2026. Notes from testing, not guarantees:

- Image generation works under `agy -p` with the Antigravity desktop app closed.
- About 1 MP native (1264x848 for 3:2), JPG from the tool (stored as PNG); about 2 minutes per
  image.
- On-image text was letter-perfect in testing.
- The model name is not reported by the tool.

## Tests

`tests/smoke.sh` runs offline smoke tests with a stub `agy`, so it generates nothing and uses
none of your plan:

```bash
bash tests/smoke.sh
```

## Terms, privacy and consent

- Not affiliated with or endorsed by Google or Anthropic. Gemini, Antigravity and Claude are
  trademarks of their owners.
- You are responsible for following Google's terms and your plan's limits. For unattended,
  scheduled or CI use, use a Gemini API key instead of a personal sign-in.
- Prompts and reference images are sent to Google.
- Only use a person's likeness with their consent.

## License

MIT. See [LICENSE](LICENSE).
