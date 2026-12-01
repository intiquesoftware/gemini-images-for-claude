---
name: gemini-imagegen
description: >
  Generate or edit images with Google Gemini's image model straight from Claude Code, through the
  Antigravity CLI (`agy`, Google sign-in on a Google AI Pro or Ultra plan, no Gemini API key),
  then finish them to spec: exact pixel or print size, resolution/DPI, padding or margins, fit
  (contain/cover), background, upscale, and output format (PNG, JPG, WebP, TIFF, PDF). Every run
  is approved in the chat first: prompt, reference images and results show right in the
  conversation, no browser needed (over 4 images, the user may pick an HTML page). Use when:
  "generate an image with Gemini", "make this in Gemini", "use Nano Banana", "run this prompt
  through Gemini", "create a poster/flyer/social graphic/ad image with Gemini", "make a 1080x1350
  version", "edit this photo with Gemini", "make 3 variations", "batch 12 images with Gemini", or
  when the user asks for both ChatGPT and Gemini versions (run this skill for the Gemini side).
  NOT for: video, vector/logo work that belongs in SVG, or image requests that name ChatGPT.
license: MIT
user-invocable: true
argument-hint: "<what to make> [output folder] [size/preset] [format] [padding] [variants]"
metadata:
  version: "1.0.0"
  category: images
---

# Gemini Images for Claude

Claude writes the prompt, Gemini makes the pixels (through the Antigravity CLI), a script makes
it to spec, Claude checks it, and the file lands in the folder the user chose. The whole loop
happens in the chat: the user sees the prompt and the reference images there, approves or tweaks
in plain words, and sees the finished image there too. Four scripts do the mechanical work. They
live in `scripts/` next to this file; below, `$SKILL_DIR` means the folder that contains this
SKILL.md.

| Script | Job |
|---|---|
| `scripts/gemini_generate.sh` | One headless `agy -p` call, Gemini's built-in image generation tool, raw image saved as PNG into a folder. Roughly 1 to 3 min per image. |
| `scripts/finish_image.py` | Size, DPI, padding, fit, background, upscale, format. Deterministic, never overwrites. |
| `scripts/make_preview.py` | Read-only HTML page, only for batches of more than 4 images when the user picks it (see "Review mode"); during a run it becomes the live results page. Opens from file://, no server. |
| `scripts/batch_generate.py` | Runs the approved manifest (1 or many jobs): generate + finish, 2 at a time, resumable. |

**Why the split:** Gemini's image tool picks its own pixel size (about 1 MP, e.g. 1264x848 for
3:2) and does not hold exact margins. So the prompt only sets **aspect ratio and composition**.
Every exact number (size, DPI, padding, format) is enforced by `finish_image.py`.

**Separate from ChatGPT Images for Claude.** This is its own skill. When the user asks for both,
run each skill on its own and show the results side by side; never route one through the other.

## Requirements

- The Antigravity CLI (`agy`), signed in once with Google OAuth on a Google account whose plan
  includes Gemini image generation (Google AI Pro or Ultra). Sign-in: run `agy` in a terminal,
  choose "Google OAuth", finish the Google page, paste the code back into that same terminal.
  The scripts look for the CLI in this order: `$AGY_BIN`, then `agy` on `PATH`, then
  `~/.local/bin/agy`. If none is found, or it is signed out, the script exits 3 with a message.
- Python 3 with Pillow (`python3 -m pip install Pillow`).
- The Antigravity desktop app is **not** needed and does not need to be open.

## Inputs to collect

Take them from the request. Ask only for what blocks the job; default the rest and say so.

| Input | Default |
|---|---|
| What to make / prompt | **Required.** |
| Base folder | **Required. Ask if not given** (see "Where files go"). |
| Exact on-image text | None. Any text gets checked letter by letter (step 8). |
| Size | A preset from `references/output-options.md`, or `WxH` px, or `WxHin` / `WxHmm` for print. None = keep native size. |
| Resolution | 300 dpi for print sizes, 72 for screen sizes. |
| Padding | 0. Accepts px, in, mm, % of the short edge; 1 to 4 values in CSS order (top right bottom left). |
| Fit | `contain` (whole image, padding fills the rest). `cover` fills and crops. |
| Background (padding colour) | `auto` (sampled from the image corners). Or hex, `white`, `transparent`. |
| Format | PNG. JPG for photos going to social, PDF for print handoff, WebP for web. |
| Variants | 1. Each variant is its own generation (1 to 2.5 min, counts against the Google AI plan). |
| Reference / edit images | None. Any image file works (see "Source images"). |

**Batch size:** any number of images works. Past 4, call out the count and estimated time in the
review handoff; Google AI plan image limits are not published and vary.

## Review mode

**Chat (default).** Everything the user needs to see goes into the conversation:

- **Images** (reference images before a run, finished images after): send the file itself into
  the chat with the host's send-file tool, so it renders inline or in the side panel. In the
  Claude desktop app that is `SendUserFile` with `display: "render"`. One card per image; for a
  run of several references, one card each is fine up to about 4. If the host has no such tool,
  give the full path instead.
- **The prompt**: a short labeled table (Reference, Format, Scene, Subject, Wardrobe or
  Product, Text verbatim, Palette, Avoid), not one long paragraph. The full prompt still goes in
  the manifest. Below the table, list the defaults you picked (output folder, size, anything
  left out such as a logo the user didn't name) so they can change them in one reply.
- **Tweaks**: after a change, re-post only the rows that changed.
- **Next step links**: when the image is headed somewhere else (a video model, a print shop, a
  social scheduler), give that prompt or text in a fenced code block so it gets a Copy button,
  put a plain markdown link to the tool next to it (e.g. `[Open Google Flow](https://flow.google.com/)`
  for an image-to-video start frame), and reveal the file so it can be dragged in
  (`open -R "<file>"` on macOS, or the host's reveal-in-Finder tool).

**HTML page (only for batches of more than 4 images, and only if the user picks it).** For 1 to
4 images, never build or open an HTML page: everything stays in the chat. For more than 4,
**ask before the review** (AskUserQuestion when available): "This batch is N images. Review it
here in the chat, or open it as an HTML page in your browser?" Offer "Here in the chat" first
and "HTML page" second, and say the HTML page shows every prompt side by side and fills in with
results as they finish. Use the answer for the whole batch (review, live results and the final
report). If the host can't ask, stay in the chat.

## Source images

Any image file can be sent with a prompt, in one of two roles: **reference** (likeness, logo,
style; several allowed, `refs` in the manifest) or **edit target** (change only what's asked,
keep the rest; `edit`).

**Never `edit` an image Gemini generated.** Each rework of a generated image loses quality
and drifts faces (hair, skin and fine detail get worse every round; identity drifts further
with each pass). For a change to a generated image, run a new fresh job: the same prompt with
the change written in, plus the original real reference photos. `edit` is only for real photos
(a client's own photo, a product shot).

**Use only images the user names, or that the prompt doc they point to names.** Never search
folders and pick images yourself. If a prompt says "attached", "reference photo", "exact
likeness", "reproduce the logo" or similar but no file is named, ask which file before the
review. If a named file doesn't exist at that path, say so and ask; don't substitute a
look-alike. The review shows every image being sent, so the user confirms them along with the
prompt. Use absolute paths for `refs` and `edit`.

## Where files go

**There is no default output folder. The user picks the base folder.** If they haven't named
one, and the prompt doc they point to doesn't say, **ask before the review** (use
AskUserQuestion when available). Suggest 2-3 likely folders from the current project (an
existing exports, assets, images or print folder) and let them choose or type another. Never
pick one silently.

Inside the base folder the layout is fixed:

```
<base folder>/
  <name>-<preset>.jpg ...          finished files
  gemini-raw/
    <set>.json                     manifest (what gets generated)
    <set>.preview.html             the approval page (HTML mode only)
    <set>.status.json              batch progress
    <name>.png                     raw original from Gemini, kept (stored as PNG)
    <name>.prompt.txt              exact prompt sent
    <name>.agy/                    agy instructions, JSON result, stderr
```

Name files `<project-slug>-<subject>` in kebab case, e.g. `acme-bakery-spring-poster`. Nothing
is ever overwritten; repeats get `-v2`, `-v3`.

The Antigravity CLI also keeps its own copy of each image under
`~/.gemini/antigravity-cli/brain/<conversation>/`. Leave it alone.

## Workflow

Every run, even a single image, goes manifest → review → approval → generate. Nothing is sent
to Gemini until the user says go (a reply that asks for a change and clearly says to go ahead
with it also counts).

1. **Load context.** Settle the base folder (ask, see above). If the project has brand docs
   (brand guidelines, style guide, design tokens), read colours, fonts and voice before writing
   the prompt. Follow any writing rules the project or user has set for on-image copy.

2. **Write the prompt(s).** Use labeled sections (Reference images, Use case, Asset type,
   Subject, Style, Composition, Lighting, Palette, `Text (verbatim)`, Constraints, Avoid). Rules:
   - State the **aspect ratio** and orientation in words ("portrait 4:5").
   - For padding or print margins, ask for **generous even breathing room**, never for exact
     inches or pixels. The exact margin is applied later with `trim` + `padding`.
   - Quote every on-image word and say "no other words, letters, logos or watermarks".
   - Photo plus text overlay: describe two layers, a full-bleed photo and an inset graphics
     layer that holds the text. Never write "fit inside the central 70%"; image models respond
     by shrinking the whole picture.
   - When reference images are attached, open the prompt by saying what each one is for
     (likeness to match, logo to reproduce exactly, style only).
   - Detailed prompt from the user: normalize it, do not embellish.

3. **Write the manifest** to `<base>/gemini-raw/<project-slug>-<set>-<YYYY-MM-DD>.json`. The
   format is in the docstring of `scripts/batch_generate.py`: `defaults` (aspect, finish list)
   plus `jobs` (name, prompt, optional aspect, refs, edit, transparent, finish). Finish entries
   take any `finish_image.py` flag (preset, size, dpi, fit, padding, trim, bg, upscale, format,
   quality); full list in `references/output-options.md`. Several finish entries per job give
   several files from one generation; the preset name becomes the file suffix (or set
   `suffix`). Variants of one idea are separate jobs (`-a`, `-b` names).

4. **Hand over the review.** Chat mode (default): send each reference image to the chat, post
   the prompt table and the defaults you picked, give the image count and a time estimate
   (about 2 min per image, halved at concurrency 2), and stop.

   HTML mode (more than 4 images, and the user picked the HTML page): build the page and open it.
   ```bash
   python3 "$SKILL_DIR/scripts/make_preview.py" "<manifest>" --raw-dir "<base>/gemini-raw" --final-dir "<base>" --title "<Project name>"
   ```
   Then open the printed `.preview.html` in the user's browser (`open` on macOS, `xdg-open` on
   Linux). The page is read-only: every prompt, the outputs, reference thumbnails and both
   folders. Give the user its full path, the image count and the time estimate, and stop.
   More than 4 images: say the count and time explicitly; approving is the opt-in. Do not make
   the preview editable.

5. **Wait for "go" or change requests.** Changes come in chat ("make the text white"): update
   the manifest, then re-post only the changed rows (chat mode) or rebuild and reopen the page
   (HTML mode, same command, it overwrites), and wait again. Only "go" (or a clear equivalent) starts generation.

6. **Generate and finish.**
   ```bash
   python3 "$SKILL_DIR/scripts/batch_generate.py" "<manifest>" --raw-dir "<base>/gemini-raw" --final-dir "<base>" --concurrency 2
   ```
   One or two images: run in the foreground with a long timeout (10 min). More: run it in the
   background. Go above concurrency 2 only if the user asks; max 4. Progress is saved to
   `<manifest-stem>.status.json`; re-running the same command resumes and skips finished jobs.
   `--dry-run` validates the manifest and lists the jobs without generating anything.

   **Live results (HTML mode only):** the batch rebuilds the preview page every time a job starts or finishes.
   Each card then shows a status badge, the generated original, the finished files (images as
   thumbnails, PDF/TIFF as links) and any warning, and the page reloads itself every 15 s while
   jobs are queued or running. The copy the user approved has no auto-reload, so right after
   starting the batch, open the preview page again so they get the live version.
   Each card reads top to bottom: prompt, output (images, then type, size, resolution and file
   size of every file), then files and links. Every file and folder (references, planned and
   finished files, raw original, agy log, plus the batch folders, manifest and page at the
   bottom) has a Copy path button; full paths are hidden on load behind a "Full paths" switch.
   There are no open-in-Finder links: browsers can only open file:// links in the browser.
   - **Gemini limit (`IMAGEGEN_UNAVAILABLE`, usually the plan's image quota):** the batch
     pauses on its own. It starts no new jobs, lets the ones already running finish, waits 2
     min, then retries the refused and unstarted jobs (later pauses wait 4, then 8 min). After 3
     pauses it stops; re-running the same command resumes. `--pause-minutes` and `--max-pauses`
     change this (`--max-pauses 0` stops at the first limit). A single image run with
     `gemini_generate.sh` still exits 4 right away.
   - **Keep the user told, live.** A background batch only notifies you when it ends, so a
     pause would otherwise be silent. Whenever a batch runs in the background, also watch its
     output for lines starting `[`, `PAUSED:`, `RESUMED:` and `STOPPED:` (in Claude Code, the
     Monitor tool with a filter such as `grep -E --line-buffered '^(\[|PAUSED|RESUMED|STOPPED)'`)
     and relay each to the user in one plain line as it arrives, for example: "Gemini says image
     generation is unavailable, most likely your plan's image limit. 12 of 20 are done and saved;
     I'll retry the other 8 at 11:15." Then "Resumed, retrying 8." Then each image as it lands
     (chat mode: send it). On `STOPPED:`, say what is saved, what is left, and that re-running
     later finishes it. If the host has no way to watch output, run with `--max-pauses 0` so the
     batch ends at the limit and you can tell the user right away. A paid Gemini API key would be a different, billed route. **Ask the user; never
     switch on your own.** A batch that
     may pause should run in the background, since pauses can outlast a foreground timeout.
   - Exit 3: `agy` not found or not signed in. Tell the user (see Requirements).

7. **Look at every raw image** with Read.

8. **Check the text letter by letter** against the requested copy: spelling, extra or missing
   words, stray letters, fake labels or signatures. Also check likeness, logo fidelity against
   the reference, composition, and the Avoid list. On a miss, fix that job's prompt in the
   manifest (one targeted change, e.g. spell the word out letter by letter) and re-run with
   `--redo <name>`. Still wrong after 2 retries: stop and show the user. A small flaw that is
   quicker to fix in a design tool (e.g. fake text on a product label): report it, don't
   regenerate.

9. **Check the finished files** (Read the image; for a PDF, `pdfinfo` for page size if
   available). Confirm padding looks right and `cover` didn't crop anything important. Read the
   batch report:
   - `WARNING: source enlarged` means detail is interpolated. For print over 1.5x, or when the
     user wants it sharp, offer an AI upscale with whatever tool they use and run
     `finish_image.py` on the upscaled file.
   - Print output under about 150 effective ppi: mention it.

10. **Show and report.** Send each finished image to the chat (chat mode), then report: full
    paths of finished files, size/format, text check result, any warning
    (upscale, ppi, retries, small flaws). For several images, a table: name, text check, files,
    notes. Offer the next variant or format in one line. If the image is a start frame for
    something else (a video, a print order), offer to write that prompt with its link (see
    "Review mode").

`scripts/gemini_generate.sh` and `scripts/finish_image.py` can still be called directly for a
quick re-finish of an existing raw image (a new size or format needs no new generation, so no
review). Anything that calls Gemini goes through the review.

## Known limits

- One image per generation call; variants are separate calls.
- Keep references to **5 or fewer per job** (refs + edit). More has not been tested.
- The aspect ratio in the prompt is usually honored but not always. Check the raw size in step
  9; `finish_image.py --fit cover` or a re-run fixes it.
- Native output is about 1 MP (smaller than ChatGPT's). Anything larger is an upscale.
- The image model ignores exact inch/pixel margin requests; margins are the finisher's job.
- Gemini follows exact character shapes from references less closely than ChatGPT (see Tested
  on). For mascots or logos, check silhouettes carefully in step 8.
- `agy --mode auto` may not be available on every account; the script uses the default mode,
  which worked headless. The script never passes `--dangerously-skip-permissions`.

## Tested on

Observed on macOS with Antigravity CLI 1.5.21 and a Google AI Pro account (2026-12-01). These are
notes from testing, not guarantees; agy and Gemini change often.

- Image generation works under `agy -p` with the Antigravity desktop app closed.
- The agent hands the job to an `image-generator` subagent that calls `generate_image`; the
  model name is not reported.
- Output was a JPG at 1264x848 for a 3:2 request, about 2 minutes per image.
- On-image text came out letter-perfect; a mascot silhouette from two references drifted
  (taller body, longer limbs).
